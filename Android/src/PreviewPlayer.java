package local.xiu.maypiano;

import java.util.*;
import static local.xiu.maypiano.Lesson.*;

// The cursor uses milliseconds in the original score. Tempo changes only
// move the wall-clock anchor, so a pause or tempo edit can fall inside a note.
final class PreviewPlayer {
    interface Output {
        void note(Note note, int velocity);
    }
    private static final class Event {
        final Note note;
        final int time, velocity;
        final boolean attack;
        Event(Note note, int velocity, boolean attack) {
            this.note=note; this.velocity=velocity; this.attack=attack;
            time=attack ? note.start : note.end;
        }
    }
    private final List<Event> events=new ArrayList<>();
    private final Map<Integer, Event> active=new TreeMap<>();
    private final int[] stepTimes;
    private final Output output;
    private final int end;
    private double position, rate;
    private long anchor;
    private int next;
    int step;
    boolean playing;

    PreviewPlayer(List<Beat> beats, List<Integer> steps, int hand, int level, Output output) {
        this.output=output;
        stepTimes=new int[steps.size()];
        for(int i=0;i<steps.size();i++) stepTimes[i]=beats.get(steps.get(i)).time;
        int last=stepTimes[stepTimes.length-1];
        for(Beat beat:beats) for(Note note:beat.notes) {
            last=Math.max(last,note.end);
            int velocity=hand==0 || note.hand==hand ? note.velocity : note.velocity*level/100;
            if(velocity<=0 || note.end<=note.start) continue;
            events.add(new Event(note,velocity,true));
            events.add(new Event(note,0,false));
        }
        events.sort(Comparator.comparingInt((Event e)->e.time).thenComparing(e->e.attack));
        end=last;
    }

    private double at(long now) { return position+(playing ? (now-anchor)*rate : 0); }
    void setRate(double speed,long now) {
        position=at(now); anchor=now; rate=speed;
    }
    private void advance(double time,boolean audible) {
        while(next<events.size() && events.get(next).time<=time) {
            Event event=events.get(next++);
            if(event.attack) active.put(event.note.key,event);
            else {
                Event owner=active.get(event.note.key);
                if(owner==null || owner.note!=event.note) continue;
                active.remove(event.note.key);
            }
            if(audible) output.note(event.note,event.velocity);
        }
        while(step+1<stepTimes.length && stepTimes[step+1]<=time) step++;
    }
    private void silence() {
        for(Event event:active.values()) output.note(event.note,0);
        active.clear();
    }
    void seek(int index,long now) {
        boolean resume=playing;
        silence();
        playing=false; step=index; position=stepTimes[index];
        if(resume) resume(now);
    }
    void resume(long now) {
        next=0; step=0; active.clear();
        advance(position,false);
        for(Event event:active.values()) output.note(event.note,event.velocity);
        anchor=now; playing=true;
    }
    void pause(long now) {
        if(!playing) return;
        position=Math.min(end,at(now));
        while(step+1<stepTimes.length && stepTimes[step+1]<=position) step++;
        playing=false; silence();
    }
    // Return wall milliseconds to the next attack, release or visible step.
    long tick(long now) {
        double time=at(now);
        advance(time,true);
        if(time>=end) { pause(now); return -1; }
        int deadline=next<events.size() ? events.get(next).time : end;
        if(step+1<stepTimes.length) deadline=Math.min(deadline,stepTimes[step+1]);
        return Math.max(1,(long)Math.ceil((deadline-time)/rate));
    }
}
