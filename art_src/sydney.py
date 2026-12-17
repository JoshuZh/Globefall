"""Sydney batch (M5): the Pit King's digger, the boxing kangaroo, set
dressing and photocard damage props. Original designs; front is +Z.
"""
import math

from kit import Model

PI = math.pi

# Weak vents on the digger, in model space (Godot uses -x, y, -z of these).
VENTS = [(-1.45, 2.55, -1.9), (1.45, 2.55, -1.9)]


def pit_king():
    """Gideon Rook, "The Pit King", in a giant hazard-yellow digger. The
    oversized gear is the bucket arm; the weak points are two glowing
    exhaust vents on the back that open after a slam."""
    m = Model("pit_king", kind="boss")
    body = m.group("body")
    for s in (-1, 1):
        body.box(1.0, 0.9, 5.2, "dark", (s * 1.5, 0.45, 0))
        body.box(1.05, 0.12, 5.3, "asphalt", (s * 1.5, 0.95, 0))
        for z in (-1.8, -0.6, 0.6, 1.8):
            body.tube(0.38, 0.38, 1.06, "metal", (s * 1.5, 0.45, z), segs=6, rot=(0, 0, PI / 2))
    body.box(2.4, 0.5, 2.4, "steel", (0, 1.15, 0))
    body.box(3.2, 1.6, 3.6, "hazard", (0, 2.2, -0.3))
    body.box(3.3, 0.18, 3.7, "dark", (0, 3.05, -0.3))
    body.box(3.0, 1.0, 1.1, "rust", (0, 1.95, -2.4))
    for (x, y, z) in VENTS:
        body.box(0.9, 0.8, 0.5, "dark", (x, y - 0.1, z + 0.3))
        body.box(0.6, 0.5, 0.06, "alarm", (x, y, z + 0.02), glow=True)
        body.tube(0.14, 0.18, 0.9, "steel", (x, y + 0.75, z + 0.4))
    # Cab with the Pit King inside.
    body.box(1.5, 1.5, 1.4, "hazard", (-0.75, 3.85, 0.65))
    body.box(1.3, 1.0, 0.08, "glass", (-0.75, 4.0, 1.36))
    body.box(1.6, 0.14, 1.5, "dark", (-0.75, 4.65, 0.65))
    king = body.joint("head", (-0.75, 3.7, 0.7))
    king.taper(0.6, 0.45, 0.6, 0.35, "banner", (0, 0, 0))
    king.ball(0.24, "dark", (0, 0.5, 0), detail=1)
    king.box(0.3, 0.12, 0.06, "brass", (0, 0.5, 0.23))
    king.disc(0.07, "lamp", (0, 0.73, 0.2), glow=True)
    king.tube(0.28, 0.3, 0.14, "gold", (0, 0.68, 0), segs=6)
    for i in range(5):
        a = i * 2 * PI / 5
        king.box(0.06, 0.16, 0.06, "gold", (math.cos(a) * 0.26, 0.82, math.sin(a) * 0.26))
    # The boom, stick and bucket: one joint so the game can swing it.
    boom = body.joint("arm_R", (0.75, 3.0, 1.2))
    boom.box(0.6, 0.6, 3.6, "hazard", (0, 1.2, 1.6), rot=(-0.6, 0, 0))
    boom.box(0.5, 3.0, 0.5, "hazard", (0, 0.8, 3.1))
    boom.box(0.3, 0.3, 0.3, "metal", (0, 2.2, 3.1))
    boom.box(1.9, 1.0, 1.0, "rust", (0, -0.9, 3.3))
    for x in (-0.7, -0.23, 0.23, 0.7):
        boom.box(0.16, 0.3, 0.2, "metal", (x, -1.5, 3.65))
    return m


def kangaroo():
    """Boxing roo: hunched, huge red gloves, a scarf over the snout and
    goggles with one glowing lens."""
    m = Model("kangaroo", kind="ally")
    body = m.group("body")
    body.ball(0.42, "sunset", (0, 1.05, -0.05), detail=1, scale=(0.9, 1.25, 1.0), rot=(0.35, 0, 0))
    body.tube(0.05, 0.14, 1.3, "sunset", (0, 0.43, -0.9), rot=(-2.1, 0, 0))
    for side, s in (("L", -1), ("R", 1)):
        hip = body.joint("hip_" + side, (s * 0.22, 0.75, -0.05))
        hip.ball(0.22, "sunset", (0, -0.15, 0), scale=(0.8, 1.2, 1.1))
        hip.tube(0.08, 0.06, 0.45, "sunset", (0, -0.45, -0.1), rot=(0.6, 0, 0))
        hip.box(0.14, 0.08, 0.6, "rust", (0, -0.7, 0.12))
    head = body.joint("head", (0, 1.62, 0.18))
    head.ball(0.2, "sunset", (0, 0, 0), detail=1, scale=(0.9, 1.0, 1.2))
    head.box(0.24, 0.18, 0.3, "teal", (0, -0.06, 0.2))
    head.box(0.32, 0.08, 0.06, "dark", (0, 0.08, 0.2))
    head.disc(0.05, "glow", (0.08, 0.08, 0.235), glow=True)
    for s in (-1, 1):
        head.taper(0.04, 0.12, 0.3, 0.05, "sunset", (s * 0.12, 0.25, -0.05), rot=(0, 0, s * -0.3))
    for side, s in (("L", -1), ("R", 1)):
        arm = body.joint("arm_" + side, (s * 0.28, 1.32, 0.2), (0.6, 0, 0))
        arm.tube(0.06, 0.05, 0.35, "sunset", (0, -0.18, 0))
        arm.ball(0.17, "alarm", (0, -0.42, 0.02), scale=(1.0, 1.1, 1.2))
        arm.tube(0.08, 0.08, 0.08, "paper", (0, -0.27, 0))
    return m


