"""The Grunt: the regimes' basic enforcer. Original design in the Courier's
style. Stocky and hunched, gas-mask hood with one glowing red lens, crooked
officer cap, one huge armoured shoulder, radio pack, and an oversized
hazard-orange bollard club (its one big piece of gear).
"""
from kit import Model


def build():
    m = Model("grunt", scale=0.8, kind="enemy")
    body = m.group("body")

    for side, s in (("L", -1), ("R", 1)):
        hip = body.joint("hip_" + side, (s * 0.22, 1.02, 0))
        hip.tube(0.17, 0.13, 0.46, "olive", (0, -0.23, 0), segs=6)
        hip.box(0.2, 0.16, 0.12, "steel", (0, -0.46, 0.1))
        hip.tube(0.13, 0.15, 0.4, "olive", (0, -0.66, 0), segs=6)
        hip.box(0.32, 0.2, 0.5, "dark", (0, -0.94, 0.07))

    body.tube(0.3, 0.28, 0.25, "dark", (0, 1.07, 0), segs=6)
    body.box(0.66, 0.1, 0.5, "brass", (0, 1.14, 0))
    body.box(0.18, 0.2, 0.12, "olive", (-0.2, 1.08, 0.27))
    body.box(0.16, 0.16, 0.1, "dark", (0.24, 1.1, 0.26))
    body.taper(0.95, 0.62, 0.75, 0.55, "olive", (0, 1.55, 0.02), rot=(0.12, 0, 0))
    body.box(0.55, 0.4, 0.12, "steel", (0, 1.58, 0.27), rot=(0.12, 0, 0))
    body.tube(0.15, 0.18, 0.18, "dark", (0, 1.97, 0.07))

    # Radio pack with a tall antenna.
    body.box(0.45, 0.55, 0.25, "steel", (0.02, 1.6, -0.31))
    body.box(0.3, 0.12, 0.08, "dark", (0.02, 1.45, -0.45))
    body.tube(0.012, 0.012, 0.8, "dark", (0.16, 2.2, -0.35), segs=4)
    body.ball(0.045, "rust", (0.16, 2.6, -0.35))

    # Gas-mask hood: one glowing red lens, set off-centre.
    head = body.joint("head", (0, 2.16, 0.1))
    head.ball(0.3, "olive", (0, 0, 0), detail=1, scale=(1, 1.05, 1.05))
    head.taper(0.3, 0.4, 0.3, 0.6, "steel", (0, -0.1, 0.18))
    head.torus(0.1, 0.035, "brass", (0.08, 0.02, 0.33))
    head.disc(0.085, "alarm", (0.08, 0.02, 0.345), glow=True)
    head.tube(0.07, 0.07, 0.16, "dark", (-0.12, -0.2, 0.3), segs=6, rot=(1.2, 0, 0.3))
    head.tube(0.27, 0.3, 0.1, "dark", (0, 0.28, -0.01), segs=7, rot=(0, 0, 0.12))
    head.box(0.36, 0.03, 0.2, "dark", (0.03, 0.24, 0.24), rot=(-0.12, 0, 0.12))
    head.box(0.08, 0.08, 0.02, "brass", (0.03, 0.31, 0.29))

    for side, s in (("L", -1), ("R", 1)):
        arm = body.joint("arm_" + side, (s * 0.5, 1.8, 0.02), (0, 0, s * 0.1))
        arm.tube(0.13, 0.11, 0.45, "olive", (0, -0.25, 0), segs=6)
        arm.tube(0.11, 0.13, 0.4, "olive", (0, -0.62, 0), segs=6)
        arm.ball(0.13, "dark", (0, -0.88, 0))
        if s < 0:
            # Oversized armoured shoulder and the bollard club.
            arm.ball(0.27, "steel", (-0.04, 0.04, 0), scale=(1.25, 0.75, 1.1))
            arm.box(0.42, 0.06, 0.3, "hazard", (-0.05, 0.22, 0))
            club = arm.joint("club", (0, -0.88, 0), (-1.2, 0, 0))
            club.tube(0.05, 0.05, 0.36, "dark", (0, -0.05, 0), segs=5)
            club.tube(0.13, 0.19, 0.95, "hazard", (0, -0.7, 0), segs=6)
            for y in (-0.45, -0.85):
                club.tube(0.18, 0.18, 0.07, "dark", (0, y, 0), segs=6)
            club.tube(0.2, 0.2, 0.06, "steel", (0, -1.18, 0), segs=6)
        else:
            arm.box(0.27, 0.12, 0.27, "hazard", (0, -0.3, 0))
    return m
