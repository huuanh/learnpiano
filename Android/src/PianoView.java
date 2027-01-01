package local.xiu.maypiano;

import android.graphics.*;
import android.view.*;
import java.util.*;
import static local.xiu.maypiano.Lesson.*;
import static local.xiu.maypiano.MainActivity.*;

final class PianoView extends View {
    final MainActivity app;
    final Paint p=new Paint(Paint.ANTI_ALIAS_FLAG);
    final Map<Integer,Integer> fingers=new HashMap<>();
    final List<Integer> whites=new ArrayList<>();
    final RectF[] keys=new RectF[128];
    final float d;
    float w,h,top,kw,deckY,cardH,cardW,deckX,deckW;
    int first=21,count=14,cardCount,firstCard;
    Bitmap sky;
    boolean compact,landscape;
    static final int PLAY_SIZE=40;
    int scrubPointer=-1;
    float staffBottom,skyHeight;
    boolean inlineProgress(){return landscape && compact && w>=500 && app.showStaff;}
    float stateLeft(){return deckX+(inlineProgress()?panelWidth()*.30f:13);}
    float stateWidth(){
        float available=sliderEnd()-stateLeft()-PLAY_SIZE-82;
        return Math.max(0,Math.min(available,Math.min(104,panelWidth()*(inlineProgress()?.16f:.25f))));
    }
    float playLeft(){return stateLeft()+stateWidth();}
    float sliderStart(){return playLeft()+PLAY_SIZE+6;}
    float tempoLeft(){return deckX+panelWidth()-(inlineProgress()?105:8)-app.tempoField.getMeasuredWidth()/d;}
    float sliderEnd(){return tempoLeft()-10;}
    float footerHeight(){return inlineProgress()?4:compact?40:46;}
    float sliderY(){return inlineProgress()?deckY+20:cardTop()+musicHeight()+footerHeight()/2;}
    void positionTransport(){
        if(w==0 || !app.practice)return;
        app.playButton.setTranslationX(playLeft()*d);
        app.playButton.setTranslationY((sliderY()-PLAY_SIZE/2f)*d);
        app.tempoField.setTranslationX(tempoLeft()*d);
        app.tempoField.setTranslationY(sliderY()*d-app.tempoField.getMeasuredHeight()/2f);
    }
    final Staff staff;
    Score layoutScore;
    List<Score.Line> systems;
    float systemWidth;
    float panelWidth(){return app.showStaff?w-2*deckX:deckW;}
    float musicHeight(){
        if(!app.showStaff)return cardH;
        float available=top-cardTop()-footerHeight()-(compact?4:40);
        return Math.max(40,landscape?available:Math.min(248,available));
    }
    PianoView(MainActivity a) {
        super(a);app=a;staff=new Staff(a,false);d=getResources().getDisplayMetrics().density;
        for(int i=21;i<=108;i++) if(!black(i))whites.add(i);
        for(int i=0;i<keys.length;i++)keys[i]=new RectF();
        setContentDescription("Đàn piano cảm ứng");
    }
    static boolean black(int key) {
        int n=key%12;return n==1 || n==3 || n==6 || n==8 || n==10;
    }
    int index() {return app.visibleStep();}
    Beat beat() {return app.beats.get(app.steps.get(index()));}
    void shift(int amount) {
        if(!fingers.isEmpty())return;
        first=Math.max(0,Math.min(whites.size()-count,first+amount));layoutKeys();invalidate();
    }
    void follow() {
        if(w==0 || !fingers.isEmpty() || app.lesson==null)return;
        top=staffBottom;
        if(landscape && (!app.practice || !app.showStaff)) {
            float needed=app.practice?cardTop()+cardH+footerHeight()+(compact?4:40):92;
            top=Math.min(staffBottom,Math.max(needed,h*.34f));
        }
        positionTransport();
        int lo=51,hi=0;
        if(app.practice) {
            for(Note n:beat().notes) if(app.selected(n)) {
                int a=whites.indexOf(black(n.key)?n.key-1:n.key);
                lo=Math.min(lo,a);hi=Math.max(hi,a+(black(n.key)?1:0));
            }
        }
        int wanted=Math.min(52,Math.max(Math.round(w/29),Math.max(12,hi-lo+3)));
        if(wanted!=count || lo<first || hi>=first+count) {
            count=wanted;
            first=Math.max(0,Math.min(52-count,app.practice?(lo+hi-count+1)/2:23-count/2));
        }
        layoutKeys();
    }
    void layoutKeys() {
        kw=w/count;
        for(RectF r:keys)r.setEmpty();
        for(int j=0;j<count;j++){
            int k=whites.get(first+j);
            keys[k].set(j*kw,top,(j+1)*kw,h);
            if(j+1<count && black(k+1)) keys[k+1].set((j+.68f)*kw,top,(j+1.32f)*kw,top+(h-top)*.62f);
        }
    }
    @Override protected void onSizeChanged(int width,int height,int oldW,int oldH) {
        w=width/d;h=height/d;
        landscape=PianoWindow.landscape(app);
        compact=h<(landscape?520:400);
        staffBottom=landscape?Math.max(96,h*.55f):
            compact?Math.max(106,h*.58f):Math.max(180,h-Math.min(265,h*.42f));
        top=staffBottom;
        deckX=12;deckW=Math.min(595,w-24);
        cardCount=Math.min(7,Math.max(3,(int)((deckW-16)/66)));
        cardW=(deckW-18)/cardCount;cardH=compact?38:66;
        deckY=compact?3:Math.max(8,(top-320)*.12f);
        if(fingers.isEmpty())follow();else {layoutKeys();positionTransport();}
        sky=Bitmap.createBitmap(width,Math.max(1,(int)Math.ceil(staffBottom*d)),Bitmap.Config.ARGB_8888);
        skyHeight=0;
    }
    // Redraw at the current height only when the panel changes size.
    // Reuse the bitmap so the sun stays round even with taller keys.
    void drawSky() {
        skyHeight=top;
        Canvas c=new Canvas(sky);c.scale(d,d);
        p.setShader(new LinearGradient(0,0,0,top,new int[]{0xff192445,0xff816388,0xfff8a37e,0xff282f4d},new float[]{0,.43f,.73f,1},Shader.TileMode.CLAMP));
        c.drawRect(0,0,w,top+1,p);
        float sx=w*.80f,sy=top*.53f,r=Math.min(top*.09f,w*.07f);
        if(w<700 && top>320) sy=Math.max(sy,deckY+184+r);
        p.setShader(new RadialGradient(sx,sy,Math.max(1,r*5),0xffffcf97,0x00ffbd93,Shader.TileMode.CLAMP));
        c.drawRect(0,0,w,top,p);p.setShader(null);
        p.setColor(0xffffedc1);c.drawCircle(sx,sy,r,p);
        Random random=new Random(22);
        for(int j=0;j<80;j++){p.setColor(0x7cffffff);c.drawCircle(random.nextFloat()*w,random.nextFloat()*top*.4f,random.nextFloat()*.86f,p);}
        for(int layer=0;layer<4;layer++){
            Path path=new Path();path.moveTo(0,top+1);
            for(int x=0;x<=w+4;x+=3) {
                float y=(float)(top*(.68+.085*layer+.057*Math.sin(8*x/w+layer)+.03*Math.cos(.042*x+layer))+random.nextFloat()*3);
                path.lineTo(x,y);
            }
            path.lineTo(w+4,top+1);path.close();
            p.setColor(new int[]{0xff725e78,0xff4c4768,0xff2c3150,0xff171d34}[layer]);c.drawPath(path,p);
        }
    }
    void box(Canvas c,float x,float y,float right,float bottom,float r,int color) {
        p.setColor(color);c.drawRoundRect(x,y,right,bottom,r,r,p);
    }
    void label(Canvas c,String value,float x,float y,float size,int color,float max,boolean center) {
        p.setColor(color);p.setTextAlign(center?Paint.Align.CENTER:Paint.Align.LEFT);
        p.setTypeface(Typeface.create("sans-serif-medium",Typeface.NORMAL));p.setTextSize(size);
        if(p.measureText(value)>max) {
            p.setTextSize(Math.max(size*.74f,size*max/p.measureText(value)));
            if(p.measureText(value)>max) value=value.substring(0,p.breakText(value,true,Math.max(1,max-12),null))+"…";
        }
        c.drawText(value,x,y,p);
    }
    float cardTop() {return deckY+(inlineProgress()?40:compact?27:58);}
    @Override protected void onDraw(Canvas c) {
        if(skyHeight!=top)drawSky();
        c.drawBitmap(sky,0,0,null);c.scale(d,d);
        if(app.practice) deck(c);
        else {
            label(c,"Chơi tự do",20,top*.33f,24,Color.WHITE,w*.6f,false);
            label(c,"Salamander Grand",20,top*.33f+24,14,MINT,w*.6f,false);
        }
        if(!compact) {
            label(c,pitch(whites.get(first))+"  –  "+pitch(whites.get(first+count-1)),14,top-11,12,DIM,w*.3f,false);
            String msg=app.practice?(app.hand==0?"Cam · Trái     Xanh · Phải":"Đệm "+app.level+"%"):"Đổi quãng bằng nút − và +";
            label(c,msg,w*.66f,top-11,12,Color.WHITE,w*.64f,true);
        }
        c.clipRect(0,top,w,h);
        c.drawColor(BG);
        for(int j=0;j<count;j++) drawKey(c,whites.get(first+j),false);
        for(int j=0;j<count-1;j++){
            int k=whites.get(first+j)+1;
            if(black(k))drawKey(c,k,true);
        }
    }
    float staffScale(){return landscape?Math.min(1.6f,Math.max(1,musicHeight()/230)):1;}
    void deck(Canvas c) {
        float x=deckX,y=deckY,end=x+panelWidth(),cy=cardTop(),bottom=cy+musicHeight()+footerHeight();
        box(c,x,y,end,bottom,15,0xea11192d);
        float baseline=y+(inlineProgress()?24:compact?19:27);
        float titleWidth=inlineProgress()?stateLeft()-x-22:panelWidth()-116;
        label(c,app.lesson.title,x+13,baseline,compact?16:19,Color.WHITE,titleWidth,false);
        label(c,"Ô "+beat().bar+"  ·  "+app.speed+"%",end-57,baseline,12,MINT,96,true);
        if(!compact) label(c,app.lesson.tip,x+13,y+49,13,DIM,panelWidth()-25,false);
        int pos=index();
        if(app.showStaff) {
            float available=panelWidth()-20,scale=staffScale();
            if(layoutScore!=app.score || systemWidth!=available/scale) {
                layoutScore=app.score;systemWidth=available/scale;
                systems=layoutScore.lines(systemWidth);
            }
            int focus=beat().bar-1;
            for(Score.Line system:systems)if(system.contains(focus)) {
                c.save();c.translate(x+10,cy);
                staff.draw(c,system,available,musicHeight(),scale);c.restore();
                break;
            }
        } else cards(c,x,cy,pos);
        float center=sliderY();
        String state=app.matched && !app.scrubbing()?"Đúng rồi!":"Bước "+(pos+1)+" / "+app.steps.size();
        for(Integer k:app.attempt)if(!app.target(beat(),k))state="Nhả "+pitch(k);
        float start=sliderStart(),stop=sliderEnd();
        if(stateWidth()>18)label(c,state,stateLeft(),center+4,12,Color.WHITE,stateWidth(),false);
        box(c,start,center-2,stop,center+2,2,0xff4e576c);
        float offset=(stop-start)*pos/Math.max(1,app.steps.size()-1);
        box(c,start,center-2,start+offset,center+2,2,MINT);
        p.setColor(MINT);c.drawCircle(start+offset,center,5,p);
    }
    void cards(Canvas c,float x,float cy,int pos) {
        firstCard=Math.max(0,Math.min(pos-1,app.steps.size()-cardCount));
        for(int j=0;j<cardCount && firstCard+j<app.steps.size();j++) {
            int index=firstCard+j;
            float left=x+9+j*cardW;
            boolean current=pos==index;
            box(c,left+2,cy,left+cardW-2,cy+cardH,8,current?MINT:0xff353c51);
            StringBuilder names=new StringBuilder(),numbers=new StringBuilder();
            for(Note n:app.beats.get(app.steps.get(index)).notes) if(app.selected(n)) {
                if(names.length()>0){names.append(" ");numbers.append(" ");}
                names.append(pitch(n.key));numbers.append(n.finger==0?"·":String.valueOf(n.finger));
            }
            label(c,numbers.toString(),left+cardW/2,cy+(compact?13:20),11,current?INK:DIM,cardW-10,true);
            label(c,names.toString(),left+cardW/2,cy+(compact?31:49),compact?15:18,current?INK:Color.WHITE,cardW-9,true);
        }
    }
    void drawKey(Canvas c,int k,boolean dark) {
        RectF r=keys[k];float x=r.centerX(),end=r.bottom;
        Note goal=null;
        if(app.practice)for(Note n:beat().notes)if(n.key==k && app.selected(n))goal=n;
        int accent=goal==null?MINT:goal.hand==1?PEACH:MINT;
        boolean down=app.held.contains(k),auto=app.sounding.containsKey(k);
        int fill=dark?0xff171a24:0xfff8f9fc;
        if(auto)fill=app.sounding.get(k).hand==1?PEACH:MINT;
        if(app.backing.contains(k)){auto=true;fill=app.hand==1?MINT:PEACH;}
        if(down)fill=goal==null && app.practice?0xffff8980:accent;
        box(c,r.left+.4f,top,r.right-.4f,end,3,dark?0xff060710:0xffbfc3d0);
        box(c,r.left+.6f,top,r.right-.6f,end-(down?1:4),3,fill);
        if(goal!=null && !down) {
            float radius=Math.min(r.width()*.45f,11);
            p.setColor(accent);c.drawCircle(x,end-20,radius,p);
            if(goal.finger>0)label(c,""+goal.finger,x,end-16,12,INK,r.width()-2,true);
        } else if(k%12==0 || down || auto)label(c,pitch(k),x,end-13,11,INK,r.width()-1,true);
    }
    int hit(float x,float y) {
        for(int pass=0;pass<2;pass++)for(int i=21;i<=108;i++)
            if(black(i)==(pass==0) && keys[i].contains(x,y))return i;
        return -1;
    }
    void touch(int id,int key,long t) {
        Integer old=fingers.get(id);
        if(old!=null && old==key)return;
        fingers.remove(id);
        if(old!=null && !fingers.containsValue(old)) app.key(old,0,t);
        if(key>=0){
            boolean sounding=fingers.containsValue(key);fingers.put(id,key);
            if(!sounding)app.key(key,86,t);
        }
        if(fingers.isEmpty()) follow();
    }
    void moveScrub(float x) {
        float fraction=Math.max(0,Math.min(1,(x-sliderStart())/Math.max(1,sliderEnd()-sliderStart())));
        app.moveScrub(Math.round(fraction*(app.steps.size()-1)));
    }
    @Override public boolean onTouchEvent(MotionEvent event) {
        int a=event.getActionMasked(),i=event.getActionIndex();
        float x=event.getX(i)/d,y=event.getY(i)/d;
        if(scrubPointer!=-1){
            if(a==MotionEvent.ACTION_CANCEL)app.finishScrub(false);
            else if(a==MotionEvent.ACTION_MOVE){
                int pointer=event.findPointerIndex(scrubPointer);
                if(pointer>=0)moveScrub(event.getX(pointer)/d);
            } else if((a==MotionEvent.ACTION_UP || a==MotionEvent.ACTION_POINTER_UP) && event.getPointerId(i)==scrubPointer){
                moveScrub(x);app.finishScrub(true);
            }
            return true;
        }
        if(a==MotionEvent.ACTION_DOWN && y<top) {
            if(app.practice && fingers.isEmpty() && x>=deckX && x<=deckX+panelWidth()) {
                boolean header=y>=deckY && y<cardTop();
                boolean footer=y>cardTop()+musicHeight() && y<=cardTop()+musicHeight()+footerHeight();
                if((inlineProgress()?header:footer) && x>=sliderStart()-6 && x<=sliderEnd()+12) {
                    scrubPointer=event.getPointerId(i);
                    app.beginScrub();
                    moveScrub(x);
                } else if(header && (!inlineProgress() || x<stateLeft()))app.library();
                else if(y>=cardTop() && y<=cardTop()+musicHeight()) {
                    if(app.showStaff) {
                        int index=staff.hit(x-deckX-10);
                        if(index>=0)app.jump(index);
                    } else app.jump(firstCard+Math.max(0,(int)((x-deckX-9)/cardW)));
                }
            }
            return true;
        }
        if(a==MotionEvent.ACTION_CANCEL){app.reset();app.update();return true;}
        if(app.preview>=0 || app.rate==0)return true;
        if(a==MotionEvent.ACTION_DOWN || a==MotionEvent.ACTION_POINTER_DOWN) touch(event.getPointerId(i),hit(x,y),event.getEventTime());
        else if(a==MotionEvent.ACTION_MOVE) {
            for(int j=0;j<event.getPointerCount();j++)if(fingers.containsKey(event.getPointerId(j)))
                touch(event.getPointerId(j),hit(event.getX(j)/d,event.getY(j)/d),event.getEventTime());
        } else touch(event.getPointerId(i),-1,event.getEventTime());
        return true;
    }
}
