"""Small effect props built in Blender like everything else."""
from kit import Model


def blade():
    """Orbiting Blade item: a short spinning cleaver."""
    m = Model("blade", kind="prop")
    g = m.group("body")
    g.box(0.55, 0.05, 0.22, "metal", (0, 0, 0))
    g.box(0.5, 0.06, 0.04, "glow", (0, 0, 0.1), glow=True)
    g.box(0.2, 0.08, 0.08, "dark", (-0.35, 0, -0.04))
    return m


def parcel():
    """Courier parcel bomb: a taped box with a blinking fuse light."""
    m = Model("parcel", kind="prop")
    g = m.group("body")
    g.box(0.5, 0.36, 0.4, "plaster", (0, 0.18, 0))
    g.box(0.52, 0.06, 0.42, "hazard", (0, 0.3, 0))
    g.box(0.08, 0.38, 0.42, "hazard", (0, 0.19, 0))
    g.box(0.1, 0.08, 0.1, "alarm", (0, 0.4, 0), glow=True)
    return m


ALL = [blade, parcel]
