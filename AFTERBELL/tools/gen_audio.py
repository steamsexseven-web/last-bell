"""Procedural sound synthesis for AFTERBELL (original, license-free).
Generates 16-bit mono WAV files with several variations per sound to avoid repetition."""
import numpy as np, wave, os
SR = 22050
ROOT = os.path.join(os.path.dirname(__file__), '..', 'audio')
rng = np.random.default_rng(7)

def write(path, x):
    x = np.asarray(x, dtype=float)
    m = np.max(np.abs(x)) + 1e-9
    x = x / m * 0.89
    p = os.path.join(ROOT, path); os.makedirs(os.path.dirname(p), exist_ok=True)
    with wave.open(p, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())

def t(d): return np.arange(int(SR * d)) / SR
def env(n, a, d):
    e = np.ones(n); na = max(1, int(a * SR)); e[:na] = np.linspace(0, 1, na)
    tt = np.arange(n - na) / SR; e[na:] = np.exp(-tt / d); return e
def lp(x, a):
    y = np.zeros_like(x); s = 0.0
    for i, v in enumerate(x): s += a * (v - s); y[i] = s
    return y
def bp(x, lo, hi): return lp(x, hi) - lp(x, lo)
def noise(d): return rng.standard_normal(int(SR * d))
def loopify(x, fade=0.5):
    n = int(fade * SR); x = x.copy(); x[:n] = x[:n] * np.linspace(0, 1, n) + x[-n:] * np.linspace(1, 0, n); return x[:-n]

def footsteps():
    surf = {'tile': (0.35, 0.9, 0.05), 'wood': (0.12, 0.45, 0.07), 'linoleum': (0.2, 0.6, 0.045),
            'concrete': (0.25, 0.8, 0.06), 'gym': (0.1, 0.5, 0.09)}
    for name, (lo, hi, dec) in surf.items():
        for v in range(4):
            d = 0.28; n = int(SR * d)
            heel = bp(noise(d), lo * rng.uniform(.9, 1.1), hi) * env(n, 0.002, dec)
            thump = np.sin(2 * np.pi * rng.uniform(70, 110) * t(d)) * env(n, 0.001, 0.03) * 0.8
            toe = np.zeros(n); off = int(SR * rng.uniform(0.05, 0.08))
            toe[off:] = bp(noise(d), lo, hi)[:n - off] * env(n - off, 0.002, dec * 0.6) * 0.5
            write(f'footsteps/{name}_{v}.wav', heel + thump + toe)

def doors():
    for v in range(3):
        d = 1.1; n = int(SR * d); tt = t(d)
        f = 180 + 90 * np.sin(2 * np.pi * rng.uniform(1.5, 3) * tt) + rng.uniform(-30, 30)
        creak = np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * (np.random.default_rng(v).random(n) > 0.3)
        creak = bp(creak.astype(float), 0.05, 0.5) * env(n, 0.15, 0.5) * 0.6
        latch = bp(noise(d), 0.4, 0.95) * env(n, 0.001, 0.02)
        write(f'doors/door_open_{v}.wav', creak + latch)
        d2 = 0.7; n2 = int(SR * d2)
        slam = lp(noise(d2), 0.08) * env(n2, 0.001, 0.12) * 3 + np.sin(2 * np.pi * 60 * t(d2)) * env(n2, 0.001, 0.15)
        write(f'doors/door_close_{v}.wav', slam + bp(noise(d2), 0.4, 0.9) * env(n2, 0.001, 0.015))
    d = 0.5; n = int(SR * d)
    write('doors/door_locked.wav', sum(np.roll(bp(noise(d), 0.5, 0.95) * env(n, 0.001, 0.015), int(SR * k * 0.07)) for k in range(3)))
    for name, f0 in (('locker_open', 900), ('locker_close', 500)):
        d = 0.6; n = int(SR * d); tt = t(d)
        ring = sum(np.sin(2 * np.pi * f0 * k * tt) / k for k in (1, 2.7, 4.1)) * env(n, 0.001, 0.12)
        write(f'interactions/{name}.wav', ring * 0.6 + lp(noise(d), 0.2) * env(n, 0.001, 0.06) * 2)

def interactions():
    d = 0.08; write('interactions/switch.wav', bp(noise(d), 0.3, 0.9) * env(int(SR * d), 0.0005, 0.01))
    for v in range(4):
        d = 0.09; write(f'interactions/key_{v}.wav', bp(noise(d), 0.3 + 0.05 * v, 0.95) * env(int(SR * d), 0.0005, 0.012))
    d = 0.4; tt = t(d); write('interactions/beep_ok.wav', np.sign(np.sin(2 * np.pi * 1200 * tt)) * (tt < 0.12) + np.sign(np.sin(2 * np.pi * 1600 * tt)) * ((tt > 0.15) & (tt < 0.27)))
    d = 0.5; tt = t(d); write('interactions/beep_bad.wav', np.sign(np.sin(2 * np.pi * 220 * tt)) * env(int(SR * d), 0.005, 0.3))
    d = 3.0; tt = t(d); hum = (np.sin(2 * np.pi * 50 * tt) + 0.5 * np.sin(2 * np.pi * 100 * tt) + 0.25 * np.sin(2 * np.pi * 150 * tt)) * (1 + 0.1 * np.sin(2 * np.pi * 0.7 * tt))
    write('interactions/panel_hum.wav', hum + lp(noise(d), 0.3) * 0.15)
    d = 3.0; write('interactions/radio_static.wav', bp(noise(d), 0.1, 0.8) * (0.7 + 0.3 * np.sin(2 * np.pi * 3 * t(d))))
    d = 1.2; tt = t(d); write('interactions/power_on.wav', lp(noise(d), 0.05) * env(int(SR * d), 0.001, 0.2) * 3 + np.sin(2 * np.pi * (40 + 60 * tt) * tt) * env(int(SR * d), 0.05, 0.6))
    d = 0.6; tt = t(d); write('interactions/task_done.wav', sum(np.sin(2 * np.pi * f * tt) * ((tt > o) & (tt < o + 0.25)) * np.exp(-(tt - o) * 6) for f, o in ((523, 0), (659, 0.1), (784, 0.2))))
    d = 0.35; write('interactions/paper.wav', bp(noise(d), 0.2, 0.9) * env(int(SR * d), 0.02, 0.1) * (0.6 + 0.4 * np.sin(2 * np.pi * 30 * t(d))))

