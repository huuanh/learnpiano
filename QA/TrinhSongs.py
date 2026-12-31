"""Five through-played piano studies. Each level uses the same complete top line.

One line of music per bar, with an explicit harmony and a full count for
pickups. A..B are octave 4, a..b octave 5, comma lowers one octave. Durations
are in eighths, s = sixteenth, t = triplet eighth. ~ extends the previous
note across a barline, - is a rest. All repeats are unfolded for A–B practice.
"""
import csv
from dataclasses import dataclass
from pathlib import Path
import re
from struct import pack


@dataclass(frozen=True)
class Score:
    slug: str
    title: str
    beats: int
    tempos: tuple
    sections: tuple


def phrase(chords, music):
    bars = [bar.strip() for bar in music.split('|')]
    assert len(chords.split()) == len(bars), (chords, bars)
    return list(zip(chords.split(), bars))


def cat_bui():
    # A pair of verse endings, parallel major bridge, then both endings again.
    statement = phrase('Am Am Dm Am E7', """
        A2 e fs es | e3 Bs Bs | d1.5 ds At At ct | E2 -2 | B c E E
    """)
    first = statement + phrase('Dm E7 E7', 'D3 Ds Es | B2 A cs Bs | B3 As As')
    second = statement + phrase('Dm E7', 'D3 Gs Ds | E2 G Ds As')
    bridge = phrase('A E A7 D Bm E7 A F#m', """
        c#2 B c#s As | E3 c#s c#s | c#2 e es ds | d3 f# |
        f#2 e es Bs | B3 c#s c#s | c#2 B c#s As | A3 As As
    """)
    # D.S. returns to the downbeat after the pickup. Only the second
    # traversal takes the sustained Coda instead of another pickup.
    middle = (
        ('Khổ 2', second + phrase('Am', 'A3 c#s c#s')),
        ('Chuyển La trưởng', bridge),
        ('Khổ 3', first),
    )
    return Score('cat-bui', 'Cát bụi', 2, (44, 52, 60, 70, 80), (
        ('Khổ 1', phrase('Am', '-3 As As') + first),
        *middle,
        ('Khổ 4', second + phrase('Am', 'A2 - As As')),
        ('Lượt 2 · Khổ 1', first),
        *((f'Lượt 2 · {name}', bars) for name, bars in middle),
        ('Lượt 2 · Khổ 4', second),
        ('Coda', phrase('Am', 'A4')),
    ))


def diem_xua():
    # Transpose to A minor for the 61-key keyboard. The first and second
    # endings have different resolutions. The last stanza follows the bridge.
    entrance = phrase('E7', '-2 e fs es e2 ct At ct')
    verse = phrase('Am Am Dm Dm E7', """
        E8 | ~2 A cs es g2 gt at et | d8 |
        ~2 et ft et e2 ct At ct | E8
    """)
    answer = phrase('E7', '~2 Et G#t Bt c2 Bt G#t Bt')
    bridge = phrase('Am Dm Am E7', """
        ~2 et et et a2 at at at | f2 - a a2 at at at |
        e2 At ct et d2 dt ft at | g#3 e d c2 Bs As
    """)
    last = phrase('E7', 'B2 e fs es e2 ct At ct')
    return Score('diem-xua', 'Diễm xưa', 4, (40, 48, 54, 62, 70), (
        ('Khổ 1', entrance + verse + phrase('E7 Am', '~2 E G#s Bs c2 ct dt ct | B8')),
        ('Khổ 2', entrance + verse + answer + phrase('Am', 'A8')),
        ('Điệp khúc', bridge),
        ('Khổ 3', last + verse + answer + phrase('Am', 'A8')),
        # The alternate final stanza shares the previous cadence's last beat.
        ('Khổ 4 · Kết', phrase('Am', '~2 e fs es e2 ct At ct') + verse + answer + phrase('Am Am', 'A8 | ~2 -6')),
    ))


