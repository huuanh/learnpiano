package local.xiu.maypiano;

import android.content.res.AssetManager;
import android.media.midi.*;
import android.os.Handler;
import java.io.IOException;

final class PianoAudio {
    static { System.loadLibrary("may"); }
    static synchronized native boolean prepare(AssetManager assets);
    static synchronized native int start();
    static synchronized native void stop();
    static synchronized native boolean connected();
    static synchronized native void note(int key,int velocity);
}

// Keep running status across packets, including packets split between callbacks.
final class MidiInput extends MidiManager.DeviceCallback {
    final MainActivity app;
    final MidiManager manager;
    final Handler ui;
    MidiDevice device;
    MidiOutputPort port;
    int generation;
    boolean enabled;
    MidiInput(MainActivity a) {
        app=a; ui=a.ui; manager=a.getSystemService(MidiManager.class);
    }
    void resume() {
        if(manager==null) return;
        enabled=true; manager.registerDeviceCallback(this,ui); scan();
    }
    void pause() {
        enabled=false;
        if(manager!=null) manager.unregisterDeviceCallback(this);
        close();
    }
    void close() {
        generation++;
        try { if(port!=null) port.close(); } catch(IOException ignored) {}
        try { if(device!=null) device.close(); } catch(IOException ignored) {}
        port=null; device=null; app.deviceName="Cảm ứng";
    }
    @Override public void onDeviceAdded(MidiDeviceInfo info) { scan(); }
    @Override public void onDeviceRemoved(MidiDeviceInfo info) {
        if(device!=null && info.getId()==device.getInfo().getId()) {
            close(); app.reset(); app.update(); scan();
        }
    }
    @SuppressWarnings("deprecation")
    void scan() {
        if(!enabled || device!=null) return;
        MidiDeviceInfo chosen=null;
        for(MidiDeviceInfo info:manager.getDevices()) {
            if(info.getOutputPortCount()==0) continue;
            if(chosen==null || info.getType()==MidiDeviceInfo.TYPE_USB) chosen=info;
            if(name(info).toLowerCase().contains("gx61")) {chosen=info;break;}
        }
        if(chosen==null) return;
        final int id=++generation;
        manager.openDevice(chosen,opened->{
            if(opened==null) return;
            if(id!=generation || !enabled) {try{opened.close();}catch(IOException ignored){} return;}
            device=opened; port=device.openOutputPort(0);
            if(port==null) {close();return;}
            app.deviceName=name(device.getInfo()); app.update();
            port.connect(new MidiReceiver(){
                int status=0,first=-1;
                @Override public synchronized void onSend(byte[] data,int off,int len,long timestamp) {
                    for(int i=off;i<off+len;i++) {
                        int n=data[i]&255;
                        if(n>=248) continue;
                        if(n>=128) {status=n<240?n&240:0;first=-1;continue;}
                        if(status==0 || status==192 || status==208) continue;
                        if(first<0) {first=n;continue;}
                        int decoded=PracticeCore.decode(status,first,n);first=-1;
                        if(decoded<0)continue;
                        final int key=(decoded>>8)-2, v=decoded&255;
                        final long ms=timestamp>0?timestamp/1000000:System.nanoTime()/1000000;
                        ui.post(()->{
                            if(id!=generation || !enabled) return;
                            if(key>=0) app.key(key,v,ms);
                            else if(key==-1 && app.ready) PianoAudio.note(-1,v);
                            else if(key==-2) app.reset();
                        });
                    }
                }
            });
        },ui);
    }
    static String name(MidiDeviceInfo info) {
        return info.getProperties().getString(MidiDeviceInfo.PROPERTY_NAME,"USB MIDI");
    }
}
