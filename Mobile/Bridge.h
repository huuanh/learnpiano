#include "../Core/MayCore.h"
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct MobileVoices MobileVoices;
void storeTone(int index, const float *left, const float *right, int frames);
MobileVoices *newVoices(double rate);
void dropVoices(MobileVoices *p);
void postNote(MobileVoices *p, int key, int value);
void mixVoices(MobileVoices *p, float *left, float *right, int count);
#ifdef __cplusplus
}
#endif
