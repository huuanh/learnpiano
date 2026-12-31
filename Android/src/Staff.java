package local.xiu.maypiano;

import android.graphics.*;
import java.util.*;
import static local.xiu.maypiano.Score.*;
import static local.xiu.maypiano.MainActivity.*;

// Both the practice strip and the scrolling page use this layout, including
// hit testing. Drawing coordinates below are half a staff space unless in dp.
final class Staff {
    static final int PAPER=0xfffffdf6;
    final Paint p=new Paint(Paint.ANTI_ALIAS_FLAG);
    final Path path=new Path();
    final MainActivity app;
    final boolean paper;
    final int ink,rule;
    final Map<Integer,Integer> altered=new HashMap<>();
    Canvas c;
    Score score;
    Line line;
    Bar bar;
    int current;
    float left,width,u,gutter,stretch,focusX;
    Staff(MainActivity app,boolean paper) {
        this.app=app;this.paper=paper;
        ink=paper?INK:0xfff1f4ff;rule=paper?0x9c122036:0x91e1e9fc;
        p.setTextAlign(Paint.Align.CENTER);
    }
    int hit(float dp) {
        if(line==null || score!=app.score)return -1;
        float start=gutter;
        for(int i=line.first;i<line.end;i++) {
            Bar b=score.bars.get(i);
            float span=b.width*stretch;
            if(dp>=start && dp<=start+span) {
                float best=Float.MAX_VALUE;int index=-1;
                for(int step:b.steps) {
                    int visible=Collections.binarySearch(app.steps,step);
                    if(visible<0)continue;
                    float distance=Math.abs(dp-b.x(score.ticks[step],start,span));
                    if(distance<best){best=distance;index=visible;}
                }
                return index;
            }
            start+=span;
        }
        return -1;
    }
    int upper(Mark m) {
        int extra=m.triplet?4:1;
        return m.beam==null?m.high-2:Math.min(m.high-2,m.beam.y-extra);
    }
    int lower(Mark m) {
        int extra=m.triplet?4:1;
        return m.beam==null?m.low+2:Math.max(m.low+2,m.beam.y+extra);
    }
    void draw(Canvas canvas,Line range,float w,float h,float scale) {
        score=app.score;line=range;
        current=app.steps.get(app.stage.index());focusX=-1;
        int above=-4,below=11,innerTop=12,innerBottom=-1;
        for(int i=line.first;i<line.end;i++) {
            Bar b=score.bars.get(i);
            for(Mark m:b.treble) {
                above=Math.min(above,upper(m));innerTop=Math.max(innerTop,lower(m));
            }
            for(Mark m:b.bass) {
                below=Math.max(below,lower(m));innerBottom=Math.min(innerBottom,upper(m));
            }
        }
        int shift=Math.max(17,innerTop-innerBottom+1);
        float label=h>=114?16*scale:0;
        float units=shift+below-above;
        u=Math.min(6.1f*scale,Math.min((h-label)/units,w/(13+line.width/6f)));
        gutter=u*13;
        stretch=(w-gutter-u)/line.width;
        float top=label+(h-label-units*u)/2-above*u;
        c=canvas;c.save();c.clipRect(0,0,w,h);c.translate(0,top);c.scale(u,u);
        float edge=1.45f,right=w/u-1;
        stroke(edge,0,edge,shift+8,.26f,ink);
        float mid=(shift+8)*.5f;
        path.reset();path.moveTo(1.25f,0);
        path.cubicTo(-.8f,3,2.4f,mid-3,.1f,mid);
        path.cubicTo(2.4f,mid+3,-.8f,shift+5,1.25f,shift+8);
        path.cubicTo(-.4f,shift+5,3.2f,mid+3,.72f,mid);
        path.cubicTo(3.2f,mid-3,-.4f,3,1.25f,0);fill(ink);
        Bar first=score.bars.get(line.first);
        for(int hand=1;hand<=2;hand++) {
            c.save();c.translate(0,hand==2?0:shift);
            for(int j=0;j<=8;j+=2)stroke(edge,j,right,j,.19f,rule);
            clef(hand);
            text(""+first.count,10.6f,3.65f,4.95f,ink);
            text(""+first.unit,10.6f,7.65f,4.95f,ink);
            c.restore();
        }
        float start=gutter;
        for(int i=line.first;i<line.end;i++) {
            bar=score.bars.get(i);
            left=start/u;width=bar.width*stretch/u;
            if(label>0) {
                float y=(label*.8f-top)/u;
                text(""+bar.number,left+1,y,11*scale/u,rule);
                if(!bar.chord.isEmpty())text(bar.chord,left+width/2,y,13*scale/u,paper?INK:PEACH);
            }
            if(app.beats.get(current).bar==bar.number) {
                float x=x(score.ticks[current]);focusX=x*u;
                paint(paper?0x2800a38f:0x3997eddd);
                c.drawRoundRect(x-2.2f,-1.5f,x+2.2f,shift+9.5f,.9f,.9f,p);
                stroke(x-1.5f,-1.65f,x+1.5f,-1.65f,.5f,paper?0xff007b73:MINT);
            }
            boolean last=bar.number==score.bars.size();
            stroke(left+width,0,left+width,shift+8,last?.84f:.25f,ink);
            if(last)stroke(left+width-1.15f,0,left+width-1.15f,shift+8,.22f,ink);
            staff(bar.treble);
            c.save();c.translate(0,shift);staff(bar.bass);c.restore();
            start+=bar.width*stretch;
        }
        c.restore();c=null;
    }
    float x(int tick){return bar.x(tick,left*u,width*u)/u;}
    void paint(int color){p.setColor(color);p.setStyle(Paint.Style.FILL);}
    void stroke(float a,float b,float x,float y,float size,int color) {
        paint(color);p.setStrokeWidth(size);c.drawLine(a,b,x,y,p);
    }
    void curve(float size,int color) {
        p.setStyle(Paint.Style.STROKE);p.setStrokeWidth(size);p.setColor(color);c.drawPath(path,p);
    }
    void fill(int color){paint(color);c.drawPath(path,p);}
    void dot(float x,float y,float r,int color){paint(color);c.drawCircle(x,y,r,p);}
    void text(String value,float x,float y,float size,int color) {
        c.save();c.translate(x,y);c.scale(size/32,size/32);
        paint(color);p.setTextSize(32);p.setTypeface(Typeface.DEFAULT_BOLD);c.drawText(value,0,0,p);
        c.restore();
    }
    void clef(int hand) {
        // Vector paths avoid relying on music-font coverage on the device.
        c.save();c.translate(5.4f,0);path.reset();
        if(hand==2) {
            path.moveTo(.05f,7.25f);
            path.cubicTo(-2.9f,6.4f,-1.1f,3.1f,1.15f,4.05f);
            path.cubicTo(4.7f,5.55f,1.7f,10.3f,-1.6f,8);
            path.cubicTo(-5.6f,4.9f,2.3f,1.95f,.55f,-2.8f);
            path.cubicTo(-2.5f,-.3f,1.3f,7.65f,.95f,10.25f);
            path.cubicTo(.75f,12,-1.85f,11.85f,-1.65f,10.36f);
            curve(.37f,ink);dot(-1.14f,10.35f,.68f,ink);
            path.reset();path.moveTo(-2.36f,6.35f);
            path.cubicTo(-3,3.1f,1.9f,1.7f,.55f,-2.8f);
            path.cubicTo(.7f,1.3f,-3.9f,2.9f,-2.36f,6.35f);fill(ink);
            path.reset();path.moveTo(-.1f,7.2f);
            path.cubicTo(-3.4f,4.9f,1.3f,2.35f,2.14f,5.3f);
            path.cubicTo(1.05f,3.8f,-2.15f,5.1f,-.1f,7.2f);fill(ink);
        } else {
            dot(-1.8f,2.17f,.92f,ink);dot(3,1,.39f,ink);dot(3,3,.39f,ink);
            path.moveTo(-2.65f,2.28f);path.cubicTo(-2.6f,-1.26f,1.9f,-.85f,1.9f,1.96f);
            path.cubicTo(1.9f,4.55f,-.85f,6.4f,-3.15f,7);
            path.cubicTo(.3f,5.2f,.65f,3.7f,.62f,1.65f);
            path.cubicTo(.5f,-.6f,-2.3f,-.15f,-2.4f,2.2f);fill(ink);
        }
        c.restore();
    }
    int color(Mark m) {
        boolean selected=app.hand==0 || app.hand==m.hand;
        if(paper && (m.step!=current || !selected))return ink;
        int hue=paper?(m.hand==1?0xffa33f15:0xff007569):(m.hand==1?PEACH:MINT);
        return selected?hue:(hue&0xffffff)|0x99_000000;
    }
    void staff(List<Mark> marks) {
        altered.clear();
        for(int i=0;i<marks.size();i++) {
            Mark m=marks.get(i);
            float x=m.wholeRest?left+width/2:x(m.tick);
            if(m.keys.length==0){rest(m,x);continue;}
            int previous=100,signPos=100;
            boolean displaced=false;
            for(int k:m.keys) {
                int y=Score.position(k,m.hand,bar.sharps);
                displaced=previous-y<=1 && !displaced;previous=y;
                float cx=x+(displaced?2:0);
                int color=!paper && m.step==current && app.held.contains(k)?Color.WHITE:color(m);
                if(y<0 || y>8)for(int j=y<0?-2:10;y<0?j>=y:j<=y;j+=y<0?-2:2)
                    stroke(cx-1.8f,j,cx+1.8f,j,.23f,ink);
                int sign=PianoView.black(k)?(bar.sharps||k%12==1||k%12==6?1:-1):0;
                if(!m.in && altered.getOrDefault(y,0)!=sign) {
                    accidental(x-(Math.abs(signPos-y)<5?4.25f:2.65f),y,sign,color);
                    altered.put(y,sign);signPos=y;
                }
                c.save();c.translate(cx,y);c.rotate(-21);
                paint(color);
                if(m.base>=192) {
                    p.setStyle(Paint.Style.STROKE);p.setStrokeWidth(.4f);
                    c.drawOval(-1.05f,-.7f,1.05f,.7f,p);
                } else c.drawOval(-1.22f,-.91f,1.22f,.91f,p);
                c.restore();
                dots(m,cx,y-(y%2==0?1:0),color);
                if(m.out)tie(cx+1,m.end==bar.length?left+width:x(m.end)-1,y,color);
                if(m.in && m.tick==0)tie(left,cx-1,y,color);
            }
            if(m.beam!=null && i==m.beam.start)stems(marks,m.beam);
        }
    }
    void accidental(float x,float y,int sign,int color) {
        c.save();c.translate(x,y);
        if(sign<0) {
            stroke(-.5f,-2.9f,-.5f,1,.27f,color);
            path.reset();path.moveTo(-.5f,1);path.cubicTo(2.15f,-.45f,.4f,-1.9f,-.5f,-.6f);curve(.36f,color);
        } else {
            stroke(-.62f,-2.5f,-.62f,sign==0?1.1f:2.5f,.25f,color);
            stroke(.62f,sign==0?-1.1f:-2.5f,.62f,2.5f,.25f,color);
            float a=sign==0?.65f:1.05f;
            stroke(-a,-.52f,a,-1.12f,.5f,color);stroke(-a,1.12f,a,.52f,.5f,color);
        }
        c.restore();
    }
    void tie(float a,float b,float y,int color) {
        if(b<=a)return;
        path.reset();path.moveTo(a,y+1);path.quadTo((a+b)/2,y+3.2f,b,y+1);curve(.29f,color);
    }
    void dots(Mark m,float x,float y,int color){
        for(int i=0;i<m.dots;i++)dot(x+2.1f+i*1.25f,y,.35f,color);
    }
    void rest(Mark m,float x) {
        c.save();c.translate(x,4);
        if(m.base>=192) {
            float y=m.base==384?-2:-1;paint(ink);c.drawRect(-1.42f,y,1.42f,y+1,p);
        } else if(m.base==96) {
            path.reset();path.moveTo(-.9f,-3.2f);path.lineTo(1,-1);
            path.quadTo(-.38f,.1f,1,1.7f);path.cubicTo(-.64f,1,-.84f,2,.25f,3.1f);
            path.cubicTo(-2,2.1f,-1.65f,.3f,.4f,1.12f);path.lineTo(-1,-.45f);
            path.lineTo(.05f,-1.83f);path.close();fill(ink);
        } else {
            stroke(1,-m.flags-.5f,-.65f,m.flags+1,.35f,ink);
            for(int i=0;i<m.flags;i++) {
                float y=2*i-m.flags,a=1-i*.53f;
                dot(a-1.72f,y,.61f,ink);
                path.reset();path.moveTo(a-1.8f,y+.43f);path.quadTo(a-1,y+1,a,y-.35f);curve(.33f,ink);
            }
        }
        dots(m,0,-1,ink);c.restore();
    }
    void stems(List<Mark> marks,Beam beam) {
        boolean up=beam.up;
        float dir=up?1:-1,y=beam.y;
        Mark first=marks.get(beam.start),last=marks.get(beam.end-1);
        if(first.triplet)text("3",(x(first.tick)+x(last.tick))/2+dir,y+(up?-1:3.3f),2.9f,ink);
        for(int i=beam.start;i<beam.end;i++) {
            Mark m=marks.get(i);
            float x=x(m.tick)+1.06f*dir;
            int color=color(m);
            stroke(x,up?m.low:m.high,x,y,.29f,color);
            for(int j=0;j<m.flags;j++) {
                float at=y+dir*j*1.55f;
                if(beam.end==beam.start+1) {
                    path.reset();path.moveTo(x,at);
                    path.cubicTo(x+.4f,at+dir*1.85f,x+2.85f,at+dir*2,x+1.42f,at+dir*4.64f);
                    path.quadTo(x+2.15f,at+dir*2.42f,x,at+dir*1.15f);fill(color);
                } else {
                    Mark prev=i==beam.start?null:marks.get(i-1),next=i+1==beam.end?null:marks.get(i+1);
                    float level=at+.48f*dir;
                    if(next!=null && next.flags>j)stroke(x,level,x(next.tick)+1.06f*dir,level,.98f,color);
                    else if(prev==null || prev.flags<=j)stroke(x,level,x+(next==null?-1.9f:1.9f),level,.98f,color);
                }
            }
        }
    }
}
