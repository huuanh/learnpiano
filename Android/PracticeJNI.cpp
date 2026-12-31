#include "MayCore.h"
#include <jni.h>
#include <algorithm>
#include <limits>
#include <vector>

// A single UI-thread owner per activity. Never call JNI from the AAudio callback.
namespace {
using Row = std::vector<MPNote>;
struct Session {
    Row notes;
    std::vector<int> boundary;
    MPScore score{}, last{};
    std::vector<MPEvent> attacks;
    MPBacking *backing = mpCreateBacking();
    bool matched = false, flexible = false, cued = false;
    ~Session() { mpDestroyBacking(backing); }
    void reset(bool clearScore) {
        if (clearScore) {
            score = {};
            last = {};
        }
        score.hasPrevious = false;
        matched = false;
        cued = false;
        attacks.clear();
        mpDestroyBacking(backing);
        backing = mpCreateBacking();
    }
    Row group(int index, int hand) const {
        Row result;
        if (index < 0 || index >= int(boundary.size()) - 1)
            return result;
        for (int i = boundary[index]; i < boundary[index + 1]; i++)
            if (!hand || hand == notes[i].hand)
                result.push_back(notes[i]);
        return result;
    }
};
Session &session(jlong ptr) {
    return *reinterpret_cast<Session *>(ptr);
}
jintArray ints(JNIEnv *env, const std::vector<jint> &data) {
    auto result = env->NewIntArray(data.size());
    if (result && !data.empty())
        env->SetIntArrayRegion(result, 0, data.size(), data.data());
    return result;
}
std::vector<jint> readKeys(JNIEnv *env, jintArray data) {
    std::vector<jint> keys(env->GetArrayLength(data));
    if (!keys.empty())
        env->GetIntArrayRegion(data, 0, keys.size(), keys.data());
    return keys;
}
} // namespace
#define JNI_METHOD(type, name)                                                                         \
    extern "C" JNIEXPORT type JNICALL Java_local_xiu_maypiano_PracticeCore_##name
