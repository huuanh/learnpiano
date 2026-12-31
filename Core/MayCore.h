#pragma once
#include <stdbool.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

// C ABI, seconds throughout. Input arrays are borrowed only for the call.
// Hand: 0 unknown/both, 1 left, 2 right. preset: -1 auto, 0 hide, 1..5 override.
typedef struct {
    double start, end;
    int key, velocity, lane, printed, forced, preset;
    int group, hand, finger, review;
} MPNote;
typedef struct {
    double time;
    int key, value, lane;
} MPEvent;
// Maps MIDI 1 channel messages to notes, sustain (-1) or panic (-2).
bool mpDecode(int status, int data1, int data2, MPEvent *out);
// Caller provides room for count notes. Returns -1 on unsupported input.
int mpPair(const MPEvent *events, int count, bool printed, MPNote *notes);
void mpCluster(MPNote *notes, int count);
void mpAnalyze(MPNote *notes, int count);

typedef struct {
    bool legato, matched, extra, finish;
} MPDecision;
// held contains the current physical keys minus carried notes, after this event.
MPDecision mpDecide(const MPNote *current, int count, const MPNote *next, int nextCount,
                    const int *held, int heldCount, int key, bool down, bool matched, bool flexible);
typedef struct {
    int expected, hit, extra, timed, onTime, early, late;
} MPTotals;
typedef struct {
    MPTotals total, left, right;
    int steps;
    bool retry, hasPrevious;
    double reference, played;
} MPScore;
typedef struct {
    bool pitch, timing;
} MPMistake;
MPMistake mpFinish(MPScore *score, const MPNote *target, int count, const MPEvent *attacks,
                   int attacksCount, double anchor, bool matched, double speed, bool flexible);
int mpReward(const MPScore *score, int steps, int percent, bool clean);
int mpVolume(int velocity, int level);

// One owner per player. Process cues and ticks on the same control thread.
// The score clock drives tempo, the host clock schedules audio.
typedef struct MPBacking MPBacking;
MPBacking *mpCreateBacking(void);
void mpDestroyBacking(MPBacking *b);
void mpStopNotes(MPBacking *b);
void mpRelease(MPBacking *b, int key);
bool mpBusy(const MPBacking *b);
bool mpSounding(const MPBacking *b, int key);
typedef struct {
    double anchor, scoreTime, cutoff, repeatInterval, speed, now, attack;
    int hand;
    bool intro;
} MPCue;
void mpCue(MPBacking *b, const MPNote *notes, int count, MPCue cue);
// The returned events are owned by b, valid until the next tick or destruction.
const MPEvent *mpTick(MPBacking *b, double now, const int *player, int count, int *outCount);
#ifdef __cplusplus
}
#endif
