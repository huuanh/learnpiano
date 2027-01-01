package local.xiu.maypiano;

import android.app.Dialog;
import android.graphics.Canvas;
import android.os.Build;
import android.view.*;
import android.widget.*;
import java.util.*;
import static local.xiu.maypiano.MainActivity.*;

// Recycle one system per row. A particularly dense measure can scroll sideways
// independently of the vertical list, without shrinking the rest of the page.
final class ScorePage extends Dialog {
    final MainActivity app;
    final ListView list;
    final ImageButton play;
    final TextView zoom,stop;
    final TempoField tempo;
    final SeekBar seek;
    final float density;
    List<Score.Line> lines=Collections.emptyList();
    float scale=1;
    int focus=-1;
    ScorePage(MainActivity a) {
        super(a,android.R.style.Theme_Material_Light_NoActionBar);
        app=a;density=a.getResources().getDisplayMetrics().density;
        LinearLayout root=new LinearLayout(a);root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(Staff.PAPER);root.setFocusableInTouchMode(true);
        LinearLayout bar=a.row();
        a.add(bar,a.text(a.lesson.title,INK,16),1.7f);
        zoom=a.button(bar,"Phóng to",INK,1.15f,()->{
            scale=scale==1?1.4f:1;reflow();
        });
        a.button(bar,"Xong",0xff007b73,.85f,this::dismiss);
        root.addView(bar,-1,a.dp(50));
        LinearLayout transport=a.row();
        play=a.previewButton(INK);
        transport.addView(play,a.dp(44),-1);
        seek=new SeekBar(getContext());
        seek.setContentDescription("Vị trí nghe thử");
        seek.setMax(a.steps.size()-1);
        seek.setEnabled(a.steps.size()>1);
        seek.setProgress(a.visibleStep());
        a.add(transport,seek,1);
        seek.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            public void onStartTrackingTouch(SeekBar bar){a.beginScrub();}
            public void onProgressChanged(SeekBar bar,int value,boolean fromUser){
                if(!fromUser)return;
                if(a.scrubbing())a.moveScrub(value);
                else a.jump(value); // Keyboard and accessibility actions.
            }
            public void onStopTrackingTouch(SeekBar bar){a.finishScrub(true);}
        });
        seek.setOnTouchListener((v,event)->{
            if(event.getActionMasked()==MotionEvent.ACTION_CANCEL)a.finishScrub(false);
            return false;
        });
        tempo=new TempoField(a,INK);transport.addView(tempo,-2,-1);
        stop=a.button(transport,"■ Dừng",INK,1,a::stopPreview);
        stop.setContentDescription("Dừng nghe thử");
        stop.setLayoutParams(new LinearLayout.LayoutParams(a.dp(60),-1));
        root.addView(transport,-1,a.dp(44));
        if(a.score.estimated)root.addView(a.text("Nhịp và trường độ ước lượng",INK,13),-1,a.dp(24));
        list=new ListView(a);
        list.setDivider(null);list.setPadding(a.dp(12),0,a.dp(12),0);
        list.setAdapter(adapter);
        list.addOnLayoutChangeListener((v,l,t,r,b,ol,ot,or,ob)->{
            if(r-l!=or-ol || b-t!=ob-ot)list.post(this::reflow);
        });
        root.addView(list,new LinearLayout.LayoutParams(-1,0,1));
        setContentView(root);
        PianoWindow.setup(a,getWindow(),root);
        if(Build.VERSION.SDK_INT>=30) {
            int light=WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS|WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
            getWindow().getInsetsController().setSystemBarsAppearance(light,light);
        }
        setOnDismissListener(d->{
            a.page=null;
            if(!a.isDestroyed())a.finishScrub(false);
        });
    }
    @Override public boolean dispatchKeyEvent(KeyEvent event) {
        return app.previewSpace(event,getCurrentFocus()) || super.dispatchKeyEvent(event);
    }
    float available(){return (list.getWidth()-2*app.dp(12))/density;}
    void reflow() {
        if(available()<=0 || !isShowing())return;
        zoom.setText(scale==1?"Phóng to":"Thu nhỏ");
        lines=app.score.lines(available()/scale);
        focus=-1;adapter.notifyDataSetChanged();follow();
    }
    void follow() {
        app.updatePreviewButton(play);tempo.refresh();stop.setEnabled(app.player!=null);
        if(seek.getProgress()!=app.visibleStep())seek.setProgress(app.visibleStep());
        int measure=app.stage.beat().bar-1;
        for(int i=0;i<lines.size();i++)if(lines.get(i).contains(measure)) {
            if(i!=focus || app.preview>=0) {
                int first=list.getFirstVisiblePosition();
                View active=list.getChildAt(i-first);
                if(focus<0 || active==null || active.getTop()<0 ||
                   (active.getBottom()>list.getHeight() && active.getHeight()<=list.getHeight()))
                    list.setSelectionFromTop(i,focus<0 && i==0?0:Math.max(0,(list.getHeight()-app.dp((int)(208*scale)))/3));
                focus=i;
            }
            break;
        }
        for(int i=0;i<list.getChildCount();i++) {
            Row row=(Row)((HorizontalScrollView)list.getChildAt(i)).getChildAt(0);
            row.invalidate();
        }
    }
    final BaseAdapter adapter=new BaseAdapter() {
        public int getCount(){return lines.size();}
        public Score.Line getItem(int position){return lines.get(position);}
        public long getItemId(int position){return position;}
        public View getView(int position,View old,ViewGroup parent) {
            HorizontalScrollView scroll=(HorizontalScrollView)old;
            if(scroll==null) {
                scroll=new HorizontalScrollView(app);
                scroll.addView(new Row());
            }
            Score.Line line=getItem(position);
            Row row=(Row)scroll.getChildAt(0);row.system=line;
            row.setLayoutParams(new FrameLayout.LayoutParams(
                Math.round(Math.max(available(),(line.width+72)*scale)*density),Math.round(208*scale*density)));
            scroll.scrollTo(0,0);row.previous=-1;row.invalidate();
            return scroll;
        }
    };
    final class Row extends View {
        Score.Line system;
        final Staff staff=new Staff(app,true);
        float tap;
        int previous=-1;
        Row() {
            super(app);
            setOnClickListener(v->{
                int index=staff.hit(tap);
                if(index>=0)app.jump(index);
            });
        }
        @Override public boolean onTouchEvent(MotionEvent event) {
            if(event.getActionMasked()==MotionEvent.ACTION_DOWN)tap=event.getX()/density;
            return super.onTouchEvent(event);
        }
        // HorizontalScrollView measures children with UNSPECIFIED width.
        @Override protected void onMeasure(int widthSpec,int heightSpec) {
            setMeasuredDimension(getLayoutParams().width,getLayoutParams().height);
        }
        @Override protected void onDraw(Canvas canvas) {
            canvas.scale(density,density);
            staff.draw(canvas,system,getWidth()/density,getHeight()/density,scale);
            if(previous!=staff.current && staff.focusX>=0 && getWidth()>list.getWidth()) {
                HorizontalScrollView scroll=(HorizontalScrollView)getParent();
                int x=Math.round(staff.focusX*density);
                if(x<scroll.getScrollX()+app.dp(22) || x>scroll.getScrollX()+scroll.getWidth()-app.dp(22))
                    scroll.scrollTo(x-scroll.getWidth()/2,0);
            }
            previous=staff.current;
        }
    }
}
