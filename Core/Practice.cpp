#include "MayCore.h"
#include <algorithm>
#include <array>
#include <bitset>
#include <cmath>
#include <vector>

namespace {
using Keys = std::bitset<128>;
int pitch(int key, bool flexible) {
    return flexible ? key % 12 : key;
}
Keys keysOf(const MPNote *notes, int count, bool flexible) {
    Keys result;
    for (int i = 0; i < count; i++)
        if (unsigned(notes[i].key) < 128)
            result.set(pitch(notes[i].key, flexible));
    return result;
}
} // namespace
MPDecision mpDecide(const MPNote *current, int count, const MPNote *next, int nextCount,
                    const int *held, int heldCount, int key, bool down, bool matched, bool flexible) {
    if (!down)
        return {false, matched, false, heldCount == 0};
    if (unsigned(key) >= 128)
        return {false, false, true, false};
    const int k = pitch(key, flexible);
    const bool legato = matched && nextCount > 0 && keysOf(next, nextCount, flexible)[k];
    const auto expected = legato ? keysOf(next, nextCount, flexible) : keysOf(current, count, flexible);
    Keys played;
    if (legato)
        played.set(k); // only the fresh attack counts for the new chord
    else
        for (int i = 0; i < heldCount; i++)
            if (unsigned(held[i]) < 128)
                played.set(pitch(held[i], flexible));
    return {legato, played == expected, (played & ~expected).any(), false};
}

MPMistake mpFinish(MPScore *score, const MPNote *target, int count, const MPEvent *attacks, int n,
                   double anchor, bool matched, double speed, bool flexible) {
    if (n <= 0 || count <= 0 || !(speed > 0))
        return {};
    auto &s = *score;
    MPMistake mistake{!matched, false};
    // A retry can advance the lesson and anchor the next interval, but does
    // not erase the first attempt or add a second denominator.
    if (!s.retry) {
        s.steps++;
        std::vector<bool> used(n);
        const double interval = (anchor - s.reference) / speed;
        const double tolerance = std::clamp(interval * .20, .060, .180);
        for (int i = 0; i < count; i++) {
            const auto &note = target[i];
            auto &side = note.hand == 1 ? s.left : s.right;
            s.total.expected++;
            side.expected++;
            if (s.hasPrevious) {
                s.total.timed++;
                side.timed++;
            }
            int j = 0;
            while (j < n && (used[j] || pitch(attacks[j].key, flexible) != pitch(note.key, flexible)))
                j++;
            if (j == n) {
                mistake.pitch = true;
                continue;
            }
            used[j] = true;
            s.total.hit++;
            side.hit++;
            if (!s.hasPrevious)
                continue;
            double delta = attacks[j].time - s.played - interval - (note.start - anchor) / speed;
            if (std::abs(delta) <= tolerance) {
                s.total.onTime++;
                side.onTime++;
            } else if (delta < 0) {
                s.total.early++;
                side.early++;
                mistake.timing = true;
            } else {
                s.total.late++;
                side.late++;
                mistake.timing = true;
            }
        }
        for (int j = 0; j < n; j++)
            if (!used[j]) {
                const int key = attacks[j].key;
                auto nearest = std::min_element(target, target + count, [key](auto a, auto b) {
                    return std::abs(a.key - key) < std::abs(b.key - key);
                });
                s.total.extra++;
                (nearest->hand == 1 ? s.left : s.right).extra++;
                mistake.pitch = true;
            }
    }
    s.reference = anchor;
    s.played = attacks[0].time;
    s.hasPrevious = matched;
    s.retry = !matched;
    return mistake;
}
int mpReward(const MPScore *s, int steps, int percent, bool clean) {
    auto &t = s->total;
    if (clean && percent < 100 && s->steps == steps && t.hit == t.expected && !t.extra &&
        t.timed >= steps - 1 && t.onTime * 10 >= t.timed * 9)
        return std::min(100, percent + 5);
    return percent;
}
int mpVolume(int velocity, int level) {
    return velocity > 0 && level > 0 ? std::max(1, velocity * std::min(level, 100) / 100) : 0;
}