def gum_tree(seed=1):
    m = Model("gum_tree", kind="prop")
    g = m.group("body")
    g.tube(0.25, 0.35, 4.5, "paper", (0, 2.25, 0), segs=6)
    g.tube(0.1, 0.16, 2.0, "paper", (0.7, 4.4, 0), segs=5, rot=(0, 0, -0.6))
    g.tube(0.1, 0.16, 1.8, "paper", (-0.6, 4.8, 0.2), segs=5, rot=(0.2, 0, 0.55))
    for (x, y, z, r) in ((1.4, 5.4, 0, 1.3), (-1.2, 5.7, 0.3, 1.2), (0.1, 6.2, -0.2, 1.4), (0.3, 5.4, 1.0, 1.0)):
        g.ball(r, "leaf", (x, y, z), detail=0, scale=(1.0, 0.6, 1.0))
    return m


def shed():
    """Corrugated-iron shed with a bull-nose veranda."""
    m = Model("shed", kind="building")
    g = m.group("body")
    g.box(5.0, 3.0, 4.0, "concrete", (0, 1.5, 0))
    for i in range(10):
        g.box(0.06, 2.9, 4.05, "metal", (-2.25 + i * 0.5, 1.5, 0))
    g.box(5.4, 0.2, 4.4, "rust", (0, 3.1, 0))
    g.box(5.2, 0.12, 1.6, "metal", (0, 2.6, 2.7), rot=(0.25, 0, 0))
    for x in (-2.4, 2.4):
        g.box(0.12, 2.5, 0.12, "dark", (x, 1.25, 3.4))
    g.box(1.6, 2.2, 0.08, "dark", (0, 1.1, 2.02))
    g.box(1.4, 0.4, 0.06, "hazard", (0, 2.5, 2.05))
    return m


def water_tank():
    m = Model("water_tank", kind="prop")
    g = m.group("body")
    for x in (-0.9, 0.9):
        for z in (-0.9, 0.9):
            g.box(0.16, 3.0, 0.16, "dark", (x, 1.5, z))
    g.box(2.2, 0.2, 2.2, "dark", (0, 3.0, 0))
    g.tube(1.3, 1.3, 2.0, "teal", (0, 4.1, 0), segs=10)
    g.tube(0.1, 1.35, 0.5, "metal", (0, 5.35, 0), segs=10)
    return m


def rubble():
    m = Model("rubble", kind="prop")
    g = m.group("body")
    for (x, z, w, h, c, r) in ((0, 0, 1.4, 0.6, "concrete", 0.2), (0.9, 0.4, 0.9, 0.5, "brick", -0.4),
                               (-0.8, 0.3, 1.0, 0.4, "plaster", 0.6), (0.2, -0.7, 0.8, 0.7, "rock", 0.1)):
        g.box(w, h, w * 0.8, c, (x, h / 2, z), rot=(r * 0.3, r, r * 0.2))
    g.box(0.12, 0.12, 2.0, "rust", (0.3, 0.6, 0.1), rot=(0.3, 0.7, 0))
    return m


def smoke():
    m = Model("smoke", kind="prop")
    g = m.group("body")
    for i, (x, r) in enumerate(((0, 0.7), (0.3, 0.9), (0.1, 1.1), (0.6, 1.3), (0.4, 1.5))):
        g.ball(r, "dark" if i < 2 else "rock", (x, 0.6 + i * 0.95, 0), detail=0)
    return m


def fire():
    m = Model("fire", kind="prop")
    g = m.group("body")
    g.box(1.6, 0.3, 1.2, "ink", (0, 0.15, 0))
    for (x, z, h, c) in ((0, 0, 1.8, "alarm"), (0.4, 0.2, 1.2, "hazard"), (-0.4, -0.1, 1.4, "hazard"), (0.1, 0.1, 0.9, "lamp")):
        g.tube(0.0, 0.32, h, c, (x, 0.3 + h / 2, z), segs=5, glow=True)
    return m


ALL = [pit_king, kangaroo, gum_tree, shed, water_tank, rubble, smoke, fire]
