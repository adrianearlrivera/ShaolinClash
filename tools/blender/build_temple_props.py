"""Build PS2-era temple courtyard prop models for ShaolinClash.

Run headless with Blender 5.3.1:
  /Applications/Blender.app/Contents/MacOS/Blender --background \
      --python /Users/adrian/Documents/side-projects/ShaolinClash/tools/blender/build_temple_props.py

Outputs:
  In assets/models/:
    - prop_guardian_lion.glb
    - prop_incense_brazier.glb
    - prop_stone_toro.glb
    - prop_training_dummy.glb
  In tools/blender/source/:
    - temple_props.blend

Coordinate convention:
  Blender exports glTF with export_yup=True, mapping Blender (bx, by, bz)
  to Godot (bx, bz, -by). Therefore to_blender(gx, gy, gz) = (gx, -gz, gy).
  All props sit with their base resting at gy = 0.0, centered at (0, 0),
  facing +Z forward (toward the courtyard/camera).
"""

import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
OUT_DIR = os.path.join(PROJECT_ROOT, "assets", "models")
SOURCE_DIR = os.path.join(SCRIPT_DIR, "source")


# ---------------------------------------------------------------------------
# Coordinate & Math Helpers
# ---------------------------------------------------------------------------

def to_blender(gx: float, gy: float, gz: float) -> Vector:
    """Convert Godot (X right, Y up, Z forward) to Blender (X right, Y back, Z up)."""
    return Vector((gx, -gz, gy))


def rot_godot_euler(rx_deg: float = 0.0, ry_deg: float = 0.0, rz_deg: float = 0.0) -> Matrix:
    """Build a 4x4 rotation matrix in Blender space matching Godot Euler degrees."""
    m_x = Matrix.Rotation(math.radians(rx_deg), 4, "X")
    m_y = Matrix.Rotation(math.radians(ry_deg), 4, "Z")
    m_z = Matrix.Rotation(math.radians(-rz_deg), 4, "Y")
    return m_y @ m_x @ m_z


