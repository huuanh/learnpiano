#include "Bridge.h"
#include <algorithm>
#include <atomic>
#include <cmath>
#include <mutex>
#include <vector>

// The 90 immutable stereo samples are shared by playback and offline video.
struct Frame { int16_t l,r; };
static std::vector<Frame> samples[90];
void storeTone(int index,const float *l,const float *r,int frames) {
    auto &s=samples[index];
    s.resize(frames);
    int start=0;
    while(start<frames-2 && std::max(fabs(l[start]),fabs(r[start]))<0.0006) ++start;
    start=std::max(0,start-35);
    auto quantize=[](float x){return int16_t(std::clamp(x,-1.f,1.f)*32766);};
    for(int i=start;i<frames;i++) {
        float fade=std::min(1.f,(frames-i)/44100.f);
        s[i-start]={quantize(l[i]*fade),quantize(r[i]*fade)};
    }
    s.resize(frames-start);
}
struct Voice {
    int key=0, sample=0;
    double pos=0, step=1;
    float gain=0, decay=1;
    bool down=false;
};
struct MobileVoices {
    Voice voices[96];
    struct Event { int key,value; } queue[1024];
    std::mutex writers;
    std::atomic<unsigned> head{0},tail{0};
    std::atomic<bool> overflow{false};
    bool pedal=false;
    double rate;
    float release,fast;
    void handle(int key,int value) {
        if(key==-2) {
            pedal=false;
            for(auto &v:voices) {v.down=false;v.decay=fast;}
        } else if(key==-1) {
            pedal=value>=64;
            if(!pedal) for(auto &v:voices) if(!v.down) v.decay=std::min(v.decay,release);
        } else if(value==0) {
            for(auto &v:voices) if(v.key==key && v.down) {
                v.down=false;
                if(!pedal) v.decay=release;
            }
        } else if(key>=0 && key<=127) {
            Voice *slot=voices;
            for(auto &v:voices) {
                if(v.key==key && v.gain>0) {v.down=false;v.decay=fast;}
                if(v.gain<slot->gain) slot=&v;
            }
            int root=std::clamp((key-20)/3,0,29);
            int layer=value<55?0:value<95?1:2;
            double pitch=std::exp2((key-(21+3*root))/12.);
            float scale=layer==0?1.48f:layer==1?1.0f:0.72f;
            *slot={key,root*3+layer,0,pitch*44100/rate,
                   scale*(0.08f+value/127.f)*0.52f,1,true};
        }
    }
};
MobileVoices *newVoices(double rate) {
    auto *p=new MobileVoices;
    p->rate=rate;
    p->release=float(exp(-1/(0.085*rate)));
    p->fast=float(exp(-1/(0.008*rate)));
    return p;
}
void dropVoices(MobileVoices *p){delete p;}
void postNote(MobileVoices *p,int key,int value) {
    std::lock_guard<std::mutex> guard(p->writers);
    auto h=p->head.load(std::memory_order_relaxed);
    if(h-p->tail.load(std::memory_order_acquire)>=1024) {p->overflow=true;return;}
    p->queue[h%1024]={key,value};
    p->head.store(h+1,std::memory_order_release);
}
// Audio thread reads the queue without locking, allocation or file access.
void mixVoices(MobileVoices *p,float *l,float *r,int count) {
    std::fill_n(l,count,0.f);
    std::fill_n(r,count,0.f);
    auto t=p->tail.load(std::memory_order_relaxed),end=p->head.load(std::memory_order_acquire);
    while(t!=end) {
        auto e=p->queue[t++%1024];
        p->handle(e.key,e.value);
    }
    p->tail.store(t,std::memory_order_release);
    if(p->overflow.exchange(false)) p->handle(-2,0);
    for(auto &v:p->voices) {
        if(!v.gain) continue;
        auto &s=samples[v.sample];
        for(int j=0;j<count;++j) {
            size_t i=size_t(v.pos);
            if(i+1>=s.size() || v.gain<0.00003f){v.gain=0;break;}
            float f=float(v.pos-i),g=v.gain/32768.f;
            l[j]+=g*(s[i].l+f*(s[i+1].l-s[i].l));
            r[j]+=g*(s[i].r+f*(s[i+1].r-s[i].r));
            v.pos+=v.step;
            v.gain*=v.decay;
        }
    }
    for(int i=0;i<count;i++) {
        l[i]=l[i]/sqrtf(1+l[i]*l[i]);
        r[i]=r[i]/sqrtf(1+r[i]*r[i]);
    }
}
