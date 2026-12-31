"""Original ASHTIDE animation set. Every clip is authored here as parameter curves.

Lengths are fractions of body height, angles are degrees. Each clip is
(seconds, fn) where fn(phase 0..1) returns a Pose.
"""
import math
import numpy as np
from rig_math import Pose, euler, frame, rot, unit

V = lambda *a: np.array(a, float)
FING = ('index', 'middle', 'ring', 'pinky')


def smooth(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


def wave(p, k=1, ph=0.0):
    return math.sin(2 * math.pi * (p * k + ph))


def hand_axes(rig, s):
    f0 = unit(rig.h[f'middle_01_{s}'] - rig.h[f'hand_{s}'])
    across = rig.h[f'index_01_{s}'] - rig.h[f'pinky_01_{s}']
    n = unit(np.cross(f0, across))
    if n[2] > 0: n = -n            # palms face the ground in the rest pose
    return f0, n


def hand_delta(rig, s, fingers, palm):
    f0, n0 = hand_axes(rig, s)
    return frame(fingers, palm) @ frame(f0, n0).T


R_GRIP = dict(fingers=V(.12, -1, -.22), palm=V(1, .1, 0))
GRIP = V(.035, -.085, -.005)


def weapon_socket(rig):
    return hand_delta(rig, 'r', R_GRIP['fingers'], R_GRIP['palm']), GRIP


BASE = dict(px=0, py=0, pz=-.02, prx=0, pry=0, prz=0, sx=4, sy=0, sz=0, hx=0, hy=0, hz=0,
            lh=V(.16, -.02, .47), rh=V(-.16, -.02, .47), lp=V(.6, .8, -.2), rp=V(-.6, .8, -.2),
            lf=V(0, 0, 0), rf=V(0, 0, 0), lfp=0, rfp=0, lfz=8, rfz=-8, lc=22, rc=22, lsh=0, rsh=0,
            lk=V(.12, -1, 0), rk=V(-.12, -1, 0), lha=None, rha=None, trig=0)


def mix(a, b, t):
    out = {}
    for k in a:
        x, y = a[k], b[k]
        if x is None or y is None:
            out[k] = x if t < .5 else y
        elif isinstance(x, tuple):          # hand orientation = (fingers, palm)
            out[k] = (x[0] + (y[0] - x[0]) * t, x[1] + (y[1] - x[1]) * t)
        else:
            out[k] = x + (y - x) * t
    return out


def P(_from=None, **kw):
    d = dict(_from or BASE)
    d.update(kw)
    return d


def keys(ks, p):
    if p <= ks[0][0]: return dict(ks[0][1])
    for (t0, a), (t1, b) in zip(ks, ks[1:]):
        if p <= t1: return mix(a, b, smooth((p - t0) / (t1 - t0)))
    return dict(ks[-1][1])


def build(rig, H, d):
    o = Pose()
    o.offset['pelvis'] = V(d['px'], d['py'], d['pz']) * H
    o.r('pelvis', d['prx'], d['pry'], d['prz'])
    for b, k in (('spine_01', .3), ('spine_02', .35), ('spine_03', .35)):
        o.r(b, d['sx'] * k, d['sy'] * k, d['sz'] * k)
    o.r('neck_01', d['hx'] * .4, d['hy'] * .4, d['hz'] * .4)
    o.r('head', d['hx'] * .6, d['hy'] * .6, d['hz'] * .6)
    o.r('clavicle_l', 0, -d['lsh']); o.r('clavicle_r', 0, d['rsh'])
    for s, S in (('l', 1), ('r', -1)):
        o.ik[f'upperarm_{s}'] = (f'lowerarm_{s}', f'hand_{s}', d[f'{s}h'] * H, d[f'{s}p'])
        o.ik_rest_hint[f'upperarm_{s}'] = np.cross(rig.h[f'lowerarm_{s}'] - rig.h[f'upperarm_{s}'], V(0, -1, 0))
        foot = rig.h[f'foot_{s}'] + d[f'{s}f'] * H
        pitch = d[f'{s}fp']
        if pitch > 0: foot = foot + V(0, 0, math.sin(math.radians(pitch)) * .085 * H)
        o.ik[f'thigh_{s}'] = (f'calf_{s}', f'foot_{s}', foot, d[f'{s}k'])
        o.ik_rest_hint[f'thigh_{s}'] = V(1, 0, 0)
        o.absolute[f'foot_{s}'] = euler(z=d[f'{s}fz']) @ euler(x=pitch)
        if pitch > 0: o.r(f'ball_{s}', -pitch * .8)
        if d[f'{s}ha'] is not None: o.absolute[f'hand_{s}'] = hand_delta(rig, s, *d[f'{s}ha'])
        f0, n0 = hand_axes(rig, s)
        ax = np.cross(f0, n0)
        for i, f in enumerate(FING):
            c = d[f'{s}c'] * (1 + .08 * i)
            if s == 'r' and f == 'index' and d['trig']: c = d['trig']
            for j, k in ((1, .8), (2, 1.1), (3, .7)):
                o.local[f'{f}_0{j}_{s}'] = rot(ax, c * k)
        o.local[f'thumb_02_{s}'] = rot(ax, d[f'{s}c'] * .3)
        o.local[f'thumb_03_{s}'] = rot(ax, d[f'{s}c'] * .5)
    return o


def gait(p, L, lift, stance=.6, dirv=V(0, -1, 0), heel=16, toe=32):
    """Foot offset and pitch for one leg at phase p."""
    p %= 1.0
    if p < stance:
        t = p / stance
        off = dirv * L * (.5 - t)
        pitch = -heel * (1 - min(1, t * 5)) if t < .2 else toe * smooth((t - .62) / .38)
        return off, pitch
    t = (p - stance) / (1 - stance)
    off = dirv * L * (-.5 + smooth(t)) + V(0, 0, lift * math.sin(math.pi * t))
    return off, toe * (1 - smooth(t * 1.6)) - heel * smooth((t - .55) / .45)


def locomotion(rig, H, L, lift, dirv, lean, stance=.55, bob=.012, arms=True, drop=-.03, extra=None):
    fwd = -dirv[1]
    def fn(p):
        lo, lp = gait(p, L, lift, stance, dirv, 14 * max(0, fwd), 30 * abs(fwd) + 14)
        ro, rp = gait(p + .5, L, lift, stance, dirv, 14 * max(0, fwd), 30 * abs(fwd) + 14)
        tw = wave(p, 1, .25 + stance * .5 - .28)
        d = P(px=.008 * wave(p, 1), pz=drop + bob * wave(p, 2, .05), prz=-7 * tw * fwd, pry=2.5 * wave(p, 1),
              sx=lean, sz=12 * tw * fwd, hx=-lean * .7, hz=-5 * tw * fwd, lf=lo, rf=ro, lfp=lp, rfp=rp, lfz=5, rfz=-5)
        if arms:
            a = tw * .16 * fwd
            d.update(lh=V(.15, -.08 + a, .60 + abs(a) * .35), rh=V(-.15, -.08 - a, .60 + abs(a) * .35),
                     lp=V(.5, 1, -.5), rp=V(-.5, 1, -.5), lc=45, rc=45)
        if extra: extra(d, p)
        return build(rig, H, d)
    return fn


# ------------------------------------------------------------------ player
def make_player(rig, H):
    c = {}
    B = lambda ks: (lambda p: build(rig, H, keys(ks, p)))
    F, Bk, Lf, Rt = V(0, -1, 0), V(0, 1, 0), V(1, 0, 0), V(-1, 0, 0)
    stand = P(pz=-.028, sz=-6, lf=V(.02, -.07, 0), rf=V(-.03, .07, 0), lfz=5, rfz=-28, prz=-10)
    def idle(p):
        return build(rig, H, P(stand, pz=-.028 - .003 * wave(p), sx=5 + 1.2 * wave(p), hx=-2 - wave(p, 1, .1)))
    c['idle'] = (3.2, idle)
    # ground speed = stride / (stance * seconds) in body heights
    c['run_f'] = (.66, locomotion(rig, H, .62, .10, F, 11, .42, .016))
    c['sprint'] = (.56, locomotion(rig, H, .84, .15, F, 19, .36, .02))
    c['run_b'] = (.70, locomotion(rig, H, .50, .07, Bk, 3, .48, .012))
    c['run_l'] = (.66, locomotion(rig, H, .50, .07, Lf, 6, .46, .012))
    c['run_r'] = (.66, locomotion(rig, H, .50, .07, Rt, 6, .46, .012))

    grip = (R_GRIP['fingers'], R_GRIP['palm'])
    under = (V(-.75, -.62, .15), V(.05, -.1, 1))
    rifle = P(sx=7, sz=-24, hx=2, hz=20, hy=-5, rh=V(-.085, -.175, .755), lh=V(-.045, -.375, .755), rha=grip, lha=under,
              rp=V(-.9, .35, -.8), lp=V(.45, .1, -1), rc=52, lc=42, trig=24, rsh=6, lsh=4)
    pistol = P(sx=5, sz=-10, hx=1, hz=8, rh=V(-.035, -.33, .79), lh=V(.015, -.325, .765), rha=grip,
               lha=(V(-.55, -.85, -.1), V(-.9, .35, .15)), rp=V(-.7, .2, -.9), lp=V(.7, .2, -.9), rc=52, lc=48, trig=24)
    def sway(b):
        def fn(p):
            d = P(b); a = .003 * wave(p)
            d['rh'] = b['rh'] + V(0, 0, a); d['lh'] = b['lh'] + V(0, 0, a); d['sx'] = b['sx'] + .8 * wave(p)
            return build(rig, H, d)
        return fn
    c['aim_rifle'] = (3.2, sway(rifle)); c['aim_pistol'] = (3.2, sway(pistol))
    low = P(rifle, rh=V(-.10, -.13, .63), lh=V(.10, -.27, .60), sz=-10, hz=6, hy=0,
            rha=(V(.75, -.75, -.45), V(.55, .62, .2)), lha=(V(-.3, -.9, .1), V(-.4, .1, 1)))
    c['low_rifle'] = (3.2, sway(low))
    lowp = P(pistol, rh=V(-.05, -.22, .58), lh=V(.0, -.21, .565), rha=(V(.25, -.75, -.7), V(1, .2, .05)))
    c['low_pistol'] = (3.2, sway(lowp))

    kick = lambda b, y, z, s: P(b, rh=b['rh'] + V(0, y, z), lh=b['lh'] + V(0, y, z * 1.4), sx=b['sx'] - s, rsh=b['rsh'] + 3)
    c['fire_rifle'] = (.16, B([(0, rifle), (.18, kick(rifle, .016, .004, 1.5)), (1, rifle)]))
    c['fire_shotgun'] = (.75, B([(0, rifle), (.09, kick(rifle, .04, .022, 7)), (.30, rifle),
                                 (.48, P(rifle, lh=rifle['lh'] + V(0, .085, 0))), (.70, rifle), (1, rifle)]))
    pk = P(pistol, rh=pistol['rh'] + V(0, .02, .025), lh=pistol['lh'] + V(0, .02, .025), rha=(V(.1, -1, .15), V(1, .1, 0)))
    c['fire_pistol'] = (.22, B([(0, pistol), (.2, pk), (1, pistol)]))
    mag = lambda b, pos, **k: P(b, lh=pos, lha=(V(-.5, -.6, .4), V(-.4, .1, 1)), **k)
    rt = P(rifle, rha=(V(.15, -1, .1), V(1, .1, -.35)), hx=14, hz=14)
    c['reload_rifle'] = (1.9, B([(0, rifle), (.14, P(rt)), (.26, mag(rt, V(-.05, -.24, .69))), (.40, mag(rt, V(.10, -.06, .52))),
                                 (.56, mag(rt, V(-.02, -.22, .62))), (.64, mag(rt, V(-.05, -.24, .71))), (.72, mag(rt, V(.0, -.18, .78))),
                                 (.80, mag(rt, V(.0, -.10, .79))), (1, rifle)]))
    ps = P(pistol, rh=V(-.05, -.24, .75), rha=(V(.1, -1, .15), V(1, .15, -.4)), hx=12)
    c['reload_pistol'] = (1.35, B([(0, pistol), (.18, P(ps, lh=V(.0, -.25, .66), lha=None)), (.40, P(ps, lh=V(.12, -.03, .54), lha=None)),
                                   (.62, P(ps, lh=V(-.01, -.24, .68), lha=None)), (.76, P(ps, lh=V(.0, -.26, .78), lha=None)), (1, pistol)]))
    ins = [(0, rifle)]
    for i in range(3):
        ins += [(.16 + i * .24, mag(rt, V(.10, -.08, .56))), (.28 + i * .24, mag(rt, V(-.05, -.27, .715)))]
    c['reload_shotgun'] = (2.1, B(ins + [(.86, P(rt, lh=rifle['lh'] + V(0, .08, 0))), (.92, rt), (1, rifle)]))
    c['swap'] = (.5, B([(0, rifle), (.45, P(rifle, rh=V(-.17, .02, .55), lh=V(.12, -.12, .55), rha=(V(.1, -.4, -1), V(1, .1, 0)))), (1, rifle)]))

    c['hit'] = (.38, B([(0, stand), (.22, P(stand, sx=20, sy=7, sz=12, hx=14, pz=-.05, py=.02)), (1, stand)]))
    tuck = P(pz=-.24, sx=58, hx=30, lh=V(.14, -.22, .25), rh=V(-.14, -.22, .25), lc=60, rc=60)
    def dodge(p):
        # low combat slide-step: drop, drive forward, recover
        ks = [(0, stand), (.22, P(tuck, prx=18, lf=V(.02, -.26, 0), rf=V(-.03, .22, .01), rfp=48)),
              (.55, P(tuck, pz=-.27, prx=26, lf=V(.03, -.20, 0), rf=V(-.03, .26, .02), rfp=60)),
              (.80, P(tuck, pz=-.12, sx=24, prx=6, lf=V(.02, .10, .01), rf=V(-.03, -.14, 0), lfp=30)), (1, stand)]
        return build(rig, H, keys(ks, p))
    c['dodge'] = (.55, dodge)
    knees = P(pz=-.235, sx=24, hx=22, lf=V(.02, .20, .02), rf=V(-.02, .24, .02), lfp=78, rfp=78,
              lh=V(.10, -.10, .28), rh=V(-.12, -.06, .27), rp=V(-.6, .8, .2))
    prone = P(pz=-.475, py=-.18, prx=84, sx=2, hx=-12, hz=55, lf=V(.05, .28, .01), rf=V(-.06, .33, .01), lfp=82, rfp=82,
              lh=V(.24, -.62, .03), rh=V(-.20, -.30, .03), lp=V(1, .2, .2), rp=V(-1, .2, .2), lk=V(.5, -.3, -1), rk=V(-.5, -.3, -1))
    c['death'] = (1.7, B([(0, stand), (.16, P(stand, sx=-10, hx=-14, pz=-.05, lh=V(.2, -.15, .62), rh=V(-.2, -.05, .55))),
                          (.45, knees), (.60, P(knees, sx=34)), (.86, prone), (1, prone)]))
    # ---- story scene: two friends falling out
    talk = P(stand, sz=0, prz=0, rfz=-14, lf=V(.02, -.03, 0), rf=V(-.03, .04, 0), sx=3, lh=V(.16, -.04, .49), rh=V(-.16, -.05, .49))
    chop = P(talk, sx=9, hx=4, rh=V(-.13, -.30, .66), rp=V(-1, .5, -.6), rc=20, rha=(V(.1, -1, .25), V(.9, .1, .1)), px=.004)
    open_ = P(talk, sx=1, hx=-6, rh=V(-.24, -.20, .60), lh=V(.24, -.18, .59), rp=V(-1, .6, -.3), lp=V(1, .6, -.3), rc=12, lc=12, rha=(V(-.35, -.9, .1), V(.2, .1, 1)), lha=(V(.35, -.9, .1), V(-.2, .1, 1)), hz=5)
    c['argue'] = (3.4, B([(0, talk), (.12, chop), (.17, P(chop, rh=V(-.12, -.31, .58))), (.24, chop), (.29, P(chop, rh=V(-.12, -.31, .58), hx=8)), (.46, talk), (.62, open_), (.78, P(open_, sx=4, hz=-6)), (1, talk)]))
    c['listen'] = (3.4, lambda p: build(rig, H, P(talk, hx=3 + 3 * wave(p), hz=9 * wave(p, 1, .2), sx=4 + 1.5 * wave(p, 2), px=.006 * wave(p), rh=V(-.17, -.03, .47), lh=V(.17, -.03, .47), rc=58, lc=58)))
    wind = P(talk, sx=-6, py=.02, lh=V(.13, -.10, .70), rh=V(-.13, -.10, .70), lp=V(1, .6, -.5), rp=V(-1, .6, -.5), rf=V(-.03, .14, 0), rfp=18)
    push = P(talk, sx=17, py=-.06, pz=-.05, hx=-8, lh=V(.09, -.44, .74), rh=V(-.09, -.44, .74), lp=V(1, .3, -.5), rp=V(-1, .3, -.5), lc=8, rc=8, lha=(V(0, -.35, 1), V(0, -1, -.2)), rha=(V(0, -.35, 1), V(0, -1, -.2)), lf=V(.03, -.17, 0), rf=V(-.03, .16, 0), rfp=26)
    c['shove'] = (1.0, B([(0, talk), (.26, wind), (.42, push), (.56, push), (1, talk)]))
    c['reel'] = (1.3, B([(0, talk), (.14, P(talk, sx=-20, hx=16, py=.05, pz=-.05, lh=V(.30, -.24, .66), rh=V(-.31, -.20, .62), lp=V(1, .5, -.2), rp=V(-1, .5, -.2), rf=V(-.04, .20, .02))),
                         (.40, P(talk, sx=8, py=.10, pz=-.09, hx=6, lh=V(.27, -.16, .52), rh=V(-.26, -.12, .52), lf=V(.05, .06, 0), rf=V(-.05, .26, 0), rfp=16)), (1, P(talk, sx=9, hx=-4, rc=70, lc=70))]))
    c['walk'] = (1.08, locomotion(rig, H, .46, .05, F, 5, .60, .010, extra=lambda d, p: d.update(lh=V(.16, -.02 - .09 * wave(p, 1, .25), .48), rh=V(-.16, -.02 + .09 * wave(p, 1, .25), .48), hx=7)))
    c['cheer'] = (2.4, lambda p: build(rig, H, P(stand, sx=-3, hx=-8, rh=V(-.17, -.05, 1.12 + .015 * wave(p, 2)),
                                                 rp=V(-1, .2, -.3), rc=70, rha=(V(0, -.1, 1), V(.3, -1, 0)))))
    return c


# ------------------------------------------------------------------ the Ashen
def claw(**k):
    return P(lc=30, rc=34, **k)


def make_zombie(rig, H, hulk=False):
    c = {}
    B = lambda ks: (lambda p: build(rig, H, keys(ks, p)))
    F = V(0, -1, 0)
    w = 1.35 if hulk else 1.0
    hang = claw(sx=20, sy=5, hx=-16, hy=14, hz=6, pz=-.045, prz=6, lh=V(.17 * w, -.12, .43), rh=V(-.20 * w, -.03, .45),
                lp=V(.7, .9, .1), rp=V(-.8, .8, .1), lf=V(.03, -.05, 0), rf=V(-.02, .06, 0), rfz=-24, lsh=-5, rsh=7)
    def idle(p):
        return build(rig, H, P(hang, px=.014 * wave(p), sy=5 + 4 * wave(p, 1, .1), sx=20 + 3 * wave(p, 2), hy=14 + 7 * wave(p, 1, .3),
                               hz=6 + 9 * wave(p, 1, .55), lh=hang['lh'] + V(.01 * wave(p), .015 * wave(p, 1, .2), 0)))
    c['idle'] = (3.6, idle)

    def shamble(reach, L, drag, lean):
        def fn(p):
            lo, lp = gait(p, L, .035, .62, F, 6, 26)
            ro, rp = gait(p + .46, L * .8, .012, .66, F, 0, 40 * drag + 10)
            lurch = wave(p, 1, -.02)
            d = P(hang, px=.022 * wave(p, 1, .02), pz=-.05 + .012 * wave(p, 2, .1) - .010 * lurch, pry=5 * lurch, prz=-6 * wave(p, 1, .2),
                  sx=lean + 4 * wave(p, 2, .2), sy=-7 * lurch, sz=9 * wave(p, 1, .22), hy=13 + 6 * wave(p, 1, .4), hx=-lean * .8,
                  lf=lo + V(.01, 0, 0), rf=ro - V(.02, 0, 0), lfp=lp, rfp=rp, lfz=4, rfz=-30 * drag)
            if reach:
                a = .02 * wave(p, 1, .15)
                d.update(lh=V(.09, -.37 + a, .72 + a), rh=V(-.12, -.30 - a, .66 - a), lp=V(1, .3, -.5), rp=V(-1, .3, -.5), lsh=8, rsh=8)
            else:
                d.update(lh=hang['lh'] + V(0, .05 * wave(p, 1, .45), .01), rh=hang['rh'] + V(0, -.035 * wave(p, 1, .4), 0))
            return build(rig, H, d)
        return fn
    c['walk_a'] = (1.25, shamble(False, .40, 1.0, 20))
    c['walk_b'] = (1.15, shamble(True, .44, .5, 15))

    def run(p):
        lo, lp = gait(p, .72, .13, .40, F, 10, 40); ro, rp = gait(p + .5, .66, .10, .42, F, 6, 46)
        tw = wave(p, 1, .17)
        return build(rig, H, claw(pz=-.055 + .02 * wave(p, 2, .05), prz=-9 * tw, sx=33 + 4 * wave(p, 2), sz=14 * tw, sy=4 * wave(p),
                                  hx=-30, hy=8 * wave(p, 1, .3), hz=-6 * tw, lf=lo, rf=ro, lfp=lp, rfp=rp,
                                  lh=V(.13, -.36 + .07 * tw, .60 + .05 * wave(p, 1, .3)), rh=V(-.13, -.33 - .09 * tw, .56 - .06 * wave(p, 1, .3)),
                                  lp=V(1, .5, -.3), rp=V(-1, .5, -.3)))
    c['run'] = (.62, run)

    step = P(hang, lf=V(.02, -.12, 0), rf=V(-.02, .10, 0), rfp=12)
    c['attack_a'] = (1.0, B([(0, hang), (.32, P(step, sx=-4, sz=-28, hx=4, hz=20, rh=V(-.24, .03, .93), lh=V(.14, -.28, .62), rp=V(-1, .6, 0), rc=18)),
                             (.48, P(step, sx=34, sz=26, hx=-26, pz=-.09, rh=V(.06, -.40, .60), lh=V(.20, -.06, .52), rp=V(-1, .2, .1))),
                             (.62, P(step, sx=36, sz=32, hx=-24, pz=-.09, rh=V(.13, -.26, .42), lh=V(.22, -.02, .50))), (1, hang)]))
    c['attack_b'] = (1.1, B([(0, hang), (.30, P(step, sx=2, hx=-12, lh=V(.17, -.18, .84), rh=V(-.17, -.18, .84), lp=V(1, .4, -.4), rp=V(-1, .4, -.4))),
                             (.46, P(step, py=-.06, sx=30, hx=-34, pz=-.07, lh=V(.07, -.46, .72), rh=V(-.07, -.46, .72), lp=V(1, .3, -.3), rp=V(-1, .3, -.3), lc=50, rc=50)),
                             (.66, P(step, py=-.07, sx=38, hx=-8, pz=-.08, lh=V(.06, -.34, .66), rh=V(-.06, -.34, .66), lp=V(1, .4, -.2), rp=V(-1, .4, -.2), lc=55, rc=55)), (1, hang)]))
    c['hit_l'] = (.45, B([(0, hang), (.2, P(hang, sx=-8, sy=16, sz=32, hx=6, hy=22, py=.03, lh=V(.30, .02, .60), rh=V(-.22, -.20, .55))), (1, hang)]))
    c['hit_r'] = (.45, B([(0, hang), (.2, P(hang, sx=-8, sy=-16, sz=-32, hx=6, hy=-20, py=.03, rh=V(-.30, .02, .60), lh=V(.22, -.20, .55))), (1, hang)]))
    c['stagger'] = (1.1, B([(0, hang), (.14, P(hang, sx=-22, hx=-20, py=.05, pz=-.06, lh=V(.34, -.05, .78), rh=V(-.34, -.05, .74), rf=V(-.02, .16, 0), lp=V(1, .5, 0), rp=V(-1, .5, 0))),
                            (.45, P(hang, sx=12, py=.09, pz=-.10, lf=V(.03, .10, 0), rf=V(-.03, .20, 0), lh=V(.28, -.2, .55), rh=V(-.26, -.12, .52))), (1, P(hang))]))
    back = P(hang, pz=-.47, py=.30, prx=-86, sx=-2, hx=-6, hy=20, hz=30, lf=V(.05, -.10, .015), rf=V(-.05, .02, .015), lfp=-48, rfp=-20, lfz=25, rfz=-20,
             lk=V(.5, -.2, 1), rk=V(-.3, -.2, 1), lh=V(.33, .55, .03), rh=V(-.26, .33, .03), lp=V(1, 0, .4), rp=V(-1, 0, .4), lsh=0, rsh=0)
    c['death_back'] = (1.1, B([(0, hang), (.18, P(hang, sx=-26, hx=-30, py=.05, pz=-.06, lh=V(.30, -.18, .85), rh=V(-.30, -.10, .78), lp=V(1, .5, 0), rp=V(-1, .5, 0))),
                               (.42, P(hang, sx=-14, prx=-34, py=.17, pz=-.20, hx=-10, lf=V(.04, -.06, 0), rf=V(-.03, .10, 0), lh=V(.34, .0, .62), rh=V(-.32, .10, .55), lp=V(1, .4, .2), rp=V(-1, .4, .2))),
                               (.72, P(back, pz=-.455)), (.80, P(back, hx=10)), (1, back)]))
    fwd = P(hang, pz=-.475, py=-.16, prx=85, sx=2, sy=0, hx=-8, hy=0, hz=-50, lf=V(.05, .30, .01), rf=V(-.07, .34, .01), lfp=82, rfp=82, lfz=10, rfz=-14,
            lh=V(.20, -.56, .03), rh=V(-.26, -.20, .03), lp=V(1, .2, .3), rp=V(-1, .2, .3), lk=V(.4, -.3, -1), rk=V(-.4, -.3, -1), lsh=0, rsh=0)
    kn = P(hang, pz=-.24, sx=30, hx=20, lf=V(.02, .20, .02), rf=V(-.02, .24, .02), lfp=78, rfp=78, lh=V(.18, -.06, .24), rh=V(-.18, .02, .24))
    c['death_fwd'] = (1.35, B([(0, hang), (.12, P(hang, sx=-8, hx=-12)), (.42, kn), (.76, P(fwd, pz=-.46)), (1, fwd)]))
    push = P(fwd, pz=-.33, py=-.10, prx=58, sx=-8, hx=-34, hz=0, lh=V(.17, -.38, .03), rh=V(-.17, -.34, .03), lf=V(.03, .24, .02), rf=V(-.05, .10, .01))
    c['rise'] = (2.0, B([(0, P(fwd, pz=-.62, lf=fwd['lf'] - V(0, 0, .12), rf=fwd['rf'] - V(0, 0, .12), lh=V(.18, -.44, .10), rh=V(-.2, -.40, -.05))),
                         (.18, P(fwd, pz=-.54, lh=V(.18, -.46, .16), rh=V(-.2, -.42, .12), hx=-34, hz=10)), (.42, push),
                         (.66, P(hang, pz=-.25, py=-.02, sx=48, hx=-30, lf=V(.03, -.10, 0), rf=V(-.03, .20, .01), rfp=55, lh=V(.12, -.24, .20), rh=V(-.16, -.10, .22))),
                         (.86, P(hang, sx=34, hy=-10, pz=-.08)), (1, hang)]))
    c['roar'] = (1.7, B([(0, hang), (.22, P(hang, sx=30, hx=8)), (.40, P(hang, sx=-20, hx=-34, hy=0, lh=V(.34 * w, -.08, .62), rh=V(-.34 * w, -.08, .62), lp=V(1, .8, .1), rp=V(-1, .8, .1), lc=20, rc=20)),
                         (.76, P(hang, sx=-22, hx=-36, hy=6, lh=V(.35 * w, -.10, .60), rh=V(-.35 * w, -.10, .64), lp=V(1, .8, .1), rp=V(-1, .8, .1), lc=20, rc=20)), (1, hang)]))
    return c


def make_hulk(rig, H):
    c = make_zombie(rig, H, hulk=True)
    B = lambda ks: (lambda p: build(rig, H, keys(ks, p)))
    st = claw(sx=16, hx=-14, pz=-.05, lh=V(.24, -.10, .44), rh=V(-.25, -.08, .44), lp=V(.9, .8, .1), rp=V(-.9, .8, .1),
              lf=V(.05, -.06, 0), rf=V(-.05, .06, 0), lfz=16, rfz=-20)
    up = P(st, sx=-20, hx=-10, lh=V(.12, -.04, 1.06), rh=V(-.12, -.04, 1.06), lp=V(1, -.4, .3), rp=V(-1, -.4, .3), lc=70, rc=70, pz=-.03)
    dn = P(st, sx=62, hx=-30, pz=-.17, lh=V(.08, -.44, .16), rh=V(-.08, -.44, .16), lf=V(.07, -.16, 0), rf=V(-.06, .12, 0), rfp=20, lc=75, rc=75)
    c['slam'] = (1.6, B([(0, st), (.36, up), (.46, up), (.56, dn), (.74, P(dn, sx=58)), (1, st)]))
    return c


def make_spitter(rig, H):
    c = make_zombie(rig, H)
    B = lambda ks: (lambda p: build(rig, H, keys(ks, p)))
    st = claw(sx=14, hx=-10, pz=-.04, lh=V(.19, -.06, .46), rh=V(-.20, -.04, .46), lp=V(.8, .8, .1), rp=V(-.8, .8, .1), lf=V(.03, -.08, 0), rf=V(-.03, .08, 0), rfz=-20)
    draw = P(st, sx=-24, hx=-32, pz=-.05, py=.03, lh=V(.30, .06, .56), rh=V(-.30, .06, .56), lp=V(1, .7, 0), rp=V(-1, .7, 0), lc=60, rc=60)
    out = P(st, sx=40, hx=-30, pz=-.09, py=-.05, lh=V(.26, .12, .52), rh=V(-.26, .12, .52), lp=V(1, .7, .2), rp=V(-1, .7, .2), lf=V(.03, -.16, 0))
    c['spit'] = (1.5, B([(0, st), (.22, P(draw, sx=-12)), (.52, draw), (.60, draw), (.68, out), (.80, P(out, sx=34)), (1, st)]))
    return c
