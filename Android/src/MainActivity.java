package local.xiu.maypiano;

import android.app.*;
import android.content.*;
import android.content.res.Configuration;
import android.graphics.*;
import android.os.*;
import android.view.*;
import android.widget.*;
import android.text.*;
import java.util.*;
import static local.xiu.maypiano.Lesson.*;

public final class MainActivity extends Activity {
    static final int BG=0xff111727, MINT=0xff97eddd, PEACH=0xffffb783, INK=0xff122036, DIM=0xffb8c4d8;
    final PracticeCore core=new PracticeCore();
    final Set<Integer> backing=new HashSet<>();
    final Handler ui=new Handler(Looper.getMainLooper()), music=new Handler(Looper.getMainLooper());
    final Handler releases=new Handler(Looper.getMainLooper());
    final List<Lesson> catalog=new ArrayList<>();
    final List<Integer> steps=new ArrayList<>();
    final Set<Integer> held=new HashSet<>(),attempt=new HashSet<>();
    final Map<Integer,Note> sounding=new HashMap<>();
    final String[] hands={"Hai tay","Tay trái","Tay phải"};
    SharedPreferences prefs;
    PianoView stage;
    LinearLayout root,toolbar,controls;
    Score score;
    ScorePage page;
    boolean showStaff;
    TextView displayButton,pageButton,title;
    void toggleStaff() {
        showStaff=!showStaff;
        prefs.edit().putBoolean("staff",showStaff).apply();
        update();
    }
    void showPage() {
        if(page!=null || !stage.fingers.isEmpty())return;
        page=new ScorePage(this);
        page.show();
    }
    TextView status,handButton,playButton,modeButton;
    MidiInput midi;
    String deviceName="Cảm ứng";
    Lesson lesson;
    List<Beat> beats;
    int step,hand,speed,level,rate,preview=-1;
    boolean practice,loop,matched,running,ready,failed;
    int dp(int n) {return Math.round(getResources().getDisplayMetrics().density*n);}
    LinearLayout row() {
        LinearLayout r=new LinearLayout(this);r.setGravity(Gravity.CENTER_VERTICAL);r.setPadding(dp(5),0,dp(5),0);return r;
    }
    void add(LinearLayout row,View v,float weight) {
        row.addView(v,new LinearLayout.LayoutParams(0,-1,weight));
    }
    TextView text(String label,int color,int size) {
        TextView t=new TextView(this);t.setText(label);t.setTextColor(color);t.setTextSize(size);
        t.setGravity(Gravity.CENTER);t.setSingleLine(true);t.setEllipsize(TextUtils.TruncateAt.END);
        return t;
    }
    TextView button(LinearLayout row,String label,int color,float weight,Runnable action) {
        TextView b=text(label,color,13);b.setTypeface(Typeface.DEFAULT_BOLD);
        b.setOnClickListener(v->action.run()); b.setBackgroundResource(android.R.drawable.list_selector_background);
        add(row,b,weight);return b;
    }
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        prefs=getSharedPreferences("practice",MODE_PRIVATE);
        for(String row:lines(getAssets(),"catalog.tsv")) catalog.add(new Lesson(row));
        root=new LinearLayout(this);root.setOrientation(LinearLayout.VERTICAL);root.setBackgroundColor(BG);
        toolbar=new LinearLayout(this);
        root.addView(toolbar,-1,dp(48));
        LinearLayout top=row();
        title=button(top,"Mây Piano",Color.WHITE,1.1f,this::info);title.setTextSize(16);
        status=text("",DIM,12);add(top,status,1.15f);
        showStaff=prefs.getBoolean("staff",true);
        displayButton=button(top,"",Color.WHITE,1,this::toggleStaff);
        pageButton=button(top,"Toàn bản",MINT,1,this::showPage);
        button(top,"Thư viện  ›",MINT,1.05f,this::library);
        add(toolbar,top,1);
        stage=new PianoView(this);
        root.addView(stage,new LinearLayout.LayoutParams(-1,0,1));
        controls=row();
        modeButton=button(controls,"Tự do",Color.WHITE,.88f,this::toggle);
        handButton=button(controls,"Hai tay",MINT,1,this::hands);
        playButton=button(controls,"▶ Nghe",MINT,1.02f,this::play);
        button(controls,"Trợ tập",PEACH,1,this::options);
        arrangeControls();
        setContentView(root);
        PianoWindow.setup(this,getWindow(),root);
        midi=new MidiInput(this);
        String last=prefs.getString("last","drill-1");
        Lesson first=catalog.get(0);
        for(Lesson l:catalog) if(last.equals(l.id)) first=l;
        load(first);practice=prefs.getBoolean("practice",true);update();
        new Thread(()->{
            boolean ok=PianoAudio.prepare(getAssets());
            ui.post(()->{if(isDestroyed()) return;ready=ok;failed=!ok;if(running) activate();});
        },"piano-bank").start();
    }
    void arrangeControls() {
        // Keep the original touch height. On wide displays the transport
        // fits alongside the library controls, leaving the bottom for keys.
        boolean single=PianoWindow.landscape(this) && getResources().getConfiguration().screenWidthDp>=540;
        ViewGroup parent=single?toolbar:root;
        if(controls.getParent()==parent)return;
        if(controls.getParent()!=null)((ViewGroup)controls.getParent()).removeView(controls);
        if(single)add(toolbar,controls,1);
        else root.addView(controls,-1,dp(50));
    }
    @Override public void onConfigurationChanged(Configuration config) {
        super.onConfigurationChanged(config);
        arrangeControls();
        PianoWindow.refresh(this,getWindow());
        if(page!=null)PianoWindow.refresh(this,page.getWindow());
    }
    @Override public void onMultiWindowModeChanged(boolean multi,Configuration config) {
        super.onMultiWindowModeChanged(multi,config);
        PianoWindow.refresh(this,getWindow());
        if(page!=null)PianoWindow.refresh(this,page.getWindow());
    }
    void activate() {
        if(ready) {
            rate=PianoAudio.start();
            android.util.Log.i("MayPiano","AAudio "+rate+" Hz, "+catalog.size()+" lessons");
            if(rate>0) {ui.removeCallbacks(checkAudio);ui.postDelayed(checkAudio,1200);}
        }
        update();
    }
    final Runnable checkAudio=new Runnable() {
        public void run() {
            if(!running) return;
            if(!PianoAudio.connected()) {reset();activate();}
            else ui.postDelayed(this,1200);
        }
    };
    @Override protected void onResume() {
        super.onResume(); running=true;
        if(ready) activate();
        midi.resume();
    }
    @Override protected void onPause() {
        running=false;ui.removeCallbacks(checkAudio);midi.pause();reset();save();
        if(ready) PianoAudio.stop();rate=0;super.onPause();
    }
    @Override protected void onDestroy() {
        ui.removeCallbacksAndMessages(null);
        if(page!=null)page.dismiss();
        core.close();
        super.onDestroy();
    }
    void save() {
        String k=lesson.id+"/";
        prefs.edit().putString("last",lesson.id).putBoolean("practice",practice)
                .putInt(k+"step",step).putInt(k+"bar",current().bar).putInt(k+"hand",hand)
                .putInt(k+"speed",speed).putInt(k+"level",level).putBoolean(k+"loop",loop).apply();
    }
    void load(Lesson l) {
        if(lesson!=null) {reset();save();}
        lesson=l;beats=l.read(getAssets(),core);practice=true;
        score=new Score(getAssets(),l.id,beats);
        String k=l.id+"/";
        hand=prefs.getInt(k+"hand",0);speed=prefs.getInt(k+"speed",100);
        level=prefs.getInt(k+"level",75);loop=prefs.getBoolean(k+"loop",false);
        rebuild();step=Math.max(0,Math.min(steps.size()-1,prefs.getInt(k+"step",0)));update();
    }
    void rebuild() {
        steps.clear();
        for(int i=0;i<beats.size();i++) if(beats.get(i).has(hand)) steps.add(i);
        if(steps.isEmpty()){hand=0;rebuild();}
    }
    Beat current() {return beats.get(steps.get(step));}
    boolean selected(Note n) {return hand==0 || n.hand==hand;}
    void update() {
        status.setText(failed || (ready && rate==0) ? "Lỗi âm thanh":!ready?"Nạp tiếng đàn…":deviceName);
        title.setVisibility(practice?View.GONE:View.VISIBLE);
        displayButton.setVisibility(practice?View.VISIBLE:View.GONE);
        pageButton.setVisibility(practice?View.VISIBLE:View.GONE);
        displayButton.setText(showStaff?"Thẻ nốt":"Khuông");
        if(page!=null)page.follow();
        modeButton.setText(practice?"Tự do":"Vào tập");
        handButton.setText(practice?hands[hand]:"− Quãng");
        playButton.setText(!practice?"+ Quãng":preview>=0?"■ Dừng":"▶ Nghe");
        stage.follow();stage.invalidate();
    }
    void reset() {
        music.removeCallbacksAndMessages(null);releases.removeCallbacksAndMessages(null);preview=-1;
        PracticeCore.reset(core.handle,false);backing.clear();
        matched=false;held.clear();attempt.clear();sounding.clear();stage.fingers.clear();
        if(ready) PianoAudio.note(-2,0);
        stage.invalidate();
    }
    void toggle() {reset();practice=!practice;update();save();}
    void jump(int i) {reset();PracticeCore.reset(core.handle,true);step=Math.max(0,Math.min(i,steps.size()-1));update();save();}
    void key(int key,int v,long time) {
        if(rate==0 || preview>=0) return;
        if(v==0) {
            if(!held.remove(key))return;
            attempt.remove(key);
        } else {
            backing.remove(key);held.add(key);
            if(practice)attempt.add(key);
        }
        PianoAudio.note(key,v);
        if(practice) {
            int next=step+1<steps.size()?steps.get(step+1):loop?steps.get(0):-1;
            int action=PracticeCore.event(core.handle,steps.get(step),next,hand,key,v>0,
                time/1000.,speed/100.,PracticeCore.keys(attempt),step+1==steps.size());
            if((action&PracticeCore.ADVANCE)!=0) {
                attempt.clear();
                if((action&PracticeCore.LEGATO)!=0)attempt.add(key);
                step++;
                if(step==steps.size()) {
                    step=0;
                    if(!loop)Toast.makeText(this,"Hoàn thành · "+lesson.title,Toast.LENGTH_SHORT).show();
                }
                update();save();
            }
            if((action&PracticeCore.RETRY)!=0) {
                stopBacking();
                PracticeCore.reset(core.handle,false);
            }
            matched=(action&PracticeCore.MATCH)!=0;
            if((action&PracticeCore.CUE)!=0 && hand!=0 && level>0)accompany();
        }
        stage.invalidate();
    }
    boolean target(Beat b,int key) {
        for(Note n:b.notes) if(selected(n) && (lesson.flexible?n.key%12==key%12:n.key==key)) return true;
        return false;
    }
    void stopBacking() {
        music.removeCallbacks(backingTick);
        for(int key:backing)if(!held.contains(key))PianoAudio.note(key,0);
        backing.clear();
    }
    void sound(Note n,int velocity,long duration) {
        if(held.contains(n.key) || velocity<1) return;
        PianoAudio.note(n.key,velocity);sounding.put(n.key,n);stage.invalidate();
        releases.postDelayed(()->{
            if(sounding.get(n.key)==n) {
                sounding.remove(n.key);if(!held.contains(n.key)) PianoAudio.note(n.key,0);stage.invalidate();
            }
        },Math.max(20,duration));
    }
    // Use the same clock for all scheduler ticks. Device timestamps only
    // measure tempo and rhythm, so callback jitter does not change the score.
    final Runnable backingTick=new Runnable() {
        @Override public void run(){
            int[] output=PracticeCore.tick(core.handle,SystemClock.uptimeMillis()/1000.,PracticeCore.keys(held),level);
            for(int i=1;i<output.length;i+=2){
                int key=output[i],v=output[i+1];
                if(v>0)backing.add(key);else backing.remove(key);
                PianoAudio.note(key,v);
            }
            if(output.length>1)stage.invalidate();
            if(output[0]!=0)music.postDelayed(this,6);
        }
    };
    void accompany() {
        music.removeCallbacks(backingTick);
        if(step==0)stopBacking();
        int next=step+1<steps.size()?steps.get(step+1):beats.size();
        PracticeCore.cue(core.handle,steps.get(step),next,hand,speed/100.,
            SystemClock.uptimeMillis()/1000.,loop && step==0,steps.get(steps.size()-1));
        backingTick.run();
    }
    void play() {
        if(!practice) {stage.shift(7);return;}
        boolean was=preview>=0;reset();
        if(!was) {
            int first=steps.get(step),base=beats.get(first).time;
            preview=step;
            long finish=0;
            int index=step;
            for(int i=first;i<beats.size();i++) {
                Beat b=beats.get(i);
                if(index<steps.size() && steps.get(index)==i) {
                    final int j=index++;
                    music.postDelayed(()->{preview=j;update();},(b.time-base)*100L/speed);
                }
                for(Note n:b.notes) {
                    int velocity=selected(n)?n.velocity:n.velocity*level/100;
                    music.postDelayed(()->sound(n,velocity,(n.end-n.start)*100L/speed),(n.start-base)*100L/speed);
                    finish=Math.max(finish,(n.end-base)*100L/speed);
                }
            }
            music.postDelayed(()->{reset();update();},finish+100);
        }
        update();
    }
    void hands() {
        if(!practice){stage.shift(-7);return;}
        reset();update();
        new AlertDialog.Builder(this).setTitle("Tay bạn chơi").setSingleChoiceItems(hands,hand,(d,i)->{
            int old=steps.get(step);if(hand!=i)PracticeCore.reset(core.handle,true);hand=i;rebuild();step=0;
            while(step+1<steps.size() && steps.get(step)<old) step++;
            if(hand!=i) Toast.makeText(this,"Bài này không có nốt cho tay đã chọn",Toast.LENGTH_SHORT).show();
            d.dismiss();update();save();
        }).setNegativeButton("Đóng",null).show();
    }
    void options() {
        reset();update();
        if(!practice) {info();return;}
        String[] entries={"Tốc độ · "+speed+"%","Âm lượng đệm · "+level+"%",loop?"Tắt lặp":"Lặp cả bài","Tập từ đầu","Kết quả từng tay","Hướng dẫn và nguồn âm thanh"};
        new AlertDialog.Builder(this).setTitle("Trợ tập").setItems(entries,(d,i)->{
            if(i<2) {
                int[] values=i==0?new int[]{40,50,65,75,85,100,125}:new int[]{0,15,25,40,50,60,75,90,100};
                String[] labels=new String[values.length];int pick=0;
                for(int j=0;j<values.length;j++) {labels[j]=values[j]+"%";if(values[j]==(i==0?speed:level))pick=j;}
                new AlertDialog.Builder(this).setTitle(i==0?"Tốc độ":"Âm lượng đệm").setSingleChoiceItems(labels,pick,(dialog,j)->{
                    if(i==0)speed=values[j];else level=values[j];
                    dialog.dismiss();update();save();
                }).show();
            } else if(i==2) {loop=!loop;save();update();}
            else if(i==3) jump(0);
            else if(i==4) new AlertDialog.Builder(this).setTitle("Kết quả từng tay")
                .setMessage(core.summary()).setPositiveButton("Đóng",null).show();
            else info();
        }).show();
    }
    void info() {
        new AlertDialog.Builder(this).setTitle("Mây Piano · Android 0.9.8").setMessage(
            (practice?lesson.title+" · "+lesson.tip+"\n\n":"")+"Chạm phím sáng hoặc kết nối đàn MIDI qua USB. Cam là tay trái, xanh là tay phải. Số 1 là ngón cái. Chạm nốt trên khuông hoặc thẻ nốt để chuyển bước. Chọn Toàn bản để cuộn và phóng to.\n\nChọn một tay để Mây tự đệm tay kia. Vào Trợ tập để chỉnh tốc độ và âm lượng. Xoay ngang để thấy nhiều phím hơn.\n\nSalamander Grand Piano V3 · Alexander Holm · CC BY 3.0. Mẫu Tone Piano đã cắt ngắn và phối lớp lực.").setPositiveButton("Đóng",null)
            .setNeutralButton("Nguồn", (d,i)->new AlertDialog.Builder(this).setTitle("Ghi công và nguồn bài tập")
            .setMessage(TextUtils.join("\n",lines(getAssets(),"Credits.txt"))+"\n\n"+TextUtils.join("\n",lines(getAssets(),"songbook.md"))).setPositiveButton("Đóng",null).show()).show();
    }
    void library() {
        reset();update();save();
        LinearLayout panel=new LinearLayout(this);panel.setOrientation(LinearLayout.VERTICAL);panel.setPadding(dp(14),0,dp(14),0);
        EditText query=new EditText(this);query.setHint("Tìm bài hoặc tác giả");query.setSingleLine();panel.addView(query);
        Spinner filter=new Spinner(this);
        String[] categories={"Tất cả · 91 bản + 8 bài luyện","Luyện ngón","Nhạc Việt","Nhạc Trịnh","Quốc tế","Phim & piano","Cổ điển"};
        filter.setAdapter(new ArrayAdapter<>(this,android.R.layout.simple_spinner_dropdown_item,categories));
        panel.addView(filter,-1,dp(44));
        ListView list=new ListView(this);panel.addView(list,new LinearLayout.LayoutParams(-1,0,1));
        List<Lesson> visible=new ArrayList<>();
        Runnable refresh=()->{
            int pos=filter.getSelectedItemPosition();
            String q=plain(query.getText().toString());
            visible.clear();List<String> rows=new ArrayList<>();
            for(Lesson l:catalog) {
                if(pos>0 && !l.genre.equals(categories[pos]) && !(pos==2 && l.genre.equals("Nhạc Trịnh"))) continue;
                if(!l.search.contains(q))continue;
                visible.add(l);int bar=prefs.getInt(l.id+"/bar",0);
                rows.add(l.title+"\n"+(l.level==0?l.edition:"Cấp "+l.level)+" · "+l.artist+(bar>0?" · Ô "+bar:""));
            }
            list.setAdapter(new ArrayAdapter<String>(this,android.R.layout.simple_list_item_1,rows){
                public View getView(int i,View convert,ViewGroup parent) {
                    TextView v=(TextView)super.getView(i,convert,parent);v.setSingleLine(false);v.setTextSize(15);
                    v.setTextColor(visible.get(i).id.equals(lesson.id)?MINT:Color.WHITE);
                    v.setPadding(dp(10),dp(9),dp(6),dp(9));return v;
                }
            });
        };
        filter.setOnItemSelectedListener(new AdapterView.OnItemSelectedListener(){
            public void onNothingSelected(AdapterView<?> v){}
            public void onItemSelected(AdapterView<?> a,View v,int i,long id){refresh.run();}
        });
        query.addTextChangedListener(new TextWatcher(){
            public void beforeTextChanged(CharSequence s,int a,int b,int c){}
            public void onTextChanged(CharSequence s,int a,int b,int c){refresh.run();}
            public void afterTextChanged(Editable s){}
        });
        refresh.run();
        AlertDialog d=new AlertDialog.Builder(this).setView(panel).setNegativeButton("Đóng",null).create();
        list.setOnItemClickListener((a,v,i,id)->{d.dismiss();load(visible.get(i));save();});
        d.show();d.getWindow().setLayout(-1,-1);
    }
}
