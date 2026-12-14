#include "Grand.h"
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdio>
#include <memory>
#include <mutex>
#include <vector>

// This reader only supports the 2013 consolidated stereo Steinway Grand 2
// layout installed by Apple's sound library. Nothing is extracted to disk.
namespace {
constexpr int frameCount = 45988864;
constexpr unsigned capacity = 1024;
struct Frame { int16_t left, right; };
struct Zone {
    int attack, length, tail, tailLength;
    float level;
    double step;
    float correlation=0;
};
struct Voice {
    const Zone *z = nullptr;
    double pos = 0;
    float gain = 0, decay = 1;
    int key = 0;
    bool held = false, replaced = false;
};
struct Event { int key, value; };
int read32(const unsigned char *p) {
    uint32_t v;
    memcpy(&v,p,4);
    return int(v);
}
float interpolate(float a,float b,float c,float d,float t) {
    return b + 0.5f*t*((c-a)+t*((2*a-5*b+4*c-d)+t*(3*(b-c)+d-a)));
}
float soften(float x) {
    const float t = fabsf(x)-0.72f;
    return t <= 0 ? x : copysignf(0.72f+0.25f*t/(0.25f+t),x);
}
}
struct Grand {
    std::vector<Frame> pcm;
    Zone zones[7][128]{};
    Voice voices[128]{};
    bool pedal = false;
    float damp[128]{}, retrigger;
    Event queue[capacity]{};
    std::mutex producers; // only MIDI and UI submit events. The renderer never takes this lock.
    std::atomic<unsigned> head{0}, tail{0};
    std::atomic<bool> overflow{false};
    std::atomic<UInt32> lastFrames{0};

