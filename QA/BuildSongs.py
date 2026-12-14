"""Regenerate the short practice arrangements only. Durations are in eighths, s is a sixteenth."""
from pathlib import Path
from struct import pack
import re
from VietnameseSongs import build_vietnamese

OUT = Path(__file__).resolve().parents[1] / 'Songbook'
OUT.mkdir(exist_ok=True)

def vlq(n):
    b = [n & 127]
    while n > 127:
        n >>= 7
        b.insert(0, (n & 127) | 128)
    return bytes(b)

def track(events, end):
    prev = 0
    data = bytearray()
    for tick, message in sorted(events):
        data.extend(vlq(tick-prev) + message)
        prev = tick
    data.extend(vlq(end-prev)+b'\xff\x2f\x00')
    return b'MTrk'+pack('>I',len(data))+data

def pitch(token):
    # C..B are in octave 4, c..b in octave 5. Explicit octave overrides case.
    m = re.fullmatch(r'([A-Ga-g])([#b]?)([2-6]?)',token)
    assert m, token
    n,alter,octave=m.groups()
    return (1+int(octave or (5 if n.islower() else 4)))*12 + [0,2,4,5,7,9,11]['CDEFGAB'.index(n.upper())] + {'':0,'b':-1,'#':1}[alter]

def song(name,bpm,meter,treble,bass,pickup=0):
    beats,den=meter
    size=beats*8//den
    hand_parts=[]
    for hand,bars in enumerate((treble,bass)):
        events=[(0,bytes([192+hand,0]))]
        pos=0
        for i,bar in enumerate(bars):
            t=0
            for word in bar.split():
                note,_,val=word.partition(':')
                length=0.5 if val=='s' else float(val or 2)
                # Quarter units of an eighth let a grace note borrow a 32nd
                # from its principal without moving the next beat.
                assert length>0 and (length*4).is_integer(),(name,i,word)
                if note!='-':
                    for k in map(pitch,note.split('+')):
                        assert 36<=k<=96,(name,i,k)
                        velocity=57 if length==0.25 else (79 if hand==0 else 56)+(6 if t==0 else 0)
                        events.append((pos,bytes([144+hand,k,velocity])))
                        events.append((pos+int(length*192),bytes([128+hand,k,0])))
                pos+=int(length*192)
                t+=length
            assert t==(pickup if i==0 and pickup else size),(name,i,t,bar)
        hand_parts.append(track(events,pos))
    assert len(treble)==len(bass),name
    tempo=round(60000000/bpm)
    control=track([(0,b'\xff\x58\x04'+bytes([beats,{4:2,8:3}[den],36 if den==8 else 24,8])),
                   (0,b'\xff\x51\x03'+tempo.to_bytes(3,'big'))],pos)
    (OUT/(name+'.mid')).write_bytes(b'MThd'+pack('>IHHH',6,1,3,384)+control+b''.join(hand_parts))

def hold(notes,n=8):
    return [k+':'+str(n) for k in notes.split()]

four=(4,4)
three=(3,4)
song('mary',82,four,['E D C D','E E E:4','D D D:4','E G G:4','E D C D','E E E E','D D E D','C:8'],
    hold('C3 C3 G2 C3 C3 C3 G2 C3'))
song('butterfly',84,four,['C D E C']*2+['E F G:4']*2+['G:1 A:1 G:1 F:1 E C']*2+['C G3 C:4']*2,
    hold('C3 C3 C3 C3 C3 C3 C3 C3'))
opening=['C C G G','A A G:4','F F E E','D D C:4']
song('twinkle',84,four,opening+['G G F F','E E D:4']*2+opening,
    ['C3:8']+['F3:4 C3:4','F3:4 C3:4','G2:4 C3:4']+['C3:4 F3:4','C3:4 G2:4']*2+['C3:8','F3:4 C3:4','F3:4 C3:4','G2:4 C3:4'])
