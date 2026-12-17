"""Art checks run on every build: triangle budget and floating parts.

A part counts as attached if it intersects, touches (within TOUCH) or sits
inside another part. Every part must connect to the largest part through
such contacts, or it is reported as floating.
"""
from mathutils import Vector
from mathutils.bvhtree import BVHTree

TOUCH = 0.02  # ref units (about 1.5 cm on a character)
PLAYER_MAX_TRIS = 1000
CHARACTER_MIN_TRIS = 300
RAY_DIR = Vector((0.123, 0.987, 0.31)).normalized()


def _bvh(part):
    return BVHTree.FromPolygons(part.verts, part.faces, all_triangles=False)


def _inside(tree, point):
    """Ray parity test against a closed part."""
    hits, origin = 0, point.copy()
    for _ in range(32):
        loc, _n, _i, _d = tree.ray_cast(origin, RAY_DIR)
        if loc is None:
            break
        hits += 1
        origin = loc + RAY_DIR * 1e-5
    return hits % 2 == 1


def _close(tree, verts):
    for v in verts:
        hit = tree.find_nearest(v, TOUCH)
        if hit[0] is not None:
            return True
    return False


def _touching(a, b, ta, tb):
    if ta.overlap(tb):
        return True
    if _close(tb, a.verts) or _close(ta, b.verts):
        return True
    ca = sum(a.verts, Vector()) / len(a.verts)
    cb = sum(b.verts, Vector()) / len(b.verts)
    return _inside(tb, ca) or _inside(ta, cb)


def floating_parts(model):
    parts = model.parts
    trees = [_bvh(p) for p in parts]
    boxes = []
    for p in parts:
        lo = Vector((min(v[i] for v in p.verts) for i in range(3)))
        hi = Vector((max(v[i] for v in p.verts) for i in range(3)))
        boxes.append((lo, hi))
    links = {i: set() for i in range(len(parts))}
    for i in range(len(parts)):
        for j in range(i + 1, len(parts)):
            (la, ha), (lb, hb) = boxes[i], boxes[j]
            if any(la[k] > hb[k] + TOUCH or lb[k] > ha[k] + TOUCH for k in range(3)):
                continue
            if _touching(parts[i], parts[j], trees[i], trees[j]):
                links[i].add(j)
                links[j].add(i)
    start = max(range(len(parts)), key=lambda i: _volume(boxes[i]))
    seen, todo = {start}, [start]
    while todo:
        for n in links[todo.pop()]:
            if n not in seen:
                seen.add(n)
                todo.append(n)
    return [parts[i].label for i in range(len(parts)) if i not in seen]


def _volume(box):
    d = box[1] - box[0]
    return d.x * d.y * d.z


def report(model):
    floating = floating_parts(model)
    tris = model.tris()
    problems = []
    if floating:
        problems.append("floating parts: " + ", ".join(floating))
    if model.kind == "player" and tris >= PLAYER_MAX_TRIS:
        problems.append("%d triangles (players must stay under %d)" % (tris, PLAYER_MAX_TRIS))
    if model.kind in ("player", "enemy") and tris < CHARACTER_MIN_TRIS:
        problems.append("%d triangles (characters need at least %d)" % (tris, CHARACTER_MIN_TRIS))
    return {"tris": tris, "parts": len(model.parts), "kind": model.kind,
            "floating": floating, "problems": problems}


def self_test():
    """Proves the checker catches a gap and accepts a touch. Raises if not."""
    from kit import Model
    m = Model("selftest")
    g = m.group("body")
    g.box(1, 1, 1, "dark", (0, 0, 0))
    g.box(1, 1, 1, "dark", (1.0, 0, 0))   # touching face to face
    g.ball(0.1, "dark", (0.2, 0.1, 0))     # buried inside the first box
    g.box(0.2, 0.2, 0.2, "dark", (3.0, 0, 0))  # floating
    found = floating_parts(m)
    if found != ["body/3:dark"]:
        raise AssertionError("floating-part check is broken: %s" % found)
