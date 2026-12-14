"""Two-hand piano studies. Durations in eighth notes. Default meter 4/4. Sources and scope in Songbook/README.md."""

# Each voicing lists the bass, fifth, octave and third (above the octave).
# The small patterns stay within an octave. Wider runs use successive positions.
VOICINGS = {
    'C': 'C3 G3 C E', 'Dm': 'D3 A3 D F', 'Em': 'E2 B2 E3 G3',
    'F': 'F2 C3 F3 A3', 'G': 'G2 D3 G3 B3', 'Am': 'A2 E3 A3 C',
    'Bb': 'Bb2 F3 Bb3 D', 'Gm': 'G2 D3 G3 Bb3', 'D': 'D3 A3 D F#',
    'A': 'A2 E3 A3 C#', 'E': 'E2 B2 E3 G#3', 'C2': 'C2 G2 C3 E3',
    'Dm2': 'D2 A2 D3 F3', 'Eb': 'Eb2 Bb2 Eb3 G3',
}

def bass(symbol, pattern):
    root, fifth, octave, third = VOICINGS[symbol].split()
    if pattern == 'hold':
        return f'{root}:8'
    if pattern == 'half':
        return f'{root}:4 {fifth}:4'
    if pattern == 'pulse':
        return f'{root} {fifth} {root} {fifth}'
    if pattern == 'rise':
        return f'{root} {fifth} {octave} {fifth}'
    if pattern == 'offbeat':
        return f'{root} {fifth}+{octave}:1 -:1 {root}:1 {fifth}+{octave}:1 -'
    if pattern == 'wave':
        line = (root, fifth, octave, third, octave, fifth, octave, fifth)
        return ' '.join(n+':1' for n in line)
    if pattern == 'jump':
        return f'{root}:1 -:1 {octave}+{third}:1 {fifth}:1 {root} {octave}+{third}:1 -:1'
    if pattern == 'run':
        line = (root, fifth, octave, third, octave, fifth, octave, third)
        return ' '.join(n+':s' for n in line) + f' {octave} {fifth}+{octave}'
    if pattern == 'end':
        return f'{root}+{fifth}:8'
    raise ValueError(pattern)

