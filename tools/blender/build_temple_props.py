"""Build low-poly PS1-era temple courtyard prop models for ShaolinClash.

Run headless with Blender 5.3.1:
  /Applications/Blender.app/Contents/MacOS/Blender --background \
      --python /Users/adrian/Documents/side-projects/ShaolinClash/tools/blender/build_temple_props.py

Outputs (in assets/models/):
  - prop_guardian_lion.glb
  - prop_incense_brazier.glb
  - prop_stone_toro.glb
  - prop_training_dummy.glb
  - temple_props.blend

Coordinate convention:
  Blender exports glTF with export_yup=True, mapping Blender (bx, by, bz)
  to Godot (bx, bz, -by). Therefore to_blender(gx, gy, gz) = (gx, -gz, gy).
  All props sit with their base resting at gy = 0.0, centered at (0, 0),
  facing +Z forward (toward the courtyard/camera).
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
OUT_DIR = os.path.join(PROJECT_ROOT, "assets", "models")


# ---------------------------------------------------------------------------
# Coordinate & Math Helpers
# ---------------------------------------------------------------------------

def to_blender(gx: float, gy: float, gz: float) -> Vector:
    """Convert Godot (X right, Y up, Z forward) to Blender (X right, Y back, Z up)."""
    return Vector((gx, -gz, gy))


def rot_godot_euler(rx_deg: float = 0.0, ry_deg: float = 0.0, rz_deg: float = 0.0) -> Matrix:
    """Build a 4x4 rotation matrix in Blender space matching Godot Euler degrees."""
    # Map Godot axes (gx, gy, gz) -> Blender (gx, -gz, gy)
    m_x = Matrix.Rotation(math.radians(rx_deg), 4, "X")
    m_y = Matrix.Rotation(math.radians(ry_deg), 4, "Z")
    m_z = Matrix.Rotation(math.radians(-rz_deg), 4, "Y")
    return m_y @ m_x @ m_z


# ---------------------------------------------------------------------------
# Scene & Material Setup
# ---------------------------------------------------------------------------

def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_materials() -> dict[str, bpy.types.Material]:
    """Create materials matching TempleArena.gd exact surface names."""
    specs = {
        "StoneDark":  ((0.25, 0.23, 0.22, 1.0), 0.90, 0.00, None, 0.0),
        "StoneLight": ((0.56, 0.51, 0.44, 1.0), 0.84, 0.00, None, 0.0),
        "StoneLion":  ((0.50, 0.47, 0.43, 1.0), 0.86, 0.00, None, 0.0),
        "WoodDark":   ((0.22, 0.13, 0.09, 1.0), 0.78, 0.00, None, 0.0),
        "WoodWarm":   ((0.45, 0.28, 0.15, 1.0), 0.72, 0.00, None, 0.0),
        "Crimson":    ((0.56, 0.11, 0.09, 1.0), 0.76, 0.00, None, 0.0),
        "Gold":       ((0.86, 0.66, 0.22, 1.0), 0.34, 0.88, None, 0.0),
        "Bronze":     ((0.38, 0.26, 0.15, 1.0), 0.44, 0.82, None, 0.0),
        "ToroGlow":   ((1.00, 0.78, 0.42, 1.0), 0.35, 0.00, (1.00, 0.56, 0.18, 1.0), 2.2),
    }
    mats: dict[str, bpy.types.Material] = {}
    for name, (base, rough, metal, emissive, em_strength) in specs.items():
        mat = bpy.data.materials.new(name=name)
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        if bsdf is not None:
            bsdf.inputs["Base Color"].default_value = base
            bsdf.inputs["Roughness"].default_value = rough
            bsdf.inputs["Metallic"].default_value = metal
            if emissive is not None and "Emission Color" in bsdf.inputs:
                bsdf.inputs["Emission Color"].default_value = emissive
                bsdf.inputs["Emission Strength"].default_value = em_strength
        mats[name] = mat
    return mats


# ---------------------------------------------------------------------------
# BMesh Geometry Primitives (all authored in Godot space!)
# ---------------------------------------------------------------------------

def apply_box_uvs(bm: bmesh.types.BMesh, scale: float = 1.0) -> None:
    """Assign deterministic tri-planar/box UVs so every face has valid UVs."""
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        n = face.normal
        ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
        for loop in face.loops:
            co = loop.vert.co
            if az >= ax and az >= ay:
                u, v = co.x * scale, co.y * scale
            elif ax >= ay:
                u, v = co.y * scale, co.z * scale
            else:
                u, v = co.x * scale, co.z * scale
            loop[uv_layer].uv = (u, v)


def finalize_mesh(
    name: str,
    bm: bmesh.types.BMesh,
    collection: bpy.types.Collection,
    mat_list: list[bpy.types.Material],
) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    apply_box_uvs(bm, scale=0.8)
    for face in bm.faces:
        face.smooth = False
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for mat in mat_list:
        mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    return obj


class PropBuilder:
    """Helper accumulating multi-material geometry in Godot coordinates."""

    def __init__(self, name: str, mats: dict[str, bpy.types.Material]):
        self.name = name
        self.mats = mats
        self.mat_order: list[str] = []
        self.mat_index_map: dict[str, int] = {}
        self.bm = bmesh.new()

    def _mat_idx(self, mat_name: str) -> int:
        if mat_name not in self.mat_index_map:
            self.mat_index_map[mat_name] = len(self.mat_order)
            self.mat_order.append(mat_name)
        return self.mat_index_map[mat_name]

    def _assign_mat(self, geom_verts: list[bmesh.types.BMVert], mat_name: str) -> None:
        idx = self._mat_idx(mat_name)
        vset = set(geom_verts)
        for f in self.bm.faces:
            if f.verts and all(v in vset for v in f.verts):
                f.material_index = idx

    def _tag_new_faces(self, prev_face_count: int, mat_name: str) -> None:
        idx = self._mat_idx(mat_name)
        self.bm.faces.ensure_lookup_table()
        for f in self.bm.faces[prev_face_count:]:
            f.material_index = idx

    def add_box(
        self,
        size: tuple[float, float, float],
        pos: tuple[float, float, float],
        mat_name: str,
        rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
        bevel: float = 0.0,
    ) -> None:
        sx, sy, sz = size
        prev = len(self.bm.faces)
        ret = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = ret["verts"]
        # Scale in Blender space (sx, sz, sy) because Godot Y is Blender Z
        scale_m = Matrix.Diagonal((sx, sz, sy, 1.0))
        bmesh.ops.transform(self.bm, matrix=scale_m, verts=verts)
        if bevel > 0.0:
            edges = list({e for v in verts for e in v.link_edges})
            bmesh.ops.bevel(
                self.bm,
                geom=edges,
                offset=bevel,
                segments=1,
                affect="EDGES",
                clamp_overlap=True,
            )
            # Re-gather all vertices added since? Better to transform via existingverts
        rot_m = rot_godot_euler(*rot_deg)
        trans_m = Matrix.Translation(to_blender(*pos))
        # Find verts of newly created faces if beveled, else use verts
        if bevel > 0.0:
            self.bm.faces.ensure_lookup_table()
            target_verts = list({v for f in self.bm.faces[prev:] for v in f.verts})
        else:
            target_verts = verts
        bmesh.ops.transform(self.bm, matrix=trans_m @ rot_m, verts=target_verts)
        self._tag_new_faces(prev, mat_name)

    def add_frustum(
        self,
        r_bottom: float,
        r_top: float,
        height: float,
        segments: int,
        pos: tuple[float, float, float],
        mat_name: str,
        rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
        cap_bottom: bool = True,
        cap_top: bool = True,
    ) -> None:
        """Cylinder/frustum centered vertically at pos (height along Godot Y)."""
        prev = len(self.bm.faces)
        ret = bmesh.ops.create_cone(
            self.bm,
            cap_ends=cap_bottom or cap_top,
            cap_tris=False,
            segments=segments,
            radius1=r_bottom,
            radius2=r_top,
            depth=height,
        )
        verts = ret["verts"]
        if not (cap_bottom and cap_top):
            self.bm.faces.ensure_lookup_table()
            to_del = []
            for f in self.bm.faces[prev:]:
                if not cap_bottom and f.normal.z < -0.9:
                    to_del.append(f)
                elif not cap_top and f.normal.z > 0.9:
                    to_del.append(f)
            if to_del:
                bmesh.ops.delete(self.bm, geom=to_del, context="FACES")
        rot_m = rot_godot_euler(*rot_deg)
        trans_m = Matrix.Translation(to_blender(*pos))
        bmesh.ops.transform(self.bm, matrix=trans_m @ rot_m, verts=verts)
        self._tag_new_faces(prev, mat_name)

    def add_lathe(
        self,
        profile_ry: list[tuple[float, float]],
        segments: int,
        mat_name: str,
        angle_offset_deg: float = 0.0,
        close_bottom: bool = False,
        close_top: bool = False,
    ) -> None:
        """Revolve a list of (radius, godot_y) points around the vertical Godot Y axis."""
        prev = len(self.bm.faces)
        idx = self._mat_idx(mat_name)
        rings: list[list[bmesh.types.BMVert]] = []
        off = math.radians(angle_offset_deg)
        for r, gy in profile_ry:
            ring = []
            for i in range(segments):
                ang = off + (2.0 * math.pi * i) / segments
                gx = math.cos(ang) * r
                gz = math.sin(ang) * r
                ring.append(self.bm.verts.new(to_blender(gx, gy, gz)))
            rings.append(ring)

        for r_i in range(len(rings) - 1):
            r0 = rings[r_i]
            r1 = rings[r_i + 1]
            for i in range(segments):
                j = (i + 1) % segments
                f = self.bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
                f.material_index = idx

        if close_bottom and len(rings[0]) >= 3:
            f = self.bm.faces.new(list(reversed(rings[0])))
            f.material_index = idx
        if close_top and len(rings[-1]) >= 3:
            f = self.bm.faces.new(rings[-1])
            f.material_index = idx

    def add_icosphere(
        self,
        radius: float,
        pos: tuple[float, float, float],
        mat_name: str,
        subdivisions: int = 1,
        scale: tuple[float, float, float] = (1.0, 1.0, 1.0),
        rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
    ) -> None:
        prev = len(self.bm.faces)
        ret = bmesh.ops.create_icosphere(self.bm, subdivisions=subdivisions, radius=radius)
        verts = ret["verts"]
        scale_m = Matrix.Diagonal((scale[0], scale[2], scale[1], 1.0))
        rot_m = rot_godot_euler(*rot_deg)
        trans_m = Matrix.Translation(to_blender(*pos))
        bmesh.ops.transform(self.bm, matrix=trans_m @ rot_m @ scale_m, verts=verts)
        self._tag_new_faces(prev, mat_name)

    def add_tube_along_points(
        self,
        points_godot: list[tuple[float, float, float]],
        radii: list[float],
        segments: int,
        mat_name: str,
        cap_start: bool = True,
        cap_end: bool = True,
    ) -> None:
        """Sweep a polygonal cross-section along a polyline in Godot coordinates."""
        idx = self._mat_idx(mat_name)
        pts = [to_blender(*p) for p in points_godot]
        rings: list[list[bmesh.types.BMVert]] = []
        up_ref = Vector((0.0, 0.0, 1.0))
        alt_ref = Vector((1.0, 0.0, 0.0))

        for k, p in enumerate(pts):
            if k == 0:
                tangent = (pts[1] - pts[0]).normalized()
            elif k == len(pts) - 1:
                tangent = (pts[-1] - pts[-2]).normalized()
            else:
                t1 = (pts[k] - pts[k - 1]).normalized()
                t2 = (pts[k + 1] - pts[k]).normalized()
                tangent = (t1 + t2)
                if tangent.length < 1e-5:
                    tangent = t1
                tangent.normalize()

            ref = up_ref if abs(tangent.dot(up_ref)) < 0.92 else alt_ref
            side = tangent.cross(ref).normalized()
            binorm = tangent.cross(side).normalized()
            r = radii[k]
            ring = []
            for i in range(segments):
                ang = (2.0 * math.pi * i) / segments
                offset = (side * math.cos(ang) + binorm * math.sin(ang)) * r
                ring.append(self.bm.verts.new(p + offset))
            rings.append(ring)

        for k in range(len(rings) - 1):
            r0 = rings[k]
            r1 = rings[k + 1]
            for i in range(segments):
                j = (i + 1) % segments
                f = self.bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
                f.material_index = idx

        if cap_start:
            f = self.bm.faces.new(list(reversed(rings[0])))
            f.material_index = idx
        if cap_end:
            f = self.bm.faces.new(rings[-1])
            f.material_index = idx

    def build(self, collection: bpy.types.Collection) -> bpy.types.Object:
        mat_list = [self.mats[m] for m in self.mat_order]
        return finalize_mesh(self.name, self.bm, collection, mat_list)


# ---------------------------------------------------------------------------
# 1. Guardian Lion (Shishi) — height ~2.05m, footprint ~1.0m x 1.05m, faces +Z
# ---------------------------------------------------------------------------

def build_guardian_lion(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = bpy.data.collections.new("prop_guardian_lion")
    bpy.context.scene.collection.children.link(col)
    pb = PropBuilder("GuardianLion", mats)

    # --- Multi-tiered carved lotus stone pedestal (y = 0.0 to 1.03) ---
    pb.add_box((0.98, 0.16, 1.04), (0.0, 0.08, 0.0), "StoneDark")
    pb.add_box((0.88, 0.08, 0.94), (0.0, 0.20, 0.0), "StoneLight")
    pb.add_box((0.76, 0.06, 0.82), (0.0, 0.27, 0.0), "StoneDark")
    # Recessed waisted drum shaft
    pb.add_box((0.68, 0.42, 0.74), (0.0, 0.51, 0.0), "StoneDark")
    # Subtle side carved relief panels
    for sx in (-1.0, 1.0):
        pb.add_box((0.04, 0.30, 0.50), (sx * 0.34, 0.51, 0.0), "StoneLight")
    for sz in (-1.0, 1.0):
        pb.add_box((0.46, 0.30, 0.04), (0.0, 0.51, sz * 0.37), "StoneLight")
    # Flared carved lotus collar (y = 0.72 to 0.89)
    pb.add_lathe(
        [(0.38, 0.72), (0.48, 0.78), (0.52, 0.86), (0.46, 0.89)],
        segments=8,
        mat_name="StoneLight",
        angle_offset_deg=22.5,
        close_bottom=True,
        close_top=True,
    )
    # Upper stepped cornice moldings (y = 0.89 to 1.03)
    pb.add_box((0.86, 0.07, 0.92), (0.0, 0.925, 0.0), "StoneDark")
    pb.add_box((0.78, 0.07, 0.84), (0.0, 0.995, 0.0), "StoneLight")

    # --- Seated Imperial Guardian Lion (y = 1.03 to 2.05, facing +Z) ---
    base_y = 1.03

    # Muscular curved hindquarters / torso rising toward chest
    pb.add_tube_along_points(
        [
            (0.0, base_y + 0.14, -0.22),
            (0.0, base_y + 0.28, -0.10),
            (0.0, base_y + 0.44, 0.04),
            (0.0, base_y + 0.56, 0.10),
        ],
        [0.21, 0.23, 0.24, 0.18],
        segments=8,
        mat_name="StoneLion",
    )

    # Folded muscular hind haunches
    for sx in (-1.0, 1.0):
        pb.add_icosphere(
            0.16,
            (sx * 0.19, base_y + 0.19, -0.12),
            "StoneLion",
            subdivisions=1,
            scale=(0.85, 1.05, 1.25),
        )
        # Rear paw tucked slightly forward
        pb.add_box((0.12, 0.07, 0.16), (sx * 0.21, base_y + 0.035, 0.02), "StoneLion")

    # Proud arched chest puff
    pb.add_icosphere(
        0.21,
        (0.0, base_y + 0.44, 0.14),
        "StoneLion",
        subdivisions=1,
        scale=(1.10, 1.05, 0.85),
    )

    # Front right leg planted firmly on slab
    pb.add_tube_along_points(
        [
            (-0.18, base_y + 0.42, 0.14),
            (-0.19, base_y + 0.23, 0.20),
            (-0.19, base_y + 0.06, 0.23),
        ],
        [0.095, 0.078, 0.088],
        segments=6,
        mat_name="StoneLion",
    )
    pb.add_box((0.14, 0.07, 0.16), (-0.19, base_y + 0.035, 0.26), "StoneLion")

    # Front left leg raised on embroidered stone brocade orb
    orb_pos = (0.19, base_y + 0.12, 0.25)
    pb.add_icosphere(0.12, orb_pos, "StoneLight", subdivisions=1)
    # Decorative gold brocade belt around orb
    pb.add_frustum(0.124, 0.124, 0.028, 8, orb_pos, "Gold", rot_deg=(18.0, 0.0, -12.0))
    pb.add_tube_along_points(
        [
            (0.18, base_y + 0.44, 0.14),
            (0.20, base_y + 0.31, 0.22),
            (0.19, base_y + 0.22, 0.26),
        ],
        [0.095, 0.076, 0.082],
        segments=6,
        mat_name="StoneLion",
    )
    pb.add_box((0.13, 0.06, 0.14), (0.19, base_y + 0.22, 0.27), "StoneLion", rot_deg=(24.0, 0.0, 0.0))

    # Sweeping tufted tail curling up the back
    pb.add_tube_along_points(
        [
            (0.0, base_y + 0.10, -0.34),
            (0.0, base_y + 0.24, -0.43),
            (0.0, base_y + 0.42, -0.41),
            (0.0, base_y + 0.54, -0.32),
        ],
        [0.06, 0.055, 0.065, 0.095],
        segments=6,
        mat_name="StoneLion",
    )
    pb.add_icosphere(0.085, (0.0, base_y + 0.58, -0.30), "StoneDark", subdivisions=0, scale=(1.0, 1.35, 0.9))

    # Guardian bell collar (Gold)
    pb.add_frustum(0.185, 0.195, 0.04, 8, (0.0, base_y + 0.58, 0.12), "Gold", rot_deg=(18.0, 0.0, 0.0))
    pb.add_icosphere(0.055, (0.0, base_y + 0.50, 0.29), "Gold", subdivisions=0)

    # Sculpted snarling lion head (y = 1.66 to 2.02)
    head_y = base_y + 0.72  # 1.75
    pb.add_icosphere(0.19, (0.0, head_y, 0.14), "StoneLion", subdivisions=1, scale=(1.12, 1.02, 1.08))
    # Wide snout / upper muzzle
    pb.add_box((0.24, 0.11, 0.18), (0.0, head_y - 0.02, 0.28), "StoneLion")
    # Dark nostrils/brow ridge
    pb.add_box((0.26, 0.055, 0.10), (0.0, head_y + 0.08, 0.28), "StoneDark")
    # Eyes (subtle recessed dark sockets with slight gleam)
    for sx in (-1.0, 1.0):
        pb.add_box((0.055, 0.05, 0.04), (sx * 0.095, head_y + 0.04, 0.29), "StoneDark")
    # Open snarling lower jaw
    pb.add_box((0.20, 0.06, 0.16), (0.0, head_y - 0.13, 0.27), "StoneLion", rot_deg=(20.0, 0.0, 0.0))
    # Inner dark mouth cavity
    pb.add_box((0.15, 0.055, 0.10), (0.0, head_y - 0.08, 0.28), "StoneDark")

    # Radial crown of low-poly curly mane tufts framing head and neck
    mane_angles = [-150, -115, -80, -45, 0, 45, 80, 115, 150]
    for i, ang_deg in enumerate(mane_angles):
        ang = math.radians(ang_deg)
        mx = math.sin(ang) * 0.22
        my = head_y + 0.08 + math.cos(ang) * 0.17
        mz = 0.07 - abs(math.sin(ang)) * 0.05
        # Keep top crown reaching ~2.05m
        mat = "StoneLion" if i % 2 == 0 else "StoneDark"
        pb.add_icosphere(0.078, (mx, my, mz), mat, subdivisions=0, scale=(0.95, 1.05, 0.90))

    # Rear neck mane curls
    for sx in (-0.15, 0.0, 0.15):
        pb.add_icosphere(0.085, (sx, head_y - 0.06, -0.05), "StoneDark", subdivisions=0)

    pb.build(col)
    return col


# ---------------------------------------------------------------------------
# 2. Incense Brazier (Bronze Ding Cauldron) — height ~1.38m, base radius ~0.82m
# ---------------------------------------------------------------------------

def build_incense_brazier(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = bpy.data.collections.new("prop_incense_brazier")
    bpy.context.scene.collection.children.link(col)
    pb = PropBuilder("IncenseBrazier", mats)

    # --- Octagonal carved stone plinth (y = 0.0 to 0.16) ---
    pb.add_lathe(
        [(0.82, 0.0), (0.82, 0.10), (0.74, 0.16)],
        segments=8,
        mat_name="StoneDark",
        angle_offset_deg=22.5,
        close_bottom=True,
        close_top=True,
    )

    # --- 3 outward-curved clawed tripod legs (120° apart, symmetric around +Z) ---
    for i in range(3):
        ang = math.radians(90.0 + i * 120.0)
        ca, sa = math.cos(ang), math.sin(ang)
        leg_pts = [
            (ca * 0.38, 0.78, sa * 0.38),
            (ca * 0.50, 0.60, sa * 0.50),
            (ca * 0.52, 0.38, sa * 0.52),
            (ca * 0.57, 0.21, sa * 0.57),
        ]
        leg_radii = [0.105, 0.092, 0.070, 0.086]
        pb.add_tube_along_points(leg_pts, leg_radii, segments=6, mat_name="Bronze")
        # Gold beast-mask knee cap and clawed foot pad resting on plinth y = 0.16
        pb.add_icosphere(0.085, (ca * 0.53, 0.58, sa * 0.53), "Gold", subdivisions=0, scale=(1.0, 1.1, 1.0))
        pb.add_frustum(0.095, 0.078, 0.06, 6, (ca * 0.57, 0.19, sa * 0.57), "Gold")

    # --- Deep flared ribbed bronze bowl with OPEN TOP cavity at y = 1.30 ---
    # Profile loops down outside -> up rim -> down inside to ember seat at y = 1.10
    bowl_profile = [
        (0.08, 0.66),
        (0.32, 0.68),
        (0.50, 0.78),
        (0.58, 0.94),
        (0.59, 1.12),
        (0.65, 1.28),
        (0.62, 1.32),
        (0.52, 1.32),
        (0.49, 1.26),
        (0.46, 1.10),
        (0.08, 1.08),
    ]
    pb.add_lathe(
        bowl_profile,
        segments=12,
        mat_name="Bronze",
        angle_offset_deg=15.0,
        close_bottom=True,
        close_top=True,
    )

    # Raised geometric taotie-style Gold relief band around mid-upper body
    pb.add_frustum(0.608, 0.608, 0.12, 12, (0.0, 1.03, 0.0), "Gold", cap_bottom=False, cap_top=False)
    # Subtle flared lotus rim lip accent
    pb.add_frustum(0.648, 0.658, 0.036, 12, (0.0, 1.29, 0.0), "Gold", cap_bottom=False, cap_top=False)

    # 6 protruding angular flange ribs around bowl
    for i in range(6):
        ang = math.radians(i * 60.0)
        ca, sa = math.cos(ang), math.sin(ang)
        pb.add_box(
            (0.055, 0.34, 0.085),
            (ca * 0.595, 1.00, sa * 0.595),
            "Gold",
            rot_deg=(0.0, math.degrees(-ang) + 90.0, 0.0),
        )

    # Two ornate arched upright loop handles on ±X (reaching ~1.38m)
    for sx in (-1.0, 1.0):
        handle_pts = [
            (sx * 0.56, 1.18, -0.09),
            (sx * 0.72, 1.28, -0.08),
            (sx * 0.74, 1.38, -0.04),
            (sx * 0.74, 1.38, 0.04),
            (sx * 0.72, 1.28, 0.08),
            (sx * 0.56, 1.18, 0.09),
        ]
        pb.add_tube_along_points(handle_pts, [0.038] * len(handle_pts), segments=6, mat_name="Gold")

    pb.build(col)
    return col


# ---------------------------------------------------------------------------
# 3. Stone Toro Lantern — height ~2.28m, base radius ~0.46m
# ---------------------------------------------------------------------------

def build_stone_toro(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = bpy.data.collections.new("prop_stone_toro")
    bpy.context.scene.collection.children.link(col)
    pb = PropBuilder("StoneToro", mats)

    # Flared lotus base (StoneDark, y = 0.0 to 0.34)
    pb.add_lathe(
        [(0.46, 0.0), (0.46, 0.12), (0.40, 0.18), (0.34, 0.28), (0.24, 0.34)],
        segments=6,
        mat_name="StoneDark",
        angle_offset_deg=30.0,
        close_bottom=True,
        close_top=True,
    )

    # Tapered hexagonal stone column (StoneLight, y = 0.34 to 1.18)
    pb.add_frustum(0.18, 0.145, 0.84, 6, (0.0, 0.76, 0.0), "StoneLight", rot_deg=(0.0, 30.0, 0.0))
    # Central decorative ring band (StoneDark)
    pb.add_frustum(0.195, 0.195, 0.09, 6, (0.0, 0.76, 0.0), "StoneDark", rot_deg=(0.0, 30.0, 0.0))

    # Stepped lotus platform tray (StoneDark, y = 1.18 to 1.38)
    pb.add_lathe(
        [(0.17, 1.18), (0.29, 1.24), (0.36, 1.32), (0.33, 1.38)],
        segments=6,
        mat_name="StoneDark",
        angle_offset_deg=30.0,
        close_bottom=True,
        close_top=True,
    )

    # Hexagonal open-window firebox chamber (y = 1.38 to 1.70)
    for i in range(6):
        ang = math.radians(30.0 + i * 60.0)
        px = math.cos(ang) * 0.24
        pz = math.sin(ang) * 0.24
        pb.add_box((0.062, 0.30, 0.062), (px, 1.53, pz), "StoneLight", rot_deg=(0.0, -30.0 - i * 60.0, 0.0))

    # ToroGlow inner lantern core centered at y = 1.52
    pb.add_frustum(0.15, 0.15, 0.24, 6, (0.0, 1.52, 0.0), "ToroGlow", rot_deg=(0.0, 30.0, 0.0))

    # Top firebox frame ring (StoneLight)
    pb.add_frustum(0.29, 0.31, 0.06, 6, (0.0, 1.69, 0.0), "StoneLight", rot_deg=(0.0, 30.0, 0.0))

    # Sweeping upturned 6-sided pagoda roof cap (StoneDark, y = 1.72 to 2.08)
    pb.add_lathe(
        [(0.52, 1.72), (0.48, 1.77), (0.33, 1.88), (0.20, 1.99), (0.12, 2.08)],
        segments=6,
        mat_name="StoneDark",
        angle_offset_deg=30.0,
        close_bottom=True,
        close_top=True,
    )
    # Upturned eave corner tips (warabi-te curls)
    for i in range(6):
        ang = math.radians(30.0 + i * 60.0)
        ex = math.cos(ang) * 0.51
        ez = math.sin(ang) * 0.51
        pb.add_box((0.065, 0.08, 0.09), (ex, 1.77, ez), "StoneDark", rot_deg=(18.0, -math.degrees(ang) + 90.0, 0.0))

    # Carved lotus bud finial (Gold, y = 2.08 to 2.28)
    pb.add_lathe(
        [(0.11, 2.08), (0.12, 2.11), (0.075, 2.15), (0.085, 2.19), (0.035, 2.25), (0.008, 2.28)],
        segments=6,
        mat_name="Gold",
        angle_offset_deg=30.0,
        close_bottom=True,
        close_top=True,
    )

    pb.build(col)
    return col


# ---------------------------------------------------------------------------
# 4. Training Dummy (Muk Yan Jong) — height ~1.90m, width ~1.20m, faces +Z
# ---------------------------------------------------------------------------

def build_training_dummy(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = bpy.data.collections.new("prop_training_dummy")
    bpy.context.scene.collection.children.link(col)
    pb = PropBuilder("TrainingDummy", mats)

    # --- Mortise-and-tenon heavy dark timber floor base (WoodDark) ---
    pb.add_box((1.20, 0.12, 0.22), (0.0, 0.06, -0.06), "WoodDark")
    pb.add_box((0.24, 0.12, 0.94), (0.0, 0.06, 0.0), "WoodDark")
    # Front corner mortise gusset blocks
    for sx in (-1.0, 1.0):
        pb.add_box((0.12, 0.09, 0.14), (sx * 0.48, 0.16, 0.02), "WoodDark")

    # Side support uprights
    for sx in (-1.0, 1.0):
        pb.add_box((0.11, 1.50, 0.11), (sx * 0.48, 0.85, -0.08), "WoodDark")
        # Tenon cap block
        pb.add_box((0.14, 0.06, 0.14), (sx * 0.48, 1.62, -0.08), "WoodDark")

    # Twin horizontal crossbars holding trunk
    for cy in (0.78, 1.24):
        pb.add_box((1.18, 0.10, 0.08), (0.0, cy, -0.08), "WoodDark")
        # End pegs
        for sx in (-1.0, 1.0):
            pb.add_box((0.04, 0.14, 0.05), (sx * 0.56, cy, -0.08), "WoodWarm")

    # --- Faceted hardwood dummy trunk (WoodWarm, y = 0.12 to 1.90) ---
    pb.add_frustum(0.135, 0.132, 1.72, 10, (0.0, 0.98, 0.0), "WoodWarm")
    # Domed top crown
    pb.add_frustum(0.132, 0.095, 0.06, 10, (0.0, 1.87, 0.0), "WoodWarm")
    # Gold cap band near top
    pb.add_frustum(0.138, 0.138, 0.055, 10, (0.0, 1.78, 0.0), "Gold")

    # Crimson cloth wrap around striking zone + waist sash
    pb.add_frustum(0.142, 0.142, 0.22, 10, (0.0, 1.56, 0.0), "Crimson")
    pb.add_frustum(0.141, 0.141, 0.075, 10, (0.0, 0.96, 0.0), "Crimson")

    # --- Two staggered tapered upper wooden arms protruding +Z ---
    # Upper-left arm
    pb.add_tube_along_points(
        [
            (-0.07, 1.50, 0.06),
            (-0.11, 1.51, 0.28),
            (-0.14, 1.52, 0.50),
        ],
        [0.048, 0.040, 0.030],
        segments=6,
        mat_name="WoodWarm",
    )
    # Upper-right arm (slightly lower & staggered)
    pb.add_tube_along_points(
        [
            (0.07, 1.42, 0.06),
            (0.11, 1.43, 0.28),
            (0.14, 1.44, 0.50),
        ],
        [0.048, 0.040, 0.030],
        segments=6,
        mat_name="WoodWarm",
    )

    # --- Central thrusting arm protruding +Z ---
    pb.add_tube_along_points(
        [
            (0.0, 1.12, 0.06),
            (0.0, 1.13, 0.27),
            (0.0, 1.14, 0.48),
        ],
        [0.050, 0.041, 0.032],
        segments=6,
        mat_name="WoodWarm",
    )

    # --- Bent lower kicking leg with foot peg ---
    pb.add_tube_along_points(
        [
            (0.0, 0.62, 0.07),
            (0.0, 0.47, 0.34),
            (0.0, 0.18, 0.46),
        ],
        [0.062, 0.055, 0.046],
        segments=6,
        mat_name="WoodWarm",
    )
    # Dark knee collar & foot peg tip
    pb.add_box((0.12, 0.07, 0.07), (0.0, 0.47, 0.34), "WoodDark", rot_deg=(28.0, 0.0, 0.0))
    pb.add_box((0.11, 0.06, 0.12), (0.0, 0.16, 0.50), "WoodDark")

    pb.build(col)
    return col


# ---------------------------------------------------------------------------
# Export & Reporting
# ---------------------------------------------------------------------------

def count_triangles(obj: bpy.types.Object) -> int:
    mesh = obj.data
    total = 0
    for poly in mesh.polygons:
        n = len(poly.vertices)
        if n >= 3:
            total += n - 2
    return total


def export_collection_glb(col: bpy.types.Collection, filepath: str) -> int:
    bpy.ops.object.select_all(action="DESELECT")
    tris = 0
    for obj in col.objects:
        if obj.type == "MESH":
            obj.select_set(True)
            tris += count_triangles(obj)

    bpy.ops.export_scene.gltf(
        filepath=filepath,
        use_selection=True,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
    )
    return tris


def main() -> None:
    os.makedirs(OUT_DIR, exist_ok=True)
    clear_scene()
    mats = make_materials()

    builders = [
        ("prop_guardian_lion", build_guardian_lion),
        ("prop_incense_brazier", build_incense_brazier),
        ("prop_stone_toro", build_stone_toro),
        ("prop_training_dummy", build_training_dummy),
    ]

    collections: list[tuple[str, bpy.types.Collection]] = []
    report: list[tuple[str, int, int]] = []

    for prop_name, builder_fn in builders:
        col = builder_fn(mats)
        collections.append((prop_name, col))
        glb_path = os.path.join(OUT_DIR, f"{prop_name}.glb")
        tris = export_collection_glb(col, glb_path)
        size_bytes = os.path.getsize(glb_path)
        report.append((f"{prop_name}.glb", tris, size_bytes))

    # Arrange props side-by-side inside temple_props.blend for convenient inspection
    # (does not affect the already-exported origin-centered GLB files!)
    offsets_x = [-3.6, -1.2, 1.2, 3.6]
    for (prop_name, col), ox in zip(collections, offsets_x):
        for obj in col.objects:
            obj.location.x += ox

    blend_path = os.path.join(OUT_DIR, "temple_props.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)

    print("=== ShaolinClash Temple Props Export Summary ===")
    for fname, tris, sz in report:
        print(f"  {fname:28s} | {tris:4d} tris | {sz:6d} bytes ({sz / 1024:.1f} KB)")
    blend_sz = os.path.getsize(blend_path)
    print(f"  {'temple_props.blend':28s} | gallery   | {blend_sz:6d} bytes ({blend_sz / 1024:.1f} KB)")
    print("================================================")


if __name__ == "__main__":
    main()