ode=['E E F G','G F E D','C C D E']
song('ode',88,four,ode+['E:3 D:1 D:4']+ode+['D:3 C:1 C:4','D D E C','D E:1 F:1 E C','D E:1 F:1 E D','C D G3:4']+ode+['D:3 C:1 C:4'],
    ['C3:8','G2:8','C3:8','C3:4 G2:4','C3:8','G2:8','C3:8','G2:4 C3:4']+['G2:4 C3:4']*3+['G2:8','C3:8','G2:8','C3:8','G2:4 C3:4'])
song('inh-la-oi',76,(2,4),['A E:1 G:1','A:4','G G:1 E:1','D:4','A E','D E','A A:1 G:1','E G:1 -:1','D E','A E','G G:1 E:1','D:4','A E:1 G:1','A:4','G G:1 E:1','G:4'],
    hold('A3 A3 C3 G3 A3 G3 A3 C3 G3 A3 C3 G3 A3 A3 C3 G3',4))
song('birthday',86,three,['G:1 G:1','A G c','B:4 G:1 G:1','A G d','c:4 G:1 G:1','g e c','B A f:1 f:1','e c d','c:6'],
    ['-']+hold('C3 G3 G3 C3 C3 F3',6)+['C3:4 G3','C3:6'],pickup=2)
bells=['E E E:4','E E E:4','E G C D','E:8','F F F F','F E E E:1 E:1']
song('bells',108,four,bells+['E D D E','D:4 G:4']+bells+['G G F D','C:8'],
    ['C3:4 G3:4']*4+['F3:4 C3:4','C3:4 G3:4','G2:4 D3:4','G2:4 D3:4']+['C3:4 G3:4']*4+['F3:4 C3:4','C3:4 G3:4','G2:4 D3:4','C3:8'])
song('silent',69,(6,8),['G:3 A:1 G','E:6']*2+['d:4 d','B:6','c:4 c','G:6']+
    ['A:4 A','c:3 B:1 A','G:3 A:1 G','E:6']*2+['d:4 d','f:3 d:1 B','c:6','e:6','c G E','G:3 F:1 D','C:6','-:6'],
    [k+':3 '+v+':3' for k,v in [('C3','G3')]*4+[('G2','D3')]*2+[('C3','G3')]*2+([('F3','A3')]*2+[('C3','G3')]*2)*2+[('G2','D3')]*2+[('C3','G3')]*3+[('G2','D3'),('C3','G3'),('C3','-')]])
song('auld',80,four,['G3','C:3 C:1 C E','D:3 C:1 D E','C C E G','A:6 A','G:3 E:1 E C','D:3 C:1 D E','C:3 A3:1 A3 G3','C:6 A',
    'G:3 E:1 E C','D:3 C:1 D A','G:3 E:1 E G','A:6 c','G:3 E:1 E C','D:3 C:1 D E','C:3 A3:1 A3 G3','C:8'],
    ['-']+hold('C3 G2 C3 F3 C3 G2 F3 C3 C3 G2 C3 F3 C3 G2 F3 C3'),pickup=2)
song('love',72,(6,8),['C:3 G:3','D:1 C:5','D:3 E:3','F:3 E:3','D:6','-:6',
    'G3:3 A3:3','B3:3 C:3','D:3 E:3','F:3 E:3','D:6','C:6'],
    hold('C3 A2 C3 F3 G2 G2 F3 G2 A2 F3 G2 C3',6))
# Pop accompaniment drills. Vary inversions and pulse on the second pass.
voicings=['C+E+G','B3+D+G','C+E+A','C+F+A']
song('mot-nha',80,four,[c+':4 '+c+':4' for c in voicings]+[' '.join([c]*4) for c in voicings]+['C+E+G:8'],
    hold('C3 G2 A2 F2')+['C3:4 G3:4','G2:4 D3:4','A2:4 E3:4','F2:4 C3:4','C3:8'])
