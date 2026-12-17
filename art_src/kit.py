"""Low-poly modelling kit. Shapes are written in "ref space" (x right as
seen from the front, y up, z towards the viewer), matching the three.js
references in reference/. Export converts to Blender/glTF so the model faces
Godot's -Z.

A Model has Groups (joints: body, hip_L, arm_R ...). Each group becomes one
mesh object whose origin is the joint, so Godot can animate it.
"""
import math
import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

import palette

# ref (xr, yr, zr) -> Blender (-xr, zr, yr): turn 180 degrees and go Z-up.
CONV = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))


def trs(pos=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    s = Matrix.Diagonal((*scale, 1.0))
    return Matrix.Translation(Vector(pos)) @ Euler(rot, "XYZ").to_matrix().to_4x4() @ s


class Part:
    def __init__(self, label, group, verts, faces, color, glow):
        self.label, self.group, self.color, self.glow = label, group, color, glow
        self.verts, self.faces = verts, faces  # verts in ref world space

    def tris(self):
        return sum(len(f) - 2 for f in self.faces)


class Group:
    def __init__(self, model, name, parent, matrix):
        self.model, self.name, self.parent, self.matrix = model, name, parent, matrix

    def joint(self, name, pos=(0, 0, 0), rot=(0, 0, 0)):
        return self.model.group(name, self, pos, rot)

    def _add(self, bm, color, pos, rot, scale, glow):
        palette.index_of(color)  # fails fast on unknown colours
        m = self.matrix @ trs(pos, rot, scale)
        bm.verts.index_update()
        verts = [m @ v.co for v in bm.verts]
        faces = [[v.index for v in f.verts] for f in bm.faces]
        bm.free()
        label = "%s/%d:%s" % (self.name, len(self.model.parts), color)
        part = Part(label, self, verts, faces, color, glow)
        self.model.parts.append(part)
        return part

    # Primitives mirror three.js geometry so the reference ports 1:1.
    def box(self, w, h, d, color, pos, rot=(0, 0, 0), glow=False):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        return self._add(bm, color, pos, rot, (w, h, d), glow)

    def tube(self, rt, rb, h, color, pos, segs=5, rot=(0, 0, 0), scale=(1, 1, 1), glow=False):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=True, segments=segs,
                              radius1=rb, radius2=rt, depth=h,
                              matrix=Matrix.Rotation(-math.pi / 2, 4, "X"))
        return self._add(bm, color, pos, rot, scale, glow)

    def taper(self, wt, wb, h, d, color, pos, rot=(0, 0, 0)):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=True, segments=4,
                              radius1=wb * 0.707, radius2=wt * 0.707, depth=h,
                              matrix=Matrix.Rotation(-math.pi / 2, 4, "X"))
        bmesh.ops.rotate(bm, verts=bm.verts, matrix=Matrix.Rotation(math.pi / 4, 3, "Y"))
        return self._add(bm, color, pos, rot, (1, 1, d), False)

    def ball(self, r, color, pos, detail=0, scale=(1, 1, 1), rot=(0, 0, 0), glow=False):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=detail + 1, radius=r)
        return self._add(bm, color, pos, rot, scale, glow)

    def disc(self, r, color, pos, segs=8, rot=(0, 0, 0), glow=False):
        bm = bmesh.new()
        bmesh.ops.create_circle(bm, cap_ends=True, cap_tris=True, segments=segs, radius=r)
        return self._add(bm, color, pos, rot, (1, 1, 1), glow)

    def torus(self, big, small, color, pos, radial=4, tubular=8, rot=(0, 0, 0)):
        bm = bmesh.new()
        ring = []
        for j in range(tubular):
            u = j / tubular * math.tau
            row = []
            for i in range(radial):
                v = i / radial * math.tau
                k = big + small * math.cos(v)
                row.append(bm.verts.new((k * math.cos(u), k * math.sin(u), small * math.sin(v))))
            ring.append(row)
        for j in range(tubular):
            for i in range(radial):
                a, b = ring[j][i], ring[(j + 1) % tubular][i]
                c, d = ring[(j + 1) % tubular][(i + 1) % radial], ring[j][(i + 1) % radial]
                bm.faces.new((a, b, c, d))
        return self._add(bm, color, pos, rot, (1, 1, 1), False)

    def sheet(self, points, quads, color, pos=(0, 0, 0), rot=(0, 0, 0)):
        """Free-form open surface: points in local space, quads as index lists."""
        bm = bmesh.new()
        vs = [bm.verts.new(p) for p in points]
        for q in quads:
            bm.faces.new([vs[i] for i in q])
        return self._add(bm, color, pos, rot, (1, 1, 1), False)


class Model:
    def __init__(self, name, scale=1.0, kind="character"):
        self.name, self.scale, self.kind = name, scale, kind
        self.groups, self.parts = {}, []

    def group(self, name, parent=None, pos=(0, 0, 0), rot=(0, 0, 0)):
        base = parent.matrix if parent else Matrix.Identity(4)
        g = Group(self, name, parent, base @ trs(pos, rot))
        self.groups[name] = g
        return g

    def tris(self):
        return sum(p.tris() for p in self.parts)

    def build_objects(self):
        """Creates one Blender object per group and returns them."""
        objs = {}
        s = Matrix.Scale(self.scale, 4)
        for g in self.groups.values():  # dict keeps creation order: parents first
            parts = [p for p in self.parts if p.group is g]
            # Scale lives in the vertices and joint offsets, not on nodes.
            world = CONV @ s @ g.matrix @ s.inverted() @ CONV.inverted()
            mesh = None
            if parts:
                mesh = bpy.data.meshes.new(g.name)
                bm = bmesh.new()
                uv = bm.loops.layers.uv.new("UVMap")
                inv = g.matrix.inverted()
                for p in parts:
                    vs = [bm.verts.new(CONV @ s @ (inv @ v)) for v in p.verts]
                    coord = palette.uv_for(p.color, p.glow)
                    for f in p.faces:
                        face = bm.faces.new([vs[i] for i in f])
                        for loop in face.loops:
                            loop[uv].uv = coord
                bm.to_mesh(mesh)
                bm.free()
            obj = bpy.data.objects.new(g.name, mesh)
            bpy.context.scene.collection.objects.link(obj)
            if g.parent is not None:
                obj.parent = objs[g.parent.name]
            obj.matrix_world = world
            objs[g.name] = obj
        return objs