def mot_coi():
    # The held notes at the end of each two-bar pair continue under the
    # changing bass. Both stanzas are written out, including the return.
    # The additional final couplet reprises only lines 3 and 4.
    couplet = phrase('Em Em Am Am Am B7 Em Em', """
        ~ g g g | g g e A | A4 | ~4 | ~ A a g | g B g f# | e4 | ~4
    """)
    verse = phrase('Em Em Em Am Am Em Em', """
        g e c' b | b4 | ~4 | ~ a a a | a a e B | B4 | ~4
    """) + couplet
    middle = phrase('G G Bm Em Am Em Em G Em Am B7 Em', """
        ~2 d ds ds | g2 d ds Bs | B2 B Bs Bs | e2 B Bs As | A3 B | e4 |
        ~2 g gs gs | b2 g gs es | e2 f# f#s f#s | a2 f# f#s Bs | B3 g | e4
    """)
    pickup = phrase('Em', '~ b b b')
    return Score('mot-coi-di-ve', 'Một cõi đi về', 2, (44, 52, 62, 72, 82), (
        ('Lời 1 · Mở đầu', phrase('Em', '- b b b') + verse),
        ('Lời 1 · Đoạn giữa', middle),
        ('Lời 1 · Trở lại', pickup + verse),
        ('Lời 2 · Mở đầu', pickup + verse),
        ('Lời 2 · Đoạn giữa', middle),
        ('Lời 2 · Trở lại', pickup + verse),
        ('Hai câu kết', couplet + phrase('Em', '~4')),
    ))


def noi_vong():
    verse = phrase('Em C B7 Em Am D G Em Am D7 G C E7 Am B7 Em G B7 Am', """
        b2 a2 | g2 e1.5 ds | B2 g1.5 f#s | e3 e | e2 d1.5 es |
        a a - gs as | b2 g1.5 f#s | e4 | ~2 a2 | d'2 b2 | b3 g |
        g3 f# | e3 e | a2 g1.5 as | b b - gs f#s | e3 d |
        B3 B | f#3 f# | a3 gs es
    """)
    chorus = phrase('G Em C G', 'b a a gs f#s | e2 e g | g f# f# d | d2 B B')
    # Read the manuscript's closing repeat as one return to the start.
    # Share the turnaround bar between the held E and the next pickup.
    cadence = phrase('D Em', 'd d d d | e4')
    pickup = phrase('Em', '~2 e2')
    middle = (
        ('Điệp khúc 1', phrase('Em', '~2 e b') + chorus + phrase('Em', 'B2 e d#s es')),
        ('Điệp khúc 2', phrase('B7', 'f#2 e b') + chorus + phrase('B7 Em', 'B2 g1.5 f#s | e4')),
        ('Lời 2', pickup + verse),
    )
    return Score('noi-vong-tay-lon', 'Nối vòng tay lớn', 2, (52, 64, 78, 94, 112), (
        ('Lời 1', phrase('Em', '-2 e2') + verse + cadence),
        *middle,
        ('Nối sang lượt 2', cadence),
        ('Lượt 2 · Lời 1', pickup + verse + cadence),
        *((f'Lượt 2 · {name}', bars) for name, bars in middle),
        ('Câu kết', cadence + phrase('Em', '~4')),
    ))


def bien_nho():
    # Two pairs of verses surrounding the contrasting central section.
    a = phrase('Am Dm E7', 'A3 E A E E D | D3 D F A c B | B3 E G# B d c')
    b = phrase('Am A7 Dm', 'e3 d f e d B | B3 A c B A F | F3 A F E B B')
    c = phrase('Am Dm E7', 'A3 E A E E D | D3 D F A B E | E3 E G# B d c')
    d = phrase('Am A7 Dm', 'e3 d f e d B | B3 A c B A F | F3 A F A F E')
    lift = phrase('E7', 'B6 At et et')
    return Score('bien-nho', 'Biển nhớ', 4, (40, 46, 54, 60, 68), (
        ('Khổ 1', phrase('Am', '-5 E A A') + a + lift + b + phrase('E7', 'B4 E2 A A')),
        ('Khổ 2', c + lift + d + phrase('Am', 'A4 - A A A')),
        ('Đoạn giữa', phrase('Dm Dm E7 E7', 'D3 D F A B2 | E3 E B c d2 | G#3 B e2 e e | e6 Et At At')),
        ('Khổ 3', a + lift + b + phrase('E7', 'B6 Et At At')),
        ('Khổ cuối', c + lift + d + phrase('Am', 'A8')),
    ))


