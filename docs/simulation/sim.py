"""Animated simulation of Thapar Auto's current matching process.

Decisions follow MatchingService / Auto.java exactly:
  * shared request -> pool into the FULLEST en-route auto with the same direction,
    enough free seats, canPickUp(pickup) and canServeDrop(drop);
  * otherwise dispatch the LONGEST-WAITING online idle auto (FIFO by queuedAt);
  * otherwise "No autos available right now".
  * Seats are released only by completeTrip(), never when a rider gets off.
  * Nothing calls Auto.moveTo(), so the server's currentStopOrder stays at the
    first pickup for the whole trip.
Physical movement is simulated separately so the gap between the server's view
and the real auto is visible. Frames are piped to ffmpeg as raw RGB.
"""
import math, subprocess, sys
from PIL import Image, ImageDraw, ImageFont, ImageEnhance

FPS = 30
W, H = 1920, 1080
MAPW = 1240
SEG_T = 2.6          # seconds per stop-to-stop segment
DWELL = 1.0          # seconds stopped when someone boards/alights
FFMPEG = sys.argv[1] if len(sys.argv) > 1 else 'ffmpeg'
OUT = sys.argv[2] if len(sys.argv) > 2 else 'sim.mp4'

RED = (225, 29, 42); DARK = (184, 20, 32); INK = (26, 26, 26); MUTED = (107, 114, 128)
GREEN = (22, 163, 74); AMBER = (217, 119, 6); BLUE = (37, 99, 235); WHITE = (255, 255, 255)
LINE = (229, 231, 235); SOFT = (255, 241, 242)
AUTO_COLORS = [RED, BLUE, (124, 58, 237)]

def font(size, bold=False):
    return ImageFont.truetype('/System/Library/Fonts/HelveticaNeue.ttc', size, index=1 if bold else 0)
F = {k: font(*v) for k, v in {
    'h1': (40, True), 'h2': (26, True), 'b': (22, True), 'r': (22, False), 's': (19, False),
    'sb': (19, True), 'xs': (16, False), 'cap': (30, True), 'capsub': (22, False), 'tag': (15, True)}.items()}

# ---------------------------------------------------------------- map ------
STOPS = [('Main Gate', 30.35120, 76.37130), ('Hostel A', 30.35270, 76.36910),
         ('Hostel B', 30.35400, 76.36680), ('Academic Block', 30.35530, 76.36500),
         ('Library', 30.35660, 76.36310), ('Sports Complex', 30.35770, 76.36080)]
Z, TX0, TY0 = map(int, open('map_origin.txt').read().split())
base = Image.open('map.png').convert('RGB')

