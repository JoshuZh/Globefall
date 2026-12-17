"""Parametric building generators (shared city kit). Units are metres.
Each takes a seed so a city can make many varied copies.
"""
import random

from kit import Model


def _window(g, x, y, z, rng, w=0.9, h=1.2, lit_chance=0.3):
    g.box(w, h, 0.12, "dark", (x, y, z + 0.06))
    lit = rng.random() < lit_chance
    g.box(w - 0.2, h - 0.2, 0.04, "lamp" if lit else "glass", (x, y, z + 0.13), glow=lit)


def _side_window(g, side_x, y, z, rng, w=0.9, h=1.2, lit_chance=0.25):
    """Window on a side wall at x = side_x (sign picks the wall)."""
    s = 1 if side_x > 0 else -1
    g.box(0.12, h, w, "dark", (side_x + s * 0.06, y, z))
    lit = rng.random() < lit_chance
    g.box(0.04, h - 0.2, w - 0.2, "lamp" if lit else "glass", (side_x + s * 0.13, y, z), glow=lit)


def shophouse(seed=1, width=6.0, depth=5.0):
    rng = random.Random(seed)
    m = Model("shophouse", kind="building")
    g = m.group("body")
    front = depth / 2
    g.box(width, 3.2, depth, "plaster", (0, 1.6, 0))
    g.box(width, 3.0, depth, "cream", (0, 4.7, 0))
    g.box(width + 0.2, 0.5, depth + 0.2, "roof", (0, 6.45, 0))
    g.box(width - 1.2, 2.4, 0.1, "dark", (0, 1.25, front + 0.05))
    for i in range(6):
        g.box(width - 1.3, 0.06, 0.05, "concrete", (0, 0.35 + i * 0.4, front + 0.12))
    g.box(width - 0.4, 0.12, 1.4, rng.choice(["rust", "teal"]), (0, 2.85, front + 0.6), rot=(0.25, 0, 0))
    g.box(width * 0.7, 0.6, 0.15, "hazard", (0, 3.55, front + 0.08))
    for x in (-1.2, 0.0, 1.2):
        g.box(0.4, 0.3, 0.05, "lamp", (x, 3.55, front + 0.18), glow=True)
    for x in (-1.8, 0.0, 1.8):
        _window(g, x, 4.8, front, rng)
    g.box(0.8, 0.55, 0.45, "concrete", (width / 2 - 0.7, 4.0, front + 0.22))
    g.tube(0.6, 0.6, 1.0, "metal", (-1.2, 7.2, -0.5), segs=8)
    for sx in (-width / 2, width / 2):
        for z in (-1.2, 1.2):
            _side_window(g, sx, 4.8, z, rng)
    g.tube(0.08, 0.08, 6.6, "steel", (width / 2 + 0.08, 3.3, front - 0.3), segs=5)
    return m


def apartment(seed=2, width=7.0, depth=6.0, floors=5):
    rng = random.Random(seed)
    m = Model("apartment", kind="building")
    g = m.group("body")
    front = depth / 2
    height = floors * 3.0
    g.box(width, height, depth, "concrete", (0, height / 2, 0))
    g.box(width - 1.0, 0.3, depth - 1.0, "roof", (0, height + 0.15, 0))
    for f in range(floors):
        y = f * 3.0 + 1.6
        for x in (-2.2, 0.0, 2.2):
            _window(g, x, y, front, rng, w=1.0, h=1.4, lit_chance=0.35)
        for sx in (-width / 2, width / 2):
            for z in (-1.5, 1.5):
                _side_window(g, sx, y, z, rng, w=1.0, h=1.4, lit_chance=0.3)
        if f > 0:
            bx = rng.choice([-2.2, 2.2])
            g.box(2.2, 0.15, 1.1, "concrete", (bx, y - 1.0, front + 0.55))
            g.box(2.2, 0.8, 0.06, "metal", (bx, y - 0.525, front + 1.07))
            if rng.random() < 0.5:
                g.box(0.7, 0.5, 0.4, "concrete", (-bx * 0.45, y - 0.6, front + 0.2))
    g.box(1.8, 2.0, 1.8, "plaster", (1.5, height + 1.3, -1.0))
    g.tube(0.7, 0.7, 1.2, "metal", (-1.6, height + 0.9, 0.8), segs=8)
    g.tube(0.04, 0.04, 3.0, "dark", (1.8, height + 3.8, -1.2), segs=4)
    g.box(0.8, 0.05, 0.05, "dark", (1.8, height + 4.6, -1.2))
    g.tube(0.1, 0.1, height, "steel", (-width / 2 - 0.1, height / 2, front - 0.4), segs=5)
    return m


def ministry(seed=3):
    """A fictional regime office: stepped block, columns, banner and an
    abstract (original) emblem."""
    rng = random.Random(seed)
    m = Model("ministry", kind="building")
    g = m.group("body")
    g.box(10.0, 4.0, 7.0, "concrete", (0, 2.0, 0))
    g.box(7.0, 3.5, 5.5, "plaster", (0, 5.75, -0.5))
    g.box(4.0, 2.0, 4.0, "roof", (0, 8.5, -0.8))
    for i in range(3):
        g.box(6.0 - i * 0.8, 0.25, 1.0 - i * 0.3, "cream", (0, 0.125 + i * 0.25, 4.0 - i * 0.15))
    g.box(8.0, 0.4, 1.8, "cream", (0, 3.8, 4.1))
    for x in (-3.0, -1.0, 1.0, 3.0):
        g.tube(0.3, 0.36, 3.6, "cream", (x, 1.8, 4.3), segs=6)
    g.box(2.4, 1.5, 0.12, "dark", (0, 1.0, 3.53))
    for x in (-3.0, 3.0):
        _window(g, x, 2.2, 3.5, rng, w=1.2, h=1.6, lit_chance=0.0)
    for x in (-2.4, 2.4):
        _window(g, x, 5.6, 2.25, rng, w=1.0, h=1.6, lit_chance=0.6)
    g.box(2.2, 3.0, 0.08, "banner", (0, 5.8, 2.29))
    for sx in (-3.5, 3.5):
        for z in (-1.8, 0.8):
            _side_window(g, sx, 5.6, z, rng, w=1.0, h=1.6, lit_chance=0.4)
    g.torus(0.6, 0.12, "gold", (0, 6.3, 2.35), radial=4, tubular=10)
    g.disc(0.3, "alarm", (0, 6.3, 2.36), segs=8, glow=True)
    g.box(1.2, 0.18, 0.06, "gold", (0, 5.2, 2.35))
    g.tube(0.05, 0.05, 3.0, "dark", (1.5, 11.0, -0.8), segs=4)
    g.box(1.1, 0.7, 0.04, "banner", (2.05, 12.1, -0.8))
    for x in (-4.6, 4.6):
        g.box(0.35, 0.35, 0.35, "lamp", (x, 3.6, 3.55), glow=True)
    return m


ALL = [shophouse, apartment, ministry]