song('chang-trai',72,four,['E G c G','E G B G','E A c A','F A c A']+
    ['E:1 G:1 c:1 G:1 E:1 G:1 c:1 G:1','E:1 G:1 B:1 G:1 E:1 G:1 B:1 G:1','E:1 A:1 c:1 A:1 E:1 A:1 c:1 A:1','F:1 A:1 c:1 A:1 F:1 A:1 c:1 A:1','E+G+c:8'],
    hold('C3 E3 A2 F2')+['C3 G3 E3 G3','E3 B3 G3 B3','A2 E3 C3 E3','F2 C3 A2 C3','C3+G3:8'])
# A major melody recast in C, then a simple two-beat bass line.
song('nang-tho',70,four,['G:1 F:1 E:1 G:1 e:4','e:1 f:1 e B:1 B:1 c:1 d:1','c:1 B:1 c:4 c:1 c:1','d e f:4',
   'A:1 g:1 f:1 f:1 e e:1 f:1','d:4 G:1 F:1 E:1 G:1','e:4 d:1 e:1 g:1 d:1','e:1 d:1 e c:4',
   'f:1 e:1 d:1 c:1 d A','c:4 G G','C:8'],
   ['F3:4 A3:4','G3:4 D3:4','E3:4 G3:4','A2:4 E3:4','F3:4 A3:4','G3:4 D3:4','E3:4 G3:4','A2:4 E3:4','F3:4 A3:4','G2:4 D3:4','C3:8'])
song('noi-nay',88,four,['E:1 F:1 G E:1 F:1 G','E:1 F:1 A:1 G:1 E:1 G:1 A:1 G:1',
   'F:1 A:1 E:1 D:1 C D','G3:1 E:1 D:1 C:1 D:1 C:1 D:1 E:1','G:1 A:1 E:4 -',
   'E:1 F:1 G E:1 F:1 G:1 A:1','E:1 F:1 G:1 G:1 E:1 G:1 A:1 G:1',
   'F:1 G:1 E:1 D:1 C D','G3:1 E:1 D C D','E:1 E:1 E:1 G:1 E D','C:8'],
   ['C3:4 G3:4','G2:4 D3:4','A2:4 F3:4','G2:4 D3:4','C3:4 G3:4',
   'C3:4 G3:4','G2:4 D3:4','A2:4 F3:4','G2:4 D3:4','C3:4 G2:4','C3:8'])
song('laputa',80,four,['E:1 F#:1','G:3 B:1 B:3 F#:1','F#:3 B:1 B:3 E:1','E:1 F#:1 G:3 F#:1 E','D:4 - D:1 D:1',
    'C:3 B3:1 C:3 E:1','B3:4 - E:1 E:1','A3:3 B3:1 C D','B3:6 E:1 F#:1',
    'G:3 B:1 B:3 F#:1','F#:3 B:1 B:3 E:1','E:1 F#:1 G:3 F#:1 E','D:4 - D:1 D:1',
    'C:3 B3:1 C:3 E:1','B3:4 - E:1 E:1','C D:1 E:1 F#:3 G:1','E:8'],
    ['-']+['E3:4 B2:4','D3:4 B2:4','C3:4 G3:4','G2:4 D3:4','A2:4 E3:4','E3:4 B2:4','A2:4 E3:4','B2:4 D#3:4']+
    ['E3:4 B2:4','D3:4 B2:4','C3:4 G3:4','G2:4 D3:4','A2:4 E3:4','E3:4 B2:4','A2:4 B2:4','E3:8'],pickup=2)
song('titanic',76,four,['G:6 -','A:6 D','d:3 c:1 B A','A:6 -','B:1 c:1 B A G','F#:1 G:1 G:4 D',
    'G:6 -','A:6 D','d:3 c:1 B A','A:6 -','B:1 c:1 B A G','F# G:4 G','F# G A B','A:4 G:4','G:8'],
    ['E3 B3 G3 B3','D3 A3 F#3 A3','C3 G3 E3 G3','G2 D3 B2 D3','C3 G3 E3 G3','D3 A3 F#3 A3']*2+
    ['C3 G3 E3 G3','D3 A3 F#3 A3','G2+D3:8'])