    bool load(const char *exs,const char *audio,double rate) {
        using File = std::unique_ptr<FILE,decltype(&fclose)>;
        File bank(fopen(exs,"rb"),fclose), samples(fopen(audio,"rb"),fclose);
        if (!bank || !samples || rate < 8000 || rate > 768000) return false;
        unsigned char hdr[4096];
        if (fread(hdr,1,sizeof(hdr),samples.get())!=4096 || memcmp(hdr,"caff",4)) return false;
        pcm.resize(frameCount);
        if (fread(pcm.data(),sizeof(Frame),frameCount,samples.get())!=frameCount || fgetc(samples.get())!=EOF) return false;
        for (auto &s:pcm) {
            s.left = __builtin_bswap16(s.left);
            s.right = __builtin_bswap16(s.right);
        }
        // Each attack has its own sample range. Softer and louder takes
        // share a separate natural decay recording for each root key.
        fseek(bank.get(),124,SEEK_SET);
        for(int i=0;i<198;i++) {
            unsigned char z[212];
            if(fread(z,1,sizeof(z),bank.get())!=212 || z[3]!=65 || read32(z+4)!=128) return false;
            int root=z[85], lo=z[90], hi=z[91];
            int a=read32(z+96), b=read32(z+100), c=read32(z+200), d=read32(z+204);
            if(hi>127 || root<lo || root>hi || a<0 || a>frameCount-10000 || b<a+10000 || b>frameCount ||
               c<0 || c>frameCount-2000 || d<c+2000 || d>frameCount) return false;
            int layer=i<120 ? i/30 : 4+(i-120)/26;
            // Retain hammer noise just before the attack while trimming silent lead-in.
            int first = a;
            while(first<a+1800 && std::max(abs(int(pcm[first].left)),abs(int(pcm[first].right)))<180) ++first;
            if(first<a+1800) a=std::max(a,first-36);
            double sum=0;
            for(int k=a;k<a+8192;k++) {
                auto s=pcm[k];
                sum+=double(s.left)*s.left+double(s.right)*s.right;
            }
            double rms=sqrt(sum/16384.0);
            float level=float(std::clamp(pow(8500.0/std::max(1.,rms),0.7),0.65,2.3));
            for(int n=lo;n<=hi;n++) {
                zones[layer][n]={a,b-a,c,d-c,level,44100./rate*exp2((n-root)/12.)};
            }
        }
        for(int n=0;n<128;n++) {
            for(auto &layer:zones) if(!layer[n].length) return false;
            // Correct for the two recordings adding or cancelling near a
            // layer boundary. Estimate the shared energy of the attack once.
            for(int layer:{0,1,2,4,5}) {
                Zone &a=zones[layer][n], &b=zones[layer+1][n];
                double aa=0, ab=0, bb=0;
                for(int k=0;k<8192;k++) {
                    const auto &x=pcm[a.attack+k], &y=pcm[b.attack+k];
                    aa+=double(x.left)*x.left+double(x.right)*x.right;
                    ab+=double(x.left)*y.left+double(x.right)*y.right;
                    bb+=double(y.left)*y.left+double(y.right)*y.right;
                }
                a.correlation=std::clamp(ab/sqrt(std::max(1.,aa*bb)),-0.7,0.99);
            }
            // Lower strings take longer to damp. The top octave rings freely.
            double release=0.033+0.060*std::clamp((72.-n)/42.,0.,1.);
            damp[n]=float(exp(-1./(rate*release)));
        }
        retrigger=float(exp(-1./(rate*0.034)));
        return true;
    }
    void reset() {
        for(auto &v:voices) v={};
        pedal=false;
    }
    void strike(int key,int layer,float gain) {
        const Zone &z=zones[layer][key];
        auto *slot=voices;
        for(auto &v:voices) {
            if(!v.z) { slot=&v; break; }
            if(v.gain/(v.pos+1)<slot->gain/(slot->pos+1)) slot=&v;
        }
        *slot={&z,0,gain*z.level,1,key,true,false};
    }
    void apply(Event e) {
        int key=e.key, v=e.value;
        if(key==-2) { reset(); return; }
        if(key==-1) {
            pedal=v>=64;
            for(auto &s:voices) if(s.z && !s.held && !s.replaced && s.key<89)
                s.decay=pedal ? 1 : damp[s.key];
            return;
        }
        for(auto &s:voices) if(s.z && s.key==key && !s.replaced) {
            s.held=false;
            if(v>0) { s.replaced=true; s.decay=retrigger; }
            else if(!pedal && key<89) s.decay=damp[key];
        }
        if(!v) return;
        float gain=0.32f*(0.018f+0.982f*powf(float(v)/127,1.52f))/32768.f;
        int base=pedal ? 4 : 0;
        int layer=0;
        for(int threshold:{40,60,90}) {
            if(threshold==90 && pedal) break;
            if(v<threshold-4) break;
            if(v<threshold+4) {
                float t=float(v-threshold+4)/8;
                float a=cosf(t*1.57079633f), b=sinf(t*1.57079633f);
                gain/=sqrtf(1+2*a*b*zones[base+layer][key].correlation);
                strike(key,base+layer,gain*a);
                if(t>0) strike(key,base+layer+1,gain*b);
                return;
            }
            layer++;
        }
        strike(key,base+layer,gain);
    }
    void render(float *l,float *r,unsigned count) {
        unsigned read=tail.load(std::memory_order_relaxed), end=head.load(std::memory_order_acquire);
        if(overflow.exchange(false)) reset();
        else while(read!=end) apply(queue[read++%capacity]);
        tail.store(end,std::memory_order_release);
        std::fill_n(l,count,0.f);
        std::fill_n(r,count,0.f);
        for(auto &s:voices) if(s.z) {
            const auto &z=*s.z;
            constexpr int blend=640;
            int join=z.length-blend, finish=join+z.tailLength-3;
            for(unsigned i=0;i<count;i++) {
                int k=int(s.pos);
                if(k>=finish || s.gain<1.e-10f) { s.z=nullptr; break; }
                float t=float(s.pos-k);
                auto sample=[&](int x,float &left,float &right) {
                    auto p=pcm.data()+x;
                    const Frame &prev=p[k==0 ? 0 : -1];
                    left=interpolate(prev.left,p->left,p[1].left,p[2].left,t);
                    right=interpolate(prev.right,p->right,p[1].right,p[2].right,t);
                };
                float left,right;
                if(k<join) sample(z.attack+k,left,right);
                else {
                    sample(z.tail+k-join,left,right);
                    if(k<z.length-3) {
                        float a,b;
                        sample(z.attack+k,a,b);
                        float w=(k-join)/float(blend-3);
                        left=a+(left-a)*w; right=b+(right-b)*w;
                    }
                }
                float env=s.gain*std::min(1.f,k/24.f)*std::min(1.f,(finish-k)/1800.f);
                l[i]+=left*env; r[i]+=right*env;
                s.gain*=s.decay;
                s.pos+=z.step;
            }
        }
        for(unsigned i=0;i<count;i++) {
            l[i]=soften(l[i]); r[i]=soften(r[i]);
        }
    }
};
Grand *grandOpen(const char *bank,const char *audio,double rate) {
    auto p=std::make_unique<Grand>();
    return p->load(bank,audio,rate) ? p.release() : nullptr;
}
UInt32 grandLastFrames(Grand *p) { return p->lastFrames.load(std::memory_order_relaxed); }
void grandClose(Grand *p) { delete p; }
void grandEvent(Grand *p,int key,int value) {
    if(key < -2 || key>127 || value<0 || value>127) return;
    std::lock_guard<std::mutex> lock(p->producers);
    unsigned h=p->head.load(std::memory_order_relaxed);
    if(h-p->tail.load(std::memory_order_acquire)>=capacity) { p->overflow.store(true); return; }
    p->queue[h%capacity]={key,value};
    p->head.store(h+1,std::memory_order_release);
}
OSStatus grandRender(Grand *p,AudioBufferList *buffers,UInt32 frames) {
    if(buffers->mNumberBuffers!=2) return kAudio_ParamError;
    for(int i=0;i<2;i++) if(!buffers->mBuffers[i].mData || buffers->mBuffers[i].mDataByteSize<frames*sizeof(float)) return kAudio_ParamError;
    p->lastFrames.store(frames,std::memory_order_relaxed);
    p->render((float*)buffers->mBuffers[0].mData,(float*)buffers->mBuffers[1].mData,frames);
    return noErr;
}
