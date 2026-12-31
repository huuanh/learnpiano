"""Five piano studies from the two music pages of the supplied SoniaPiano PDF.
Numbers refer to the printed measures. The last digit of each token gives
the duration in eighths. A tilde continues a key across a bar line.
"""
from pathlib import Path
from struct import pack
from MidiTrack import track

# Chord cue, right-hand pitches and durations, printed fingers, bass notes.
# Bass notation: a block in brackets, otherwise quarters and a final half.
SCORE = [
    ('C',    '-2 C52 D52 C52', '454', '[C4 E4 G4]'),
    ('Em/B',  '-2 B42 D52 B42', '353', '[B3 E4 G4]'),
    ('Dm/A', '-2 A42 D52 A42', '252', '[A3 D4 F4]'),
    ('G',    '-2 B42 D52 B42', '353', '[G3 B3 D4]'),
    ('C',    'E46 F41 E41', '343', 'C3 E3 G3'),
    ('C',    'D42 C44 C41 D41', '2112', 'C3 E3 G3'),
    ('C',    'E42 G42 C52 E52', '1235', 'C3 E3 G3'),
    ('Em',   'B44 B42 C52', '234', 'E3 G3 B3'),
    ('F',    'A44 A42 B42', '223', 'F3 A3 C4'),
    ('C/E',  'G44 C52 B42', '143', 'E3 G3 C4'),
    ('F',    'B42 A42 A42 G42', '3221', 'F3 A3 C4'),
    ('Gsus4','G46 C41 D41', '112', '[G3 C4 D4]'),
    ('C',    'E46 F41 E41', '343', 'C3 E3 G3'),
    ('Fm/C',  'D42 C44 C41 D41', '2112', 'C3 F3 Ab3'),
    ('C',    'E42 G42 C52 E52', '1235', 'C3 E3 G3'),
    ('Em',   'B44 B42 C52', '234', 'E3 G3 B3'),
    ('F',    'A44 A42 B42', '223', 'F3 A3 C4'),
    ('C/E',  'G44 C52 B42', '143', 'E3 G3 C4'),
    ('F',    'B42 A42 A42 G42', '3221', 'F3 A3 C4'),
    ('G',    'G44 C52 B42', '143', 'G3 B3 D4'),
    ('F',    'B42 A46', '32', 'F3 A3 C4'),
    ('D',    '~4 A42 G42', '21', 'D3 F#3 A3'),
    ('Gsus4','G48', '1', 'G2 C3 D3 G3'),
    ('G',    '~4 E41 F41 G41 E51', '1235', '[B2 D3 G3]'),
    ('C',    'E54 E41 F41 G41 D51', '51235', 'C3 E3 G3'),
    ('E',    'D54 E41 F#41 G#42', '5123', 'E3 G#3 B3'),
    ('Am',   '-2 C54 B42', '54', 'A3 C4 E4'),
    ('F',    'A42 B42 A42 G42', '3432', 'F3 A3 C4'),
    ('C/E',  'G44 A42 G42', '232', 'E3 G3 C4'),
    ('A/C#', 'G42 A42 G42 F42', '2321', 'C#3 E3 A3'),
    ('Dm',   'F42 E42 F42 G42', '1345', 'D3 F3 A3'),
    ('Gsus4','G41 F41 E41 D45', '5432', 'G2 C3 D3 G3'),
    ('G',    '~4 E41 F41 G41 E51', '1235', '[B2 D3 G3]'),
    ('Gsus4','G41 F41 E41 D45', '5432', 'G2 C3 D3 G3'),
    ('G',    '~4 G42 G42', '55', '[B2 D3 G3]'),
    ('Gsus4','G41 F41 E41 D45', '5432', 'G2 C3 D3 G3'),
    ('G',    '~6 F42', '4', '[B2 D3 G3]'),
    ('C',    'F41 E41 D41 C45', '4321', '[C3 E3 G3]'),
]
SCORE += SCORE[:4] + [('C','C48','1','[C3 E3 G3]')]
# Both dots at the double repeat after 33 matter: back to 25, then a
# fresh repeat beginning at the second ending, through measure 38.
PARTS = [(1,4),(1,4),(5,24),(25,33),(25,31),(34,38),(34,38),(39,43)]
FORM = [i for start,end in PARTS for i in range(start,end+1)]
TEMPOS = [56,64,72,80,88]


