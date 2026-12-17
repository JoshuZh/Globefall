"""The Shooter: ranged enforcer. Original design in the approved style.
Lanky, long coat, one-shoulder cape, tall hood with one glowing scope lens,
and an oversized long rifle with a drum magazine and flared muzzle.
"""
import math

from kit import Model

PI = math.pi


def build():
    m = Model("shooter", scale=0.8, kind="enemy")
    body = m.group("body")

    for side, s in (("L", -1), ("R", 1)):
        hip = body.joint("hip_" + side, (s * 0.15, 1.2, 0))
        hip.tube(0.11, 0.08, 0.6, "steel", (0, -0.3, 0))
        hip.ball(0.09, "dark", (0, -0.62, 0.02))
        hip.tube(0.08, 0.11, 0.5, "steel", (0, -0.9, 0))
        hip.box(0.22, 0.14, 0.42, "dark", (0, -1.15, 0.07))

    body.tube(0.2, 0.22, 0.2, "dark", (0, 1.25, 0), segs=6)
    body.tube(0.3, 0.42, 0.6, "rock", (0, 1.12, -0.02), segs=6)
    body.box(0.5, 0.08, 0.36, "brass", (0, 1.36, 0))
    body.taper(0.62, 0.42, 0.8, 0.6, "rock", (0, 1.72, 0))
    body.box(0.07, 0.75, 0.04, "brass", (0.02, 1.72, 0.17), rot=(0.1, 0, -0.6))
    body.tube(0.22, 0.3, 0.16, "hazard", (0, 2.1, 0), segs=6)
    body.box(0.3, 0.35, 0.18, "olive", (0, 1.76, -0.27))
    body.box(0.36, 0.75, 0.06, "banner", (-0.28, 1.72, -0.22), rot=(0.12, 0, 0.22))

    # Tall hood, visor plate and one glowing scope lens.
    head = body.joint("head", (0, 2.34, 0.02))
    head.ball(0.22, "dark", (0, 0, 0), detail=1, scale=(0.9, 1.25, 1))
    head.box(0.28, 0.12, 0.1, "steel", (0, 0.05, 0.17))
    head.torus(0.08, 0.03, "brass", (0.07, 0.05, 0.23))
    head.disc(0.065, "alarm", (0.07, 0.05, 0.245), glow=True)
    head.box(0.3, 0.05, 0.22, "dark", (0, 0.24, 0.08), rot=(-0.15, 0, 0))

    for side, s in (("L", -1), ("R", 1)):
        arm = body.joint("arm_" + side, (s * 0.34, 2.0, 0), (0, 0, s * 0.08))
        arm.tube(0.09, 0.07, 0.45, "rock", (0, -0.24, 0))
        arm.tube(0.07, 0.08, 0.4, "dark", (0, -0.6, 0))
        arm.ball(0.08, "dark", (0, -0.82, 0))
        if s > 0:
            # The oversized long rifle, held low and pointing forward.
            arm.box(0.1, 0.16, 0.4, "dark", (0, -0.82, -0.12))
            arm.box(0.12, 0.16, 0.55, "metal", (0, -0.8, 0.3))
            arm.tube(0.13, 0.13, 0.1, "brass", (0, -0.93, 0.25), segs=8, rot=(0, 0, PI / 2))
            arm.tube(0.035, 0.035, 0.9, "dark", (0, -0.79, 1.0), rot=(PI / 2, 0, 0))
            arm.tube(0.14, 0.05, 0.25, "hazard", (0, -0.79, 1.5), segs=6, rot=(PI / 2, 0, 0))
            arm.joint("Muzzle", (0, -0.79, 1.65))  # empty: shots start here
    return m
