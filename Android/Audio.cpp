#include <aaudio/AAudio.h>
#include <android/asset_manager_jni.h>
#include <jni.h>
#include <algorithm>
#include <vector>
#include "Bridge.h"

// JNI calls are serialized by PianoAudio. Only the audio callback consumes the queue.
static MobileVoices *synth=nullptr;
static AAudioStream *stream=nullptr;
static bool loaded=false;
static aaudio_data_callback_result_t render(AAudioStream*,void* ctx,void* data,int32_t frames) {
    auto out=static_cast<float*>(data);
    float l[512],r[512];
    while(frames>0) {
        int n=std::min(512,frames);
        mixVoices(static_cast<MobileVoices*>(ctx),l,r,n);
        for(int i=0;i<n;i++) {*out++=l[i];*out++=r[i];}
        frames-=n;
    }
    return AAUDIO_CALLBACK_RESULT_CONTINUE;
}
static bool readBank(AAsset *a) {
    auto read=[a](void *bytes,int size) {
        auto p=static_cast<char*>(bytes);
        while(size>0) {
            int got=AAsset_read(a,p,size);
            if(got<=0) return false;
            p+=got;size-=got;
        }
        return true;
    };
    std::vector<int16_t> raw(264600*2);
    std::vector<float> l(264600),r(264600);
    for(int i=0;i<90;i++) {
        int frames=0;
        if(!read(&frames,4) || frames<4096 || frames>264600 || !read(raw.data(),frames*4)) return false;
        for(int j=0;j<frames;j++) {
            l[j]=raw[2*j]/32768.f;
            r[j]=raw[2*j+1]/32768.f;
        }
        storeTone(i,l.data(),r.data(),frames);
    }
    return true;
}
static void closeAudio() {
    if(stream) {AAudioStream_requestStop(stream);AAudioStream_close(stream);stream=nullptr;}
    if(synth) {dropVoices(synth);synth=nullptr;}
}
extern "C" JNIEXPORT jboolean JNICALL Java_local_xiu_maypiano_PianoAudio_prepare(JNIEnv *env,jclass,jobject manager) {
    if(loaded) return true;
    auto a=AAssetManager_open(AAssetManager_fromJava(env,manager),"grand.pcm",AASSET_MODE_STREAMING);
    if(!a) return false;
    loaded=readBank(a);
    AAsset_close(a);
    return loaded;
}
extern "C" JNIEXPORT jint JNICALL Java_local_xiu_maypiano_PianoAudio_start(JNIEnv*,jclass) {
    closeAudio();
    if(!loaded) return 0;
    for(int rate:{48000,44100}) {
        AAudioStreamBuilder *b=nullptr;
        if(AAudio_createStreamBuilder(&b)!=AAUDIO_OK) continue;
        synth=newVoices(rate);
        AAudioStreamBuilder_setSampleRate(b,rate);
        AAudioStreamBuilder_setChannelCount(b,2);
        AAudioStreamBuilder_setFormat(b,AAUDIO_FORMAT_PCM_FLOAT);
        AAudioStreamBuilder_setPerformanceMode(b,AAUDIO_PERFORMANCE_MODE_LOW_LATENCY);
        AAudioStreamBuilder_setDataCallback(b,render,synth);
        auto res=AAudioStreamBuilder_openStream(b,&stream);
        AAudioStreamBuilder_delete(b);
        if(res==AAUDIO_OK) {
            AAudioStream_setBufferSizeInFrames(stream,2*AAudioStream_getFramesPerBurst(stream));
            if(AAudioStream_requestStart(stream)==AAUDIO_OK) return rate;
        }
        closeAudio();
    }
    return 0;
}
extern "C" JNIEXPORT void JNICALL Java_local_xiu_maypiano_PianoAudio_note(JNIEnv*,jclass,jint key,jint value) {
    if(synth) postNote(synth,key,value);
}
extern "C" JNIEXPORT jboolean JNICALL Java_local_xiu_maypiano_PianoAudio_connected(JNIEnv*,jclass) {
    return stream && AAudioStream_getState(stream)!=AAUDIO_STREAM_STATE_DISCONNECTED;
}
extern "C" JNIEXPORT void JNICALL Java_local_xiu_maypiano_PianoAudio_stop(JNIEnv*,jclass) {closeAudio();}
