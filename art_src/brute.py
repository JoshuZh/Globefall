"""The Brute: heavy enforcer. Original design in the approved style.
Hulking and hunched with a tiny welder-masked head (one glowing slit), a
huge bare fist on one side and an oversized oil-drum gauntlet on the other.
"""
from kit import Model


def build():
    m = Model("brute", scale=0.9, kind="enemy")
    body = m.group("body")

    for side, s in (("L", -1), ("R", 1)):
        hip = body.joint("hip_" + side, (s * 0.3, 0.95, 0))
        hip.tube(0.24, 0.2, 0.45, "dark", (0, -0.22, 0), segs=6)
        hip.tube(0.2, 0.24, 0.4, "olive", (0, -0.62, 0), segs=6)
        hip.box(0.42, 0.22, 0.6, "dark", (0, -0.88, 0.08))

    body.box(0.8, 0.3, 0.6, "dark", (0, 1.0, 0))
    body.taper(1.5, 0.9, 1.0, 0.62, "olive", (0, 1.6, 0.05), rot=(0.25, 0, 0))
    body.box(0.7, 0.5, 0.12, "steel", (0, 1.5, 0.38), rot=(0.25, 0, 0))
    body.box(0.75, 0.08, 0.5, "hazard", (0, 1.16, 0.05))
    for s in (-1, 1):
        body.tube(0.06, 0.06, 0.7, "metal", (s * 0.25, 2.05, -0.38), rot=(-0.3, 0, 0))
    body.box(0.6, 0.4, 0.3, "steel", (0, 1.8, -0.32), rot=(0.25, 0, 0))

    # Tiny head sunk between the shoulders: welder mask, one glowing slit.
    head = body.joint("head", (0, 2.08, 0.42))
    head.ball(0.2, "dark", (0, 0, 0), detail=1)
    head.box(0.3, 0.32, 0.1, "steel", (0, 0, 0.17))
    head.box(0.2, 0.04, 0.02, "alarm", (0, 0.03, 0.225), glow=True)

    for side, s in (("L", -1), ("R", 1)):
        arm = body.joint("arm_" + side, (s * 0.82, 1.95, 0.05), (0, 0, s * 0.25))
        arm.ball(0.3, "steel", (0, 0.05, 0), scale=(1.2, 0.7, 1.1))
        arm.tube(0.2, 0.17, 0.6, "olive", (0, -0.32, 0), segs=6)
        arm.tube(0.18, 0.22, 0.55, "dark", (0, -0.85, 0), segs=6)
        if s < 0:
            arm.ball(0.28, "dark", (0, -1.2, 0), scale=(1.1, 1, 1.1))
        else:
            # The oversized oil-drum gauntlet.
            arm.tube(0.38, 0.38, 0.75, "rust", (0, -1.3, 0), segs=8)
            for y in (-1.0, -1.6):
                arm.tube(0.4, 0.4, 0.06, "dark", (0, y, 0), segs=8)
            arm.tube(0.39, 0.39, 0.1, "hazard", (0, -1.3, 0), segs=8)
    return m