def world(lat, lon):
    n = 2 ** Z
    x = (lon + 180) / 360 * n
    y = (1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * n
    return (x - TX0) * 256, (y - TY0) * 256

pts = [world(la, lo) for _, la, lo in STOPS]
xs, ys = [p[0] for p in pts], [p[1] for p in pts]
cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
span_w = (max(xs) - min(xs)) + 560
span_h = (max(ys) - min(ys)) + 420
scale = min(MAPW / span_w, H / span_h)
cw, ch = MAPW / scale, H / scale
left = max(0, min(base.width - cw, cx - cw / 2)); top = max(0, min(base.height - ch, cy - ch / 2 + 20))
crop = base.crop((int(left), int(top), int(left + cw), int(top + ch)))
crop = crop.resize((MAPW, H), Image.LANCZOS)
crop = Image.blend(crop, Image.new('RGB', crop.size, WHITE), 0.42)
ox, oy = int(left), int(top)
SP = [((x - ox) * scale, (y - oy) * scale) for x, y in pts]          # stop pixel positions, index 0..5
STAND = (SP[0][0] + 70, SP[0][1] + 95)

def pos_at(s):
    """Pixel position at float stop index s (0..5)."""
    s = max(0, min(5, s)); i = min(4, int(s)); f = s - i
    (x0, y0), (x1, y1) = SP[i], SP[i + 1]
    return x0 + (x1 - x0) * f, y0 + (y1 - y0) * f

# ---------------------------------------------------------- simulation -----
class Auto:
    def __init__(s, idx, name, cap, queued):
        s.idx, s.name, s.cap, s.queued = idx, name, cap, queued
        s.status = 'IDLE'; s.direction = None; s.seats = 0
        s.start = s.cur = s.end = None                    # server view (stop orders 1..6)
        s.x = -1.0                                        # physical: -1 = at stand, else float index 0..5
        s.target = None; s.dwell = 0; s.riders = []; s.returning = False
    def fwd(s): return s.direction == 'FORWARD'
    def has_not_passed(s, o):
        if s.cur is None: return False
        return o >= s.cur if s.fwd() else o <= s.cur
    def covers(s, o):
        if s.start is None: return False
        return s.start <= o <= s.end if s.fwd() else s.end <= o <= s.start
    def can_pick_up(s, o): return s.has_not_passed(o) and s.covers(o)
    def can_serve_drop(s, o):
        if s.covers(o): return True
        return o >= s.end if s.fwd() else o <= s.end
    def phys_passed(s, o):
        """Has the auto physically driven past stop order o in its trip direction?"""
        if s.x < 0 or s.status != 'ENROUTE' or s.deadhead: return False
        idx = o - 1
        return s.x > idx + 0.05 if s.fwd() else s.x < idx - 0.05

autos = [Auto(0, 'Auto 1 · Gurpreet', 4, 0), Auto(1, 'Auto 2 · Manpreet', 5, 1), Auto(2, 'Auto 3 · Balwinder', 4, 2)]
for a in autos: a.deadhead = False

class Rider:
    def __init__(r, name, p, d, seats):
        r.name, r.p, r.d, r.seats = name, p, d, seats
        r.state = 'new'; r.auto = None; r.note = ''

REQUESTS = [  # time, name, pickup order, drop order, seats
    (1.5, 'Aarav', 2, 5, 2), (5.0, 'Diya', 3, 4, 1), (8.0, 'Kabir', 5, 1, 1),
    (11.0, 'Rohan', 1, 6, 2), (12.6, 'Ananya', 3, 5, 1), (13.4, 'Neha', 3, 6, 2),
    (14.2, 'Ishaan', 5, 6, 1), (20.0, 'Meera', 1, 4, 1),
]
riders = []
log = []            # (time, text, color)
caption = None      # (time, title, sub, color)
T_END = 35.8
SPEED = 1.55
HOLD = 0.95
hold = 0.0
now = 0.0
pending = list(REQUESTS)

def say(title, sub, color=INK, logline=None):
    global caption, hold
    hold = HOLD
    caption = (now, title, sub, color)
    log.append((now, logline or title, color))

def book(r):
    direction = 'FORWARD' if r.d > r.p else 'BACKWARD'
    cands = [a for a in autos if a.status == 'ENROUTE' and a.direction == direction
             and a.cap - a.seats >= r.seats and a.can_pick_up(r.p) and a.can_serve_drop(r.d)]
    sname, dname = STOPS[r.p - 1][0], STOPS[r.d - 1][0]
    head = f'{r.name}: {sname} to {dname}, {r.seats} seat{"s" if r.seats > 1 else ""}'
    if cands:
        a = max(cands, key=lambda c: c.seats)
        if a.fwd(): a.start, a.end = min(a.start, r.p), max(a.end, r.d)
        else: a.start, a.end = max(a.start, r.p), min(a.end, r.d)
        a.seats += r.seats; r.auto = a; r.state = 'waiting'; a.riders.append(r)
        if a.phys_passed(r.p):
            r.state = 'missed'
            r.note = 'missed'
            say(head, f'Pooled into {a.name.split(" ·")[0]}, but it already drove past {sname}. '
                      f'The server never tracks position, so it still thinks the auto is at {STOPS[a.cur - 1][0]}.',
                AMBER, f'{r.name} pooled into {a.name.split(" ·")[0]}, but it already passed {sname}')
        else:
            say(head, f'Pooled into {a.name.split(" ·")[0]}: the fullest auto already heading that way '
                      f'({a.seats}/{a.cap} seats booked).', GREEN, f'{r.name} pooled into {a.name.split(" ·")[0]}')
        return
    idle = sorted([a for a in autos if a.status == 'IDLE' and a.cap >= r.seats], key=lambda c: c.queued)
    if idle:
        a = idle[0]
        a.status, a.direction = 'ENROUTE', direction
        a.start = a.cur = r.p; a.end = r.d; a.seats = r.seats
        a.riders = [r]; r.auto = a; r.state = 'waiting'
        a.deadhead = True; a.returning = False
        if a.x < 0: a.x = 0.0
        a.target = r.p - 1
        why = 'nothing heading that way has room' if any(o.status == 'ENROUTE' for o in autos) else 'no auto is on the road yet'
        say(head, f'Dispatched {a.name.split(" ·")[0]} from the idle queue (it has waited longest), because {why}.',
            BLUE, f'{r.name}: dispatched {a.name.split(" ·")[0]} from queue')
        return
    r.state = 'rejected'
    free = [f'{a.name.split(" ·")[0]} has {a.cap - a.seats} seat(s) unbooked' for a in autos if a.status == 'ENROUTE']
    phys = [a for a in autos if a.status == 'ENROUTE' and a.cap - sum(x.seats for x in a.riders if x.state == 'onboard') >= r.seats
            and a.direction == direction]
    extra = ''
    if phys:
        a = phys[0]
        onboard = sum(x.seats for x in a.riders if x.state == 'onboard')
        extra = (f' {a.name.split(" ·")[0]} has only {onboard} on board, but riders who got off still hold '
                 f'their seats until the trip ends.')
    say(head, 'No autos available right now.' + extra, RED, f'{r.name}: rejected, no auto available')

def step(dt):
    global now
    while pending and pending[0][0] <= now:
        t, name, p, d, s = pending.pop(0)
        r = Rider(name, p, d, s); riders.append(r); book(r)
    for a in autos:
        if a.dwell > 0:
            a.dwell -= dt; continue
        if a.returning:
            a.x -= dt / SEG_T
            if a.x <= 0: a.x = -1.0; a.returning = False
            continue
        if a.status != 'ENROUTE': continue
        if a.deadhead:
            tgt = a.target
            d = tgt - a.x
            if abs(d) <= dt / SEG_T:
                a.x = float(tgt); a.deadhead = False; a.nxt = None; arrive(a)
            else:
                a.x += math.copysign(dt / SEG_T, d)
            continue
        # serving: move one stop in trip direction toward the furthest needed stop
        step_dir = 1 if a.fwd() else -1
        if getattr(a, 'nxt', None) is None:
            a.nxt = int(round(a.x)) + step_dir
            if not 0 <= a.nxt <= 5:          # end of the line with nobody left: finish
                a.nxt = None; arrive(a); continue
        a.x += step_dir * dt / SEG_T
        if (a.fwd() and a.x >= a.nxt - 1e-9) or (not a.fwd() and a.x <= a.nxt + 1e-9):
            a.x = float(a.nxt); a.nxt = None; arrive(a)
    now += dt

def arrive(a):
    o = int(round(a.x)) + 1
    acted = False
    for r in a.riders:
        if r.state == 'onboard' and r.d == o:
            r.state = 'dropped'; acted = True
            log.append((now, f'{r.name} got off at {STOPS[o - 1][0]}', MUTED))
            still_running = [x for x in a.riders if x.state in ('waiting', 'onboard')]
            if still_running and a.seats > sum(x.seats for x in a.riders if x.state == 'onboard'):
                global caption, hold
                hold = HOLD
                caption = (now, f'{r.name} got off at {STOPS[o - 1][0]}',
                           f'Their seat is still counted as booked on {a.name.split(" ·")[0]} '
                           f'({a.seats}/{a.cap}) until the whole trip ends.', MUTED)
    for r in a.riders:
        if r.state == 'waiting' and r.p == o:
            r.state = 'onboard'; acted = True
            log.append((now, f'{r.name} boarded {a.name.split(" ·")[0]} at {STOPS[o - 1][0]}', INK))
    if acted: a.dwell = DWELL
    for r in a.riders:
        if r.state == 'waiting' and a.phys_passed(r.p):
            r.state = 'missed'
    if not [r for r in a.riders if r.state in ('waiting', 'onboard')]:
        # completeTrip(): seats reset, back of the idle queue
        a.status = 'IDLE'; a.seats = 0; a.direction = None; a.start = a.cur = a.end = None
        a.queued = now; a.riders = []; a.returning = a.x > 0
        log.append((now, f'{a.name.split(" ·")[0]} completed its trip, back of the queue', BLUE))

# ------------------------------------------------------------- drawing -----
def rr(d, box, r, fill=None, outline=None, width=1):
    d.rounded_rectangle(box, r, fill=fill, outline=outline, width=width)

def wrap(text, f, maxw, d):
    words, lines, cur = text.split(), [], ''
    for w in words:
        t = (cur + ' ' + w).strip()
        if d.textlength(t, font=f) <= maxw: cur = t
        else: lines.append(cur); cur = w
    if cur: lines.append(cur)
    return lines

def draw_frame():
    img = Image.new('RGB', (W, H), WHITE)
    img.paste(crop, (0, 0))
    d = ImageDraw.Draw(img)
    # route
    d.line([tuple(p) for p in SP], fill=(255, 255, 255), width=16, joint='curve')
    d.line([tuple(p) for p in SP], fill=RED, width=8, joint='curve')
    # stand
    sx, sy = STAND
    rr(d, (sx - 70, sy - 26, sx + 70, sy + 26), 10, fill=WHITE, outline=INK, width=2)
    d.text((sx, sy - 34), 'Auto stand', font=F['tag'], fill=INK, anchor='ms')
    # stops + waiting riders
    for i, ((x, y), (name, _, _)) in enumerate(zip(SP, STOPS)):
        d.ellipse((x - 11, y - 11, x + 11, y + 11), fill=WHITE, outline=INK, width=4)
        tw = d.textlength(f'{i + 1}  {name}', font=F['sb'])
        lx, ly = (x + 22, y - 46) if i % 2 == 0 else (x - tw - 40, y + 18)
        rr(d, (lx, ly, lx + tw + 18, ly + 32), 8, fill=WHITE, outline=LINE)
        d.text((lx + 9, ly + 6), f'{i + 1}  {name}', font=F['sb'], fill=INK)
        waiting = [r for r in riders if r.p == i + 1 and r.state in ('waiting', 'missed', 'rejected')]
        for k, r in enumerate(waiting):
            col = {'waiting': GREEN, 'missed': AMBER, 'rejected': RED}[r.state]
            px, py = x - 30 - k * 54, y - 40
            if i % 2 == 1: px, py = x + 30 + k * 54, y - 40
            d.ellipse((px - 15, py - 15, px + 15, py + 15), fill=col, outline=WHITE, width=3)
            d.text((px, py), r.name[0], font=F['b'], fill=WHITE, anchor='mm')
            d.text((px, py + 26), r.name if r.state == 'waiting' else
                   (r.name + (' (rejected)' if r.state == 'rejected' else ' (missed)')), font=F['tag'], fill=col, anchor='mm')
    # autos
    idle_slot = 0
    for a in autos:
        col = AUTO_COLORS[a.idx]
        if a.x < 0:
            ax, ay = sx - 42 + idle_slot * 42, sy; idle_slot += 1
        else:
            ax, ay = pos_at(a.x)
            ax += (a.idx - 1) * 8; ay += (a.idx - 1) * 8
        d.ellipse((ax - 22, ay - 22, ax + 22, ay + 22), fill=col, outline=WHITE, width=4)
        d.text((ax, ay), str(a.idx + 1), font=F['b'], fill=WHITE, anchor='mm')
        onboard = sum(r.seats for r in a.riders if r.state == 'onboard')
        if a.x >= 0:
            lbl = f'{onboard} on board · {a.seats}/{a.cap} booked' if a.status == 'ENROUTE' else 'returning'
            tw = d.textlength(lbl, font=F['tag'])
            rr(d, (ax - tw / 2 - 8, ay + 26, ax + tw / 2 + 8, ay + 48), 6, fill=WHITE, outline=col, width=2)
            d.text((ax, ay + 37), lbl, font=F['tag'], fill=INK, anchor='mm')
            if a.status == 'ENROUTE' and a.cur is not None and not a.deadhead:
                # server's belief: where it thinks the auto is
                bx, by = SP[a.cur - 1]
                if abs((a.cur - 1) - a.x) > 0.3:
                    d.ellipse((bx - 26, by - 26, bx + 26, by + 26), outline=col, width=3)
                    d.text((bx, by - 36), f'server thinks Auto {a.idx + 1} is here', font=F['tag'], fill=col, anchor='ms')
    d.text((14, H - 26), '© OpenStreetMap contributors', font=F['xs'], fill=MUTED)
    # caption
    if caption and now - caption[0] < 3.6:
        _, title, sub, colr = caption
        lines = wrap(sub, F['capsub'], MAPW - 120, d)
        h = 70 + 30 * len(lines)
        y0 = 24
        rr(d, (30, y0, MAPW - 30, y0 + h), 16, fill=WHITE, outline=colr, width=3)
        d.rectangle((30, y0 + 12, 38, y0 + h - 12), fill=colr)
        d.text((56, y0 + 16), title, font=F['cap'], fill=INK)
        for k, ln in enumerate(lines):
            d.text((56, y0 + 58 + 30 * k), ln, font=F['capsub'], fill=MUTED if colr == MUTED else INK)
    # panel
    px0 = MAPW
    d.rectangle((px0, 0, W, H), fill=(248, 248, 250))
    d.line((px0, 0, px0, H), fill=LINE, width=2)
    x = px0 + 36; y = 34
    d.text((x, y), 'Current matching', font=F['h1'], fill=INK); y += 52
    d.text((x, y), 'MatchingService, exactly as coded', font=F['r'], fill=MUTED); y += 46
    rules = [('1', 'Pool into the fullest en-route auto going the same way that has room'),
             ('2', 'Else dispatch the idle auto that has waited longest (FIFO queue)'),
             ('3', 'Seats are freed only when the whole trip completes'),
             ('!', 'Auto position is never updated after dispatch')]
    for n, t in rules:
        rr(d, (x, y, x + 30, y + 30), 8, fill=RED if n != '!' else AMBER)
        d.text((x + 15, y + 15), n, font=F['sb'], fill=WHITE, anchor='mm')
        for k, ln in enumerate(wrap(t, F['s'], 560, d)):
            d.text((x + 44, y + 4 + 24 * k), ln, font=F['s'], fill=INK)
        y += 26 + 24 * len(wrap(t, F['s'], 560, d))
    y += 14
    d.text((x, y), 'Autos', font=F['h2'], fill=INK); y += 40
    for a in autos:
        col = AUTO_COLORS[a.idx]
        rr(d, (x, y, W - 36, y + 74), 12, fill=WHITE, outline=LINE)
        d.ellipse((x + 14, y + 20, x + 48, y + 54), fill=col)
        d.text((x + 31, y + 37), str(a.idx + 1), font=F['sb'], fill=WHITE, anchor='mm')
        d.text((x + 62, y + 12), a.name, font=F['sb'], fill=INK)
        if a.status == 'IDLE':
            st = 'Idle · returning to stand' if a.x > 0 else 'Idle · in queue'
        else:
            st = f'On trip · {"outbound" if a.fwd() else "inbound"} · stops {a.start} to {a.end}'
        d.text((x + 62, y + 42), st, font=F['xs'], fill=MUTED)
        bx = W - 36 - 200
        for k in range(a.cap):
            onb = sum(r.seats for r in a.riders if r.state == 'onboard')
            fill = col if k < onb else ((252, 211, 214) if k < a.seats else (235, 235, 238))
            rr(d, (bx + k * 38, y + 22, bx + k * 38 + 30, y + 52), 6, fill=fill)
        y += 86
    lx = x
    for lab, colr in (('on board', RED), ('booked but empty', (252, 211, 214)), ('free', (235, 235, 238))):
        rr(d, (lx, y + 2, lx + 18, y + 20), 4, fill=colr)
        d.text((lx + 26, y + 1), lab, font=F['xs'], fill=MUTED)
        lx += 52 + d.textlength(lab, font=F['xs'])
    y += 40
    q = sorted([a for a in autos if a.status == 'IDLE'], key=lambda c: c.queued)
    d.text((x, y), 'Idle queue (longest wait first)', font=F['h2'], fill=INK); y += 40
    if q:
        qx = x
        for k, a in enumerate(q):
            rr(d, (qx, y, qx + 130, y + 40), 10, fill=WHITE, outline=AUTO_COLORS[a.idx], width=2)
            d.text((qx + 65, y + 20), f'{k + 1}. Auto {a.idx + 1}', font=F['sb'], fill=INK, anchor='mm')
            qx += 145
    else:
        d.text((x, y + 8), 'empty: every auto is on a trip', font=F['s'], fill=MUTED)
    y += 64
    d.text((x, y), 'Event log', font=F['h2'], fill=INK); y += 40
    for t, txt, colr in log[-7:]:
        d.text((x, y), f'{t:4.0f}s', font=F['xs'], fill=MUTED)
        d.text((x + 56, y), txt[:58], font=F['xs'], fill=colr if colr != MUTED else MUTED)
        y += 26
    d.text((W - 36, H - 30), f't = {now:4.1f} s', font=F['s'], fill=MUTED, anchor='rs')
    return img

def card(title, lines, sub=None):
    img = Image.new('RGB', (W, H), RED)
    d = ImageDraw.Draw(img)
    d.rectangle((0, 0, 24, H), fill=DARK)
    d.text((140, 300), title, font=font(84, True), fill=WHITE)
    y = 440
    for ln in lines:
        d.text((140, y), ln, font=font(38), fill=WHITE); y += 60
    if sub: d.text((140, H - 140), sub, font=font(26), fill=(255, 220, 224))
    return img

import os
if os.environ.get('DRY'):
    while now < T_END: step(1 / FPS)
    for t, txt, _ in log: print(f'{t:5.1f}  {txt}')
    if caption: pass
    sys.exit(0)
ff = subprocess.Popen([FFMPEG, '-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{W}x{H}',
                       '-r', str(FPS), '-i', '-', '-c:v', 'libx264', '-preset', 'medium', '-crf', '18',
                       '-pix_fmt', 'yuv420p', '-movflags', '+faststart', OUT], stdin=subprocess.PIPE)
def emit(img, n=1):
    b = img.tobytes()
    for _ in range(n): ff.stdin.write(b)

emit(card('Thapar Auto', ['How the current matching works,', 'simulated on the campus map'],
          'Rules taken from MatchingService.java and Auto.java'), int(FPS * 2.5))
dt = 1 / FPS
while now < T_END:
    hold = 0.0
    step(dt * SPEED)
    frame = draw_frame()
    emit(frame)
    if hold > 0:
        emit(frame, int(hold * FPS))
emit(card('What the simulation shows', [
    'Works:  pooling fills autos already heading the same way',
    'Works:  idle autos are dispatched fairly, in FIFO order',
    'Issue:  riders who got off still hold seats until the trip ends',
    'Issue:  the server never updates an auto\'s position, so it can',
    '             pool a student whose stop the auto has already passed'],
    'Next step: free seats on drop, track position, batch-match at rush hour'), int(FPS * 4.5))
ff.stdin.close(); ff.wait()
print('done', OUT, f'{4 + T_END + 7:.0f}s')