def build_vietnamese(song):
    def study(name, bpm, *sections):
        right, left = [], []
        for pattern, changes, melody in sections:
            bars = [s.strip() for s in melody.split('|')]
            chords = changes.split()
            assert len(chords)==len(bars), (name, pattern, len(chords),len(bars))
            right.extend(bars)
            left.extend(bass(chord, pattern) for chord in chords)
        song(name,bpm,(4,4),right,left)

    # Level 1. One sustained bass per bar and short, repeated phrases.
    family = ('c c c A | c d:1 c:1 A:4 | A d d c | d g e:4 | '
              'c d f d | f g g:4 | e d:1 e:1 g G | d c c:4')
    study('ca-nha-thuong-nhau',84,
          ('hold','Am F Dm C Dm F C C',family),
          ('hold','C F Dm Em Dm F G C',family))

    study('bac-kim-thang',88,
          ('hold','C Am F C C Am G G C Am G C',
           'e d c:4 | G c d A | A c G:4 | G A c G | e e G:4 | A G G e | '
           'e e e A | A A c d | d d d e | e A c G | c G A c | G:1 e:1 c G c'))

    study('ly-cay-bong',76,
          ('hold','Dm F Am Dm Dm F Am Dm',
           'd:1 c:1 d d c:1 d:1 | f A c A | c d:1 c:1 A c | d:8 | '
           'd d c F | c A:1 c:1 d:1 c:1 A | c d:4 c | d:8'),
          ('hold','G Dm F G G Dm F G',
           'G A:1 c:1 A G:1 F:1 | D:4 F C | D F G A | G:8 | '
           'G A:1 c:1 A G:1 F:1 | D:4 F C | D F G A | G:8'))

    # Level 2. Two left-hand beats per bar, independent phrases above.
    study('bui-phan',74,
          ('half','F C Bb Dm C F',
           'c A c:1 d:1 F | F c:1 d:1 c c | Bb G F:1 G:1 G | '
           'Bb Bb c:1 d:1 d | G:1 A:1 E D:1 E:1 E | F:1 G:1 G F:1 G:1 A:1 F:1'),
          ('half','F Bb Dm C F Bb Dm C',
           'f f g f | d:1 c:1 G:1 A:1 d f | e d e:4 | A c F F:1 G:1 | '
           'A:4 G G | F G c:4 | A c F:1 G:1 A | G G D E'),
          ('hold','F','F:8'))

    study('sau-tat-ca',72,
          ('half','C Em F G C Am F G',
           'B c G:4 | E E G d:1 c:1 | G:1 c:1 d e c | G:1 c:1 d:1 c:1 e:1 d:1 d | '
           'B c G:4 | E E G d:1 c:1 | G:1 c:1 d c e | d:1 d:1 c A c'),
          ('half','C F Em G C',
           'G:1 e:1 d:1 d:1 e f | g:4 g g | g f:1 f:1 e e | G:1 g:1 f:1 f:1 e:1 f:1 g:1 d:1 | c:8'))

    study('trong-com',88,
          ('half','C G C F G C G C',
           'G G c c | d c G:4 | G:1 F:1 G c G | c:1 c:1 c G G:1 F:1 | '
           'G:4 c c | G:4 G:1 F:1 G | c c d:1 c:1 d | e:4 c c'),
          ('half','G C F C C G F C',
           'd c d e | e e G A | G:4 A:1 G:1 A:1 G:1 | A c c:1 c:1 A | '
           'G A c G | G G c:4 | c:1 c:1 G A G | A c:6'))

    # Level 3. Repeated keys, syncopation, and a steady quarter-note bass.
    study('em-gai-mua',74,
          ('pulse','F G Em Am F G E Am',
           'C:1 E:1 G:1 c:1 B E:1 c:1 | B:1 E:1 D:1 E:1 B B | C:1 E:1 G:1 A:1 G C | '
           'A:1 G:1 D G E | C:1 E:1 G:1 c:1 B E:1 c:1 | B:1 E:1 D:1 E:1 B B | '
           'B:1 c:1 B:1 A:1 A A | A G#:1 A:1 B:4'),
          ('rise','F G Em Am F G C2 G',
           'A:1 B:1 c A:1 B:1 c | B:1 c:1 e f d:1 d:1 | B:1 c:1 d B:1 c:1 d | '
           'B:1 d:1 B G e:1 e:1 | A:1 c:1 d e c | A:1 d:1 B:1 c:1 d:1 B:1 G:1 c:1 | '
           'c:1 c:1 E F c | c:1 c:1 d c:1 B:1 c:1 d:1'),
          ('end','C','E+G+c:8'))

    study('hon-ca-yeu',72,
          ('rise','C G Am Em F C2 Dm2 G',
           'E:1 E:1 D G:4 | D:1 E:1 D E:4 | D:1 E:1 D A:4 | E:1 E:1 D C:4 | '
           'F F F:4 | E:1 E:1 D C E | D:6 - | -:4 D:1 E:1 D'),
          ('pulse','C G Am Em F C2 G',
           'G:4 D:1 E:1 D | E:4 D:1 E:1 D | A:3 A:1 G G | E:4 D:1 C:1 - | '
           'F:1 E:1 F E C | G3:1 G:1 F F E:1 D:1 | C D C B3'),
          ('end','C','C+E+G:8'))

    study('bong-bong-bang-bang',106,
          ('pulse','C G Am F C G Am F',
           'G:1 c:1 e d:1 c:1 d | c:1 B:1 c:1 B:1 c:1 d:1 e | G:1 c:1 e d:1 c:1 d | '
           'c:1 B:1 c:1 B:1 c:1 d:1 e | c:1 e:1 g f e | e d:3 c:1 d:1 e:1 | '
           'e d c:1 c:1 G | c:1 c:1 G c:1 c:1 c'),
          ('rise','C G Am F C G F C',
           'g:1 g:1 g:1 g:1 g d:1 d:1 | d:1 d:1 c:1 A:1 c:1 A:1 G:1 c:1 | '
           'g:1 g:1 g:1 g:1 g d:1 d:1 | e:1 d:1 d:1 c:1 e:1 d:1 c:1 c:1 | '
           'g:1 g:1 g:1 g:1 g d:1 d:1 | d:1 d:1 c:1 A:1 c:1 A:1 G:1 c:1 | '
           'g:1 g:1 g:1 g:1 g d:1 d:1 | e:1 d:1 d:1 c:1 e:1 d:1 c:1 c:1'),
          ('end','C','E+G+c:8'))

    study('cat-doi-noi-sau',96,
          ('pulse','Dm2 Bb F C2 Dm2 Bb F C2',
           'A G A D | A:1 A:1 A:1 A:1 A:1 G:1 A:1 D:1 | A:1 c:1 A G:1 A:1 E | '
           'E:1 E:1 E E:1 D:1 E:1 C:1 | A G A D | A:1 A:1 A:1 A:1 A:1 G:1 A:1 D:1 | '
           'A:1 c:1 A G:1 A:1 E | E:1 E:1 E:1 E:1 E:1 E:1 F:1 G:1'),
          ('offbeat','Dm2 Bb F C2 Dm2 Bb F C2',
           'c c c d | d:1 d:1 d:1 A:1 A:1 G:1 A:1 D:1 | d:1 c:1 A c A | '
           'A G A c:1 B:1 | c c c d | d:1 d:1 d:1 A:1 A:1 G:1 A:1 D:1 | '
           'd:1 c:1 A c A | A G A E'),
          ('end','Dm2','D+F+A:8'))

    # Level 4. More independence, broken chords and changes in register.
    study('chac-ai-do-se-ve',76,
          ('rise','C2 G Am Em F G C2 G',
           'E:1 D:1 E G:4 | E:1 D:1 E G:4 | A A A A | G F G:4 | '
           'E:1 G:1 A:1 A:1 A B | B:1 A:1 B:1 B:1 c c | A:1 B:1 c c c | c B A G'),
          ('wave','C2 G Am Em F G C2 G',
           'E:1 D:1 E E+G:4 | E:1 D:1 E D+G:4 | A A A A | G F E+G:4 | '
           'E:1 G:1 A:1 A:1 A B | B:1 A:1 B:1 B:1 d c | A:1 B:1 c c c | c c d d'),
          ('end','C','E+G+c:8'))

    study('tai-sinh',84,
          ('rise','Gm Dm2 Eb F Gm Dm2 Eb F',
           'G:1 G:1 G G A:1 F:1 | D:4 C D:1 F:1 | G:1 G:1 G G A | G F:6 | '
           'G:1 G:1 G G A:1 F:1 | D:4 C D:1 F:1 | G:1 G:1 G G A | F:1 D:1 G:6'),
          ('wave','Gm Dm2 Eb F Gm Dm2 Eb F',
           'Bb:1 c:1 d g g | g G:6 | d:1 d:1 c f f | f f:6 | '
           'Bb:1 c:1 d g f | g f:3 d:1 c:1 d:1 | Bb:1 c:1 d g g | g g:6'),
          ('jump','Gm Dm2 Eb F',
           'd:1 d:1 c a a | a a:6 | bb:1 a:1 g f g | f d f:4'),
          ('end','Gm','Bb+d+g:8'))

    study('bac-bling',96,
          ('offbeat','Dm2 C2 Bb C2 Dm2 C2 Bb Dm2',
           'd:1 c:1 d f d:1 d:1 | c:1 d:1 c:1 D:1 d:1 c:1 f:1 d:1 | c:1 d:1 f g f:1 d:1 | '
           'd:1 c:1 d:1 D:1 f:1 f:1 c:1 f:s d:s | f d:1 d:1 c d:1 D:1 | f:1 d:1 d:1 d:1 c:1 c:1 d:1 D:1 | '
           'f:1 d:1 d:1 d:1 c:1 c:1 d:1 D:1 | D:1 f:1 d:1 d:1 c:s c:s f:1 c:1 d:s d:s'),
          ('wave','Dm2 C2 Bb C2 Dm2 C2 Bb Dm2',
           'A+d:1 c:1 d A+f d:1 d:1 | c:1 d:1 c:1 D:1 d:1 c:1 f:1 d:1 | c:1 d:1 f Bb+g f:1 d:1 | '
           'd:1 c:1 d:1 D:1 f:1 f:1 c:1 f:s d:s | A+f d:1 d:1 c d:1 D:1 | f:1 d:1 d:1 d:1 c:1 c:1 d:1 D:1 | '
           'f:1 d:1 d:1 d:1 c:1 c:1 d:1 D:1 | D:1 f:1 d:1 d:1 c:s c:s f:1 c:1 d:s d:s'),
          ('end','Dm2','F+A+d:8'))

    # Level 5. Alternating textures and short runs in sixteenths.
    study('mot-vong-viet-nam',86,
          ('wave','Am Em F C2 Am Em F G',
           'E:1 G:1 A:1 G:1 A c:1 d:1 | B B:1 c:1 B:1 A:1 G:1 E:1 | '
           'E:1 G:1 A:1 G:1 A c:1 d:1 | c:1 d:1 e d:1 e:1 g:1 e:1 | '
           'E:1 G:1 A:1 G:1 A c:1 d:1 | B B:1 c:1 B:1 A:1 G:1 E:1 | '
           'E:1 G:1 A:1 G:1 A c:1 d:1 | G E A:4'),
          ('jump','F G Am Em F G Am Em',
           'A:1 B:1 c:1 c:1 c A:1 d:1 | c:1 d:1 B+e d:1 e:1 g:1 e:1 | '
           'e:1 g:1 a:1 a:1 a c:1 b:1 | e:1 g:1 a g:1 e:1 d:1 e:1 | '
           'A:1 B:1 c:1 c:1 c d:1 d:1 | c:1 d:1 B+e d:1 e:1 g:1 e:1 | '
           'c+e e+a d+g c+e | e:1 a:1 g e g:1 a:1'),
          ('run','F G Am Em F G',
           'c+e e+a d+g c+e | c+e e+a d+g c+e | e:1 a:1 g e d:1 e:1 | '
           'e a a e:1 b:1 | g+c6 e+b g+c6:4 | e:1 a:1 g e g:1 a:1'),
          ('end','Am','c+e+a:8'))

    study('see-tinh',112,
          ('offbeat','Gm C2 F Dm2 Gm C2 F Dm2',
           'c:1 Bb:1 A:1 Bb:1 c:1 Bb:1 A:1 Bb:1 | A G:4 - | c:1 Bb:1 A:1 Bb:1 c:1 Bb:1 A:1 Bb:1 | A F:4 - | '
           'c:1 Bb:1 A:1 Bb:1 c:1 Bb:1 A:1 Bb:1 | A G F:1 F:1 F:1 c:1 | F:1 F:1 D A F:1 F:1 | F:1 D:1 A F:1 F:1 F:1 D:1'),
          ('jump','Gm C2 F Dm2 Gm C2 F Dm2',
           'G:1 A:1 G:1 F:1 G:1 F:1 D | D:1 G:1 A:1 G:1 F C | C:1 C:1 D:1 F:1 G:1 A:1 G:1 F:1 | '
           'C:1 C:1 D F G:1 G:1 | G:1 A:1 G:1 F:1 G:1 F:1 D | D:1 G:1 A:1 G:1 F D:1 C:1 | '
           'C:1 C:1 D:1 F:1 G:1 A:1 G:1 F:1 | C:1 C:1 D:1 F:1 G:1 G:1 F'),
          ('wave','Gm C2 F Dm2 Gm C2 F C2',
           'c:1 A:1 c:1 A:1 c:1 A:1 G:s F:s D:s C:s | c:1 A:1 c:1 A:1 c:1 A:1 G | '
           'c:1 A:1 c:1 A:1 c:1 A:1 G:s F:s D:s C:s | c:1 A:1 c:1 A:1 c:1 A:1 F | '
           'd:1 f:1 d:1 c:1 d:1 c:1 A | A:1 d:1 f:1 d:1 c G | G:1 G:1 A:1 c:1 d:1 f:1 d:1 c:1 | G:1 G:1 A c d:1 d:1'),
          ('end','F','F+A+c:8'))

    study('lac-troi',82,
          ('wave','Am Em F G Am Em F G',
           'E:1 G:1 A A A | G A D:1 E:1 - | d:1 e:1 g e d | d:1 e:1 B G E | '
           'A:1 A:1 G A d:s e:s d:1 | g:1 f:s g:s e:1 d:1 d:1 c:1 d:1 B:1 | '
           'G:1 E:1 E G G | c B A:1 G:1 A'),
          ('jump','Am G F Em Am G F E',
           'd:1 e:1 g a g | e:s d:s e d:s c:s d:4 | c+e B+d A+c B+d | E:1 G:1 A:3 A:3 | '
           'e:1 e:1 d:1 d:1 c d | B:4 c B | A:4 E+A:4 | E+G#+B:4 -:4'),
          ('run','Am G F Em Am G F E',
           'B+d c+e d+g c+e | e+a:4 e:1 e:1 e:1 d:1 | d:1 e:1 e:4 - | d:1 e:1 a g g | '
           'c+e:1 c+e:1 e d d | d:1 d:1 c d c | d e A:4 | d:1 c:1 d e G#'),
          ('end','Am','A+c+e:8'))

    # Moon songs and folk melodies. Both Moon Boy studies share the key
    # and the pickup, so the player's right-hand positions carry over.
    moon_a = ['c:3 d:1 F:3 c:1', 'A A:1 G:1 A:3 c:1', 'F D:1 F:1 C:3 F:1']
    moon_b = ['c:3 c:1 c:1 d:1 F:1 G:1', 'c:6 c:1 d:1',
              'f:3 f:1 f:1 g:1 c:1 d:1', 'f:6 f:1 d:1']
    song('thang-cuoi',68,(4,4),
         ['f:1 d:1'] + moon_a + ['D:1 F:1 G F F:1 G:1'] + moon_b +
         moon_a + ['D:1 F:1 G F:4'],
         ['-'] + [bass(k,'half') for k in 'F Am Dm F C Gm C F F Am Dm'.split()]
         + ['F2:8'],pickup=2)

    # Keep the left hand below middle C, including under the low C in bar 3.
    moon_turn = 'D:1 F:1 G:s A:s G:1'
    moon_phrase = moon_a + [moon_turn+' F F:1 G:1'] + moon_b + moon_a
    moon_flow = [bass(k,'wave') for k in 'F Am Dm2 F C2 Gm C2 F F Am Dm2'.split()]
    moon_variation = ['A+c:3 d:1 F:3 c:1', 'F+A A:1 G:1 F+A:3 c:1', moon_a[2],
                      moon_turn+' F F:1 G:1', 'G+c:3 c:1 c:1 d:1 F:1 G:1',
                      'G+c:6 c:1 d:1','A+f:3 f:1 f:1 g:1 c:1 d:1','A+f:6 f:1 d:1']
    song('thang-cuoi-rai',75,(4,4),
         ['f:1 d:1']+moon_phrase+[moon_turn+' F f:1 d:1']+moon_variation+moon_a+
         [moon_turn+' C+F:4'],
         ['-']+moon_flow+[bass('F','wave')]+
         [bass(k,'rise') for k in 'F Am Dm2 F C Gm C F'.split()]+moon_flow[-3:]+
         ['F2:1 C3:1 F3:1 A3:1 F2+C3:4'],pickup=2)

    # Beo dat may troi. The opening beat is an anacrusis. The easy version
    # moves A major up to C, simplifying the melismas without adding beats.
    song('beo-dat-may-troi',56,(2,4),
         ['c','c g:1 f:1','g a:1 g:1','g e','e d:1 g:1','c e:1 c:1','G:4',
          'g:1 c6:1 e:1 f:1','g e','e d:1 g:1','c e:1 c:1','G:4',
          'A:1 d:1 d:1 f:1','e:3 d:1','e e:1 d:1','c:1 d:1 e:1 g:1',
          'c:1 G c:1','G:1 d:1 e:1 d:1','c:4'],
         ['-']+[k+':4' for k in 'C3 G2 A2 F3 C3 G2 C3 G2 A2 F3 G2 D3 C3 A2 G2 F3 G2 C3'.split()],
         pickup=2)

    # Grace attacks are played quietly on the beat. The next principal
    # and the continuing left-hand pulse stay aligned with the 2/4 bars.
    ornate = ['A e:1 d:0.25 c#:0.25 d:s',
              'd:0.25 e:1.75 e:0.25 f#:0.75 e:1',
              'e B:0.25 c#:1.75', 'B:0.25 c#:1.75 c#:s B:s c#:s e:s',
              'B:0.25 A:1.75 A:s c#:s B:s A:s','E:4',
              'd:0.25 e:0.75 a:1 d:0.25 c#:0.75 d:1',
              'd:0.25 e:1.75 B:0.25 c#:1.75','B:0.25 c#:1.75 c#:s B:s c#:s e:s',
              'B:0.25 A:1.75 A:s c#:s B:s A:s','F#:0.25 E:3.75',
              'A:0.25 F#:0.75 B:1 B:1 c#:s d:s','B:0.25 c#:2.75 B:1',
              'B:0.25 c#:1.75 c#:1 B:1','B:0.25 A:1.25 B:s c#:s B:s c#:s e:s',
              'B:0.25 A:0.75 F#:0.25 E:1.75 A:1','E:1 B:1 A:0.25 B:0.75 c#:s B:s','A:4']
    flowing = ['A2:1 E3:1 A3:1 E3:1','E2:1 B2:1 E3:1 B2:1','F#2:1 C#3:1 F#3:1 A3:1',
               'D3:1 A3:1 D:1 A3:1','A2:1 E3:1 A3:1 E3:1','E2 B2+E3',
               'A2:1 E3:1 A3:1 C#:1','E2:1 B2:1 E3:1 G#3:1','F#2:1 C#3:1 F#3:1 A3:1',
               'D3:1 A3:1 D:1 A3:1','E2 B2+E3','B2:1 F#3:1 B3:1 D:1',
               'A2:1 E3:1 A3:1 E3:1','A2:1 E3:1 C#3:1 G#3:1','F#2:1 C#3:1 E2:1 B2:1',
               'D3:1 A3:1 A2:1 E3:1','B2:1 F#3:1 E2:1 B2:1','A2+E3:4']
    song('beo-dat-may-troi-luyen',52,(2,4),['A']+ornate,['-']+flowing,pickup=2)

    study('chiec-den-ong-sao',92,
          ('hold','C G C G C G C C',
           'G E G c | c:1 d:1 e:1 d:1 c G | c A c G | A:1 G:1 E G D | '
           'G E G c | c:1 d:1 e:1 d:1 c d | e d c G | E:1 A:1 G c c'),
          ('hold','C C G C C F G C',
           'c e e:4 | c:1 c:1 c e e | d:1 e:1 d c d | e d c G | '
           'E G G:4 | G:1 G:1 E A A | e d c G | E:1 G:1 d c c'))

    study('di-cay',84,
          ('half','C G C G C C G C',
           'c G:6 | G:1 A:1 G A c | c G:6 | G:1 A:1 G A c | '
           'c c G G | c:1 d:1 e e:1 d:1 c | c:1 d:1 c d:1 B:1 B:1 c:1 | d B B c'),
          ('half','C C Am C G C G C',
           'e d c:4 | e d e g | e:1 g:1 e d c | e:1 g:1 e d c | '
           'd c c d | c d d g | e d d c | A:1 G:1 c:6'))

    study('ly-cay-da',86,
          ('rise','C G C G C G C G',
           'c d d:4 | c d e:4 | d c d e | e:1 d:1 c d c:1 c:1 | '
           'd c d e | e:1 d:1 c d c:1 c:1 | d:1 c:1 d e g | e:1 d:1 c d c'),
          ('pulse','C G C F F C G C',
           'c e d:4 | c:1 e:1 d c G:1 G:1 | c c G G | c G c A | '
           'G F F:4 | A:1 G:1 A:1 c:1 c:1 A:1 G:1 A:1 | G G A:1 G:1 A:1 c:1 | d:1 c:1 A:1 G:1 A G'))

    study('co-la',72,
          ('rise','F C2 F Dm2 F C2 F C2',
           'c G G c | G c:1 d:1 c:4 | G:1 c:1 c A:1 G:1 A | A:1 G:1 F F:4 | '
           'C C G:1 c:1 A | A:1 G:1 A:1 G:1 A:1 c:1 F | F G:1 c:1 A:1 G:1 A | G:1 c:1 F:6'),
          ('pulse','C F C2 F C2 F',
           'G F F G:1 A:1 | G F G:4 | C F:1 G:1 A G:1 c:1 | A:1 G:1 F:6 | '
           'C F:1 G:1 A G:1 c:1 | A:1 G:1 F:6'))
