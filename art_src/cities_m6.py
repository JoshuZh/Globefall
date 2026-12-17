"""M6 batch: Tokyo and Washington rulers, the Tokyo drone, and set dressing
for both cities. Original designs in the approved M2 style; front is +Z.
Rulers are fictional: no real people, uniforms or insignia.
"""
import math

from kit import Model

PI = math.pi


def kurogane():
    """Chairman Kurogane, "Thousand Bodies": a hovering black lacquer frame
    carried by a ring of six drones. When hurt, drones break off and fight
    on their own. The weak point is the glowing core under the chest."""
    m = Model("kurogane", kind="boss")
    body = m.group("body")
    body.taper(1.0, 1.4, 2.4, 0.9, "ink", (0, 2.2, 0))
    body.box(2.6, 0.3, 1.2, "banner", (0, 3.4, 0))
    body.ball(0.45, "glow", (0, 1.4, 0.55), detail=1, glow=True)
    body.tube(0.9, 0.5, 0.6, "steel", (0, 0.9, 0), segs=8)
    head = body.joint("head", (0, 3.5, 0))
    head.box(0.7, 0.8, 0.7, "dark", (0, 0.4, 0))
    head.box(0.6, 0.1, 0.06, "alarm", (0, 0.5, 0.34), glow=True)
    head.taper(0.9, 0.3, 0.25, 0.2, "gold", (0, 0.85, 0))
    for i in range(6):
        a = i * 2 * PI / 6
        body.box(2.0, 0.12, 0.12, "metal", (math.cos(a), 1.6, math.sin(a)), rot=(0, -a, 0))
        j = body.joint("drone_%d" % i, (math.cos(a) * 2.0, 1.6, math.sin(a) * 2.0))
        j.box(0.7, 0.25, 0.7, "ink", (0, 0, 0))
        j.disc(0.12, "alarm", (0, -0.12, 0), glow=True, rot=(PI, 0, 0))
        for s in (-1, 1):
            j.tube(0.28, 0.28, 0.04, "metal", (s * 0.45, 0.14, 0), segs=8)
    for s in (-1, 1):
        arm = body.joint("arm_" + ("L" if s < 0 else "R"), (s * 1.2, 3.4, 0))
        arm.box(0.35, 1.6, 0.35, "ink", (0, -0.8, 0))
        arm.box(0.5, 0.4, 0.5, "gold", (0, -1.7, 0))
    return m


def drone():
    """One of Kurogane's split-off drones."""
    m = Model("drone", kind="enemy")
    g = m.group("body")
    g.box(0.8, 0.3, 0.8, "ink", (0, 1.4, 0))
    g.box(0.5, 0.2, 0.5, "banner", (0, 1.62, 0))
    g.disc(0.14, "alarm", (0, 1.4, 0.41), glow=True)
    for x in (-0.5, 0.5):
        for z in (-0.5, 0.5):
            g.tube(0.04, 0.04, 0.3, "metal", (x * 0.76, 1.5, z * 0.76), segs=6)
            g.tube(0.3, 0.3, 0.03, "metal", (x * 0.9, 1.65, z * 0.9), segs=14)
    g.tube(0.04, 0.02, 0.5, "dark", (0, 1.05, 0), segs=4)
    return m


def graves():
    """Silas Graves, "The War Auctioneer": a walking auction podium on four
    brass legs, gavel arm raised. The lectern lamp is his weak point; when
    he rings the bell he buys reinforcements."""
    m = Model("graves", kind="boss")
    body = m.group("body")
    for x in (-1.1, 1.1):
        for z in (-1.1, 1.1):
            body.tube(0.22, 0.16, 2.2, "brass", (x, 1.1, z), segs=6)
            body.box(0.6, 0.2, 0.6, "dark", (x, 0.1, z))
    body.box(3.0, 2.0, 3.0, "banner", (0, 3.0, 0))
    body.box(3.2, 0.2, 3.2, "gold", (0, 4.1, 0))
    body.box(2.6, 1.2, 0.1, "cream", (0, 3.0, 1.52))
    body.box(1.0, 0.6, 0.12, "gold", (0, 3.1, 1.6))
    body.disc(0.3, "lamp", (0, 4.6, 1.0), glow=True)
    body.tube(0.05, 0.05, 0.5, "brass", (0, 4.35, 1.0), segs=5)
    head = body.joint("head", (0, 4.2, -0.3))
    head.taper(0.55, 0.4, 0.9, 0.3, "ink", (0, 0.45, 0))
    head.ball(0.3, "plaster", (0, 1.15, 0), detail=1)
    head.tube(0.32, 0.32, 0.5, "ink", (0, 1.55, 0), segs=8)
    head.tube(0.5, 0.5, 0.05, "ink", (0, 1.32, 0), segs=8)
    arm = body.joint("arm_R", (1.0, 4.1, -0.2))
    arm.box(0.2, 1.2, 0.2, "ink", (0, 0.6, 0))
    arm.box(0.7, 0.35, 0.35, "brass", (0, 1.3, 0))
    bell = body.joint("bell", (-1.2, 4.15, 0.8))
    bell.taper(0.2, 0.45, 0.5, 0.45, "gold", (0, 0.25, 0))
    return m


