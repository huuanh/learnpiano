package local.xiu.maypiano;

import android.content.res.AssetManager;
import java.util.*;

// Written time is in 96 ticks per quarter. The asset uses the original step
// indices, independent of playback speed or the current practice hand.
final class Score {
    final boolean estimated;
    final int[] ticks;
    final List<Bar> bars=new ArrayList<>();
    static int[] numbers(String row) {
        if(row.isEmpty())return new int[0];
        String[] fields=row.split(" ");
        int[] values=new int[fields.length];
        for(int i=0;i<values.length;i++)values[i]=Integer.parseInt(fields[i]);
        return values;
    }
    static final class Mark {
        final int tick,end,base,dots,flags,hand,step,voice;
        final boolean triplet,in,out,wholeRest;
        final int[] keys;
        int high=100,low=-100;
        Beam beam;
        Mark(int[] a) {
            tick=a[0];end=a[1];base=a[2];dots=a[3];flags=a[4];triplet=a[5]!=0;
            hand=a[6];step=a[7];in=a[8]!=0;out=a[9]!=0;wholeRest=a[10]!=0;voice=a[11];
            keys=Arrays.copyOfRange(a,12,a.length);
        }
    }
    // Share one beam height between spacing and drawing. Include stem tips
    // and triplet numbers in the vertical bounds of each staff.
    static final class Beam {
        final int start,end,y;
        final boolean up;
        Beam(List<Mark> marks,int start,int end) {
            this.start=start;this.end=end;
            int high=100,low=-100;
            for(int i=start;i<end;i++) {
                Mark m=marks.get(i);
                high=Math.min(high,m.high);low=Math.max(low,m.low);
                m.beam=this;
            }
            int voice=marks.get(start).voice;
            up=voice!=0?voice>0:high+low>=8;
            y=up?Math.min(4,high-6):Math.max(4,low+6);
        }
    }
    static final class Bar {
        final int number,count,unit,length,group,width;
        final String chord;
        final boolean sharps;
        final int[] columns;
        final float[] positions;
        final List<Mark> treble=new ArrayList<>(),bass=new ArrayList<>();
        final List<Integer> steps=new ArrayList<>();
        Bar(int index,String row,boolean defaultSharps) {
            number=index+1;
            String[] fields=row.substring(2).split("\t",-1);
            int[] a=numbers(fields[0]);
            count=a[0];unit=a[1];length=a[2];group=a[3];width=a[4];sharps=a.length>5?a[5]!=0:defaultSharps;
            chord=fields[1];columns=numbers(fields[2]);
            positions=new float[columns.length];
            float total=0;
            for(int j=0;j<columns.length;j++) {
                positions[j]=total;
                int next=j+1<columns.length?columns[j+1]:length;
                total+=.45f+(float)Math.sqrt(Math.max(6,next-columns[j])/96.);
            }
            for(int j=0;j<positions.length;j++)positions[j]/=total;
        }
        void groupStems(List<Mark> marks) {
            for(int i=0;i<marks.size();) {
                Mark a=marks.get(i);
                int end=i+1;
                if(a.keys.length!=0 && a.base<384) {
                    if(a.flags>0 && a.voice==0)while(end<marks.size()) {
                        Mark b=marks.get(end);
                        if(b.flags==0 || b.voice!=0 || b.keys.length==0 || b.triplet!=a.triplet ||
                           b.tick/group!=a.tick/group || marks.get(end-1).end!=b.tick)break;
                        end++;
                    }
                    new Beam(marks,i,end);
                }
                i=end;
            }
        }
        float x(int tick,float left,float width) {
            int i=Arrays.binarySearch(columns,tick);
            float inset=Math.min(22,width*.25f);
            return left+(i<0?width/2:inset+(width-inset-6)*positions[i]);
        }
    }
    static final int[] SHARP={0,0,1,1,2,3,3,4,4,5,5,6}, FLAT={0,0,1,2,2,3,3,4,5,5,6,6};
    static int position(int key,int hand,boolean sharps) {
        return (hand==2?38:26)-7*(key/12-1)-(sharps?SHARP:FLAT)[key%12];
    }
    Score(AssetManager assets,String id,List<Lesson.Beat> beats) {
        this(Lesson.lines(assets,id+".score"),id,beats);
    }
    Score(List<String> rows,String id,List<Lesson.Beat> beats) {
        int[] head=numbers(rows.get(0));
        estimated=head[1]!=0;ticks=Arrays.copyOfRange(head,2,head.length);
        Bar bar=null;
        for(int i=1;i<rows.size();i++) {
            String row=rows.get(i);
            if(row.startsWith("B ")) {
                bar=new Bar(bars.size(),row,head[0]!=0);bars.add(bar);
            } else {
                Mark m=new Mark(numbers(row));
                for(int key:m.keys) {
                    int pos=position(key,m.hand,bar.sharps);
                    m.high=Math.min(m.high,pos);m.low=Math.max(m.low,pos);
                }
                (m.hand==1?bar.bass:bar.treble).add(m);
            }
        }
        for(Bar b:bars) {
            b.groupStems(b.treble);b.groupStems(b.bass);
        }
        if(ticks.length!=beats.size())throw new IllegalStateException("Score timeline mismatch: "+id);
        for(int i=0;i<beats.size();i++)bars.get(beats.get(i).bar-1).steps.add(i);
    }
    static final class Line {
        final int first;
        int end,width;
        Line(int first){this.first=first;}
        boolean contains(int bar){return first<=bar && bar<end;}
    }
    List<Line> lines(float width) {
        List<Line> result=new ArrayList<>();
        Line line=null;
        for(int i=0;i<bars.size();i++) {
            Bar b=bars.get(i);
            if(line==null || line.width+b.width>width-72 ||
                b.count!=bars.get(line.first).count || b.unit!=bars.get(line.first).unit) {
                line=new Line(i);result.add(line);
            }
            line.width+=b.width;line.end=i+1;
        }
        return result;
    }
}
