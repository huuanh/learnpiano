"""Chuông năm mới — original piano miniature, 6/8. Run on its own to rebuild only this piece."""
from pathlib import Path
from struct import pack
from MidiTrack import track

# Degrees in C major from C4. Each pair is a pitch and a duration in eighths.
# The two dotted beats in each measure give level one its melodic outline.
INTRO = [
    ('F',  '63 93'), ('C/E','73 52 31'), ('Dm', '43 62 41'), ('G', '26'),
]
VERSE = [
    ('C',  '52 31 22 31'), ('Em', '73 53'), ('F', '42 61 82 71'), ('C/E','54 32'),
    ('Dm', '23 41 51 61'), ('Am', '82 61 33'), ('F', '42 31 21 31 41'), ('G', '53 23'),
]
ANSWER = [
    ('C', '52 31 22 31'), ('Em', '73 52 71'), ('F', '83 62 41'), ('Am', '34 52'),
    ('Dm','62 41 22 41'), ('C/E','52 81 73'), ('Gsus4','63 53'), ('G','26'),
]
REFRAIN = [
    ('F', '63 102 91'), ('G', '72 51 93'), ('Em', '82 71 52 31'), ('Am','64 52'),
    ('F', '42 61 83'), ('C/E','103 82 51'), ('Dm', '61 51 41 22 41'), ('G','53 73'),
]
BRIDGE = [
    ('Am','83 32 51'), ('Em','73 31 51 71'), ('Dm','92 81 63'), ('Am','36'),
    ('F', '42 51 62 81'), ('Dm','93 63'), ('Gsus4','82 91 102 81'), ('G', '74 52'),
]
CODA = [
    ('F', '63 93'), ('C/E','73 52 31'), ('G','22 41 53'), ('C','86'),
]
# Bass, the next two chord tones, and the upper extension of the broken chord.
BASS = {'C':(48,52,55,60), 'C/E':(40,43,48,52), 'Dm':(38,45,50,53),
        'Em':(40,47,52,55), 'F':(41,48,53,57), 'G':(43,50,55,59),
        'Gsus4':(43,50,55,60), 'Am':(45,52,57,60)}
SCALE = (60,62,64,65,67,69,71,72,74,76)
TEMPOS = (60,66,72,78,84)
FORM = INTRO + VERSE + ANSWER + REFRAIN + BRIDGE + REFRAIN[:-1] + [('G','73 93')] + CODA


def melody(line, level):
    attacks = {}
    t = 0
    for token in line.split():
        degree, duration = int(token[:-1]), int(token[-1])
        attacks[t] = SCALE[degree-1]
        t += duration
    assert t == 6
    if level == 1:
        # Strip the passing tones, preserving held notes across the second pulse.
        attacks = {t: key for t,key in attacks.items() if t in (0,3)}
    starts = list(attacks)
    for t, end in zip(starts, starts[1:]+[6]):
        yield t, end-t, attacks[t]


def accompaniment(level, bar, chord):
    a,b,c,d = BASS[chord]
    if bar == len(FORM)-1:
        return [(6,(a,))] if level<3 else [(6,(a,c))]
    if level == 1:
        return [(6,(a,))]
    if level == 2:
        return [(3,(a,)),(3,(b,))]
    if level == 3:
        if not (20<=bar<28 or 36<=bar<44):
            return [(3,(a,)),(3,(b,c))]
        return [(1,(a,)),(2,(b,c)),(1,(a,)),(2,(b,c))]
    if level == 4:
        return [(1,(key,)) for key in (a,b,c,b,c,b)]
    if 20<=bar<28 or 36<=bar<44:
        return [(1,(a,)),(1,(b,)),(1,(c,)),(1,(b,d)),(1,(c,)),(1,(b,))]
    if 28<=bar<36:
        return [(2,(a,)),(1,(c,)),(2,(b,d)),(1,(c,))]
    return [(1,(key,)) for key in (a,b,c,d,c,b)]


def build_new_year(out):
    assert len(FORM)==48
    for level, bpm in enumerate(TEMPOS,1):
        parts = [[(0,bytes([192+hand,0]))] for hand in (0,1)]
        count = 0

        def hit(hand, key, start, duration, velocity):
            nonlocal count
            assert 36 <= key <= 96 and 0 < duration <= 6-start
            tick = (6*bar+start)*192
            parts[hand].append((tick,bytes([144+hand,key,velocity])))
            parts[hand].append((tick+duration*192,bytes([128+hand,key,0])))
            count += 1

        for bar,(chord,line) in enumerate(FORM):
            # Shape the two refrains and let the opening bells return softly.
            dynamic = (-10 if bar<4 else 0 if bar<12 else 3 if bar<20 else
                       10 if bar<28 else -3 if bar<36 else 13 if bar<44 else -8)
            for t, length, key in melody(line, level):
                accent = 5 if t==0 else 2 if t==3 else -3
                hit(0,key,t,length,74+dynamic+accent)
                if level==5 and length>=2 and key>=67:
                    # The harmony stays below the lead, clear of the bass line.
                    pcs = {n%12 for n in BASS[chord]}
                    inner = [n for n in range(key-3,max(key-8,60),-1) if n%12 in pcs]
                    if inner:
                        hit(0,inner[0],t,length,51+dynamic)
                    if bar==47:
                        hit(0,64,t,length,49)
            t = 0
            for length,keys in accompaniment(level,bar,chord):
                for key in keys:
                    hit(1,key,t,length,49+dynamic//2+(8 if t==0 else 3 if t==3 else 0))
                t += length
            assert t==6

        end = len(FORM)*6*192
        tempo = round(60_000_000/bpm)
        meta = track([(0,b'\xff\x58\x04\x06\x03\x24\x08'),
                      (0,b'\xff\x51\x03'+tempo.to_bytes(3,'big'))],end)
        header = b'MThd'+pack('>IHHH',6,1,3,384)
        data = header+meta+b''.join(track(events,end) for events in parts)
        (out/f'chuong-nam-moi-{level}.mid').write_bytes(data)
        print(f'Chuông năm mới {level}: {count} notes, {bpm} BPM')


if __name__ == '__main__':
    build_new_year(Path(__file__).resolve().parents[1]/'Songbook')