namespace {
struct Tempo {
    double lastScore = 0, lastInput = 0, stretch = 0;
    bool started = false, possiblePause = false;
    double scale(MPCue c) {
        const double gap = c.scoreTime - lastScore, elapsed = c.attack - lastInput;
        const bool first = !started;
        lastScore = c.scoreTime;
        lastInput = c.attack;
        started = true;
        const double expected = (gap > 0 ? gap : c.repeatInterval) / c.speed;
        const double reset = std::max(1.6, 2.6 * expected);
        // At B -> A the final written duration may be different from the
        // player's pause. Keep the measured pace for a continuous lap.
        if (c.repeatInterval > 0 && gap < 0 && stretch && elapsed > 0 && elapsed < reset) {
            possiblePause = false;
            return stretch / c.speed;
        }
        if (first || gap < 0 || expected <= 0 || elapsed >= reset) {
            possiblePause = false;
            stretch = 0;
            return 1 / c.speed;
        }
        if (elapsed < .045)
            return (stretch ? stretch : 1) / c.speed;
        double ratio = std::clamp(elapsed / expected, 1. / 3, 2.4);
        if (stretch && ratio > 2 * stretch && !possiblePause) {
            possiblePause = true;
            return std::min(2.4, stretch * 1.15) / c.speed;
        }
        possiblePause = false;
        double weight = std::abs(ratio - stretch) > stretch * .25 ? .85 : .60;
        stretch = stretch ? stretch + (ratio - stretch) * weight : ratio;
        return stretch / c.speed;
    }
};
struct Hit {
    int key, velocity;
    double start, end, scoreEnd;
};
struct Group {
    int id, low, velocity;
    double offset;
    std::vector<const MPNote *> notes;
    int priority(int bass) const {
        if (offset == 0)
            return 1000;
        return (low == bass ? 300 : 0) + (notes.size() > 1 ? 150 : 0) + velocity;
    }
};
} // namespace
struct MPBacking {
    Tempo follower;
    std::vector<Hit> pending;
    size_t index = 0;
    Keys held;
    std::array<Hit, 128> sounding{};
    std::vector<MPEvent> events;
};
MPBacking *mpCreateBacking() {
    return new MPBacking;
}
void mpDestroyBacking(MPBacking *b) {
    delete b;
}
void mpStopNotes(MPBacking *b) {
    b->pending.clear();
    b->index = 0;
    b->held.reset();
}
void mpRelease(MPBacking *b, int key) {
    if (unsigned(key) < 128)
        b->held.reset(key);
}
bool mpBusy(const MPBacking *b) {
    return b->index < b->pending.size() || b->held.any();
}
bool mpSounding(const MPBacking *b, int key) {
    return unsigned(key) < 128 && b->held[key];
}
void mpCue(MPBacking *b, const MPNote *notes, int count, MPCue c) {
    if (!c.hand || !(c.speed > 0))
        return;
    const double scale = c.intro ? 1 / c.speed : b->follower.scale(c);
    for (int k = 0; k < 128; k++)
        if (b->held[k]) {
            auto &hit = b->sounding[k];
            if (hit.end > c.now)
                hit.end = c.now + std::max(0., hit.scoreEnd - c.anchor) * scale;
        }
    b->pending.clear();
    b->index = 0;
    std::vector<Group> groups;
    int bass = 128;
    for (int i = 0; i < count; i++) {
        const auto &n = notes[i];
        if (n.hand == c.hand || unsigned(n.key) >= 128)
            continue;
        if (groups.empty() || groups.back().id != n.group)
            groups.push_back({n.group, n.key, n.velocity, (n.start - c.anchor) * scale, {}});
        auto &g = groups.back();
        g.notes.push_back(&n);
        g.low = std::min(g.low, n.key);
        g.velocity = std::max(g.velocity, n.velocity);
        bass = std::min(bass, n.key);
    }
    std::vector<const Group *> keep;
    for (auto &g : groups) {
        if (scale * c.speed < .95 && !keep.empty() && g.offset - keep.back()->offset < .050) {
            if (g.priority(bass) > keep.back()->priority(bass))
                keep.back() = &g;
        } else
            keep.push_back(&g);
    }
    for (auto group : keep)
        for (auto n : group->notes) {
            double end = std::min(n->end, c.cutoff);
            b->pending.push_back({n->key, n->velocity, c.now + (n->start - c.anchor) * scale,
                                  c.now + (end - c.anchor) * scale, end});
        }
}
const MPEvent *mpTick(MPBacking *b, double now, const int *player, int count, int *outCount) {
    auto &events = b->events;
    events.clear();
    Keys active;
    for (int i = 0; i < count; i++)
        if (unsigned(player[i]) < 128)
            active.set(player[i]);
    for (int k = 0; k < 128; k++)
        if (b->held[k] && b->sounding[k].end <= now) {
            b->held.reset(k);
            if (!active[k])
                events.push_back({now, k, 0, 0});
        }
    while (b->index < b->pending.size() && b->pending[b->index].start <= now) {
        const auto &hit = b->pending[b->index++];
        int k = hit.key;
        if (hit.end <= now || active[k])
            continue;
        if (b->held[k])
            events.push_back({now, k, 0, 0});
        b->held.set(k);
        b->sounding[k] = hit;
        events.push_back({now, k, hit.velocity, 0});
    }
    *outCount = int(events.size());
    return events.empty() ? nullptr : events.data();
}
