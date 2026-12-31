package local.xiu.maypiano;

import java.io.*;
import java.util.*;
import java.util.zip.ZipFile;

// Run against the packaged JNI library and exported Swift reference, on Android.
public final class Check {
    static void require(boolean value,String label){
        if(!value) throw new AssertionError(label);
    }
    static List<String> lines(ZipFile zip,String file) throws IOException {
        List<String> rows=new ArrayList<>();
        try(BufferedReader in=new BufferedReader(new InputStreamReader(
                zip.getInputStream(zip.getEntry("assets/"+file)),"UTF-8"))){
            String line;
            while((line=in.readLine())!=null) rows.add(line);
        }
        return rows;
    }
    static int score(ZipFile zip,String id,List<Lesson.Beat> beats) throws IOException {
        Score score=new Score(lines(zip,id+".score"),id,beats);
        boolean[] attacks=new boolean[beats.size()];
        for(Score.Bar bar:score.bars) {
            require(!bar.bass.isEmpty() && !bar.treble.isEmpty(),id+" missing staff");
            for(int step:bar.steps) {
                require(Arrays.binarySearch(bar.columns,score.ticks[step])>=0,id+" missing cursor "+step);
            }
            for(List<Score.Mark> hand:Arrays.asList(bar.treble,bar.bass))for(Score.Mark m:hand) {
                if(m.keys.length==0)continue;
                require(m.base==384 || m.beam!=null,id+" missing stem");
                if(m.in)continue;
                require(m.step>=0 && beats.get(m.step).bar==bar.number,id+" wrong measure");
                attacks[m.step]=true;
                for(int key:m.keys) {
                    boolean found=false;
                    for(Lesson.Note n:beats.get(m.step).notes)if(n.key==key && n.hand==m.hand)found=true;
                    require(found,id+" wrong note or hand "+m.step);
                }
            }
        }
        for(int i=0;i<attacks.length;i++)require(attacks[i],id+" missing step "+i);
        for(int width:new int[]{230,360,780}) {
            int next=0;
            for(Score.Line line:score.lines(width)) {
                require(line.first==next && line.end>next,id+" page gap");
                next=line.end;
            }
            require(next==score.bars.size(),id+" last measure");
        }
        return score.bars.size();
    }
    static void compare(long ptr,String path) throws Exception {
        int count=0,lessons=0,bars=0;
        try(ZipFile zip=new ZipFile(path)){
            for(String line:lines(zip,"catalog.tsv")){
                String[] info=line.split("\t");
                boolean drill=info[1].equals("0");
                List<String[]> notes=new ArrayList<>();
                List<Integer> groups=new ArrayList<>();
                List<Lesson.Beat> beats=new ArrayList<>();
                int group=0;
                for(String row:lines(zip,info[0]+".txt")){
                    beats.add(new Lesson.Beat(row));
                    String[] hits=row.split(" ");
                    for(int i=2;i<hits.length;i++){notes.add(hits[i].split(","));groups.add(group);}
                    group++;
                }
                bars+=score(zip,info[0],beats);
                double[] raw=new double[notes.size()*8];int pos=0;
                for(String[] n:notes){
                    for(int j:new int[]{6,7,0,1,8,9})raw[pos++]=Double.parseDouble(n[j]);
                    int printedFinger=Integer.parseInt(n[10]);
                    raw[pos++]=drill?Integer.parseInt(n[3]):printedFinger>=0?Integer.parseInt(n[9]):0;
                    raw[pos++]=drill?Integer.parseInt(n[4]):printedFinger>0?printedFinger:-1;
                }
                int[] solved=PracticeCore.analyze(ptr,raw,info[7].equals("1"));
                for(int i=0;i<notes.size();i++){
                    String[] n=notes.get(i);
                    require(solved[3*i]==groups.get(i) && solved[3*i+1]==Integer.parseInt(n[3])
                        && solved[3*i+2]==Integer.parseInt(n[4]),info[0]+" #"+i);
                }
                count+=notes.size();lessons++;
            }
        }
        System.out.println("PASS Android notation, both staves, step mapping and wrapping: "+bars+" bars");
        require(count==30790 && lessons==99,"catalog");
        System.out.println("PASS Android and Swift grouping, hands and fingers: "+count+" notes / "+lessons+" lessons");
    }
    static void practice(long p) {
        require(PracticeCore.decode(0x91,60,83)==(62<<8|83),"note on");
        require(PracticeCore.decode(0x82,60,90)==62<<8,"note off");
        require(PracticeCore.decode(0xb0,64,127)==383,"sustain");
        require(PracticeCore.decode(0xb0,123,0)==123,"panic");
        require(PracticeCore.decode(0xb0,7,7)==-1,"ignore volume");
        // Two linked melody notes, left hand arpeggio, tempo doubles at step two.
        double[] raw={
            0,.14,48,80,0,0,1,5, 0,.4,60,72,0,0,2,1,
            .15,.28,55,80,0,0,1,2, .3,.44,52,80,0,0,1,3, .45,.59,55,80,0,0,1,2,
            .6,.74,48,80,0,0,1,5, .6,1,62,72,0,0,2,2,
            .75,.88,55,80,0,0,1,2, .9,1.04,52,80,0,0,1,3, 1.05,1.2,55,80,0,0,1,2};
        PracticeCore.analyze(p,raw,false);
        int flags=PracticeCore.event(p,0,4,2,60,true,10,1,new int[]{60},false);
        require(flags==(PracticeCore.MATCH|PracticeCore.CUE),"first cue");
        PracticeCore.cue(p,0,4,2,1,20,true,4);
        int[] out=PracticeCore.tick(p,20,new int[]{60},75);
        require(Arrays.equals(out,new int[]{1,48,60}),"bass");
        flags=PracticeCore.event(p,0,4,2,62,true,10.3,1,new int[]{60,62},false);
        require(flags==15,"legato");
        PracticeCore.cue(p,4,8,2,1,20.3,false,4);
        int played=0;
        for(int i=0;i<65;i++){
            out=PracticeCore.tick(p,20.3+i*.006,new int[]{62},40);
            for(int j=2;j<out.length;j+=2)if(out[j]>0){require(out[j]==32,"volume");played++;}
        }
        require(played==4 && out[0]==0,"tempo, no stuck keys");
        flags=PracticeCore.event(p,4,0,2,62,false,10.5,1,new int[0],true);
        int[] r=PracticeCore.report(p);
        require(flags==2 && r[0]==2 && r[1]==2 && r[6]==1 && r[8]==0 && r[15]==2,"rhythm and right hand");
        PracticeCore.reset(p,true);
        PracticeCore.event(p,0,4,2,61,true,11,1,new int[]{61},false);
        require(PracticeCore.event(p,0,4,2,61,false,11.1,1,new int[0],false)==16,"wrong attack");
        PracticeCore.event(p,0,4,2,60,true,11.2,1,new int[]{60},false);
        PracticeCore.event(p,0,4,2,60,false,11.3,1,new int[0],false);
        r=PracticeCore.report(p);
        require(r[0]==1 && r[1]==0 && r[3]==1,"first attempt only");
        System.out.println("PASS Android MIDI, legato, backing, tempo, per-hand score and retry");
    }
    public static void main(String[] args) throws Exception {
        PracticeCore session=new PracticeCore();
        try {compare(session.handle,args[0]);practice(session.handle);}
        finally {session.close();}
    }
}