SCORES = (diem_xua(), cat_bui(), bien_nho(), mot_coi(), noi_vong())

# Beat grid matches BuildSongs.track and the application's 96-unit engraving grid.
QUARTER = 384
EIGHTH = QUARTER // 2
DURATIONS = {'': EIGHTH, 's': 96, 't': 128, '1.5': 288,
             **{str(n): n * EIGHTH for n in range(2, 9)}}
PITCH = dict(zip('CDEFGAB', (0, 2, 4, 5, 7, 9, 11)))
CHORD = {
    'Am': (45, 48, 52, 57), 'A': (45, 49, 52, 57), 'A7': (45, 49, 52, 55),
    'C': (48, 52, 55, 60), 'D': (38, 42, 45, 50), 'D7': (38, 42, 45, 48),
    'Dm': (38, 41, 45, 50), 'E': (40, 44, 47, 52), 'E7': (40, 44, 47, 50),
    'Em': (40, 43, 47, 52), 'G': (43, 47, 50, 55), 'F#m': (42, 45, 49, 54),
    'Bm': (47, 50, 54, 59), 'B7': (47, 51, 54, 57),
}


def melody(text):
    """Yield offset, length, pitch (or rest/tie) in ticks."""
    at = 0
    for symbol in text.split():
        match = re.fullmatch(r"([a-gA-G~-])(#?)([,']?)([st0-9.]*)", symbol)
        assert match, symbol
        name, sharp, octave, duration = match.groups()
        key = name
        if name not in '~-':
            key = 60 + PITCH[name.upper()] + int(bool(sharp))
            key += 12 * (int(name.islower()) + {"'": 1, '': 0, ',': -1}[octave])
        yield at, DURATIONS[duration], key
        at += DURATIONS[duration]


