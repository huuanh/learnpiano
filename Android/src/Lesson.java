package local.xiu.maypiano;

import android.content.res.AssetManager;
import java.io.*;
import java.text.Normalizer;
import java.util.*;

final class Lesson {
    final String id,title,artist,genre,edition,tip,search;
    final int level;
    final double openingBpm;
    final boolean flexible;
    static class Note {
        int key,velocity,end,hand,finger,start,lane,printed,printedFinger;
        double exactStart,exactEnd;
        Note(String data) {
            String[] n=data.split(",");
            key=Integer.parseInt(n[0]); velocity=Integer.parseInt(n[1]); end=Integer.parseInt(n[2]);
            hand=Integer.parseInt(n[3]); finger=Integer.parseInt(n[4]); start=Integer.parseInt(n[5]);
            exactStart=Double.parseDouble(n[6]);exactEnd=Double.parseDouble(n[7]);
            lane=Integer.parseInt(n[8]);printed=Integer.parseInt(n[9]);
            printedFinger=n.length>10?Integer.parseInt(n[10]):-1;
        }
    }
    static class Beat {
        int time,bar;
        final List<Note> notes=new ArrayList<>();
        Beat(String row) {
            String[] f=row.split(" ");
            time=Integer.parseInt(f[0]); bar=Integer.parseInt(f[1]);
            for(int i=2;i<f.length;i++) notes.add(new Note(f[i]));
        }
        boolean has(int hand) {
            for(Note n:notes) if(hand==0 || hand==n.hand) return true;
            return false;
        }
    }
    Lesson(String row) {
        String[] f=row.split("\t",-1);
        id=f[0]; level=Integer.parseInt(f[1]); title=f[2]; artist=f[3]; genre=f[4]; edition=f[5]; tip=f[6]; flexible=f[7].equals("1");
        openingBpm=Double.parseDouble(f[8]);
        search=plain(title+" "+artist+" "+genre+" "+edition);
    }
    static String plain(String text) {
        return Normalizer.normalize(text.toLowerCase(Locale.ROOT).replace('đ','d'),Normalizer.Form.NFD)
                .replaceAll("\\p{M}","");
    }
    static List<String> lines(AssetManager assets,String name) {
        ArrayList<String> rows=new ArrayList<>();
        try(BufferedReader in=new BufferedReader(new InputStreamReader(assets.open(name),"UTF-8"))) {
            String line;
            while((line=in.readLine())!=null) if(!line.isEmpty()) rows.add(line);
        } catch(IOException e) {throw new IllegalStateException(e);}
        return rows;
    }
    List<Beat> read(AssetManager assets,PracticeCore core) {
        List<Beat> beats=new ArrayList<>();
        for(String row:lines(assets,id+".txt")) beats.add(new Beat(row));
        int count=0;
        for(Beat b:beats)count+=b.notes.size();
        double[] raw=new double[8*count];int i=0;
        for(Beat b:beats)for(Note n:b.notes) {
            raw[i++]=n.exactStart;raw[i++]=n.exactEnd;raw[i++]=n.key;raw[i++]=n.velocity;
            raw[i++]=n.lane;raw[i++]=n.printed;
            raw[i++]=level==0?n.hand:n.printedFinger>=0?n.printed:0;
            raw[i++]=level==0?n.finger:n.printedFinger>0?n.printedFinger:-1;
        }
        int[] analyzed=PracticeCore.analyze(core.handle,raw,flexible);
        i=0;
        for(int group=0;group<beats.size();group++)for(Note n:beats.get(group).notes) {
            if(analyzed[i++]!=group)throw new IllegalStateException("Inconsistent score timeline");
            n.hand=analyzed[i++];n.finger=analyzed[i++];
        }
        return beats;
    }
    static String pitch(int key) {
        return new String[]{"C","C♯","D","D♯","E","F","F♯","G","G♯","A","A♯","B"}[key%12]+(key/12-1);
    }
}
