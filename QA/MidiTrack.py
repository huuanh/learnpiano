"""Encode an SMF track from absolute ticks, including its trailing rests."""
from struct import pack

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
