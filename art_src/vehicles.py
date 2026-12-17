"""M6D vehicles in the approved M2 style. Front is +Z.
Sydney: a bull-bar ute (two seats in the cab, one in the tray)."""
import math

from kit import Model

PI = math.pi


def ute():
    m = Model("ute", kind="vehicle")
    g = m.group("body")
    g.box(2.0, 0.6, 4.6, "teal", (0, 0.75, 0))
    g.box(1.9, 0.9, 1.7, "teal", (0, 1.5, 0.55))
    g.box(1.8, 0.6, 0.06, "glass", (0, 1.62, 1.41))
    for s in (-1, 1):
        g.box(0.06, 0.5, 1.2, "glass", (s * 0.96, 1.62, 0.55))
    g.box(2.0, 0.5, 0.08, "teal", (0, 1.3, -2.27))
    for s in (-1, 1):
        g.box(0.08, 0.5, 2.0, "teal", (s * 0.97, 1.3, -1.3))
    g.box(1.9, 0.12, 2.0, "asphalt", (0, 1.06, -1.3))
    for s in (-1, 1):
        for z in (-1.5, 1.45):
            g.tube(0.42, 0.42, 0.34, "dark", (s * 1.0, 0.42, z), segs=10, rot=(0, 0, PI / 2))
            g.tube(0.2, 0.2, 0.36, "metal", (s * 1.0, 0.42, z), segs=6, rot=(0, 0, PI / 2))
    # Bull bar and lights.
    g.tube(0.06, 0.06, 2.1, "metal", (0, 1.0, 2.33), segs=6, rot=(0, 0, PI / 2))
    g.tube(0.06, 0.06, 2.1, "metal", (0, 0.6, 2.33), segs=6, rot=(0, 0, PI / 2))
    for s in (-1, 1):
        g.tube(0.06, 0.06, 0.6, "metal", (s * 0.8, 0.8, 2.33), segs=6)
        g.disc(0.14, "lamp", (s * 0.7, 0.9, 2.31), glow=True)
    g.box(1.2, 0.12, 0.3, "hazard", (0, 2.0, 0.6))
    g.box(0.5, 0.1, 0.2, "alarm", (0, 2.1, 0.6), glow=True)
    return m


ALL = [ute]
