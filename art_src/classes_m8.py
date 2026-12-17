"""M8 class models in the approved M2 style: chunky shapes, muted colours,
one oversized piece of gear and one glowing accent each. Same joints as
the Courier (body, hip_L/R, arm_L/R, head, Muzzle on arm_R) so RigAnim
and the shot code work unchanged.
"""
import math

from kit import Model

PI = math.pi


def _legs(body, trousers, boots, hip_y=1.15):
    for side, s in (("L", -1), ("R", 1)):
        hip = body.joint("hip_" + side, (s * 0.18, hip_y, 0))
        hip.tube(0.15, 0.1, 0.55, trousers, (0, -0.27, 0))
        hip.ball(0.11, trousers, (0, -0.56, 0.03))
        hip.tube(0.11, 0.15, 0.48, trousers, (0, -0.82, 0), segs=6)
        hip.box(0.3, 0.16, 0.5, boots, (0, -1.08, 0.08))


def boxer():
    """Street Boxer: hooded brawler with huge taped gloves (the gear) and a
    glowing mouthguard."""
    m = Model("boxer", scale=0.75, kind="player")
    body = m.group("body")
    _legs(body, "steel", "dark")
    body.tube(0.24, 0.28, 0.28, "dark", (0, 1.2, 0))
    body.tube(0.44, 0.28, 0.66, "rust", (0, 1.58, 0), segs=6)  # hoodie
    body.box(0.5, 0.12, 0.06, "bone", (0, 1.45, 0.3))  # pouch
    body.tube(0.3, 0.52, 0.3, "rust", (0, 1.92, 0), segs=7)  # broad shoulders
    body.box(0.7, 0.18, 0.08, "cream", (0, 1.22, 0.27))  # waistband
    head = body.joint("head", (0, 2.24, 0.03))
    head.ball(0.29, "bone", (0, 0, 0), detail=1)
    head.ball(0.34, "rust", (0, 0.04, -0.06), detail=1, scale=(1.05, 1.0, 1.0))  # hood
    head.box(0.36, 0.07, 0.06, "glow", (0, -0.1, 0.27), glow=True)  # mouthguard
    head.box(0.3, 0.06, 0.05, "dark", (0, 0.07, 0.29))  # brow tape
    for side, s in (("L", -1), ("R", 1)):
        arm = body.joint("arm_" + side, (s * 0.5, 1.86, 0), (0, 0, s * 0.18))
        arm.tube(0.13, 0.1, 0.42, "rust", (0, -0.22, 0))
        arm.tube(0.1, 0.11, 0.3, "bone", (0, -0.55, 0))
        arm.ball(0.3, "alarm" if s > 0 else "banner", (0, -0.86, 0.06), detail=1, scale=(1.0, 1.1, 1.15))
        arm.tube(0.17, 0.2, 0.16, "cream", (0, -0.62, 0.02), segs=8)  # wrist tape
        if s > 0:
            arm.joint("Muzzle", (0, -1.1, 0.1))
    return m


def medic():
    """Field Medic: slim, long coat, an oversized supply backpack with
    canisters (the gear) and a glowing teal plus. Dart gun on the right."""
    m = Model("medic", scale=0.75, kind="player")
    body = m.group("body")
    _legs(body, "steel", "dark")
    body.tube(0.2, 0.24, 0.26, "dark", (0, 1.18, 0))
    body.tube(0.34, 0.22, 0.62, "cream", (0, 1.56, 0), segs=6)
    body.tube(0.38, 0.3, 0.5, "cream", (0, 1.05, 0), segs=6)  # coat skirt
    body.tube(0.24, 0.42, 0.28, "teal", (0, 1.88, 0), segs=7)
    body.box(0.06, 0.5, 0.05, "teal", (0, 1.5, 0.27))
    pack = body.joint("pack", (0, 1.7, -0.5))
    pack.box(0.8, 1.0, 0.45, "olive", (0, 0, 0))
    pack.box(0.86, 0.14, 0.5, "dark", (0, 0.42, 0))
    pack.box(0.3, 0.08, 0.04, "glow", (0, 0.05, -0.24), glow=True)
    pack.box(0.08, 0.3, 0.04, "glow", (0, 0.05, -0.24), glow=True)
    for x in (-0.48, 0.48):
        pack.tube(0.12, 0.12, 0.6, "metal", (x, -0.05, 0), segs=6)
        pack.disc(0.12, "teal", (x, 0.26, 0))
    head = body.joint("head", (0, 2.18, 0.03))
    head.ball(0.27, "bone", (0, 0, 0), detail=1)
    head.box(0.42, 0.12, 0.1, "dark", (0, 0.05, 0.22))  # goggles band
    for x in (-0.1, 0.1):
        head.disc(0.07, "teal", (x, 0.05, 0.28))
    head.box(0.36, 0.16, 0.06, "cream", (0, -0.12, 0.24))  # mask
    for side, s in (("L", -1), ("R", 1)):
        arm = body.joint("arm_" + side, (s * 0.42, 1.8, 0), (0, 0, s * 0.14))
        arm.tube(0.1, 0.08, 0.42, "cream", (0, -0.22, 0))
        if s < 0:
            arm.tube(0.08, 0.09, 0.32, "cream", (0, -0.56, 0))
            arm.ball(0.1, "bone", (0, -0.78, 0))
        else:
            arm.tube(0.09, 0.1, 0.3, "cream", (0, -0.55, 0))
            arm.box(0.14, 0.5, 0.16, "steel", (0, -0.8, 0.06))
            arm.tube(0.03, 0.03, 0.3, "metal", (0, -1.1, 0.06))
            arm.joint("Muzzle", (0, -1.25, 0.06))
    return m


ALL = [boxer, medic]
