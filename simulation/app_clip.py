"""30-second overview clip of Thapar Auto's app layout, built from real screenshots."""
import subprocess, sys, math
from PIL import Image, ImageDraw, ImageFont, ImageFilter

FFMPEG, OUT = sys.argv[1], sys.argv[2]
SHOTS = '/Users/tushitkumar/thapar-auto/docs/screenshots/'
W, H, FPS = 1920, 1080, 30
RED = (225, 29, 42); DARK = (184, 20, 32); INK = (26, 26, 26); MUTED = (107, 114, 128)
WHITE = (255, 255, 255); CANVAS = (246, 246, 248); PINK = (255, 204, 209)
def font(size, bold=False):
    return ImageFont.truetype('/System/Library/Fonts/HelveticaNeue.ttc', size, index=1 if bold else 0)

SCREENS = [  # file, step label, title, detail
    ('01-login', 'Sign in', 'One page for everyone', 'Students and Captains sign in here. Demo mode: tap any account.'),
    ('02-home', 'Home', 'Live campus map', 'Six stops on the loop, autos moving along the route, "Where to?" below.'),
    ('03-stop-picker', 'Choose stops', 'Pick pickup and drop', 'Search the campus stops and star favourites for one-tap booking.'),
    ('04-ride-options', 'Ride options', 'Shared or Private', 'Rs 10 a seat to share, Rs 40 for the whole auto. Fare and ETA up front.'),
    ('05-payment', 'Pay', 'Pay the driver by UPI', 'Driver, vehicle number and fare before you confirm.'),
    ('06-ride', 'Live ride', 'Your ride, live', 'Start OTP in big digits, driver card with number plate, call, share, SOS.'),
    ('07-captain', 'Captain', 'The Captain\'s dashboard', 'Online switch, today\'s earnings, riders on the trip, enter OTP to start.'),
    ('08-my-rides', 'History', 'My rides', 'Every trip with its status, ready to rate.'),
    ('09-receipt', 'Receipt', 'Receipts', 'Route, seats, fare and booking ID for every finished ride.'),
]
PH_W = 470
PH_H = round(PH_W * 1398 / 682)
PX, PY = 1250, (H - PH_H) // 2

def rounded(img, r):
    m = Image.new('L', img.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, img.size[0] - 1, img.size[1] - 1), r, fill=255)
    out = Image.new('RGBA', img.size); out.paste(img, (0, 0), m); return out

screens = [rounded(Image.open(SHOTS + f + '.jpg').convert('RGB').resize((PH_W, PH_H), Image.LANCZOS), 44) for f, *_ in SCREENS]

base = Image.new('RGB', (W, H), WHITE)
bd = ImageDraw.Draw(base)
bd.ellipse((1020, -120, 2240, 1100), fill=RED)              # big red disc behind the phone
# phone body + shadow
shadow = Image.new('RGBA', (W, H), (0, 0, 0, 0))
ImageDraw.Draw(shadow).rounded_rectangle((PX - 14, PY + 10, PX + PH_W + 14, PY + PH_H + 40), 64, fill=(0, 0, 0, 90))
base.paste(Image.alpha_composite(base.convert('RGBA'), shadow.filter(ImageFilter.GaussianBlur(28))).convert('RGB'))
bd = ImageDraw.Draw(base)
bd.rounded_rectangle((PX - 14, PY - 14, PX + PH_W + 14, PY + PH_H + 14), 58, fill=INK)
# route motif bottom-left
pts = [(120 + i * 150, 960 - i * 34) for i in range(6)]
bd.line(pts, fill=RED, width=8, joint='curve')
for x, y in pts: bd.ellipse((x - 13, y - 13, x + 13, y + 13), fill=WHITE, outline=RED, width=5)
bd.text((120, 110), 'THAPAR AUTO  ·  APP OVERVIEW', font=font(26, True), fill=RED)

SEG = 30 / len(SCREENS)          # ~3.33 s per screen
TR = 0.45                        # transition seconds

def ease(t): return 0.5 - 0.5 * math.cos(math.pi * max(0, min(1, t)))

def wrap(d, text, f, maxw):
    out, cur = [], ''
    for w in text.split():
        t = (cur + ' ' + w).strip()
        if d.textlength(t, font=f) <= maxw: cur = t
        else: out.append(cur); cur = w
    return out + ([cur] if cur else [])

ff = subprocess.Popen([FFMPEG, '-y', '-loglevel', 'error', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{W}x{H}',
                       '-r', str(FPS), '-i', '-', '-c:v', 'libx264', '-preset', 'medium', '-crf', '18',
                       '-pix_fmt', 'yuv420p', '-movflags', '+faststart', OUT], stdin=subprocess.PIPE)
N = int(30 * FPS)
F_TITLE, F_BODY, F_STEP = font(84, True), font(36), font(24, True)
for n in range(N):
    t = n / FPS
    i = min(len(SCREENS) - 1, int(t // SEG)); local = t - i * SEG
    frame = base.copy()
    # phone screen: slide in from the right during the first TR seconds
    k = ease(local / TR) if i > 0 else 1
    scr = Image.new('RGBA', (PH_W, PH_H), (0, 0, 0, 0))
    if i > 0 and k < 1:
        scr.paste(screens[i - 1], (int(-PH_W * k), 0), screens[i - 1])
        scr.paste(screens[i], (int(PH_W * (1 - k)), 0), screens[i])
    else:
        scr.paste(screens[i], (0, 0), screens[i])
    frame.paste(scr, (PX, PY), scr)
    d = ImageDraw.Draw(frame)
    # captions fade/slide in
    a = ease((local - 0.15) / 0.45)
    _, step, title, body = SCREENS[i]
    off = int((1 - a) * 30)
    def col(c):  # blend toward white for fade
        return tuple(int(255 + (v - 255) * a) for v in c)
    d.text((120, 300 + off), f'{i + 1:02d}  {step.upper()}', font=F_STEP, fill=col(RED))
    y = 350 + off
    for ln in wrap(d, title, F_TITLE, 900):
        d.text((120, y), ln, font=F_TITLE, fill=col(INK)); y += 96
    y += 20
    for ln in wrap(d, body, F_BODY, 820):
        d.text((120, y), ln, font=F_BODY, fill=col(MUTED)); y += 50
    # progress dots
    for k2 in range(len(SCREENS)):
        x = 120 + k2 * 34
        d.ellipse((x, 830, x + 16, 846), fill=RED if k2 <= i else (229, 231, 235))
    ff.stdin.write(frame.tobytes())
ff.stdin.close(); ff.wait()
print('done', OUT)
