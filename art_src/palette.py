"""The one shared 32-colour palette. Models pick colours by name.

Exported as assets/palette.png (32 x 2): row 0 is lit colour, row 1 marks
the same colour as glowing. Mesh UVs point at a texel, so every model uses
the same tiny texture and one material.
"""

COLORS = [
    ("coat", "3f5873"), ("cloak", "b4533c"), ("dark", "23233a"), ("bone", "d9ccb0"),
    ("brass", "b08a4a"), ("metal", "6f7890"), ("glow", "6ff5e0"), ("rock", "5b5570"),
    ("moss", "7d8f6a"), ("bird", "aab0c4"), ("olive", "6b7048"), ("steel", "4b5a72"),
    ("hazard", "e0892b"), ("teal", "3f8f87"), ("rust", "8c4436"), ("alarm", "ff4a3d"),
    ("lamp", "ffd38a"), ("plaster", "c9b79c"), ("brick", "9a5b4a"), ("concrete", "8d8a93"),
    ("asphalt", "3a3646"), ("roof", "5a4a5e"), ("glass", "2b3550"), ("cream", "e8dcc0"),
    ("banner", "7a2e3a"), ("gold", "d1a84a"), ("night", "2e2a55"), ("dusk", "8a5c86"),
    ("sunset", "e9a27c"), ("leaf", "5f7a4e"), ("ink", "14101f"), ("paper", "f3e9da"),
]
assert len(COLORS) == 32
NAMES = [n for n, _ in COLORS]


def index_of(name):
    return NAMES.index(name)


def rgb(name):
    h = dict(COLORS)[name]
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def uv_for(name, glow=False):
    return ((index_of(name) + 0.5) / 32.0, 0.75 if glow else 0.25)


def write_png(path):
    import bpy
    img = bpy.data.images.new("palette", 32, 2, alpha=True)
    px = []
    for _row in range(2):  # Blender rows run bottom-up; both rows hold the same colours
        for name in NAMES:
            px.extend((*rgb(name), 1.0))
    img.pixels = px
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)
