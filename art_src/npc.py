"""Shared humanoid kit for non-combat people (art.md: one skeleton with
swappable heads, torsos, hats and gear). Every variant keeps the joints
body, hip_L/R, arm_L/R and head so RigAnim drives them all.
"""
from kit import Model


def _base(m, coat, trousers, boots="dark", height=1.0):
    """Legs, hips and a plain torso. Returns the body group."""
    body = m.group("body")
    for side, s in (("L", -1), ("R", 1)):
        hip = body.joint("hip_" + side, (s * 0.14, 0.95 * height, 0))
        hip.tube(0.1, 0.08, 0.5 * height, trousers, (0, -0.25 * height, 0))
        hip.tube(0.08, 0.07, 0.45 * height, trousers, (0, -0.68 * height, 0))
        hip.box(0.18, 0.12, 0.3, boots, (0, -0.9 * height, 0.05))
    body.box(0.42, 0.2, 0.26, trousers, (0, 1.0 * height, 0))
    body.taper(0.5, 0.4, 0.62 * height, 0.28, coat, (0, 1.38 * height, 0))
    return body


def _arms(body, coat, skin, height=1.0, spread=0.08):
    arms = {}
    for side, s in (("L", -1), ("R", 1)):
        arm = body.joint("arm_" + side, (s * 0.3, 1.62 * height, 0), (0, 0, s * spread))
        arm.tube(0.07, 0.06, 0.35 * height, coat, (0, -0.18 * height, 0))
        arm.tube(0.06, 0.055, 0.32 * height, coat, (0, -0.5 * height, 0))
        arm.ball(0.06, skin, (0, -0.68 * height, 0))
        arms[side] = arm
    return arms


def quartermaster():
    """Stocky trader in a gas mask (one green lens) with an oversized
    rack of supply crates strapped to the back."""
    m = Model("quartermaster", kind="npc")
    body = _base(m, "olive", "dark")
    body.box(0.46, 0.5, 0.05, "plaster", (0, 1.28, 0.15))  # apron
    body.box(0.3, 0.06, 0.06, "brass", (0, 1.05, 0.17))
    _arms(body, "olive", "bone")
    head = body.joint("head", (0, 1.82, 0))
    head.ball(0.19, "dark", (0, 0, 0), detail=1)
    head.tube(0.07, 0.09, 0.12, "steel", (0, -0.06, 0.17), rot=(1.4, 0, 0))
    head.disc(0.055, "glow", (0.08, 0.05, 0.18), glow=True)
    head.torus(0.06, 0.02, "metal", (-0.08, 0.05, 0.17))
    head.tube(0.24, 0.26, 0.08, "rust", (0, 0.13, 0), segs=6)
    # The oversized gear: a tall rack of crates on the back.
    body.box(0.06, 1.1, 0.06, "metal", (-0.22, 1.55, -0.2))
    body.box(0.06, 1.1, 0.06, "metal", (0.22, 1.55, -0.2))
    body.box(0.6, 0.36, 0.42, "olive", (0, 1.25, -0.42))
    body.box(0.62, 0.06, 0.44, "hazard", (0, 1.25, -0.42))
    body.box(0.5, 0.32, 0.36, "steel", (0.05, 1.59, -0.4))
    body.box(0.4, 0.28, 0.32, "olive", (-0.04, 1.89, -0.38))
    body.box(0.3, 0.12, 0.05, "paper", (-0.04, 1.89, -0.21))
    return m


def civilian_worker():
    """Dock worker in a hi-vis vest and hard hat with a glowing head lamp."""
    m = Model("civilian_worker", kind="npc")
    body = _base(m, "hazard", "coat")
    body.box(0.44, 0.08, 0.28, "paper", (0, 1.3, 0))
    body.box(0.5, 0.3, 0.3, "teal", (0.05, 1.08, -0.25))  # lunch cooler
    _arms(body, "coat", "bone")
    head = body.joint("head", (0, 1.82, 0))
    head.ball(0.18, "bone", (0, 0, 0), detail=1)
    head.box(0.26, 0.14, 0.1, "paper", (0, -0.06, 0.14))
    head.ball(0.21, "hazard", (0, 0.06, 0), scale=(1.1, 0.6, 1.1))
    head.box(0.44, 0.04, 0.46, "hazard", (0, 0.05, 0.03))
    head.disc(0.05, "lamp", (0, 0.13, 0.2), glow=True)
    return m


def civilian_shopper():
    """Commuter with a scarf mask, glowing earbud and an oversized parcel."""
    m = Model("civilian_shopper", kind="npc")
    body = _base(m, "cloak", "dark", boots="rust")
    arms = _arms(body, "cloak", "bone", spread=0.05)
    arms["R"].box(0.5, 0.45, 0.35, "plaster", (0.05, -0.75, 0.12))
    arms["R"].box(0.52, 0.06, 0.37, "rust", (0.05, -0.75, 0.12))
    head = body.joint("head", (0, 1.82, 0))
    head.ball(0.18, "brick", (0, 0, 0), detail=1)
    head.box(0.3, 0.16, 0.22, "teal", (0, -0.08, 0.06))
    head.ball(0.19, "ink", (0, 0.07, -0.03), scale=(1.0, 0.8, 1.0))
    head.ball(0.045, "glow", (0.17, 0.0, 0), glow=True)
    return m


def keeper():
    """Kangaroo keeper: wide-brim hat, dust goggles (one glowing lens) and
    an oversized bag of spare boxing gloves."""
    m = Model("keeper", kind="npc")
    body = _base(m, "moss", "olive")
    _arms(body, "moss", "bone")
    body.box(0.5, 0.06, 0.3, "brass", (0, 1.05, 0))
    body.ball(0.32, "rust", (0.32, 1.25, -0.25), scale=(0.9, 1.1, 0.9))
    body.ball(0.12, "alarm", (0.32, 1.6, -0.25))
    body.box(0.05, 0.6, 0.05, "dark", (0.15, 1.45, -0.05), rot=(0, 0, 0.6))
    head = body.joint("head", (0, 1.82, 0))
    head.ball(0.18, "bone", (0, 0, 0), detail=1)
    head.box(0.3, 0.14, 0.18, "cloak", (0, -0.08, 0.08))
    head.box(0.3, 0.07, 0.06, "dark", (0, 0.04, 0.17))
    head.disc(0.045, "glow", (-0.07, 0.04, 0.2), glow=True)
    head.tube(0.38, 0.4, 0.05, "plaster", (0, 0.12, 0), segs=8)
    head.tube(0.18, 0.2, 0.18, "plaster", (0, 0.22, 0), segs=8)
    return m


ALL = [quartermaster, civilian_worker, civilian_shopper, keeper]
