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


ALL = [boxer]