def pagoda_tower():
    """A tall Tokyo block: stacked eaves, neon strips, rooftop sign frame."""
    m = Model("pagoda_tower", kind="building")
    g = m.group("body")
    g.box(7.0, 12.0, 7.0, "concrete", (0, 6.0, 0))
    for i in range(4):
        y = 2.8 + i * 3.0
        g.box(8.0, 0.25, 8.0, "roof", (0, y, 0))
        g.box(7.1, 0.12, 0.08, "glow" if i % 2 else "alarm", (0, y - 0.4, 3.52), glow=True)
    for x in (-2.2, 0, 2.2):
        for i in range(4):
            g.box(1.4, 1.6, 0.08, "glass", (x, 1.5 + i * 3.0, 3.52))
    g.box(4.0, 2.0, 0.2, "dark", (0, 12.9, 0))
    g.box(3.6, 1.6, 0.06, "dusk", (0, 12.9, 0.12), glow=True)
    return m


def vending_stall():
    m = Model("vending_stall", kind="prop")
    g = m.group("body")
    for x in (-0.6, 0.6):
        g.box(1.2, 1.9, 0.8, "paper" if x < 0 else "teal", (x, 0.95, 0))
        g.box(0.9, 1.0, 0.06, "glass", (x, 1.15, 0.41))
        g.box(0.9, 0.12, 0.06, "glow", (x, 1.75, 0.41), glow=True)
    g.box(2.8, 0.1, 1.3, "banner", (0, 1.95, 0.3), rot=(0.15, 0, 0))
    return m


def maple_tree():
    m = Model("maple_tree", kind="prop")
    g = m.group("body")
    g.tube(0.2, 0.3, 3.0, "brick", (0, 1.5, 0), segs=6)
    g.tube(0.08, 0.14, 1.6, "brick", (0.5, 3.0, 0), segs=5, rot=(0, 0, -0.7))
    for (x, y, z, r) in ((0.9, 3.6, 0, 1.1), (-0.7, 3.8, 0.2, 1.0), (0.1, 4.4, -0.2, 1.2), (0.2, 3.5, 0.9, 0.9)):
        g.ball(r, "cloak", (x, y, z), detail=0, scale=(1.0, 0.7, 1.0))
    return m


def exchange_hall():
    """Washington set piece: a fictional domed hall with columns."""
    m = Model("exchange_hall", kind="building")
    g = m.group("body")
    g.box(16.0, 1.0, 10.0, "plaster", (0, 0.5, 0))
    g.box(14.0, 7.0, 8.0, "cream", (0, 4.5, -0.5))
    for i in range(7):
        g.tube(0.4, 0.45, 6.0, "paper", (-6.0 + i * 2.0, 4.0, 4.0), segs=8)
    g.box(15.0, 0.8, 1.8, "plaster", (0, 7.4, 3.8))
    g.taper(0.4, 15.0, 1.6, 0.12, "cream", (0, 8.6, 3.8))  # d scales depth: 15 x 0.12 = 1.8 m
    g.tube(4.0, 4.0, 2.0, "cream", (0, 9.0, -0.5), segs=12)
    g.ball(4.0, "paper", (0, 10.0, -0.5), detail=2, scale=(1.0, 0.8, 1.0))
    g.tube(0.4, 0.2, 1.6, "gold", (0, 13.6, -0.5), segs=6)
    for i in range(5):
        g.box(1.0, 3.0, 0.08, "glass", (-4.0 + i * 2.0, 3.5, 3.52))
    return m


def obelisk():
    m = Model("obelisk", kind="prop")
    g = m.group("body")
    g.box(3.0, 0.8, 3.0, "plaster", (0, 0.4, 0))
    g.taper(1.0, 1.6, 12.0, 1.3, "paper", (0, 6.8, 0))
    g.taper(0.05, 1.0, 1.2, 0.9, "paper", (0, 13.4, 0))
    return m


def oak_tree():
    m = Model("oak_tree", kind="prop")
    g = m.group("body")
    g.tube(0.3, 0.4, 3.0, "roof", (0, 1.5, 0), segs=6)
    for (x, y, z, r) in ((0, 4.2, 0, 1.8), (1.2, 3.6, 0.4, 1.2), (-1.1, 3.8, -0.3, 1.3), (0.2, 3.5, -1.2, 1.1)):
        g.ball(r, "moss", (x, y, z), detail=0, scale=(1.0, 0.8, 1.0))
    return m


def barricade():
    m = Model("barricade", kind="prop")
    g = m.group("body")
    g.box(3.0, 1.1, 0.6, "concrete", (0, 0.55, 0))
    g.box(3.0, 0.15, 0.62, "hazard", (0, 0.85, 0))
    return m


ALL = [kurogane, drone, graves, pagoda_tower, vending_stall, maple_tree, exchange_hall, obelisk, oak_tree, barricade]
