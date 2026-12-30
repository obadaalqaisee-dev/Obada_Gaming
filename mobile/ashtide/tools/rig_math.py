"""Small pose toolkit used to author every ASHTIDE animation in code.

A pose stores, per bone, a rotation delta expressed in armature axes
(X = character left, -Y = forward, Z = up). Two-bone IK drives arms and legs.
"""
import math
import numpy as np


def rot(axis, deg):
    a = np.asarray(axis, float)
    a = a / np.linalg.norm(a)
    t = math.radians(deg)
    k = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + math.sin(t) * k + (1 - math.cos(t)) * (k @ k)


def euler(x=0.0, y=0.0, z=0.0):
    """x>0 pitches forward/down, y>0 leans to the character's left, z>0 turns left."""
    return rot((0, 0, 1), z) @ rot((0, 1, 0), y) @ rot((1, 0, 0), x)


def unit(v):
    v = np.asarray(v, float)
    return v / (np.linalg.norm(v) + 1e-9)


def frame(d, side):
    d = unit(d)
    s = unit(np.asarray(side, float) - d * np.dot(side, d))
    return np.stack([d, s, np.cross(d, s)], axis=1)


class Rig:
    def __init__(self, heads, tails, rests, parents, order):
        self.h, self.t, self.rest, self.parent, self.order = heads, tails, rests, parents, order

    def solve(self, pose):
        """Returns {bone: (global delta rotation, head position)}."""
        out = {}
        loc = pose.local
        for b in self.order:
            p = self.parent[b]
            if not p:
                out[b] = (loc.get(b, np.eye(3)), self.h[b] + pose.offset.get(b, np.zeros(3)))
                continue
            pd, ph = out[p]
            pos = ph + pd @ (self.h[b] - self.h[p] + pose.offset.get(b, np.zeros(3)))
            d = pd @ loc.get(b, np.eye(3))
            if b in pose.absolute:
                w = pose.absolute[b]
                d = w
            out[b] = (d, pos)
            if b in pose.ik:
                self._ik(pose, b, out)
        return out

    def _ik(self, pose, upper, out):
        lower, end, target, pole = pose.ik[upper]
        pos = out[upper][1]
        a = self.h[lower] - self.h[upper]
        c = self.h[end] - self.h[lower]
        la, lc = np.linalg.norm(a), np.linalg.norm(c)
        v = np.asarray(target, float) - pos
        dist = min(max(np.linalg.norm(v), abs(la - lc) + 1e-3), (la + lc) * 0.998)
        v = unit(v)
        ca = (la * la + dist * dist - lc * lc) / (2 * la * dist)
        ang = math.acos(max(-1, min(1, ca)))
        side = unit(np.asarray(pole, float) - v * np.dot(pole, v))
        du = v * math.cos(ang) + side * math.sin(ang)
        elbow = pos + du * la
        dl = unit(pos + v * dist - elbow)
        n = unit(np.cross(du, dl)) if np.linalg.norm(np.cross(du, dl)) > 1e-4 else unit(np.cross(v, side))
        rn = unit(np.cross(a, c))
        if np.dot(rn, pose.ik_rest_hint.get(upper, rn)) < 0:
            rn = -rn
        pose.absolute[lower] = frame(dl, n) @ frame(c, rn).T
        du_rot = frame(du, n) @ frame(a, rn).T
        out[upper] = (du_rot, pos)


class Pose:
    def __init__(self):
        self.local, self.absolute, self.offset, self.ik, self.ik_rest_hint = {}, {}, {}, {}, {}

    def r(self, bone, x=0.0, y=0.0, z=0.0):
        self.local[bone] = self.local.get(bone, np.eye(3)) @ euler(x, y, z)
        return self