JNI_METHOD(jlong, create)(JNIEnv *, jclass) {
    return reinterpret_cast<jlong>(new Session);
}
JNI_METHOD(void, destroy)(JNIEnv *, jclass, jlong ptr) {
    delete reinterpret_cast<Session *>(ptr);
}
JNI_METHOD(void, reset)(JNIEnv *, jclass, jlong ptr, jboolean clear) {
    session(ptr).reset(clear);
}
JNI_METHOD(jint, decode)(JNIEnv *, jclass, jint status, jint key, jint value) {
    MPEvent event{};
    if (!mpDecode(status, key, value, &event))
        return -1;
    return ((event.key + 2) << 8) | event.value;
}
// Rows contain exact score seconds (not rounded UI milliseconds), MIDI lane,
// printed staff and optional author-provided hand/finger locks for drills.
JNI_METHOD(jintArray, analyze)(JNIEnv *env, jclass, jlong ptr, jdoubleArray data, jboolean flexible) {
    auto &s = session(ptr);
    s.reset(true);
    s.flexible = flexible;
    const int length = env->GetArrayLength(data);
    if (!length || length % 8)
        return nullptr;
    std::vector<double> raw(length);
    env->GetDoubleArrayRegion(data, 0, length, raw.data());
    s.notes.clear();
    s.boundary.clear();
    for (int i = 0; i < length; i += 8) {
        MPNote n{};
        n.start = raw[i];
        n.end = raw[i + 1];
        n.key = int(raw[i + 2]);
        n.velocity = int(raw[i + 3]);
        n.lane = int(raw[i + 4]);
        n.printed = int(raw[i + 5]);
        n.forced = int(raw[i + 6]);
        n.preset = int(raw[i + 7]);
        if (unsigned(n.key) > 127 || n.forced < 0 || n.forced > 2 || n.preset > 5)
            return nullptr;
        s.notes.push_back(n);
    }
    mpAnalyze(s.notes.data(), s.notes.size());
    std::vector<int> out;
    for (int i = 0; i < int(s.notes.size()); i++) {
        auto &n = s.notes[i];
        if (n.group == int(s.boundary.size()))
            s.boundary.push_back(i);
        out.insert(out.end(), {n.group, n.hand, n.finger});
    }
    s.boundary.push_back(s.notes.size());
    return ints(env, out);
}
JNI_METHOD(jint, event)(JNIEnv *env, jclass, jlong ptr, jint step, jint next, jint hand, jint key,
                        jboolean down, jdouble time, jdouble speed, jintArray pressed, jboolean last) {
    auto &s = session(ptr);
    auto current = s.group(step, hand);
    if (current.empty() || unsigned(key) > 127)
        return 0;
    auto following = s.matched ? s.group(next, hand) : Row{};
    auto held = readKeys(env, pressed);
    if (down)
        mpRelease(s.backing, key);
    auto decision = mpDecide(current.data(), current.size(), following.data(), following.size(),
                             held.data(), held.size(), key, down, s.matched, s.flexible);
    bool advance = false, stop = false;
    if (decision.legato || decision.finish) {
        if (!s.attacks.empty()) {
            mpFinish(&s.score, current.data(), current.size(), s.attacks.data(), s.attacks.size(),
                     current.front().start, s.matched, speed, s.flexible);
            advance = s.matched;
            if (advance && last) {
                s.last = s.score;
                s.score = {};
            }
            stop = !advance;
        }
        s.attacks.clear();
        s.matched = false;
        s.cued = false;
    }
    if (down) {
        s.attacks.push_back({time, key, 1, 0});
        s.matched = decision.matched;
    }
    bool cue = down && s.matched && !s.cued;
    if (cue)
        s.cued = true;
    return (s.matched ? 1 : 0) | (advance ? 2 : 0) | (decision.legato ? 4 : 0) | (cue ? 8 : 0) |
           (stop ? 16 : 0);
}
JNI_METHOD(void, cue)(JNIEnv *, jclass, jlong ptr, jint step, jint next, jint hand, jdouble speed,
                      jdouble now, jboolean loopStart, jint last) {
    auto &s = session(ptr);
    auto current = s.group(step, hand);
    if (current.empty() || s.attacks.empty())
        return;
    int first = s.boundary[step];
    int limit = next > step && next < int(s.boundary.size()) ? s.boundary[next] : int(s.notes.size());
    double interval = 0;
    if (loopStart) {
        mpStopNotes(s.backing);
        auto final = s.group(last, hand);
        if (!final.empty()) {
            double end = final.front().start;
            for (int i = s.boundary[last]; i < int(s.notes.size()); i++)
                end = std::max(end, s.notes[i].end);
            interval = std::max(.045, end - final.front().start);
        }
    }
    MPCue c{s.notes[first].start,
            current.front().start,
            std::numeric_limits<double>::infinity(),
            interval,
            speed,
            now,
            s.attacks.front().time,
            hand,
            false};
    mpCue(s.backing, s.notes.data() + first, limit - first, c);
}
JNI_METHOD(jintArray, tick)(JNIEnv *env, jclass, jlong ptr, jdouble now, jintArray pressed,
                            jint level) {
    auto &s = session(ptr);
    auto keys = readKeys(env, pressed);
    int count = 0;
    auto events = mpTick(s.backing, now, keys.data(), keys.size(), &count);
    std::vector<jint> out;
    out.reserve(1 + count * 2);
    out.push_back(mpBusy(s.backing));
    for (int i = 0; i < count; i++) {
        out.push_back(events[i].key);
        out.push_back(mpVolume(events[i].value, level));
    }
    return ints(env, out);
}
JNI_METHOD(jintArray, report)(JNIEnv *env, jclass, jlong ptr) {
    auto &s = session(ptr);
    auto &score = s.score.steps ? s.score : s.last;
    std::vector<int> out{score.steps};
    for (auto t : {score.total, score.left, score.right})
        out.insert(out.end(), {t.hit, t.expected, t.extra, t.onTime, t.timed, t.early, t.late});
    return ints(env, out);
}
