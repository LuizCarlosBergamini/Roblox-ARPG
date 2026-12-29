"""Faceted low-poly building blocks for the map kit. Units: 1 = 1 stud. Z up, +Y = Roblox -Z.

Every shape is its own closed shell, so a piece stays watertight however shapes overlap. The camera side is
+X / -Y in Blender (Roblox +X / +Z).
"""

import math

import bpy  # must come before bmesh
import bmesh
from mathutils import Matrix, Vector

import palette

# Baked cel shading: faces turned away from this light use the shadow swatch.
LIGHT = Vector((0.45, -0.35, 0.82)).normalized()
SHADOW_BELOW = 0.35


class Piece:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")

    def _paint(self, faces, color):
        self.bm.normal_update()
        for face in faces:
            coords = palette.uv(color, shadow=face.normal.dot(LIGHT) < SHADOW_BELOW)
            for loop in face.loops:
                loop[self.uv].uv = coords

    def _finish(self, verts, color, outline):
        faces = list({face for vert in verts for face in vert.link_faces})
        self._paint(faces, color)
        if outline:
            self._outline(faces, outline)

    def _outline(self, faces, thickness):
        """Inverted hull: a slightly bigger copy, faces turned inward, in ink."""
        self.bm.normal_update()
        verts = {vert for face in faces for vert in face.verts}
        copies = {}
        for vert in verts:
            # Offset so every adjacent face moves out by `thickness` (keeps corners closed).
            normal = vert.normal
            cosine = min((normal.dot(face.normal) for face in vert.link_faces), default=1)
            copies[vert] = self.bm.verts.new(vert.co + normal * (thickness / max(cosine, 0.35)))
        for face in faces:
            shell = self.bm.faces.new([copies[vert] for vert in reversed(face.verts)])
            for loop in shell.loops:
                loop[self.uv].uv = palette.uv("ink")

    def box(self, center, size, color, bevel=0.0, rot_z=0.0, outline=0.0):
        matrix = Matrix.Translation(center) @ Matrix.Rotation(rot_z, 4, "Z") @ Matrix.Diagonal((*size, 1))
        verts = bmesh.ops.create_cube(self.bm, size=1.0, matrix=matrix)["verts"]
        if bevel > 0:
            edges = list({edge for vert in verts for edge in vert.link_edges})
            result = bmesh.ops.bevel(
                self.bm, geom=edges, offset=bevel, segments=1, affect="EDGES", profile=0.5
            )
            verts = [v for v in verts if v.is_valid] + result["verts"]
        self._finish([v for v in verts if v.is_valid], color, outline)

    def prism(self, center, radius, height, color, sides=8, top_radius=None, outline=0.0):
        """Vertical closed cylinder or cone; `center` is the middle of the prism."""
        verts = bmesh.ops.create_cone(
            self.bm,
            cap_ends=True,
            segments=sides,
            radius1=radius,
            radius2=radius if top_radius is None else top_radius,
            depth=height,
            matrix=Matrix.Translation(center) @ Matrix.Rotation(math.pi / sides, 4, "Z"),
        )["verts"]
        self._finish(verts, color, outline)

    def rod(self, start, end, radius, color, sides=6, outline=0.0):
        """Closed cylinder between two points."""
        start, end = Vector(start), Vector(end)
        axis = end - start
        turn = Vector((0, 0, 1)).rotation_difference(axis.normalized()).to_matrix().to_4x4()
        verts = bmesh.ops.create_cone(
            self.bm,
            cap_ends=True,
            segments=sides,
            radius1=radius,
            radius2=radius,
            depth=axis.length,
            matrix=Matrix.Translation((start + end) / 2) @ turn,
        )["verts"]
        self._finish(verts, color, outline)

    def triangles(self):
        return sum(len(face.verts) - 2 for face in self.bm.faces)

    def to_object(self, material):
        mesh = bpy.data.meshes.new(self.name)
        bm = self.bm.copy()
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bm.to_mesh(mesh)
        bm.free()
        mesh.materials.append(material)
        return bpy.data.objects.new(self.name, mesh)
