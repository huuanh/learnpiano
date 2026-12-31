package local.xiu.maypiano;

import java.util.Set;

// The native session belongs to one Activity and runs exclusively on its UI thread.
final class PracticeCore {
    static { System.loadLibrary("may"); }
    static final int MATCH=1, ADVANCE=2, LEGATO=4, CUE=8, RETRY=16;
    private static native long create();
    private static native void destroy(long handle);
    static native int decode(int status,int key,int value);
    static native int[] analyze(long handle,double[] notes,boolean flexible);
    static native void reset(long handle,boolean clearScore);
    static native int event(long handle,int step,int next,int hand,int key,boolean down,
                            double time,double speed,int[] pressed,boolean last);
    static native void cue(long handle,int step,int next,int hand,double speed,double now,
                           boolean loopStart,int last);
    static native int[] tick(long handle,double now,int[] held,int level);
    static native int[] report(long handle);
    long handle=create();
    void close() {destroy(handle);handle=0;}
    static int[] keys(Set<Integer> held) {
        int[] out=new int[held.size()];int i=0;
        for(int k:held)out[i++]=k;
        return out;
    }
    static String percent(int hit,int total) {
        return total==0?"–":Math.round(100.0*hit/total)+"%";
    }
    String summary() {
        int[] r=report(handle);
        if(r[0]==0)return "Hãy chơi hết một bước để xem kết quả.";
        StringBuilder msg=new StringBuilder(r[0]+" bước · Tính lần thử đầu tiên");
        String[] labels={"Tổng cộng","Tay trái","Tay phải"};
        for(int j=0;j<3;j++){
            int i=1+j*7;
            if(r[i+1]==0) continue;
            msg.append("\n\n").append(labels[j]).append("\nNốt ").append(percent(r[i],r[i+1]+r[i+2]))
                .append("   ·   Nhịp ").append(percent(r[i+3],r[i+4]))
                .append("\nThừa ").append(r[i+2]).append("   ·   Sớm ").append(r[i+5]).append("   ·   Muộn ").append(r[i+6]);
        }
        return msg.toString();
    }
}