def environment():
    d = 20.0; tt = t(d)
    drone = sum(np.sin(2 * np.pi * f * tt + rng.uniform(0, 6)) * a for f, a in ((43.6, 1), (44.1, 0.8), (87.3, 0.25), (130.8, 0.1)))
    air = lp(noise(d), 0.01) * 6
    write('ambience/school_night.wav', loopify(drone * 0.5 + air))
    write('ambience/wind.wav', loopify(bp(noise(d), 0.005, 0.05) * (0.6 + 0.4 * np.sin(2 * np.pi * 0.08 * tt + np.sin(2 * np.pi * 0.21 * tt)))))
    rain = bp(noise(d), 0.2, 0.9) * 0.3; drops = (np.random.default_rng(3).random(len(tt)) > 0.9993).astype(float)
    write('ambience/rain.wav', loopify(rain + lp(drops, 0.3) * 8))
    d = 6.0; tt = t(d); write('ambience/electric_hum.wav', loopify(np.sin(2 * np.pi * 120 * tt) * 0.3 + bp(noise(d), 0.3, 0.6) * 0.05, 0.2))
    write('ambience/ventilation.wav', loopify(lp(noise(d), 0.03) * 3 + np.sin(2 * np.pi * 31 * tt) * 0.2, 0.3))
    for v in range(3):
        d = 1.5; n = int(SR * d); write(f'environment/distant_bang_{v}.wav', lp(noise(d), 0.02 + 0.01 * v) * env(n, 0.002, 0.25))
        d = 1.8; tt = t(d); f = rng.uniform(120, 220)
        cr = np.sign(np.sin(2 * np.pi * np.cumsum(f + 40 * np.sin(2 * np.pi * 2 * tt)) / SR)).astype(float)
        write(f'environment/creak_{v}.wav', bp(cr, 0.04, 0.3) * env(int(SR * d), 0.3, 0.6))
        d = 2.0; write(f'environment/distant_steps_{v}.wav', sum(np.roll(lp(noise(d), 0.05) * env(int(SR * d), 0.002, 0.05), int(SR * k * 0.55)) for k in range(3)))
    d = 0.6; write('environment/flicker.wav', bp(noise(d), 0.3, 0.7) * (np.random.default_rng(9).random(int(SR * d)) > 0.6))
    d = 2.6; tt = t(d)
    write('environment/announce_chime.wav', sum(np.sin(2 * np.pi * f * tt) * np.exp(-np.maximum(tt - o, 0) * 2.2) * (tt > o) for f, o in ((659, 0), (523, 0.6), (392, 1.2))))
    d = 8.0; tt = t(d); write('environment/alarm.wav', np.sign(np.sin(2 * np.pi * np.where((tt % 1) < 0.5, 660, 880) * tt)) * 0.5)

def ui_music():
    d = 0.06; write('UI/click.wav', bp(noise(d), 0.2, 0.7) * env(int(SR * d), 0.0005, 0.01) + np.sin(2 * np.pi * 900 * t(d)) * env(int(SR * d), 0.0005, 0.02))
    d = 0.05; write('UI/hover.wav', np.sin(2 * np.pi * 1400 * t(d)) * env(int(SR * d), 0.001, 0.01) * 0.4)
    d = 2.2; tt = t(d); write('music/stinger.wav', (np.sign(np.sin(2 * np.pi * 55 * tt)) + np.sign(np.sin(2 * np.pi * 58.3 * tt))) * env(int(SR * d), 0.02, 0.8) * 0.4 + sum(np.sin(2 * np.pi * f * tt) for f in (1244, 1318)) * env(int(SR * d), 0.3, 0.8) * 0.1)
    d = 1.0; tt = t(d); write('music/heartbeat.wav', sum(np.sin(2 * np.pi * 55 * tt) * np.exp(-np.maximum(tt - o, 0) * 25) * (tt > o) for o in (0, 0.22)))
    d = 1.5; tt = t(d); write('music/caught.wav', lp(noise(d), 0.2) * env(int(SR * d), 0.005, 0.3) * 2 + np.sin(2 * np.pi * (90 - 50 * tt) * tt) * env(int(SR * d), 0.01, 0.6))
    d = 24.0; tt = t(d)
    pad = sum(np.sin(2 * np.pi * f * tt) * (0.5 + 0.5 * np.sin(2 * np.pi * r * tt)) for f, r in ((110, 0.05), (130.8, 0.07), (164.8, 0.04), (55, 0.03)))
    write('music/menu_theme.wav', loopify(pad * 0.4 + lp(noise(d), 0.01) * 2, 1.0))

if __name__ == '__main__':
    footsteps(); doors(); interactions(); environment(); ui_music()
    print('ok')