def pitch(name):
    return 12*(int(name[-1])+1) + dict(C=0,D=2,E=4,F=5,G=7,A=9,B=11)[name[0]] + name.count('#')-name.count('b')


def bass(number, level, text):
    keys=[pitch(n) for n in text.strip('[]').split()]
    end=4 if number==37 else 8
    if level==1 or number==43 and level==2:
        return [(0,end,keys[0])]
    if level==2:
        return [(0,end//2,keys[0]),(end//2,6 if number==12 else end,keys[-1])]
    if level==3 or number==43 or level==4 and text.startswith('['):
        # In measure 12 the melody takes over C4 and D4 at the last beat.
        # Release those piano keys before the attacks, retaining G3.
        return [(0,6 if number==12 and key>=60 else end,key) for key in keys]
    if level==4:
        return [(i*2,2*i+2 if i+1<len(keys) else end,k) for i,k in enumerate(keys)]
    pattern=[0,1,2,1,0,1,2,1] if len(keys)==3 else [0,1,2,3,2,1,2,3]
    if number==12:
        pattern[6:]=[0,0]
    return [(i,i+1,keys[pattern[i]]) for i in range(end)]


def build_happy_new_year(out):
    assert len(SCORE)==43 and len(FORM)==59
    melody=[]
    guide=['source\tchord\tright\tleft\tsplit']
    for i,number in enumerate(FORM):
        chord,line,fingers,low=SCORE[number-1]
        t=i*8
        count=0
        for token in line.split():
            name,length=token[:-1],int(token[-1])
            if name=='~':
                assert melody[-1][1]==t
                melody[-1][1]+=length
            elif name!='-':
                melody.append([t,t+length,pitch(name)])
                count+=1
            t+=length
        assert t==8*(i+1) and count==len(fingers)
        left='000' if low.startswith('[') else '5321' if len(low.split())==4 else '521' if number==14 else '531'
        split=4 if number in (5,12,13) else 1 if number in (32,34,36,38) else 0
        guide.append(f'{number}\t{chord}\t{fingers}\t{left}\t{split}')
    (out/'HappyNewYear.tsv').write_text('\n'.join(guide)+'\n',encoding='utf-8')
    end=len(FORM)*8*192
    for level,tempo in enumerate(TEMPOS,1):
        left=[(8*i+a,8*i+b,key) for i,no in enumerate(FORM)
              for a,b,key in bass(no,level,SCORE[no-1][3])]
        parts=[]
        for hand,notes in enumerate((melody,left)):
            events=[(0,bytes([192+hand,0]))]
            for a,b,key in notes:
                assert 36<=key<=96 and a<b and b*192<=end
                v=(77 if hand==0 else 52)+(5 if a%8==0 else 0)
                if 28<=a//8<49: v+=5
                events.extend([(192*a,bytes([144+hand,key,v])),(192*b,bytes([128+hand,key,0]))])
            parts.append(track(events,end))
        for a,b,k in left:
            assert not any(m==k and x<b and y>a for x,y,m in melody),(a,b,k)
        meta=track([(0,b'\xff\x58\x04\x04\x02\x18\x08'),
                    (0,b'\xff\x51\x03'+round(60_000_000/tempo).to_bytes(3,'big'))],end)
        data=b'MThd'+pack('>IHHH',6,1,3,384)+meta+b''.join(parts)
        (out/f'happy-new-year-{level}.mid').write_bytes(data)
        print(level, len(melody), len(left), len(melody)+len(left), 'attacks')


if __name__=='__main__':
    build_happy_new_year(Path(__file__).resolve().parents[1]/'Songbook')
