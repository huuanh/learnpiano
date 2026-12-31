// Host-side check of the packed Android bank with the shared iOS/Android mixer.
#include "Bridge.h"
#include <cassert>
#include <cmath>
#include <cstdio>
#include <vector>
int main(int argc,char** argv) {
    assert(argc==2);
    FILE *f=fopen(argv[1],"rb");
    assert(f);
    for(int i=0;i<90;i++) {
        int n=0;
        assert(fread(&n,4,1,f)==1 && n>=4096 && n<=264600);
        std::vector<int16_t> data(n*2);
        std::vector<float> l(n),r(n);
        assert(fread(data.data(),4,n,f)==size_t(n));
        for(int j=0;j<n;j++){l[j]=data[2*j]/32768.f;r[j]=data[2*j+1]/32768.f;}
        storeTone(i,l.data(),r.data(),n);
    }
    assert(fgetc(f)==EOF);fclose(f);
    for(int rate:{44100,48000}) {
        float peak=0,l[8192],r[8192];
        for(int key=21;key<=108;key++) for(int volume:{10,40,75,100,127}) {
            auto s=newVoices(rate);
            postNote(s,key,volume);
            mixVoices(s,l,r,8192);
            double energy=0;
            for(int j=0;j<8192;j++) {
                energy+=l[j]*l[j]+r[j]*r[j];
                peak=fmax(peak,fmax(fabs(l[j]),fabs(r[j])));
            }
            assert(std::isfinite(energy) && energy>0.000001 && peak<1);
            postNote(s,-2,0);mixVoices(s,l,r,8192);
            assert(fabs(l[8191])+fabs(r[8191])<0.0001);
            dropVoices(s);
        }
        printf("PASS %d Hz, 88 keys x 5 velocities, peak %.4f, all notes off\n",rate,peak);
    }
}
