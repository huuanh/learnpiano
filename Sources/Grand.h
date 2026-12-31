#include "../Core/MayCore.h"
#pragma once
#include <AudioToolbox/AudioToolbox.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct Grand Grand;
Grand *grandOpen(const char *instrument, const char *audio, double rate);
UInt32 grandLastFrames(Grand *);
void grandClose(Grand *);
void grandEvent(Grand *, int key, int value);
OSStatus grandRender(Grand *, AudioBufferList *, UInt32 frames);
#ifdef __cplusplus
}
#endif