def bass_pattern(score, level, bar, variant, triplets, final):
    """Each tuple is a length in ticks and indices in the LH chord voicing."""
    length = score.beats * QUARTER
    if level == 1:
        return [(length, 0)]
    if final:
        return [(length, 0, 2)] if level >= 3 else [(length, 0)]
    if level == 2:
        return [(length//2, 0), (length//2, 2)]
    if level == 3:
        if score.beats == 2:
            return [(384, 0), (384, 1, 2)]
        return [(384, i) for i in (0, 2, 3, 2)]
    if score.slug == 'noi-vong-tay-lon':
        # March pulse, with a short off-beat answer on the second pass.
        if level == 4 or bar % 4 == 3:
            return [(192, 0), (192, 1, 2), (192, 2), (192, 1, 3)]
        return [(192, 0), (192, 1, 3), (96, 2), (96, 1), (192, 2, 3)]
    if score.slug == 'mot-coi-di-ve' and variant % 3 == 1:
        return [(384, 0), (192, 1, 2), (192, 2, 3)] if level == 4 else [
            (192, 0), (192, 1, 2), (192, 3), (192, 1, 2)]
    # Keep the bass in the same subdivision as each right-hand triplet.
    pattern = []
    turn = (bar + variant) % 2
    for beat in range(score.beats):
        i = beat % 2
        start, finish = ((0, 2), (3, 2))[i]
        if turn and i:
            start, finish = 1, 2
        if beat in triplets:
            if level == 4:
                pattern.append((384, start))
            else:
                pattern.extend((128, k) for k in ((0, 1, 2) if i == 0 else (3, 2, 1)))
        elif level == 5 and i:
            pattern.extend([(192, 1, 3), (192, 2)] if turn else [(192, 3), (192, 1, 2)])
        else:
            pattern.extend([(192, start), (192, finish)])
    return pattern


def harmonize(key, chord, level, offset, ticks):
    # Add inner voices only beneath a sustained or accented melody tone.
    if level < 4 or ticks < QUARTER or offset % QUARTER:
        return []
    if level == 4 and (ticks < 2 * QUARTER or offset != 0):
        return []
    colors = {n % 12 for n in chord}
    if key % 12 not in colors:
        return []
    floor = max(60, max(chord)+1, key-9)
    inner = [n for n in range(key-3, floor-1, -1) if n%12 in colors]
    return inner[:2 if level == 5 and ticks >= 2 * QUARTER else 1]


def make_tracks(score, level, track):
    length = score.beats * QUARTER
    chords, sections, right, left = [], [], [], []
    count = sum(len(bars) for _, bars in score.sections)
    lead = None
    for section, (name, bars) in enumerate(score.sections):
        sections.append(f'{len(chords)+1}:{name}')
        for i, (symbol, text) in enumerate(bars):
            index = len(chords)
            start = index * length
            final = index == count-1
            chords.append(symbol)
            chord = CHORD[symbol]
            notes = list(melody(text))
            assert notes[-1][0]+notes[-1][1] == length, (score.slug, index+1, text)
            accent = (0, 2, 5, 1)[section%4] - (5 if final else 0)
            for at, ticks, key in notes:
                if key == '~':
                    assert lead is not None and lead[1] == start+at
                    lead[1] += ticks
                elif key != '-':
                    velocity = 77 + accent + (6 if at == 0 else -4 if ticks < EIGHTH else 0)
                    lead = [start+at, start+at+ticks, key, velocity]
                    right.append(lead)
                    for inner in harmonize(key, chord, level, at, ticks):
                        right.append([start+at, start+at+ticks, inner, velocity-19])
            triplets = {at//QUARTER for at, ticks, _ in notes if ticks == 128}
            at = 0
            for ticks, *indices in bass_pattern(score, level, i, section, triplets, final):
                for k in indices:
                    velocity = 57 + accent + (4 if at == 0 else -5 if len(indices)>1 else -2)
                    left.append([start+at, start+at+ticks, chord[k], velocity])
                at += ticks
            assert at == length

    end = count * length
    bpm = score.tempos[level-1]
    control = track([(0, bytes([255, 88, 4, score.beats, 2, 24, 8])),
                     (0, b'\xff\x51\x03'+round(60000000/bpm).to_bytes(3, 'big'))], end)
    data = b'MThd'+pack('>IHHH', 6, 1, 3, QUARTER)+control
    held = {}
    for hand, part in enumerate((right, left)):
        events = [(0, bytes([192+hand, 0]))]
        for begin, stop, key, velocity in part:
            assert 36 <= key <= 96 and 0 <= begin < stop <= end
            assert held.get(key, 0) <= begin, (score.slug, level, key, begin)
            held[key] = stop
            events.append((begin, bytes([144+hand, key, velocity])))
            events.append((stop, bytes([128+hand, key, 0])))
        data += track(events, end)
    return data, ' '.join(chords), '|'.join(sections)


def build_trinh(out: Path, track):
    rows = []
    editions = {
        'cat-bui': 'https://vnguitar.net/attachments/55-cat-bui-jpg.16421/',
        'noi-vong-tay-lon': 'https://www.vietnam.vn/noi-vong-tay-lon-khuc-ca-doan-ket',
        'mot-coi-di-ve': 'https://vnguitar.net/attachments/mot-coi-di-ve-pdf.12259/',
        'diem-xua': 'https://www.tcs-home.org/songs/titles/diem-xua',
    }
    for score in SCORES:
        source = editions.get(score.slug, f'https://truongca.com/images/sheet/pdf/{score.slug.split("-")[0]}/{score.slug}-trinh-cong-son-truongca.com.pdf')
        for level, tempo in enumerate(score.tempos, 1):
            midi, chords, sections = make_tracks(score, level, track)
            slug = f'{score.slug}-piano-{level}'
            (out / f'trinh-{slug}.mid').write_bytes(midi)
            rows.append([slug, score.title, level, tempo, f'{score.beats}/4', chords, sections, source])
    with (out/'Trinh.tsv').open('w', encoding='utf-8', newline='') as file:
        writer = csv.writer(file, delimiter='\t', lineterminator='\n')
        writer.writerow('id title level bpm meter chords sections source'.split())
        writer.writerows(rows)