song('let-it-be',76,four,
    ['E+G+c:3 E+G+c:1 E+G+c:4','D+G+B:3 D+G+B:1 D+G+B:4','E+A+c:4 E+A+c:4','F+A+c:4 F+A+c:4',
     'E+G+c:4 E+G+c:4','D+G+B:4 D+G+B:4','F+A+c E+G+c D+F+B C+E+G','C+E+G:8']*2,
    ['C3:4 G3:4','B2:4 G3:4','A2:4 E3:4','F2:4 C3:4','C3:4 E3:4','G2:4 D3:4','F3 E3 D3 C3','C3:4 G2:4']+
    ['C3 G3 C3 G3','B2 G3 B2 G3','A2 E3 A2 E3','F2 C3 F2 C3','C3 G3 C3 G3','G2 D3 G2 D3','F3 E3 D3 C3','C3:8'])
def repeat_pattern(keys,n):
    return ' '.join([k+':1' for k in keys.split()]*n)
song('someone',76,four,[repeat_pattern(line,2) for line in ('A c# e c#','G# c# e c#','F# A c# A','F# A d A')]*3+['E+A+c#:8'],
    hold('A2 G#2 F#2 D3')+['A2:4 E3:4','G#2:4 E3:4','F#2:4 C#3:4','D3:4 A3:4']*2+['A2+E3:8'])
song('interstellar',90,(6,8),
    [repeat_pattern(n+' e',3) for n in ('A','B','c','B')]*2+
    [repeat_pattern(n+' e',3) for n in ('A+c','B+d','A+c','G+B')]+['A+c+e:6'],
    hold('F3 G3 A3 G3',6)+['F3:3 C4:3','G3:3 B3:3','A3:3 C4:3','G3:3 B3:3']*2+['A2+E3:6'])
song('river',78,four,
    [repeat_pattern(notes,2) for notes in ('F# A c# A','E A d A','E A c# A','E G# B G#')]+
    [repeat_pattern(notes,2) for notes in ('A c# f# c#','A d e d','A c# e c#','G# B e B')]+['A+c#+e:8'],
    ['F#2 C#3 A3 C#3','D3 A3 B3 A3','A2 E3 A3 E3','E3 B3 G#3 B3']*2+['A2+E3:8'])
# Canon in D, two statement variations followed by a cadence.
canon_bass=['D3:4 A2:4','B2:4 F#2:4','G2:4 D3:4','G2:4 A2:4']
canon_arp=['D3 A3 A2 E3','B2 F#3 F#2 C#3','G2 D3 D3 A3','G2 D3 A2 E3']
song('canon',78,four,['f#:4 e:4','d:4 c#:4','B:4 A:4','B:4 c#:4',
    'd:4 c#:4','B:4 A:4','G:4 F#:4','G:4 E:4',
    'D F# A G','F# D F# E','D B3 D A','G B A G','F# D E c#','d f# a A','B G A F#','D d d c#','F#+A+d:8'],
    canon_bass*2+canon_arp*2+['D3+A3:8'])
# Main theme of Für Elise in eighth-note study values. Both hands fit C2–C7.
# Keep the initial upbeat, then retain the original six-note groups.
song('elise-theme',94,three,['e:1 d#:1','e:1 d#:1 e:1 B:1 d:1 c:1','A:3 C:1 E:1 A:1','B:3 E:1 G#:1 B:1','c:3 E:1 e:1 d#:1',
       'e:1 d#:1 e:1 B:1 d:1 c:1','A:3 C:1 E:1 A:1','B:3 E:1 c:1 B:1','A:6'],
     ['-','-:6','A2:1 E3:1 A3:1 -:3','E2:1 E3:1 G#3:1 -:3','A2:1 E3:1 A3:1 -:3',
      '-:6','A2:1 E3:1 A3:1 -:3','E2:1 E3:1 G#3:1 -:3','A2:1 E3:1 A3:4'],pickup=2)

build_vietnamese(song)
