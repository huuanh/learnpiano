#include "Bridge.h"
#include <algorithm>
#include <atomic>
#include <cmath>
#include <mutex>
#include <vector>

// The 90 immutable stereo samples are shared by playback and offline video.
struct Frame { int16_t l,r; };
static std::vector<Frame> samples[90];
struct Blend { int index; float a,b; };
static Blend blends[30][128];
// Normalize attack energy, including correlation between adjacent layers.
// Build the entire curve once, before any real-time or offline rendering.
static void prepareRoot(int root) {
    auto energy=[](const auto &a,const auto &b) {
        double sum=0;
        size_t count=std::min({size_t(8192),a.size(),b.size()});
        for(size_t i=0;i<count;++i)
            sum+=double(a[i].l)*b[i].l+double(a[i].r)*b[i].r;
        return sum;
    };
    auto *bank=samples+root*3;
    double rms[3],corr[2];
    for(int i=0;i<3;++i) rms[i]=sqrt(std::max(1.,energy(bank[i],bank[i])));
    // Keep the middle take as the phase reference to avoid cancellation.
    double sign[3]={1,1,1};
    for(int i=0;i<2;++i) {
        const double c=energy(bank[i],bank[i+1])/(rms[i]*rms[i+1]);
        if(c<0) sign[i==0 ? 0 : 2]=-1;
        corr[i]=std::abs(c);
    }
    for(int v=1;v<=127;++v) {
        int i=v<75 ? 0 : 1;
        double t=std::clamp((v-(i==0?35.:75.))/40.,0.,1.);
        double b=t*t*(3-2*t),a=1-b;
        double gain=0.52*rms[1]/sqrt(a*a+b*b+2*a*b*corr[i]);
        blends[root][v]={3*root+i,float(sign[i]*a*gain/rms[i]),float(sign[i+1]*b*gain/rms[i+1])};
    }
}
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
    if(index%3==2) prepareRoot(index/3);
}
struct Voice {
    int key=0, sample=0;
    double pos=0, step=1;
    float gain=0, decay=1, a=0, b=0;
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
            const auto blend=blends[root][std::clamp(value,1,127)];
            double pitch=std::exp2((key-(21+3*root))/12.);
            *slot={key,blend.index,0,pitch*44100/rate,
                   0.08f+value/127.f,1,blend.a,blend.b,true};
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
        const auto &s=samples[v.sample], &other=samples[v.sample+1];
        const size_t length=std::max(v.a ? s.size():0,v.b ? other.size():0);
        for(int j=0;j<count;++j) {
            size_t i=size_t(v.pos);
            if(i+1>=length || v.gain<0.00003f){v.gain=0;break;}
            float f=float(v.pos-i),g=v.gain/32768.f;
            auto add=[&](const auto &tone,float weight){
                if(weight==0 || i+1>=tone.size()) return;
                l[j]+=g*weight*(tone[i].l+f*(tone[i+1].l-tone[i].l));
                r[j]+=g*weight*(tone[i].r+f*(tone[i+1].r-tone[i].r));
            };
            add(s,v.a); add(other,v.b);
            v.pos+=v.step;
            v.gain*=v.decay;
        }
    }
    for(int i=0;i<count;i++) {
        l[i]=l[i]/sqrtf(1+l[i]*l[i]);
        r[i]=r[i]/sqrtf(1+r[i]*r[i]);
    }
}