def _catmull_rom_scalar(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
    t2 = t * t
    t3 = t2 * t
    return 0.5 * (
        (2.0 * p1)
        + (-p0 + p2) * t
        + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
        + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
    )


def sample_catmull_rom(
    points: list[tuple[float, float, float]],
    radii: list[float],
    steps_per_seg: int = 3,
) -> tuple[list[tuple[float, float, float]], list[float]]:
    """Interpolate a smooth Catmull-Rom curve through 3D Godot points and radii."""
    n = len(points)
    if n < 2 or steps_per_seg <= 1:
        return points, radii
    out_pts: list[tuple[float, float, float]] = []
    out_rad: list[float] = []
    for i in range(n - 1):
        p0 = points[max(i - 1, 0)]
        p1 = points[i]
        p2 = points[i + 1]
        p3 = points[min(i + 2, n - 1)]
        r0 = radii[max(i - 1, 0)]
        r1 = radii[i]
        r2 = radii[i + 1]
        r3 = radii[min(i + 2, n - 1)]
        count = steps_per_seg if i < n - 2 else steps_per_seg + 1
        for s in range(count):
            t = s / float(steps_per_seg)
            pt = (
                _catmull_rom_scalar(p0[0], p1[0], p2[0], p3[0], t),
                _catmull_rom_scalar(p0[1], p1[1], p2[1], p3[1], t),
                _catmull_rom_scalar(p0[2], p1[2], p2[2], p3[2], t),
            )
            rr = max(0.004, _catmull_rom_scalar(r0, r1, r2, r3, t))
            out_pts.append(pt)
            out_rad.append(rr)
    return out_pts, out_rad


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

def apply_box_uvs(bm: bmesh.types.BMesh, scale: float = 0.8) -> None:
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

    def _tag_new_faces(self, prev_face_count: int, mat_name: str, smooth: bool = False) -> None:
        idx = self._mat_idx(mat_name)
        self.bm.faces.ensure_lookup_table()
        for f in self.bm.faces[prev_face_count:]:
            f.material_index = idx
            f.smooth = smooth

    def add_box(
        self,
        size: tuple[float, float, float],
        pos: tuple[float, float, float],
        mat_name: str,
        rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
        bevel: float = 0.0,
        bevel_segments: int = 1,
        smooth: bool = False,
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
                segments=bevel_segments,
                affect="EDGES",
                clamp_overlap=True,
            )
            self.bm.faces.ensure_lookup_table()
            target_verts = list({v for f in self.bm.faces[prev:] for v in f.verts})
        else:
            target_verts = verts
        rot_m = rot_godot_euler(*rot_deg)
        trans_m = Matrix.Translation(to_blender(*pos))
        bmesh.ops.transform(self.bm, matrix=trans_m @ rot_m, verts=target_verts)
        self._tag_new_faces(prev, mat_name, smooth=smooth)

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
        smooth: bool = True,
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

        idx = self._mat_idx(mat_name)
        self.bm.faces.ensure_lookup_table()
        for f in self.bm.faces[prev:]:
            f.material_index = idx
            # Keep flat end caps crisp while curving side walls
            f.smooth = smooth and (abs(f.normal.z) < 0.9)

        rot_m = rot_godot_euler(*rot_deg)
        trans_m = Matrix.Translation(to_blender(*pos))
        bmesh.ops.transform(self.bm, matrix=trans_m @ rot_m, verts=verts)

    def add_lathe(
        self,
        profile_ry: list[tuple[float, float]],
        segments: int,
        mat_name: str,
        angle_offset_deg: float = 0.0,
        close_bottom: bool = False,
        close_top: bool = False,
        smooth: bool = True,
        pos: tuple[float, float, float] = (0.0, 0.0, 0.0),
    ) -> None:
        """Revolve a list of (radius, godot_y) points around the vertical Godot Y axis."""
        idx = self._mat_idx(mat_name)
        rings: list[list[bmesh.types.BMVert]] = []
        off = math.radians(angle_offset_deg)
        ox, oy, oz = pos
        for r, gy in profile_ry:
            ring = []
            for i in range(segments):
                ang = off + (2.0 * math.pi * i) / segments
                gx = ox + math.cos(ang) * r
                gz = oz + math.sin(ang) * r
                ring.append(self.bm.verts.new(to_blender(gx, oy + gy, gz)))
            rings.append(ring)

        for r_i in range(len(rings) - 1):
            r0 = rings[r_i]
            r1 = rings[r_i + 1]
            # Detect near-horizontal shelves/rims so flat ledges stay crisp
            dr = abs(profile_ry[r_i + 1][0] - profile_ry[r_i][0])
            dy = abs(profile_ry[r_i + 1][1] - profile_ry[r_i][1])
            face_smooth = smooth and (dy > 0.004 or dr < 0.015)
            for i in range(segments):
                j = (i + 1) % segments
                f = self.bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
                f.material_index = idx
                f.smooth = face_smooth

        if close_bottom and len(rings[0]) >= 3:
            f = self.bm.faces.new(list(reversed(rings[0])))
            f.material_index = idx
            f.smooth = False
        if close_top and len(rings[-1]) >= 3:
            f = self.bm.faces.new(rings[-1])
            f.material_index = idx
            f.smooth = False

    def add_uvsphere(
        self,
        radius: float,
        pos: tuple[float, float, float],
        mat_name: str,
        segments: int = 10,
        ring_count: int = 6,
        scale: tuple[float, float, float] = (1.0, 1.0, 1.0),
        rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
        smooth: bool = True,
    ) -> None:
        prev = len(self.bm.faces)
        ret = bmesh.ops.create_uvsphere(
            self.bm, u_segments=segments, v_segments=ring_count, radius=radius
        )
        verts = ret["verts"]
        scale_m = Matrix.Diagonal((scale[0], scale[2], scale[1], 1.0))
        rot_m = rot_godot_euler(*rot_deg)
        trans_m = Matrix.Translation(to_blender(*pos))
        bmesh.ops.transform(self.bm, matrix=trans_m @ rot_m @ scale_m, verts=verts)
        self._tag_new_faces(prev, mat_name, smooth=smooth)

    def add_torus(
        self,
        major_radius: float,
        minor_radius: float,
        pos: tuple[float, float, float],
        mat_name: str,
        major_segments: int = 16,
        minor_segments: int = 8,
        rot_deg: tuple[float, float, float] = (0.0, 0.0, 0.0),
        scale: tuple[float, float, float] = (1.0, 1.0, 1.0),
        smooth: bool = True,
    ) -> None:
        """Create a closed torus centered at pos (lying flat in Godot XZ plane)."""
        idx = self._mat_idx(mat_name)
        rings: list[list[bmesh.types.BMVert]] = []
        scale_m = Matrix.Diagonal((scale[0], scale[2], scale[1], 1.0))
        rot_m = rot_godot_euler(*rot_deg)
        trans_m = Matrix.Translation(to_blender(*pos))
        xform = trans_m @ rot_m @ scale_m

        for i in range(major_segments):
            theta = (2.0 * math.pi * i) / major_segments
            ct, st = math.cos(theta), math.sin(theta)
            ring = []
            for j in range(minor_segments):
                phi = (2.0 * math.pi * j) / minor_segments
                cp, sp = math.cos(phi), math.sin(phi)
                rr = major_radius + minor_radius * cp
                gx = rr * ct
                gy = minor_radius * sp
                gz = rr * st
                ring.append(self.bm.verts.new(xform @ to_blender(gx, gy, gz)))
            rings.append(ring)

        for i in range(major_segments):
            r0 = rings[i]
            r1 = rings[(i + 1) % major_segments]
            for j in range(minor_segments):
                jn = (j + 1) % minor_segments
                f = self.bm.faces.new((r0[j], r1[j], r1[jn], r0[jn]))
                f.material_index = idx
                f.smooth = smooth

    def add_tube_along_points(
        self,
        points_godot: list[tuple[float, float, float]],
        radii: list[float],
        segments: int,
        mat_name: str,
        cap_start: bool = True,
        cap_end: bool = True,
        smooth: bool = True,
        steps_per_seg: int = 1,
    ) -> None:
        """Sweep a circular cross-section along a polyline (optionally Catmull-Rom smoothed)."""
        if steps_per_seg > 1 and len(points_godot) >= 2:
            points_godot, radii = sample_catmull_rom(points_godot, radii, steps_per_seg)

        idx = self._mat_idx(mat_name)
        pts = [to_blender(*p) for p in points_godot]
        rings: list[list[bmesh.types.BMVert]] = []

        # Parallel transport frame to prevent twisting along curved paths
        t0 = (pts[1] - pts[0]).normalized()
        ref = Vector((0.0, 0.0, 1.0)) if abs(t0.dot(Vector((0.0, 0.0, 1.0)))) < 0.92 else Vector((1.0, 0.0, 0.0))
        side = t0.cross(ref).normalized()
        binorm = t0.cross(side).normalized()
        prev_t = t0

        for k, p in enumerate(pts):
            if k == 0:
                tangent = t0
            elif k == len(pts) - 1:
                tangent = (pts[-1] - pts[-2]).normalized()
            else:
                t1 = (pts[k] - pts[k - 1]).normalized()
                t2 = (pts[k + 1] - pts[k]).normalized()
                tangent = t1 + t2
                tangent = t1 if tangent.length < 1e-5 else tangent.normalized()

            if k > 0:
                axis = prev_t.cross(tangent)
                if axis.length > 1e-5:
                    ang = prev_t.angle(tangent)
                    rot = Matrix.Rotation(ang, 3, axis.normalized())
                    side = (rot @ side).normalized()
                    binorm = tangent.cross(side).normalized()
                prev_t = tangent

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
                f.smooth = smooth

        if cap_start:
            f = self.bm.faces.new(list(reversed(rings[0])))
            f.material_index = idx
            f.smooth = False
        if cap_end:
            f = self.bm.faces.new(rings[-1])
            f.material_index = idx
            f.smooth = False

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

    # --- Multi-tiered carved stone lotus pedestal (y = 0.0 to 1.03) ---
    pb.add_box((1.00, 0.14, 1.06), (0.0, 0.07, 0.0), "StoneDark", bevel=0.016)
    pb.add_box((0.90, 0.07, 0.96), (0.0, 0.175, 0.0), "StoneLight", bevel=0.012)
    pb.add_box((0.78, 0.06, 0.84), (0.0, 0.24, 0.0), "StoneDark", bevel=0.010)
    # Recessed waisted drum shaft
    pb.add_box((0.68, 0.45, 0.74), (0.0, 0.495, 0.0), "StoneDark")
    # Corner chamfer pilasters
    for sx in (-1.0, 1.0):
        for sz in (-1.0, 1.0):
            pb.add_box((0.065, 0.45, 0.065), (sx * 0.325, 0.495, sz * 0.355), "StoneLight")
    # Recessed relief panel frames on all 4 sides
    for sx in (-1.0, 1.0):
        pb.add_box((0.036, 0.32, 0.50), (sx * 0.345, 0.495, 0.0), "StoneLight")
        pb.add_box((0.024, 0.22, 0.38), (sx * 0.362, 0.495, 0.0), "StoneDark")
    for sz in (-1.0, 1.0):
        pb.add_box((0.46, 0.32, 0.036), (0.0, 0.495, sz * 0.375), "StoneLight")
        pb.add_box((0.34, 0.22, 0.024), (0.0, 0.495, sz * 0.392), "StoneDark")

    # Flared carved lotus collar (y = 0.72 to 0.89)
    pb.add_lathe(
        [(0.38, 0.72), (0.45, 0.755), (0.51, 0.81), (0.53, 0.865), (0.47, 0.89)],
        segments=12,
        mat_name="StoneLight",
        angle_offset_deg=15.0,
        close_bottom=True,
        close_top=True,
        smooth=True,
    )
    # 8 carved lotus petal reliefs ringing the collar
    for i in range(8):
        ang = math.radians(i * 45.0)
        ca, sa = math.cos(ang), math.sin(ang)
        pb.add_uvsphere(
            0.095,
            (ca * 0.465, 0.815, sa * 0.465),
            "StoneLight" if i % 2 == 0 else "StoneDark",
            segments=6,
            ring_count=3,
            scale=(0.55, 0.82, 1.05),
            rot_deg=(24.0, -math.degrees(ang) + 90.0, 0.0),
        )

    # Upper stepped cornice moldings (y = 0.89 to 1.03)
    pb.add_box((0.88, 0.07, 0.94), (0.0, 0.925, 0.0), "StoneDark", bevel=0.012)
    pb.add_box((0.80, 0.07, 0.86), (0.0, 0.995, 0.0), "StoneLight", bevel=0.010)

    # --- Seated Imperial Guardian Lion (y = 1.03 to 2.05, facing +Z) ---
    base_y = 1.03

    # Smooth muscular hindquarters / torso rising toward chest
    pb.add_tube_along_points(
        [
            (0.0, base_y + 0.13, -0.23),
            (0.0, base_y + 0.25, -0.14),
            (0.0, base_y + 0.40, 0.00),
            (0.0, base_y + 0.56, 0.10),
        ],
        [0.19, 0.225, 0.235, 0.185],
        segments=8,
        mat_name="StoneLion",
        steps_per_seg=2,
    )

    # Folded muscular hind haunches & sculpted paws with claws
    for sx in (-1.0, 1.0):
        pb.add_uvsphere(
            0.165,
            (sx * 0.185, base_y + 0.18, -0.13),
            "StoneLion",
            segments=8,
            ring_count=5,
            scale=(0.82, 1.02, 1.26),
        )
        pb.add_box((0.125, 0.068, 0.155), (sx * 0.205, base_y + 0.034, 0.01), "StoneLion")
        for toe in (-1, 0, 1):
            pb.add_uvsphere(
                0.026,
                (sx * 0.205 + toe * 0.036, base_y + 0.024, 0.088),
                "StoneDark",
                segments=5,
                ring_count=3,
                scale=(0.85, 0.85, 1.35),
            )

    # Proud arched chest puff + sculpted sternum muscle
    pb.add_uvsphere(
        0.215,
        (0.0, base_y + 0.43, 0.13),
        "StoneLion",
        segments=10,
        ring_count=6,
        scale=(1.08, 1.06, 0.86),
    )

    # Front right leg planted firmly on slab
    pb.add_tube_along_points(
        [
            (-0.175, base_y + 0.44, 0.13),
            (-0.195, base_y + 0.26, 0.19),
            (-0.19, base_y + 0.06, 0.23),
        ],
        [0.10, 0.080, 0.088],
        segments=7,
        mat_name="StoneLion",
        steps_per_seg=2,
    )
    pb.add_box((0.145, 0.072, 0.155), (-0.19, base_y + 0.036, 0.26), "StoneLion")
    for toe in (-1, 0, 1):
        pb.add_uvsphere(
            0.029,
            (-0.19 + toe * 0.042, base_y + 0.026, 0.342),
            "StoneDark",
            segments=5,
            ring_count=3,
            scale=(0.85, 0.85, 1.4),
        )

    # Front left leg raised on embroidered stone brocade orb
    orb_pos = (0.19, base_y + 0.12, 0.25)
    pb.add_uvsphere(0.122, orb_pos, "StoneLight", segments=8, ring_count=5)
    # Crossed golden brocade bands around orb
    pb.add_torus(0.122, 0.014, orb_pos, "Gold", major_segments=12, minor_segments=4, rot_deg=(20.0, 0.0, -14.0))
    pb.add_torus(0.122, 0.014, orb_pos, "Gold", major_segments=12, minor_segments=4, rot_deg=(-22.0, 72.0, 18.0))
    pb.add_tube_along_points(
        [
            (0.175, base_y + 0.45, 0.13),
            (0.205, base_y + 0.33, 0.22),
            (0.19, base_y + 0.23, 0.255),
        ],
        [0.10, 0.078, 0.084],
        segments=7,
        mat_name="StoneLion",
        steps_per_seg=2,
    )
    pb.add_box((0.135, 0.062, 0.145), (0.19, base_y + 0.23, 0.268), "StoneLion", rot_deg=(24.0, 0.0, 0.0))
    for toe in (-1, 0, 1):
        pb.add_uvsphere(
            0.026,
            (0.19 + toe * 0.038, base_y + 0.20, 0.335),
            "StoneDark",
            segments=5,
            ring_count=3,
            scale=(0.85, 0.85, 1.35),
        )

    # Sweeping curling tufted tail rising up the back
    pb.add_tube_along_points(
        [
            (0.0, base_y + 0.10, -0.34),
            (0.0, base_y + 0.24, -0.43),
            (0.0, base_y + 0.43, -0.41),
            (0.0, base_y + 0.56, -0.31),
        ],
        [0.062, 0.056, 0.066, 0.088],
        segments=6,
        mat_name="StoneLion",
        steps_per_seg=2,
    )
    pb.add_uvsphere(0.086, (0.0, base_y + 0.60, -0.29), "StoneDark", segments=6, ring_count=4, scale=(0.95, 1.35, 0.88))
    pb.add_uvsphere(0.058, (0.0, base_y + 0.68, -0.27), "StoneLion", segments=6, ring_count=3, scale=(0.85, 1.3, 0.78))

    # Guardian collar + ornate golden bell
    pb.add_torus(0.188, 0.024, (0.0, base_y + 0.585, 0.12), "Gold", major_segments=12, minor_segments=4, rot_deg=(18.0, 0.0, 0.0))
    pb.add_uvsphere(0.056, (0.0, base_y + 0.495, 0.295), "Gold", segments=8, ring_count=5)

    # Sculpted snarling lion head (y = 1.66 to 2.02)
    head_y = base_y + 0.72  # 1.75
    pb.add_uvsphere(0.195, (0.0, head_y, 0.14), "StoneLion", segments=8, ring_count=5, scale=(1.12, 1.02, 1.08))
    # Wide upper muzzle & sculpted nose bridge
    pb.add_box((0.24, 0.105, 0.175), (0.0, head_y - 0.015, 0.28), "StoneLion", bevel=0.022)
    pb.add_box((0.095, 0.075, 0.115), (0.0, head_y + 0.042, 0.305), "StoneLion", rot_deg=(16.0, 0.0, 0.0))
    # Sculpted dark nostrils & fierce arched brow ridges
    pb.add_uvsphere(0.052, (0.0, head_y + 0.015, 0.362), "StoneDark", segments=6, ring_count=3, scale=(1.35, 0.68, 0.65))
    for sx in (-1.0, 1.0):
        pb.add_box((0.125, 0.048, 0.095), (sx * 0.078, head_y + 0.088, 0.275), "StoneDark", rot_deg=(10.0, 0.0, sx * -14.0))
        # Eye socket & carved bulging eye
        pb.add_uvsphere(0.040, (sx * 0.096, head_y + 0.042, 0.292), "StoneDark", segments=6, ring_count=3, scale=(1.1, 0.9, 0.65))
        pb.add_uvsphere(0.025, (sx * 0.096, head_y + 0.042, 0.312), "StoneLight", segments=6, ring_count=3)
        # Curled ear
        pb.add_uvsphere(0.055, (sx * 0.175, head_y + 0.145, 0.11), "StoneLion", segments=6, ring_count=3, scale=(0.62, 1.12, 0.72), rot_deg=(0.0, sx * 18.0, sx * -20.0))

    # Open snarling lower jaw, mouth cavity & carved fangs
    pb.add_box((0.20, 0.058, 0.155), (0.0, head_y - 0.132, 0.27), "StoneLion", rot_deg=(22.0, 0.0, 0.0))
    pb.add_box((0.155, 0.055, 0.105), (0.0, head_y - 0.078, 0.278), "StoneDark")
    for sx in (-1.0, 1.0):
        # Upper and lower fangs
        pb.add_frustum(0.016, 0.004, 0.048, 5, (sx * 0.068, head_y - 0.066, 0.335), "StoneLight", rot_deg=(180.0, 0.0, 0.0))
        pb.add_frustum(0.014, 0.004, 0.040, 5, (sx * 0.056, head_y - 0.102, 0.325), "StoneLight", rot_deg=(18.0, 0.0, 0.0))

    # Dense radial crown of smooth spiral mane curls framing head and neck
    mane_angles = [-155, -125, -95, -65, -35, 0, 35, 65, 95, 125, 155]
    for i, ang_deg in enumerate(mane_angles):
        ang = math.radians(ang_deg)
        mx = math.sin(ang) * 0.228
        my = head_y + 0.065 + math.cos(ang) * 0.185
        mz = 0.075 - abs(math.sin(ang)) * 0.055
        mat = "StoneLion" if i % 2 == 0 else "StoneDark"
        pb.add_uvsphere(
            0.074,
            (mx, my, mz),
            mat,
            segments=6,
            ring_count=3,
            scale=(0.95, 1.06, 0.92),
        )

    # Rear neck mane curls
    for i, sx in enumerate((-0.17, -0.085, 0.0, 0.085, 0.17)):
        mat = "StoneDark" if i % 2 == 0 else "StoneLion"
        pb.add_uvsphere(0.082, (sx, head_y - 0.05 + (0.04 if i == 2 else 0.0), -0.055), mat, segments=6, ring_count=3)

    pb.build(col)
    return col


# ---------------------------------------------------------------------------
# 2. Incense Brazier (Bronze Ding Cauldron) — height ~1.38m, base radius ~0.82m
# ---------------------------------------------------------------------------

def build_incense_brazier(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = bpy.data.collections.new("prop_incense_brazier")
    bpy.context.scene.collection.children.link(col)
    pb = PropBuilder("IncenseBrazier", mats)

    # --- Beveled octagonal stone plinth (y = 0.0 to 0.16) ---
    pb.add_lathe(
        [(0.82, 0.0), (0.82, 0.095), (0.78, 0.12), (0.76, 0.125), (0.74, 0.16)],
        segments=8,
        mat_name="StoneDark",
        angle_offset_deg=22.5,
        close_bottom=True,
        close_top=True,
        smooth=False,
    )
    # Subtle inner recessed stone ring pad
    pb.add_lathe(
        [(0.68, 0.16), (0.68, 0.175), (0.64, 0.185)],
        segments=8,
        mat_name="StoneLight",
        angle_offset_deg=22.5,
        close_bottom=False,
        close_top=True,
        smooth=False,
    )

    # --- 3 smoothly curved cabriole bronze tripod legs (120° apart) ---
    for i in range(3):
        ang = math.radians(90.0 + i * 120.0)
        ca, sa = math.cos(ang), math.sin(ang)
        leg_pts = [
            (ca * 0.37, 0.78, sa * 0.37),
            (ca * 0.51, 0.61, sa * 0.51),
            (ca * 0.53, 0.40, sa * 0.53),
            (ca * 0.58, 0.21, sa * 0.58),
        ]
        leg_radii = [0.106, 0.094, 0.070, 0.088]
        pb.add_tube_along_points(leg_pts, leg_radii, segments=8, mat_name="Bronze", steps_per_seg=2)
        # Gold beast-mask knee cap medallion
        pb.add_uvsphere(
            0.092,
            (ca * 0.54, 0.59, sa * 0.54),
            "Gold",
            segments=8,
            ring_count=5,
            scale=(1.0, 1.12, 0.92),
            rot_deg=(0.0, -math.degrees(ang) + 90.0, 0.0),
        )
        # Clawed gold foot collar & 3 sculpted toes resting at plinth y = 0.16
        pb.add_frustum(0.100, 0.082, 0.055, 8, (ca * 0.58, 0.188, sa * 0.58), "Gold")
        for toe_deg in (-32.0, 0.0, 32.0):
            tang = ang + math.radians(toe_deg)
            pb.add_uvsphere(
                0.032,
                (ca * 0.58 + math.cos(tang) * 0.085, 0.178, sa * 0.58 + math.sin(tang) * 0.085),
                "Gold",
                segments=5,
                ring_count=3,
                scale=(1.25, 0.75, 0.85),
                rot_deg=(0.0, -math.degrees(tang), 0.0),
            )

    # --- Deep ribbed lotus-flared bronze bowl with OPEN TOP cavity at y = 1.32 ---
    # Inner rim radius ~0.49m, dipping cleanly to y = 1.08 for TempleArena.gd embers/flames
    bowl_profile = [
        (0.08, 0.66),
        (0.24, 0.67),
        (0.42, 0.73),
        (0.53, 0.83),
        (0.585, 0.96),
        (0.59, 1.10),
        (0.625, 1.22),
        (0.66, 1.29),
        (0.635, 1.32),
        (0.525, 1.32),
        (0.49, 1.27),
        (0.46, 1.10),
        (0.08, 1.08),
    ]
    pb.add_lathe(
        bowl_profile,
        segments=18,
        mat_name="Bronze",
        angle_offset_deg=10.0,
        close_bottom=True,
        close_top=True,
        smooth=True,
    )

    # Raised geometric taotie-style Gold relief bands & torus moldings
    pb.add_frustum(0.606, 0.606, 0.11, 18, (0.0, 1.03, 0.0), "Gold", cap_bottom=False, cap_top=False)
    pb.add_torus(0.608, 0.015, (0.0, 1.09, 0.0), "Gold", major_segments=18, minor_segments=4)
    pb.add_torus(0.608, 0.015, (0.0, 0.97, 0.0), "Gold", major_segments=18, minor_segments=4)
    # Flared lotus rim lip accent
    pb.add_torus(0.654, 0.018, (0.0, 1.295, 0.0), "Gold", major_segments=18, minor_segments=4)

    # 6 protruding beveled flange ribs around bowl
    for i in range(6):
        ang = math.radians(i * 60.0)
        ca, sa = math.cos(ang), math.sin(ang)
        pb.add_box(
            (0.058, 0.34, 0.088),
            (ca * 0.598, 1.00, sa * 0.598),
            "Gold",
            rot_deg=(0.0, math.degrees(-ang) + 90.0, 0.0),
            bevel=0.009,
        )

    # Two ornate arched upright dragon-ear loop handles on ±X (reaching ~1.38m)
    for sx in (-1.0, 1.0):
        handle_pts = [
            (sx * 0.56, 1.18, -0.10),
            (sx * 0.72, 1.29, -0.085),
            (sx * 0.75, 1.38, -0.042),
            (sx * 0.75, 1.38, 0.042),
            (sx * 0.72, 1.29, 0.085),
            (sx * 0.56, 1.18, 0.10),
        ]
        pb.add_tube_along_points(handle_pts, [0.036, 0.042, 0.038, 0.038, 0.042, 0.036], segments=6, mat_name="Gold", steps_per_seg=2)
        # Decorative collar beads at handle mountings
        for sz in (-0.10, 0.10):
            pb.add_uvsphere(0.048, (sx * 0.59, 1.19, sz), "Gold", segments=6, ring_count=4)

    pb.build(col)
    return col


# ---------------------------------------------------------------------------
# 3. Stone Toro Lantern — height ~2.28m, base radius ~0.46m
# ---------------------------------------------------------------------------

def build_stone_toro(mats: dict[str, bpy.types.Material]) -> bpy.types.Collection:
    col = bpy.data.collections.new("prop_stone_toro")
    bpy.context.scene.collection.children.link(col)
    pb = PropBuilder("StoneToro", mats)

    # Carved 12-sided lotus base (StoneDark, y = 0.0 to 0.34)
    pb.add_lathe(
        [(0.46, 0.0), (0.46, 0.10), (0.42, 0.14), (0.40, 0.18), (0.34, 0.27), (0.25, 0.34)],
        segments=12,
        mat_name="StoneDark",
        angle_offset_deg=15.0,
        close_bottom=True,
        close_top=True,
        smooth=True,
    )
    # 6 carved lotus petals hugging the flared base
    for i in range(6):
        ang = math.radians(30.0 + i * 60.0)
        ca, sa = math.cos(ang), math.sin(ang)
        pb.add_uvsphere(
            0.095,
            (ca * 0.345, 0.215, sa * 0.345),
            "StoneLight",
            segments=8,
            ring_count=4,
            scale=(0.50, 0.85, 1.15),
            rot_deg=(-22.0, -math.degrees(ang) + 90.0, 0.0),
        )

    # Gracefully tapered 12-sided stone column with subtle entasis (StoneLight, y = 0.34 to 1.18)
    pb.add_lathe(
        [
            (0.195, 0.34),
            (0.182, 0.42),
            (0.174, 0.62),
            (0.166, 0.76),
            (0.158, 0.94),
            (0.148, 1.10),
            (0.156, 1.18),
        ],
        segments=12,
        mat_name="StoneLight",
        angle_offset_deg=15.0,
        close_bottom=True,
        close_top=True,
        smooth=True,
    )
    # Base & neck astragal rings + sculpted central lotus collar ring (StoneDark)
    pb.add_torus(0.194, 0.022, (0.0, 0.365, 0.0), "StoneDark", major_segments=12, minor_segments=6)
    pb.add_torus(0.164, 0.020, (0.0, 1.155, 0.0), "StoneDark", major_segments=12, minor_segments=6)
    pb.add_lathe(
        [(0.172, 0.70), (0.212, 0.74), (0.218, 0.76), (0.212, 0.78), (0.172, 0.82)],
        segments=12,
        mat_name="StoneDark",
        angle_offset_deg=15.0,
        close_bottom=True,
        close_top=True,
        smooth=True,
    )

    # Stepped hexagonal firebox platform tray (StoneDark, y = 1.18 to 1.38)
    pb.add_lathe(
        [(0.175, 1.18), (0.28, 1.23), (0.35, 1.29), (0.37, 1.335), (0.345, 1.38)],
        segments=6,
        mat_name="StoneDark",
        angle_offset_deg=30.0,
        close_bottom=True,
        close_top=True,
        smooth=False,
    )
    pb.add_frustum(0.32, 0.32, 0.028, 6, (0.0, 1.385, 0.0), "StoneLight", rot_deg=(0.0, 30.0, 0.0), smooth=False)

    # Pierced stone lattice firebox chamber (y = 1.38 to 1.70)
    for i in range(6):
        ang = math.radians(30.0 + i * 60.0)
        next_ang = math.radians(30.0 + (i + 1) * 60.0)
        px = math.cos(ang) * 0.245
        pz = math.sin(ang) * 0.245
        # Corner stone pillar (beveled)
        pb.add_box(
            (0.064, 0.31, 0.064),
            (px, 1.535, pz),
            "StoneLight",
            rot_deg=(0.0, -30.0 - i * 60.0, 0.0),
            bevel=0.008,
        )
        # Pierced lattice horizontal & vertical mullions on alternating faces
        mid_ang = (ang + next_ang) * 0.5
        mx = math.cos(mid_ang) * 0.212
        mz = math.sin(mid_ang) * 0.212
        rot_y = -math.degrees(mid_ang) + 90.0
        pb.add_box((0.20, 0.024, 0.024), (mx, 1.535, mz), "StoneLight", rot_deg=(0.0, rot_y, 0.0))
        if i % 2 == 0:
            pb.add_box((0.024, 0.26, 0.024), (mx, 1.535, mz), "StoneLight", rot_deg=(0.0, rot_y, 0.0))

    # Glowing inner lantern core (ToroGlow) centered at y = 1.52
    pb.add_lathe(
        [(0.11, 1.40), (0.148, 1.44), (0.155, 1.52), (0.148, 1.60), (0.11, 1.64)],
        segments=12,
        mat_name="ToroGlow",
        angle_offset_deg=15.0,
        close_bottom=True,
        close_top=True,
        smooth=True,
    )

    # Top firebox frame ring (StoneLight)
    pb.add_frustum(0.29, 0.32, 0.055, 6, (0.0, 1.69, 0.0), "StoneLight", rot_deg=(0.0, 30.0, 0.0), smooth=False)

    # Sweeping curved 6-sided upturned pagoda roof cap (StoneDark, y = 1.72 to 2.08)
    pb.add_lathe(
        [
            (0.535, 1.72),
            (0.495, 1.76),
            (0.415, 1.82),
            (0.32, 1.89),
            (0.23, 1.96),
            (0.16, 2.03),
            (0.125, 2.08),
        ],
        segments=6,
        mat_name="StoneDark",
        angle_offset_deg=30.0,
        close_bottom=True,
        close_top=True,
        smooth=False,
    )
    # Crisp corner hip ridges & upturned warabi-te scroll curls
    for i in range(6):
        ang = math.radians(30.0 + i * 60.0)
        ca, sa = math.cos(ang), math.sin(ang)
        ridge_pts = [
            (ca * 0.525, 1.765, sa * 0.525),
            (ca * 0.355, 1.875, sa * 0.355),
            (ca * 0.145, 2.055, sa * 0.145),
        ]
        pb.add_tube_along_points(ridge_pts, [0.030, 0.024, 0.020], segments=6, mat_name="StoneLight", smooth=True)
        # Upturned corner tip scroll
        pb.add_box(
            (0.066, 0.088, 0.095),
            (ca * 0.525, 1.778, sa * 0.525),
            "StoneDark",
            rot_deg=(22.0, -math.degrees(ang) + 90.0, 0.0),
            bevel=0.010,
        )

    # Turned lotus-bud golden finial (Gold, y = 2.08 to 2.28)
    pb.add_lathe(
        [
            (0.122, 2.08),
            (0.132, 2.10),
            (0.105, 2.125),
            (0.072, 2.148),
            (0.092, 2.185),
            (0.082, 2.215),
            (0.044, 2.252),
            (0.012, 2.278),
            (0.004, 2.285),
        ],
        segments=12,
        mat_name="Gold",
        angle_offset_deg=15.0,
        close_bottom=True,
        close_top=True,
        smooth=True,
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
    pb.add_box((1.22, 0.12, 0.22), (0.0, 0.06, -0.06), "WoodDark", bevel=0.014)
    pb.add_box((0.24, 0.12, 0.96), (0.0, 0.06, 0.0), "WoodDark", bevel=0.014)
    # Front corner mortise gusset blocks & wedge pegs
    for sx in (-1.0, 1.0):
        pb.add_box((0.13, 0.095, 0.145), (sx * 0.48, 0.162, 0.015), "WoodDark", bevel=0.010)
        pb.add_box((0.042, 0.052, 0.068), (sx * 0.48, 0.215, 0.015), "WoodWarm", bevel=0.006)

    # Beveled side support uprights
    for sx in (-1.0, 1.0):
        pb.add_box((0.115, 1.50, 0.115), (sx * 0.48, 0.85, -0.08), "WoodDark", bevel=0.012)
        # Tenon cap block
        pb.add_box((0.15, 0.065, 0.15), (sx * 0.48, 1.62, -0.08), "WoodDark", bevel=0.010)

    # Twin horizontal spring crossbars holding trunk + chamfered wedges/pegs
    for cy in (0.78, 1.24):
        pb.add_box((1.20, 0.102, 0.082), (0.0, cy, -0.08), "WoodDark", bevel=0.010)
        # Retaining end pegs
        for sx in (-1.0, 1.0):
            pb.add_box((0.042, 0.148, 0.054), (sx * 0.565, cy, -0.08), "WoodWarm", bevel=0.006)
        # Trunk collar cheek blocks
        pb.add_box((0.30, 0.125, 0.096), (0.0, cy, -0.08), "WoodDark", bevel=0.009)

    # --- Smooth 16-sided hardwood dummy trunk (WoodWarm, y = 0.12 to 1.90) ---
    pb.add_frustum(0.136, 0.132, 1.72, 16, (0.0, 0.98, 0.0), "WoodWarm", smooth=True)
    # Turned domed top crown
    pb.add_lathe(
        [(0.132, 1.84), (0.128, 1.868), (0.110, 1.89), (0.072, 1.90)],
        segments=16,
        mat_name="WoodWarm",
        close_bottom=False,
        close_top=True,
        smooth=True,
    )
    # Brass cap ring near top (Gold)
    pb.add_frustum(0.139, 0.139, 0.052, 16, (0.0, 1.78, 0.0), "Gold", smooth=True)
    pb.add_torus(0.140, 0.009, (0.0, 1.805, 0.0), "Gold", major_segments=16, minor_segments=6)
    pb.add_torus(0.140, 0.009, (0.0, 1.755, 0.0), "Gold", major_segments=16, minor_segments=6)

    # Crimson cloth wrap around striking zone + waist sash with fold ridges
    pb.add_lathe(
        [
            (0.138, 1.445),
            (0.145, 1.465),
            (0.142, 1.505),
            (0.146, 1.545),
            (0.143, 1.585),
            (0.146, 1.635),
            (0.140, 1.665),
        ],
        segments=16,
        mat_name="Crimson",
        close_bottom=False,
        close_top=False,
        smooth=True,
    )
    pb.add_lathe(
        [
            (0.138, 0.92),
            (0.145, 0.94),
            (0.142, 0.96),
            (0.145, 0.985),
            (0.138, 1.005),
        ],
        segments=16,
        mat_name="Crimson",
        close_bottom=False,
        close_top=False,
        smooth=True,
    )
    # Small tied crimson sash knot on side
    pb.add_uvsphere(0.036, (0.146, 0.96, 0.025), "Crimson", segments=8, ring_count=5, scale=(0.65, 1.05, 1.15))

    # --- Smoothly tapered staggered upper wooden arms protruding +Z ---
    # Upper-left arm
    pb.add_frustum(0.056, 0.052, 0.05, 10, (-0.072, 1.50, 0.11), "WoodDark", rot_deg=(90.0, 0.0, 0.0))
    pb.add_tube_along_points(
        [
            (-0.07, 1.50, 0.07),
            (-0.11, 1.51, 0.28),
            (-0.14, 1.52, 0.50),
        ],
        [0.048, 0.040, 0.030],
        segments=12,
        mat_name="WoodWarm",
        steps_per_seg=2,
    )
    pb.add_uvsphere(0.030, (-0.14, 1.52, 0.50), "WoodWarm", segments=10, ring_count=5, scale=(1.0, 1.0, 0.72))

    # Upper-right arm (slightly lower & staggered)
    pb.add_frustum(0.056, 0.052, 0.05, 10, (0.072, 1.42, 0.11), "WoodDark", rot_deg=(90.0, 0.0, 0.0))
    pb.add_tube_along_points(
        [
            (0.07, 1.42, 0.07),
            (0.11, 1.43, 0.28),
            (0.14, 1.44, 0.50),
        ],
        [0.048, 0.040, 0.030],
        segments=12,
        mat_name="WoodWarm",
        steps_per_seg=2,
    )
    pb.add_uvsphere(0.030, (0.14, 1.44, 0.50), "WoodWarm", segments=10, ring_count=5, scale=(1.0, 1.0, 0.72))

    # --- Central thrusting arm protruding +Z ---
    pb.add_frustum(0.058, 0.054, 0.05, 10, (0.0, 1.12, 0.11), "WoodDark", rot_deg=(90.0, 0.0, 0.0))
    pb.add_tube_along_points(
        [
            (0.0, 1.12, 0.07),
            (0.0, 1.13, 0.27),
            (0.0, 1.14, 0.48),
        ],
        [0.050, 0.042, 0.032],
        segments=12,
        mat_name="WoodWarm",
        steps_per_seg=2,
    )
    pb.add_uvsphere(0.032, (0.0, 1.14, 0.48), "WoodWarm", segments=10, ring_count=5, scale=(1.0, 1.0, 0.72))

    # --- Sculpted bent lower kicking leg with knee collar & dowel peg ---
    pb.add_tube_along_points(
        [
            (0.0, 0.62, 0.07),
            (0.0, 0.47, 0.34),
            (0.0, 0.18, 0.46),
        ],
        [0.064, 0.056, 0.046],
        segments=12,
        mat_name="WoodWarm",
        steps_per_seg=2,
    )
    # Dark beveled knee collar & dowel peg
    pb.add_box((0.125, 0.072, 0.072), (0.0, 0.47, 0.34), "WoodDark", rot_deg=(28.0, 0.0, 0.0), bevel=0.010)
    pb.add_frustum(0.016, 0.016, 0.165, 8, (0.0, 0.47, 0.34), "WoodWarm", rot_deg=(0.0, 0.0, 90.0))
    # Beveled foot peg tip
    pb.add_box((0.115, 0.062, 0.128), (0.0, 0.16, 0.50), "WoodDark", bevel=0.012)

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
    os.makedirs(SOURCE_DIR, exist_ok=True)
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

    blend_path = os.path.join(SOURCE_DIR, "temple_props.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)

    print("=== ShaolinClash Temple Props Export Summary ===")
    for fname, tris, sz in report:
        print(f"  {fname:28s} | {tris:5d} tris | {sz:7d} bytes ({sz / 1024:.1f} KB)")
    blend_sz = os.path.getsize(blend_path)
    print(f"  {'temple_props.blend':28s} | gallery    | {blend_sz:7d} bytes ({blend_sz / 1024:.1f} KB)")
    print("================================================")


if __name__ == "__main__":
    main()
