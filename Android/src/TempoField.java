package local.xiu.maypiano;

import android.content.Context;
import android.text.InputType;
import android.view.*;
import android.view.inputmethod.*;
import android.widget.*;

final class TempoField extends LinearLayout {
    private final EditText entry;
    private final MainActivity app;

    TempoField(MainActivity app,int color) {
        super(app);
        this.app=app;
        setGravity(Gravity.CENTER_VERTICAL);
        entry=new EditText(app);
        entry.setSingleLine(true);
        entry.setTextSize(15);
        entry.setTextColor(color);
        entry.setGravity(Gravity.CENTER);
        entry.setInputType(InputType.TYPE_CLASS_NUMBER);
        entry.setImeOptions(EditorInfo.IME_ACTION_DONE | EditorInfo.IME_FLAG_NO_EXTRACT_UI);
        entry.setSelectAllOnFocus(true);
        entry.setContentDescription("Nhập tempo nghe thử, từ 20 đến 300 BPM");
        addView(entry,app.dp(48),-1);
        addView(app.text("BPM",color,12));
        entry.setOnFocusChangeListener((v,focused)->{
            if(!focused) {entry.setError(null);refresh();}
        });
        entry.setOnEditorActionListener((v,id,event)->{
            boolean enter=event!=null && (event.getKeyCode()==KeyEvent.KEYCODE_ENTER ||
                    event.getKeyCode()==KeyEvent.KEYCODE_NUMPAD_ENTER);
            if(id!=EditorInfo.IME_ACTION_DONE && !enter)return false;
            if(enter && event.getAction()!=KeyEvent.ACTION_DOWN)return true;
            int value;
            try {value=Integer.parseInt(entry.getText().toString().trim());}
            catch(NumberFormatException e) {value=0;}
            if(value<20 || value>300) {
                entry.setError("Nhập số nguyên từ 20 đến 300 BPM");
                entry.selectAll();return true;
            }
            app.setPreviewBpm(value);
            InputMethodManager ime=(InputMethodManager)app.getSystemService(Context.INPUT_METHOD_SERVICE);
            if(ime!=null)ime.hideSoftInputFromWindow(entry.getWindowToken(),0);
            entry.clearFocus();
            return true;
        });
        refresh();
    }
    void refresh() {
        if(app.lesson!=null && !entry.hasFocus()) {
            String tempo=String.valueOf(app.displayBpm());
            if(!tempo.contentEquals(entry.getText()))entry.setText(tempo);
        }
    }
}
