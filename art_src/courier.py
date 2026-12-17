"""The Courier (starter class). Ported shape-for-shape from
reference/courier.html: sealed helmet with one glowing porthole, tall
lopsided mail pack with flag and beacon, parcel-cannon arm, road-sign
shoulder guard, torn twin-tail cloak and a pigeon on the shoulder.
"""
import math

from kit import Model

PI = math.pi


def build():
    m = Model("courier", scale=0.75, kind="player")
    body = m.group("body")

    for side, s in (("L", -1), ("R", 1)):
        hip = body.joint("hip_" + side, (s * 0.17, 1.15, 0))
        hip.tube(0.14, 0.09, 0.55, "dark", (0, -0.27, 0))
        hip.ball(0.11, "brass", (0, -0.56, 0.03))
        hip.tube(0.11, 0.16, 0.48, "bone", (0, -0.82, 0), segs=6)
        hip.box(0.3, 0.14, 0.48, "dark", (0, -1.08, 0.08))

    body.tube(0.21, 0.26, 0.26, "dark", (0, 1.18, 0))
    body.tube(0.36, 0.22, 0.6, "coat", (0, 1.55, 0), segs=6)
    body.box(0.09, 0.68, 0.05, "brass", (0, 1.54, 0.285), rot=(0.2, 0, 0.65))
    for x in (-0.2, 0.22):
        body.box(0.17, 0.2, 0.12, "bone", (x, 1.19, 0.22))
    body.tube(0.24, 0.47, 0.3, "cloak", (0, 1.86, 0), segs=7)

    # Tall, lopsided mail pack.
    pack = body.joint("pack", (0.04, 1.72, -0.45), (0, 0, -0.09))
    pack.box(0.62, 0.8, 0.34, "metal", (0, 0, 0))
    pack.box(0.7, 0.13, 0.42, "brass", (0, 0.4, 0))
    pack.box(0.46, 0.26, 0.3, "bone", (-0.05, 0.6, 0), rot=(0, 0.3, 0))
    pack.box(0.3, 0.2, 0.24, "cloak", (0.05, 0.83, 0), rot=(0, -0.25, 0))
    pack.tube(0.12, 0.12, 0.82, "moss", (0, -0.45, -0.04), segs=6, rot=(0, 0, PI / 2))
    pack.box(0.1, 0.06, 0.06, "brass", (0.37, 0.36, -0.1))
    pack.tube(0.015, 0.015, 0.9, "dark", (0.41, 0.8, -0.1))
    pack.ball(0.06, "glow", (0.41, 1.27, -0.1), glow=True)
    flag = pack.joint("flag", (0.41, 1.08, -0.1))
    flag.box(0.24, 0.15, 0.02, "cloak", (-0.14, 0, 0))
    for x in (-0.18, 0.18):
        pack.box(0.07, 0.07, 0.03, "glow", (x, -0.2, -0.18), glow=True)

    # Sealed helmet with one porthole lens (the one glowing feature).
    head = body.joint("head", (0, 2.18, 0.03))
    head.ball(0.31, "bone", (0, 0, 0), detail=1, scale=(1, 0.95, 1.05))
    head.torus(0.15, 0.045, "brass", (0.04, 0, 0.315))
    head.disc(0.13, "glow", (0.04, 0, 0.33), glow=True)
    head.box(0.11, 0.19, 0.19, "dark", (-0.3, -0.02, 0))
    head.tube(0.02, 0.02, 0.3, "brass", (-0.31, 0.2, 0))
    head.box(0.05, 0.14, 0.42, "cloak", (0, 0.29, -0.04))

    # Left: slim arm and road-sign shoulder. Right: parcel cannon.
    for side, s in (("L", -1), ("R", 1)):
        arm = body.joint("arm_" + side, (s * 0.44, 1.8, 0), (0, 0, s * 0.16))
        arm.tube(0.11, 0.08, 0.42, "coat", (0, -0.22, 0))
        if s < 0:
            arm.tube(0.27, 0.27, 0.06, "brass", (-0.07, 0.03, 0), segs=7, rot=(0, 0, 1.15))
            arm.tube(0.09, 0.11, 0.34, "dark", (0, -0.57, 0))
            arm.ball(0.11, "bone", (0, -0.8, 0))
        else:
            arm.ball(0.17, "metal", (0, 0, 0))
            arm.tube(0.19, 0.23, 0.55, "metal", (0, -0.65, 0.05), segs=6)
            arm.tube(0.25, 0.25, 0.09, "brass", (0, -0.9, 0.05), segs=6)
            arm.tube(0.16, 0.16, 0.02, "glow", (0, -0.96, 0.05), segs=6, glow=True)
            arm.joint("Muzzle", (0, -1.0, 0.05))  # empty: shots and the flash start here
            arm.box(0.16, 0.3, 0.14, "cloak", (0.2, -0.58, 0.05))

    # Pigeon sidekick on the sign shoulder.
    bird = body.joint("pigeon", (-0.46, 2.17, 0))
    bird.ball(0.12, "bird", (0, 0, 0), scale=(0.9, 0.9, 1.3))
    bird.ball(0.07, "bird", (0, 0.13, 0.1))
    bird.tube(0, 0.03, 0.09, "brass", (0, 0.12, 0.2), segs=4, rot=(PI / 2, 0, 0))

    # Torn twin-tail cloak, baked in its resting pose.
    for s in (-1, 1):
        body.sheet(*_tail(s), "cloak", pos=(s * 0.19, 1.9, -0.62))
    return m


def _tail(s):
    points, quads = [], []
    cols, rows = 3, 5
    for r in range(rows):
        for c in range(cols):
            x, y = (c - 1) * 0.15, -r * 1.15 / 4
            d = -y / 1.15
            notch = 0.22 if r == rows - 1 and c == 1 else 0.0
            points.append((x * (1 - d * 0.35) + s * d * 0.18, y + notch, -d * 0.085))
    for r in range(rows - 1):
        for c in range(cols - 1):
            i = r * cols + c
            quads.append((i, i + 1, i + 1 + cols, i + cols))
    return points, quads
