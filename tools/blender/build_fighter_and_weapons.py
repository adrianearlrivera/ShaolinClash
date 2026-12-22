"""
ShaolinClash — PS2-Era Hero-Quality Character & Weapon Generator
Blender 5.3.1 headless build script.

Generates:
  - tools/blender/source/shaolin_monk.blend  (editable source file)
  - assets/models/shaolin_monk.glb           (14 separate pivot-local named meshes)
  - assets/models/weapon_bo_staff.glb
  - assets/models/weapon_dao_saber.glb
  - assets/models/weapon_guandao.glb

Coordinate Convention (Godot -> Blender -> glTF export_yup=True):
  Godot:   +X = Forward, +Y = Up, +Z = Right
  Blender: (bx, by, bz) = (gx, -gz, gy)
  glTF (export_yup=True): (bx, bz, -by) = (gx, gy, gz)
"""

import math
import os
import struct
import json
import bpy
import bmesh
from mathutils import Vector, Euler, Matrix


# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
PROJECT_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
OUT_DIR = os.path.join(PROJECT_ROOT, "assets", "models")
SOURCE_DIR = os.path.join(SCRIPT_DIR, "source")
os.makedirs(OUT_DIR, exist_ok=True)
os.makedirs(SOURCE_DIR, exist_ok=True)


# ---------------------------------------------------------------------------
# Coordinate Conversion (Godot local space -> Blender Z-up space)
# ---------------------------------------------------------------------------
def to_blender(gx: float, gy: float, gz: float) -> Vector:
    return Vector((gx, -gz, gy))


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


# ---------------------------------------------------------------------------
# Curve Interpolation Helpers (Catmull-Rom / Cosine)
# ---------------------------------------------------------------------------
def _catmull_rom_scalar(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
    t2 = t * t
    t3 = t2 * t
    return 0.5 * (
        (2.0 * p1)
        + (-p0 + p2) * t
        + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
        + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
    )


def subdivide_rings(rings: list, subdivisions: int = 2) -> list:
    """
    Smoothly interpolate a list of loft ring dicts using Catmull-Rom splines.
    Preserves optional per-ring 'mat' (from the segment's starting ring) and
    interpolates numeric keys ('y', 'rx', 'rz', 'x_off', 'z_off', 'scale_x_pos', 'scale_x_neg').
    """
    if subdivisions <= 1 or len(rings) < 2:
        return list(rings)
    n = len(rings)
    num_keys = ("y", "rx", "rz", "x_off", "z_off", "scale_x_pos", "scale_x_neg")
    defaults = {"y": 0.0, "rx": 0.01, "rz": 0.01, "x_off": 0.0, "z_off": 0.0, "scale_x_pos": 1.0, "scale_x_neg": 1.0}
    out = []
    for i in range(n - 1):
        r0 = rings[max(0, i - 1)]
        r1 = rings[i]
        r2 = rings[i + 1]
        r3 = rings[min(n - 1, i + 2)]
        steps = subdivisions if i < n - 2 else subdivisions
        for s in range(steps):
            t = s / float(subdivisions)
            nr = {}
            for k in num_keys:
                if k in r1 or k in r2:
                    v0 = r0.get(k, defaults[k])
                    v1 = r1.get(k, defaults[k])
                    v2 = r2.get(k, defaults[k])
                    v3 = r3.get(k, defaults[k])
                    val = _catmull_rom_scalar(v0, v1, v2, v3, t)
                    if k in ("rx", "rz"):
                        val = max(0.001, val)
                    nr[k] = val
            if "mat" in r1:
                nr["mat"] = r1["mat"]
            if "mod" in r1 and t == 0.0:
                nr["mod"] = r1["mod"]
            out.append(nr)
    out.append(dict(rings[-1]))
    return out


def subdivide_dict_curve(points: list, keys: tuple, subdivisions: int = 2) -> list:
    """Generic Catmull-Rom subdivision for ribbon/blade section dicts."""
    if subdivisions <= 1 or len(points) < 2:
        return list(points)
    n = len(points)
    out = []
    for i in range(n - 1):
        p0 = points[max(0, i - 1)]
        p1 = points[i]
        p2 = points[i + 1]
        p3 = points[min(n - 1, i + 2)]
        for s in range(subdivisions):
            t = s / float(subdivisions)
            np = {}
            for k in keys:
                np[k] = _catmull_rom_scalar(p0[k], p1[k], p2[k], p3[k], t)
            out.append(np)
    out.append(dict(points[-1]))
    return out


# ---------------------------------------------------------------------------
# Material Library (Exact names preserved)
# ---------------------------------------------------------------------------
MATERIAL_SPECS = {
    # Fighter materials
    "Robe":      ((0.92, 0.50, 0.09, 1.0), 0.84, 0.0),
    "RobeDark":  ((0.68, 0.34, 0.06, 1.0), 0.86, 0.0),
    "Sash":      ((0.76, 0.11, 0.11, 1.0), 0.78, 0.0),
    "Skin":      ((0.86, 0.65, 0.48, 1.0), 0.66, 0.0),
    "SkinShade": ((0.56, 0.38, 0.26, 1.0), 0.82, 0.0),
    "Cream":     ((0.92, 0.87, 0.75, 1.0), 0.84, 0.0),
    "Shoe":      ((0.12, 0.10, 0.09, 1.0), 0.82, 0.0),
    "Bead":      ((0.36, 0.20, 0.10, 1.0), 0.44, 0.0),
    "Eye":       ((0.05, 0.04, 0.04, 1.0), 0.12, 0.0),
    "Brow":      ((0.14, 0.10, 0.08, 1.0), 0.74, 0.0),
    # Weapon materials
    "Wood":      ((0.38, 0.20, 0.10, 1.0), 0.58, 0.0),
    "Grip":      ((0.70, 0.12, 0.12, 1.0), 0.76, 0.0),
    "Gold":      ((0.93, 0.74, 0.22, 1.0), 0.24, 0.88),
    "Steel":     ((0.82, 0.86, 0.90, 1.0), 0.20, 0.92),
    "Edge":      ((0.96, 0.98, 1.00, 1.0), 0.10, 0.98),
    "Tassel":    ((0.86, 0.10, 0.12, 1.0), 0.68, 0.0),
    "Jade":      ((0.24, 0.78, 0.58, 1.0), 0.18, 0.42),
}


def get_material(name: str) -> bpy.types.Material:
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    color, roughness, metallic = MATERIAL_SPECS[name]
    bsdf = mat.node_tree.nodes.get("Principled BSDF") if mat.node_tree else None
    if bsdf:
        bsdf.inputs["Base Color"].default_value = color
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
    return mat


# ---------------------------------------------------------------------------
# BMesh Part Builder (accumulates multiple sculpted sub-forms into one mesh)
# ---------------------------------------------------------------------------
class PartBuilder:
    def __init__(self, name: str):
        self.name = name
        self.bm = bmesh.new()
        self.mat_names = []
        self._mat_index = {}

    def mat_idx(self, mat_name: str) -> int:
        if mat_name not in self._mat_index:
            self._mat_index[mat_name] = len(self.mat_names)
            self.mat_names.append(mat_name)
        return self._mat_index[mat_name]

    def _transform_pt(self, pt: Vector, offset=(0.0, 0.0, 0.0), rot_deg=(0.0, 0.0, 0.0)) -> Vector:
        if rot_deg != (0.0, 0.0, 0.0):
            # Godot Euler XYZ applied in Godot coordinates before converting to Blender
            mat = Euler((
                math.radians(rot_deg[0]),
                math.radians(rot_deg[1]),
                math.radians(rot_deg[2]),
            ), 'XYZ').to_matrix()
            pt = mat @ pt
        return to_blender(pt.x + offset[0], pt.y + offset[1], pt.z + offset[2])

    def add_loft(
        self,
        rings: list,
        sides: int,
        mat_name: str,
        offset=(0.0, 0.0, 0.0),
        rot_deg=(0.0, 0.0, 0.0),
        cap_bottom: bool = True,
        cap_top: bool = True,
        smooth: bool = True,
        angle_offset: float = 0.0,
        mod_fn=None,
        cap_smooth: bool = None,
    ):
        """
        Build a lofted ring mesh in Godot coordinates.
        Each ring dict supports:
          y, rx, rz, x_off (default 0), z_off (default 0), mat (optional override),
          mod (optional per-ring callable (angle) -> (dx, dy, dz)),
          scale_x_pos, scale_x_neg (optional asymmetric front/back scaling)
        """
        if cap_smooth is None:
            cap_smooth = smooth
        mi = self.mat_idx(mat_name)
        ring_verts = []
        for r_idx, r in enumerate(rings):
            ry = r["y"]
            rx = r["rx"]
            rz = r["rz"]
            x_off = r.get("x_off", 0.0)
            z_off = r.get("z_off", 0.0)
            s_xpos = r.get("scale_x_pos", 1.0)
            s_xneg = r.get("scale_x_neg", 1.0)
            r_mod = r.get("mod", None)
            verts = []
            for s in range(sides):
                a = angle_offset + (s / sides) * math.tau
                ca = math.cos(a)
                sa = math.sin(a)
                gx = ca * rx * (s_xpos if ca >= 0.0 else s_xneg) + x_off
                gy = ry
                gz = sa * rz + z_off
                if mod_fn is not None:
                    gx, gy, gz = mod_fn(gx, gy, gz, a, r_idx)
                if r_mod is not None:
                    dx, dy, dz = r_mod(a)
                    gx += dx
                    gy += dy
                    gz += dz
                bpt = self._transform_pt(Vector((gx, gy, gz)), offset, rot_deg)
                verts.append(self.bm.verts.new(bpt))
            ring_verts.append(verts)

        created_faces = []
        for r_idx in range(len(ring_verts) - 1):
            r0 = ring_verts[r_idx]
            r1 = ring_verts[r_idx + 1]
            face_mat = self.mat_idx(rings[r_idx].get("mat", mat_name))
            for s in range(sides):
                sn = (s + 1) % sides
                try:
                    f = self.bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
                    f.material_index = face_mat
                    f.smooth = smooth
                    created_faces.append(f)
                except ValueError:
                    pass

        if cap_bottom and len(ring_verts[0]) >= 3:
            try:
                f = self.bm.faces.new(list(reversed(ring_verts[0])))
                f.material_index = self.mat_idx(rings[0].get("mat", mat_name))
                f.smooth = cap_smooth
                created_faces.append(f)
            except ValueError:
                pass
        if cap_top and len(ring_verts[-1]) >= 3:
            try:
                f = self.bm.faces.new(ring_verts[-1])
                f.material_index = self.mat_idx(rings[-1].get("mat", mat_name))
                f.smooth = cap_smooth
                created_faces.append(f)
            except ValueError:
                pass
        return created_faces

    def add_uv_sphere(
        self,
        radius: float,
        segs: int,
        rings: int,
        mat_name: str,
        offset=(0.0, 0.0, 0.0),
        rot_deg=(0.0, 0.0, 0.0),
        scale=(1.0, 1.0, 1.0),
        smooth: bool = True,
    ):
        """Build a clean quad-based UV ellipsoid with pinched poles."""
        mi = self.mat_idx(mat_name)
        sx, sy, sz = scale
        pole_bot = self.bm.verts.new(self._transform_pt(Vector((0.0, -radius * sy, 0.0)), offset, rot_deg))
        pole_top = self.bm.verts.new(self._transform_pt(Vector((0.0,  radius * sy, 0.0)), offset, rot_deg))

        ring_verts = []
        for r in range(1, rings):
            phi = -math.pi * 0.5 + (r / rings) * math.pi
            cp = math.cos(phi)
            sp = math.sin(phi)
            rv = []
            for s in range(segs):
                theta = (s / segs) * math.tau
                ct, st = math.cos(theta), math.sin(theta)
                p = Vector((cp * ct * radius * sx, sp * radius * sy, cp * st * radius * sz))
                rv.append(self.bm.verts.new(self._transform_pt(p, offset, rot_deg)))
            ring_verts.append(rv)

        # Bottom fan
        for s in range(segs):
            sn = (s + 1) % segs
            try:
                f = self.bm.faces.new((pole_bot, ring_verts[0][sn], ring_verts[0][s]))
                f.material_index = mi
                f.smooth = smooth
            except ValueError:
                pass

        # Middle quads
        for r in range(len(ring_verts) - 1):
            r0, r1 = ring_verts[r], ring_verts[r + 1]
            for s in range(segs):
                sn = (s + 1) % segs
                try:
                    f = self.bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
                    f.material_index = mi
                    f.smooth = smooth
                except ValueError:
                    pass

        # Top fan
        last = ring_verts[-1]
        for s in range(segs):
            sn = (s + 1) % segs
            try:
                f = self.bm.faces.new((last[s], last[sn], pole_top))
                f.material_index = mi
                f.smooth = smooth
            except ValueError:
                pass

    def add_box(
        self,
        size: tuple,
        mat_name: str,
        offset=(0.0, 0.0, 0.0),
        rot_deg=(0.0, 0.0, 0.0),
        smooth: bool = False,
        bevel: float = 0.0,
    ):
        sx, sy, sz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        mi = self.mat_idx(mat_name)
        corners = [
            Vector((-sx, -sy, -sz)),
            Vector(( sx, -sy, -sz)),
            Vector(( sx, -sy,  sz)),
            Vector((-sx, -sy,  sz)),
            Vector((-sx,  sy, -sz)),
            Vector(( sx,  sy, -sz)),
            Vector(( sx,  sy,  sz)),
            Vector((-sx,  sy,  sz)),
        ]
        vs = [self.bm.verts.new(self._transform_pt(c, offset, rot_deg)) for c in corners]
        quads = [
            (0, 3, 2, 1),
            (4, 5, 6, 7),
            (0, 1, 5, 4),
            (2, 3, 7, 6),
            (1, 2, 6, 5),
            (3, 0, 4, 7),
        ]
        new_faces = []
        new_edges = set()
        for q in quads:
            try:
                f = self.bm.faces.new([vs[i] for i in q])
                f.material_index = mi
                f.smooth = smooth
                new_faces.append(f)
                for e in f.edges:
                    new_edges.add(e)
            except ValueError:
                pass
        if bevel > 0.0 and new_edges:
            res = bmesh.ops.bevel(
                self.bm,
                geom=list(new_edges),
                offset=bevel,
                segments=1,
                profile=0.5,
                affect='EDGES',
                clamp_overlap=True,
            )
            for f in res.get("faces", []):
                f.material_index = mi
                f.smooth = smooth

    def add_ribbon(
        self,
        sections: list,
        mat_name: str,
        offset=(0.0, 0.0, 0.0),
        rot_deg=(0.0, 0.0, 0.0),
        smooth: bool = True,
        subdivisions: int = 2,
        cross_points: int = 8,
    ):
        """
        Build a thick curved cloth ribbon along sections:
        each dict: y, x, z, half_w (Z half-width), half_t (X half-thickness)
        Uses Catmull-Rom subdivision and an 8-point sculpted cloth cross-section.
        """
        secs = subdivide_dict_curve(sections, ("x", "y", "z", "half_w", "half_t"), subdivisions)
        mi = self.mat_idx(mat_name)
        rings = []
        for s in secs:
            x, y, z = s["x"], s["y"], s["z"]
            hw = max(0.002, s["half_w"])
            ht = max(0.002, s["half_t"])
            if cross_points >= 8:
                # 8-point soft oval-fold cross-section with crisp-feeling cloth edges
                pts = [
                    Vector((x + ht,        y, z)),
                    Vector((x + ht * 0.72, y, z + hw * 0.58)),
                    Vector((x + ht * 0.28, y, z + hw)),
                    Vector((x - ht * 0.35, y, z + hw)),
                    Vector((x - ht * 0.92, y, z)),
                    Vector((x - ht * 0.35, y, z - hw)),
                    Vector((x + ht * 0.28, y, z - hw)),
                    Vector((x + ht * 0.72, y, z - hw * 0.58)),
                ]
            else:
                pts = [
                    Vector((x + ht,       y, z)),
                    Vector((x + ht * 0.4, y, z + hw)),
                    Vector((x - ht * 0.5, y, z + hw)),
                    Vector((x - ht,       y, z)),
                    Vector((x - ht * 0.5, y, z - hw)),
                    Vector((x + ht * 0.4, y, z - hw)),
                ]
            rings.append([self.bm.verts.new(self._transform_pt(p, offset, rot_deg)) for p in pts])

        for i in range(len(rings) - 1):
            r0, r1 = rings[i], rings[i + 1]
            n = len(r0)
            for k in range(n):
                kn = (k + 1) % n
                try:
                    f = self.bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                    f.material_index = mi
                    f.smooth = smooth
                except ValueError:
                    pass
        try:
            f0 = self.bm.faces.new(list(reversed(rings[0])))
            f0.material_index = mi
            f0.smooth = False
            f1 = self.bm.faces.new(rings[-1])
            f1.material_index = mi
            f1.smooth = False
        except ValueError:
            pass

    def add_tube(
        self,
        points: list,
        sides: int,
        mat_name: str,
        offset=(0.0, 0.0, 0.0),
        rot_deg=(0.0, 0.0, 0.0),
        smooth: bool = True,
        cap_ends: bool = True,
    ):
        """
        Sweep a circular cross-section along an arbitrary 3D centerline in Godot coords.
        Each point is a tuple/list: (x, y, z, radius).
        """
        mi = self.mat_idx(mat_name)
        n_pts = len(points)
        if n_pts < 2:
            return
        centers = [Vector((p[0], p[1], p[2])) for p in points]
        radii = [p[3] for p in points]
        rings = []

        prev_n = None
        for i in range(n_pts):
            if i == 0:
                tangent = (centers[1] - centers[0]).normalized()
            elif i == n_pts - 1:
                tangent = (centers[-1] - centers[-2]).normalized()
            else:
                tangent = (centers[i + 1] - centers[i - 1]).normalized()
            if tangent.length < 1e-6:
                tangent = Vector((0.0, 1.0, 0.0))

            if prev_n is None:
                ref = Vector((1.0, 0.0, 0.0)) if abs(tangent.x) < 0.85 else Vector((0.0, 0.0, 1.0))
                normal = tangent.cross(ref).normalized()
            else:
                normal = (prev_n - tangent * prev_n.dot(tangent))
                if normal.length < 1e-6:
                    ref = Vector((1.0, 0.0, 0.0)) if abs(tangent.x) < 0.85 else Vector((0.0, 0.0, 1.0))
                    normal = tangent.cross(ref).normalized()
                else:
                    normal.normalize()
            binormal = tangent.cross(normal).normalized()
            prev_n = normal

            c = centers[i]
            r = radii[i]
            rv = []
            for s in range(sides):
                a = (s / sides) * math.tau
                pt = c + (normal * math.cos(a) + binormal * math.sin(a)) * r
                rv.append(self.bm.verts.new(self._transform_pt(pt, offset, rot_deg)))
            rings.append(rv)

        for i in range(n_pts - 1):
            r0, r1 = rings[i], rings[i + 1]
            for s in range(sides):
                sn = (s + 1) % sides
                try:
                    f = self.bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
                    f.material_index = mi
                    f.smooth = smooth
                except ValueError:
                    pass

        if cap_ends:
            try:
                f0 = self.bm.faces.new(list(reversed(rings[0])))
                f0.material_index = mi
                f0.smooth = False
                f1 = self.bm.faces.new(rings[-1])
                f1.material_index = mi
                f1.smooth = False
            except ValueError:
                pass

    def add_helical_wrap(
        self,
        y_start: float,
        y_end: float,
        r_start: float,
        r_end: float,
        turns: float,
        cord_r: float,
        steps: int,
        sides: int,
        mat_name: str,
        offset=(0.0, 0.0, 0.0),
        rot_deg=(0.0, 0.0, 0.0),
        rz_scale: float = 1.0,
        phase: float = 0.0,
    ):
        """Build a raised spiral cord / grip wrap around the Godot Y axis."""
        pts = []
        for i in range(steps + 1):
            t = i / float(steps)
            y = y_start + (y_end - y_start) * t
            r = r_start + (r_end - r_start) * t
            a = phase + t * turns * math.tau
            pts.append((math.cos(a) * r, y, math.sin(a) * r * rz_scale, cord_r))
        self.add_tube(pts, sides=sides, mat_name=mat_name, offset=offset, rot_deg=rot_deg, smooth=True, cap_ends=True)

    def add_beveled_blade(
        self,
        sections: list,
        flat_mat: str,
        edge_mat: str,
        spine_mat: str = None,
        offset=(0.0, 0.0, 0.0),
        rot_deg=(0.0, 0.0, 0.0),
        subdivisions: int = 2,
        fuller: bool = True,
    ):
        """
        Build a PS2-era single-edged curved Chinese blade (Dao / Guan Dao)
        with an optional recessed fuller groove along the flat and crisp edge bevels.
        Cutting edge is along +X; spine is along -X.
        """
        secs = subdivide_dict_curve(
            sections,
            ("y", "x_spine", "x_bevel", "x_edge", "z_half_spine", "z_half_bevel"),
            subdivisions,
        )
        m_flat = self.mat_idx(flat_mat)
        m_edge = self.mat_idx(edge_mat)
        m_spine = self.mat_idx(spine_mat if spine_mat else flat_mat)

        rings = []
        for i, s in enumerate(secs):
            y = s["y"]
            xs = s["x_spine"]
            xb = s["x_bevel"]
            xe = s["x_edge"]
            zs = max(0.001, s["z_half_spine"])
            zb = max(0.0008, s["z_half_bevel"])
            if fuller:
                # 8-point cross-section with shallow fuller groove between spine and bevel
                t_full = i / max(1, len(secs) - 1)
                groove = 0.72 if 0.08 < t_full < 0.80 else 0.96
                xm = xs + (xb - xs) * 0.42
                zm = (zs * 0.55 + zb * 0.45) * groove
                pts = [
                    Vector((xs, y,  zs)),   # 0 spine right
                    Vector((xm, y,  zm)),   # 1 fuller right
                    Vector((xb, y,  zb)),   # 2 bevel right
                    Vector((xe, y,  0.0)),  # 3 sharp edge
                    Vector((xb, y, -zb)),   # 4 bevel left
                    Vector((xm, y, -zm)),   # 5 fuller left
                    Vector((xs, y, -zs)),   # 6 spine left
                ]
                face_mats = [m_flat, m_flat, m_edge, m_edge, m_flat, m_flat, m_spine]
                face_smooth = [False, False, False, False, False, False, False]
            else:
                pts = [
                    Vector((xs, y,  zs)),
                    Vector((xb, y,  zb)),
                    Vector((xe, y,  0.0)),
                    Vector((xb, y, -zb)),
                    Vector((xs, y, -zs)),
                ]
                face_mats = [m_flat, m_edge, m_edge, m_flat, m_spine]
                face_smooth = [False, False, False, False, False]
            rings.append([self.bm.verts.new(self._transform_pt(p, offset, rot_deg)) for p in pts])

        n = len(rings[0])
        for i in range(len(rings) - 1):
            r0, r1 = rings[i], rings[i + 1]
            for k in range(n):
                kn = (k + 1) % n
                try:
                    f = self.bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                    f.material_index = face_mats[k]
                    f.smooth = face_smooth[k]
                except ValueError:
                    pass
        try:
            fb = self.bm.faces.new(list(reversed(rings[0])))
            fb.material_index = m_spine
            fb.smooth = False
        except ValueError:
            pass
        try:
            ft = self.bm.faces.new(rings[-1])
            ft.material_index = m_edge
            ft.smooth = False
        except ValueError:
            pass

    def add_torus_ring(
        self,
        major_r: float,
        minor_r: float,
        major_seg: int,
        minor_seg: int,
        mat_name: str,
        offset=(0.0, 0.0, 0.0),
        rot_deg=(0.0, 0.0, 0.0),
        smooth: bool = True,
    ):
        """Build a torus lying in the Godot XY plane (hole along Z)."""
        mi = self.mat_idx(mat_name)
        rings = []
        for i in range(major_seg):
            theta = (i / major_seg) * math.tau
            ct, st = math.cos(theta), math.sin(theta)
            ring = []
            for j in range(minor_seg):
                phi = (j / minor_seg) * math.tau
                cp, sp = math.cos(phi), math.sin(phi)
                rr = major_r + minor_r * cp
                p = Vector((rr * ct, rr * st, minor_r * sp))
                ring.append(self.bm.verts.new(self._transform_pt(p, offset, rot_deg)))
            rings.append(ring)

        for i in range(major_seg):
            r0 = rings[i]
            r1 = rings[(i + 1) % major_seg]
            for j in range(minor_seg):
                jn = (j + 1) % minor_seg
                try:
                    f = self.bm.faces.new((r0[j], r1[j], r1[jn], r0[jn]))
                    f.material_index = mi
                    f.smooth = smooth
                except ValueError:
                    pass

    def mirror_z_from(self, other: "PartBuilder"):
        """Clone geometry from another PartBuilder mirrored across Godot Z=0 (Blender Y=0)."""
        self.mat_names = list(other.mat_names)
        self._mat_index = dict(other._mat_index)
        v_map = {}
        for v in other.bm.verts:
            v_map[v] = self.bm.verts.new(Vector((v.co.x, -v.co.y, v.co.z)))
        for f in other.bm.faces:
            verts = [v_map[v] for v in reversed(f.verts)]
            try:
                nf = self.bm.faces.new(verts)
                nf.material_index = f.material_index
                nf.smooth = f.smooth
            except ValueError:
                pass

    def build_object(self) -> bpy.types.Object:
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()

        for mn in self.mat_names:
            mesh.materials.append(get_material(mn))

        # Generate clean box-projected UVs directly in bmesh for reliable headless export
        uv_layer = mesh.uv_layers.new(name="UVMap")
        for poly in mesh.polygons:
            n = poly.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            for li in poly.loop_indices:
                v = mesh.vertices[mesh.loops[li].vertex_index].co
                if az >= ax and az >= ay:
                    u, w = v.x * 1.4 + 0.5, v.y * 1.4 + 0.5
                elif ax >= ay:
                    u, w = v.y * 1.4 + 0.5, v.z * 1.4 + 0.5
                else:
                    u, w = v.x * 1.4 + 0.5, v.z * 1.4 + 0.5
                uv_layer.data[li].uv = (u, w)

        obj = bpy.data.objects.new(self.name, mesh)
        obj.location = (0.0, 0.0, 0.0)
        bpy.context.collection.objects.link(obj)
        return obj


# ---------------------------------------------------------------------------
# Shaolin Monk Fighter (14 Pivot-Local Named Meshes — PS2 Hero Quality)
# ---------------------------------------------------------------------------
def build_hips() -> PartBuilder:
    pb = PartBuilder("HipsMesh")

    # Multi-pleated flowing kung-fu robe skirt (y = -0.275 .. +0.065)
    def skirt_pleat_fn(gx, gy, gz, angle, r_idx):
        t = max(0.0, min(1.0, (0.065 - gy) / 0.34))
        amp = 0.004 + 0.018 * (t ** 1.15)
        # Primary deep kung-fu robe pleats + subtle secondary cloth ripple
        wave = math.cos(angle * 6.0) * amp + math.sin(angle * 12.0 + 0.4) * (amp * 0.25)
        ca, sa = math.cos(angle), math.sin(angle)
        return (gx + ca * wave, gy, gz + sa * wave)

    skirt_ctrl = [
        {"y": -0.275, "rx": 0.252, "rz": 0.312, "x_off": -0.004},
        {"y": -0.190, "rx": 0.228, "rz": 0.284, "x_off": -0.002},
        {"y": -0.095, "rx": 0.196, "rz": 0.246, "x_off": -0.004},
        {"y":  0.000, "rx": 0.172, "rz": 0.220, "x_off": -0.006},
        {"y":  0.065, "rx": 0.156, "rz": 0.205, "x_off": -0.008},
    ]
    pb.add_loft(
        subdivide_rings(skirt_ctrl, 1),
        sides=16,
        mat_name="RobeDark",
        smooth=True,
        cap_smooth=False,
        mod_fn=skirt_pleat_fn,
    )

    # Thick wrapped multi-band crimson sash belt (y = -0.014 .. +0.145)
    sash_ctrl = [
        {"y": -0.014, "rx": 0.192, "rz": 0.240, "x_off": -0.006},
        {"y":  0.018, "rx": 0.206, "rz": 0.252, "x_off": -0.003},
        {"y":  0.045, "rx": 0.196, "rz": 0.244, "x_off": -0.003},  # wrapped band seam
        {"y":  0.078, "rx": 0.212, "rz": 0.258, "x_off": -0.001},
        {"y":  0.112, "rx": 0.194, "rz": 0.240, "x_off": -0.005},
        {"y":  0.145, "rx": 0.168, "rz": 0.214, "x_off": -0.008},
    ]
    pb.add_loft(sash_ctrl, sides=16, mat_name="Sash", smooth=True, cap_smooth=False)

    # Sculpted double-loop front sash knot at (0.202, 0.060, 0.0)
    pb.add_uv_sphere(
        radius=0.052, segs=8, rings=4, mat_name="Sash",
        offset=(0.204, 0.060, 0.0), scale=(0.82, 0.86, 1.08), smooth=True,
    )
    # Left & right cloth knot loops
    for side in (-1.0, 1.0):
        pb.add_torus_ring(
            major_r=0.036, minor_r=0.014, major_seg=8, minor_seg=5,
            mat_name="Sash", offset=(0.210, 0.058, side * 0.046),
            rot_deg=(side * 22.0, 12.0, 8.0), smooth=True,
        )
    return pb


def build_sash_front() -> PartBuilder:
    pb = PartBuilder("SashFrontMesh")
    pb.add_ribbon([
        {"y":  0.012, "x": 0.006, "z":  0.000, "half_w": 0.064, "half_t": 0.018},
        {"y": -0.110, "x": 0.022, "z":  0.004, "half_w": 0.078, "half_t": 0.020},
        {"y": -0.250, "x": 0.034, "z": -0.002, "half_w": 0.082, "half_t": 0.017},
        {"y": -0.390, "x": 0.044, "z":  0.000, "half_w": 0.052, "half_t": 0.011},
    ], mat_name="Sash", smooth=True, subdivisions=2, cross_points=8)
    return pb


def build_sash_tail_a() -> PartBuilder:
    pb = PartBuilder("SashTailAMesh")
    pb.add_ribbon([
        {"y":  0.012, "x": -0.008, "z": 0.000, "half_w": 0.042, "half_t": 0.014},
        {"y": -0.120, "x": -0.024, "z": 0.006, "half_w": 0.054, "half_t": 0.015},
        {"y": -0.270, "x": -0.046, "z": 0.014, "half_w": 0.052, "half_t": 0.013},
        {"y": -0.410, "x": -0.068, "z": 0.020, "half_w": 0.030, "half_t": 0.009},
    ], mat_name="Sash", smooth=True, subdivisions=2, cross_points=8)
    return pb


def build_sash_tail_b() -> PartBuilder:
    pb = PartBuilder("SashTailBMesh")
    pb.add_ribbon([
        {"y":  0.012, "x": -0.008, "z":  0.000, "half_w": 0.038, "half_t": 0.012},
        {"y": -0.105, "x": -0.020, "z": -0.006, "half_w": 0.046, "half_t": 0.014},
        {"y": -0.230, "x": -0.038, "z": -0.012, "half_w": 0.044, "half_t": 0.012},
        {"y": -0.345, "x": -0.056, "z": -0.018, "half_w": 0.026, "half_t": 0.008},
    ], mat_name="Sash", smooth=True, subdivisions=2, cross_points=8)
    return pb


def build_torso() -> PartBuilder:
    pb = PartBuilder("TorsoMesh")

    # Sculpted athletic V-tapered upper body (y = -0.05 .. +0.60)
    def torso_anatomy(gx, gy, gz, angle, r_idx):
        ca, sa = math.cos(angle), math.sin(angle)
        dx = 0.0
        dz = 0.0
        # Waist cloth folds near bottom (y < 0.14)
        if gy < 0.15:
            wt = max(0.0, (0.15 - gy) / 0.20)
            fold = math.cos(angle * 7.0) * 0.006 * wt
            dx += ca * fold
            dz += sa * fold
        # Pectoral contour & sternum groove (y in 0.18 .. 0.48)
        if 0.18 < gy < 0.49 and ca > 0.15:
            pt = math.sin(((gy - 0.18) / 0.31) * math.pi)
            pec_lobe = math.sin(min(1.0, abs(sa) * 1.35) * math.pi)
            dx += (0.028 * pt * (ca ** 1.15)) * (0.28 + 0.72 * pec_lobe)
            # Subtle central sternum hollow
            if abs(sa) < 0.22:
                dx -= 0.008 * pt * (1.0 - abs(sa) / 0.22)
        # Back shoulder blades & spinal crease (y in 0.16 .. 0.50)
        if 0.16 < gy < 0.52 and ca < -0.25:
            bt = math.sin(((gy - 0.16) / 0.36) * math.pi)
            spine = max(0.0, 1.0 - abs(sa) * 3.2)
            scapula = math.sin(min(1.0, max(0.0, (abs(sa) - 0.18) * 1.8)) * math.pi)
            dx += 0.011 * bt * spine - 0.012 * bt * scapula * abs(ca)
        # Broad athletic lats along +-Z
        if 0.14 < gy < 0.49:
            lt = math.sin(((gy - 0.14) / 0.35) * math.pi)
            dz += math.copysign(0.016 * lt * (abs(sa) ** 1.4), sa)
        return (gx + dx, gy, gz + dz)

    torso_ctrl = [
        {"y": -0.050, "rx": 0.158, "rz": 0.214, "x_off": -0.005},
        {"y":  0.045, "rx": 0.136, "rz": 0.186, "x_off": -0.012},  # cinched waist
        {"y":  0.145, "rx": 0.152, "rz": 0.218, "x_off": -0.002},  # lower ribcage
        {"y":  0.265, "rx": 0.182, "rz": 0.272, "x_off":  0.014},  # mid chest
        {"y":  0.395, "rx": 0.206, "rz": 0.324, "x_off":  0.026},  # upper pecs / broad shoulders
        {"y":  0.495, "rx": 0.168, "rz": 0.286, "x_off":  0.012},  # trapezius / collarbone slope
        {"y":  0.555, "rx": 0.118, "rz": 0.172, "x_off":  0.004},  # trap taper
        {"y":  0.605, "rx": 0.086, "rz": 0.104, "x_off":  0.000},  # neck base
    ]
    pb.add_loft(
        subdivide_rings(torso_ctrl, 1),
        sides=18,
        mat_name="Robe",
        smooth=True,
        cap_smooth=False,
        mod_fn=torso_anatomy,
    )

    # Cream inner V-neck tunic exposed at chest opening
    tunic_ctrl = [
        {"y": 0.245, "rx": 0.020, "rz": 0.048, "x_off": 0.002},
        {"y": 0.350, "rx": 0.028, "rz": 0.072, "x_off": 0.014},
        {"y": 0.460, "rx": 0.032, "rz": 0.086, "x_off": 0.012},
        {"y": 0.525, "rx": 0.022, "rz": 0.074, "x_off": -0.008},
    ]
    pb.add_loft(tunic_ctrl, sides=10, mat_name="Cream", offset=(0.200, 0.0, 0.0), smooth=True)

    # Layered overlapping kung-fu gi lapels (Sash) hugging pectoral slope with hem thickness
    pb.add_ribbon([
        {"y": 0.165, "x": 0.194, "z":  0.010, "half_w": 0.032, "half_t": 0.015},
        {"y": 0.275, "x": 0.222, "z": -0.042, "half_w": 0.035, "half_t": 0.016},
        {"y": 0.405, "x": 0.236, "z": -0.086, "half_w": 0.036, "half_t": 0.017},
        {"y": 0.515, "x": 0.174, "z": -0.104, "half_w": 0.032, "half_t": 0.016},
    ], mat_name="Sash", smooth=True, subdivisions=1, cross_points=6)
    pb.add_ribbon([
        {"y": 0.185, "x": 0.188, "z": -0.018, "half_w": 0.030, "half_t": 0.014},
        {"y": 0.285, "x": 0.218, "z":  0.042, "half_w": 0.035, "half_t": 0.016},
        {"y": 0.405, "x": 0.236, "z":  0.086, "half_w": 0.036, "half_t": 0.017},
        {"y": 0.515, "x": 0.174, "z":  0.104, "half_w": 0.032, "half_t": 0.016},
    ], mat_name="Sash", smooth=True, subdivisions=1, cross_points=6)

    # Draped shoulder vest / collar trim (RobeDark)
    vest_ctrl = [
        {"y": 0.482, "rx": 0.180, "rz": 0.302, "x_off": 0.012},
        {"y": 0.528, "rx": 0.152, "rz": 0.238, "x_off": 0.006},
        {"y": 0.588, "rx": 0.102, "rz": 0.138, "x_off": 0.000},
    ]
    pb.add_loft(vest_ctrl, sides=18, mat_name="RobeDark", smooth=True, cap_smooth=False)

    # 14-bead smooth spherical wooden prayer necklace + larger carved central lotus bead
    bead_count = 14
    tilt_rad = math.radians(-28.0)
    ct, st = math.cos(tilt_rad), math.sin(tilt_rad)
    for i in range(bead_count):
        a = (i / bead_count) * math.tau
        lx = math.cos(a) * 0.232
        lz = math.sin(a) * 0.240
        gx = 0.058 + lx * ct
        gy = 0.460 + lx * st
        gz = lz
        if i == 0:
            # Larger carved central lotus bead
            pb.add_uv_sphere(
                radius=0.039, segs=8, rings=4, mat_name="Bead",
                offset=(gx + 0.010, gy - 0.010, gz), scale=(1.0, 1.15, 1.0), smooth=True,
            )
            pb.add_torus_ring(
                major_r=0.036, minor_r=0.007, major_seg=8, minor_seg=4,
                mat_name="Bead", offset=(gx + 0.010, gy - 0.010, gz),
                rot_deg=(0.0, 0.0, -28.0), smooth=True,
            )
        else:
            pb.add_uv_sphere(
                radius=0.025, segs=6, rings=3, mat_name="Bead",
                offset=(gx, gy, gz), smooth=True,
            )

    return pb


def build_head() -> PartBuilder:
    pb = PartBuilder("HeadMesh")

    # Smooth oval human cranium with brow ridge, cheekbones, tapered jaw & chin
    def face_anatomy(gx, gy, gz, angle, r_idx):
        ca, sa = math.cos(angle), math.sin(angle)
        dx = 0.0
        dz = 0.0
        # Chin / jawline sharpness
        if 0.045 < gy < 0.115 and ca > 0.35:
            jt = math.sin(((gy - 0.045) / 0.070) * math.pi)
            dx += 0.018 * jt * ((ca - 0.35) / 0.65)
            # Taper side jaw smoothly
            dz -= math.copysign(0.006 * jt * abs(sa), sa)
        # Cheekbones flare
        if 0.120 < gy < 0.185 and 0.05 < ca < 0.85:
            ct = math.sin(((gy - 0.120) / 0.065) * math.pi)
            dz += math.copysign(0.013 * ct * math.sin(ca * math.pi), sa)
            dx += 0.007 * ct * math.sin(ca * math.pi)
        # Prominent martial artist brow ridge
        if 0.192 < gy < 0.232 and ca > 0.50:
            bt = math.sin(((gy - 0.192) / 0.040) * math.pi)
            dx += 0.014 * bt * ((ca - 0.50) / 0.50)
        # Slight occipital curve at back of skull
        if 0.14 < gy < 0.28 and ca < -0.5:
            dx -= 0.008 * abs(ca) * math.sin(((gy - 0.14) / 0.14) * math.pi)
        return (gx + dx, gy, gz + dz)

    head_ctrl = [
        {"y": -0.040, "rx": 0.082, "rz": 0.090, "x_off": -0.008},  # neck base
        {"y":  0.025, "rx": 0.072, "rz": 0.074, "x_off": -0.004},  # upper neck
        {"y":  0.068, "rx": 0.096, "rz": 0.086, "x_off":  0.028},  # chin & jaw
        {"y":  0.118, "rx": 0.116, "rz": 0.106, "x_off":  0.024},  # mouth/lower cheek
        {"y":  0.158, "rx": 0.128, "rz": 0.118, "x_off":  0.018},  # cheekbones
        {"y":  0.205, "rx": 0.138, "rz": 0.124, "x_off":  0.010},  # brow ridge
        {"y":  0.268, "rx": 0.134, "rz": 0.120, "x_off":  0.000},  # forehead / cranium
        {"y":  0.326, "rx": 0.104, "rz": 0.094, "x_off": -0.008},  # upper skull
        {"y":  0.362, "rx": 0.036, "rz": 0.032, "x_off": -0.012},  # crown
    ]
    pb.add_loft(
        subdivide_rings(head_ctrl, 1),
        sides=18,
        mat_name="Skin",
        smooth=True,
        mod_fn=face_anatomy,
    )

    # Sculpted nose (bridge + tip + nostrils)
    pb.add_loft([
        {"y": -0.036, "rx": 0.026, "rz": 0.022, "x_off":  0.012},
        {"y": -0.016, "rx": 0.030, "rz": 0.024, "x_off":  0.016},
        {"y":  0.012, "rx": 0.020, "rz": 0.018, "x_off":  0.006},
        {"y":  0.042, "rx": 0.013, "rz": 0.015, "x_off": -0.004},
    ], sides=8, mat_name="Skin", offset=(0.144, 0.152, 0.0), rot_deg=(0.0, 0.0, 12.0), smooth=True)
    for sz in (-0.016, 0.016):
        pb.add_uv_sphere(
            radius=0.012, segs=6, rings=3, mat_name="Skin",
            offset=(0.152, 0.124, sz), scale=(1.0, 0.78, 0.95), smooth=True,
        )

    # Sculpted lips / determined mouth crease
    pb.add_ribbon([
        {"y": 0.101, "x": 0.132, "z": -0.034, "half_w": 0.005, "half_t": 0.008},
        {"y": 0.104, "x": 0.143, "z":  0.000, "half_w": 0.006, "half_t": 0.011},
        {"y": 0.101, "x": 0.132, "z":  0.034, "half_w": 0.005, "half_t": 0.008},
    ], mat_name="SkinShade", smooth=True, subdivisions=1, cross_points=6)
    pb.add_ribbon([
        {"y": 0.092, "x": 0.130, "z": -0.028, "half_w": 0.006, "half_t": 0.009},
        {"y": 0.091, "x": 0.142, "z":  0.000, "half_w": 0.007, "half_t": 0.012},
        {"y": 0.092, "x": 0.130, "z":  0.028, "half_w": 0.006, "half_t": 0.009},
    ], mat_name="Skin", smooth=True, subdivisions=1, cross_points=6)

    # Recessed eye sockets (SkinShade), glossy eyes (Eye), upper/lower eyelids (Skin)
    for sz in (-0.050, 0.050):
        # Socket shadow recess
        pb.add_loft([
            {"y": -0.018, "rx": 0.012, "rz": 0.028},
            {"y":  0.000, "rx": 0.016, "rz": 0.032},
            {"y":  0.018, "rx": 0.012, "rz": 0.028},
        ], sides=8, mat_name="SkinShade", offset=(0.131, 0.178, sz), smooth=True)
        # Glossy eyeball
        pb.add_uv_sphere(
            radius=0.017, segs=8, rings=4, mat_name="Eye",
            offset=(0.141, 0.177, sz), scale=(0.75, 0.72, 1.12), smooth=True,
        )
        # Upper eyelid arc
        pb.add_ribbon([
            {"y": 0.183, "x": 0.138, "z": sz - 0.024, "half_w": 0.004, "half_t": 0.008},
            {"y": 0.188, "x": 0.148, "z": sz,         "half_w": 0.005, "half_t": 0.010},
            {"y": 0.183, "x": 0.138, "z": sz + 0.024, "half_w": 0.004, "half_t": 0.008},
        ], mat_name="Skin", smooth=True, subdivisions=1, cross_points=6)
        # Lower eyelid arc
        pb.add_ribbon([
            {"y": 0.170, "x": 0.136, "z": sz - 0.022, "half_w": 0.003, "half_t": 0.007},
            {"y": 0.168, "x": 0.145, "z": sz,         "half_w": 0.004, "half_t": 0.008},
            {"y": 0.170, "x": 0.136, "z": sz + 0.022, "half_w": 0.003, "half_t": 0.007},
        ], mat_name="Skin", smooth=True, subdivisions=1, cross_points=6)

    # Expressive angled eyebrows
    pb.add_box((0.024, 0.014, 0.056), "Brow", offset=(0.145, 0.206, -0.052), rot_deg=(-15.0, 0.0, 0.0), smooth=True, bevel=0.003)
    pb.add_box((0.024, 0.014, 0.056), "Brow", offset=(0.145, 0.206,  0.052), rot_deg=( 15.0, 0.0, 0.0), smooth=True, bevel=0.003)

    # Detailed ears with outer helix rim on ±Z
    for sz in (-0.126, 0.126):
        side = 1.0 if sz > 0 else -1.0
        pb.add_loft([
            {"y": -0.036, "rx": 0.020, "rz": 0.012, "x_off":  0.002},
            {"y":  0.000, "rx": 0.028, "rz": 0.015, "x_off":  0.000},
            {"y":  0.038, "rx": 0.024, "rz": 0.013, "x_off": -0.002},
        ], sides=8, mat_name="Skin", offset=(-0.006, 0.166, sz), smooth=True)
        # Outer rim curl
        pb.add_torus_ring(
            major_r=0.026, minor_r=0.006, major_seg=6, minor_seg=4,
            mat_name="Skin", offset=(-0.008, 0.168, sz + side * 0.006),
            rot_deg=(0.0, 90.0, 0.0), smooth=True,
        )

    # Wrapped cloth headband (Sash) with layered fold ridge
    hb_ctrl = [
        {"y": 0.216, "rx": 0.145, "rz": 0.131, "x_off":  0.006},
        {"y": 0.236, "rx": 0.150, "rz": 0.136, "x_off":  0.004},
        {"y": 0.252, "rx": 0.144, "rz": 0.130, "x_off":  0.001},  # fold crease
        {"y": 0.270, "rx": 0.143, "rz": 0.128, "x_off": -0.002},
    ]
    pb.add_loft(hb_ctrl, sides=18, mat_name="Sash", smooth=True, cap_smooth=False)

    # Rear headband knot + gracefully curved tails trailing -X
    pb.add_uv_sphere(
        radius=0.028, segs=8, rings=3, mat_name="Sash",
        offset=(-0.144, 0.236, 0.0), scale=(0.8, 0.9, 1.1), smooth=True,
    )
    pb.add_ribbon([
        {"y": 0.234, "x": -0.146, "z": 0.016, "half_w": 0.018, "half_t": 0.009},
        {"y": 0.206, "x": -0.206, "z": 0.036, "half_w": 0.024, "half_t": 0.009},
        {"y": 0.158, "x": -0.268, "z": 0.052, "half_w": 0.014, "half_t": 0.006},
    ], mat_name="Sash", smooth=True, subdivisions=1, cross_points=6)
    pb.add_ribbon([
        {"y": 0.226, "x": -0.146, "z": -0.016, "half_w": 0.016, "half_t": 0.008},
        {"y": 0.186, "x": -0.196, "z": -0.036, "half_w": 0.020, "half_t": 0.008},
        {"y": 0.130, "x": -0.244, "z": -0.048, "half_w": 0.013, "half_t": 0.005},
    ], mat_name="Sash", smooth=True, subdivisions=1, cross_points=6)
    return pb


def build_left_upper_arm() -> PartBuilder:
    pb = PartBuilder("LeftUpperArmMesh")
    # Defined deltoid cap + muscular upper sleeve + thick rolled kung-fu cuff
    ctrl = [
        {"y": -0.295, "rx": 0.068, "rz": 0.062, "x_off": -0.002, "mat": "RobeDark"},
        {"y": -0.268, "rx": 0.092, "rz": 0.084, "x_off":  0.002, "mat": "RobeDark"},  # rolled cuff lip
        {"y": -0.228, "rx": 0.084, "rz": 0.076, "x_off":  0.004, "mat": "RobeDark"},
        {"y": -0.145, "rx": 0.095, "rz": 0.084, "x_off":  0.016, "mat": "Robe"},      # bicep swell
        {"y": -0.045, "rx": 0.098, "rz": 0.090, "x_off":  0.006, "mat": "Robe"},
        {"y":  0.022, "rx": 0.108, "rz": 0.104, "x_off":  0.004, "mat": "Robe"},      # deltoid cap
        {"y":  0.072, "rx": 0.058, "rz": 0.058, "x_off":  0.000, "mat": "Robe"},
    ]
    pb.add_loft(subdivide_rings(ctrl, 1), sides=16, mat_name="Robe", smooth=True, cap_smooth=False)
    return pb


def build_left_forearm() -> PartBuilder:
    pb = PartBuilder("LeftForearmMesh")

    # Muscular tapered forearm (Skin) y = +0.02 .. -0.255
    fore_ctrl = [
        {"y": -0.255, "rx": 0.048, "rz": 0.043, "x_off":  0.000},
        {"y": -0.185, "rx": 0.058, "rz": 0.053, "x_off":  0.003},
        {"y": -0.110, "rx": 0.072, "rz": 0.065, "x_off":  0.008},
        {"y": -0.042, "rx": 0.078, "rz": 0.072, "x_off":  0.008},
        {"y":  0.020, "rx": 0.064, "rz": 0.060, "x_off": -0.004},
    ]
    pb.add_loft(subdivide_rings(fore_ctrl, 1), sides=14, mat_name="Skin", smooth=True)

    # Overlapping diagonal cloth wrist wraps (Cream) + crimson sash tie (Sash)
    pb.add_loft([
        {"y": -0.252, "rx": 0.054, "rz": 0.049, "x_off": 0.000},
        {"y": -0.155, "rx": 0.068, "rz": 0.062, "x_off": 0.005},
    ], sides=14, mat_name="Cream", smooth=True, cap_smooth=False)
    pb.add_helical_wrap(
        y_start=-0.246, y_end=-0.160, r_start=0.055, r_end=0.068,
        turns=2.5, cord_r=0.007, steps=12, sides=4, mat_name="Cream",
        offset=(0.003, 0.0, 0.0), rz_scale=0.92,
    )
    pb.add_loft([
        {"y": -0.244, "rx": 0.059, "rz": 0.054, "x_off": 0.000},
        {"y": -0.218, "rx": 0.063, "rz": 0.058, "x_off": 0.001},
    ], sides=14, mat_name="Sash", smooth=True, cap_smooth=False)

    # Sculpted anatomical clenched fist: palm pad + 4 curled finger/knuckle ridges + tucked thumb
    pb.add_loft([
        {"y": -0.342, "rx": 0.040, "rz": 0.036, "x_off": 0.006},
        {"y": -0.305, "rx": 0.052, "rz": 0.048, "x_off": 0.010},
        {"y": -0.250, "rx": 0.044, "rz": 0.040, "x_off": 0.000},
    ], sides=10, mat_name="Skin", offset=(0.004, 0.0, 0.0), smooth=True)

    # 4 distinct curled finger/knuckle ridges along the front (+X) of the fist
    for i, fz in enumerate((-0.032, -0.011, 0.011, 0.032)):
        flen = 0.022 if i in (1, 2) else 0.019
        pb.add_box(
            (0.030, flen, 0.019), "Skin",
            offset=(0.052, -0.312 + (1.5 - abs(i - 1.5)) * 0.002, fz),
            rot_deg=(0.0, 0.0, -8.0), smooth=True, bevel=0.0,
        )

    # Tucked thumb crossing over the curled fingers
    pb.add_loft([
        {"y": -0.024, "rx": 0.017, "rz": 0.015, "x_off":  0.004},
        {"y":  0.000, "rx": 0.019, "rz": 0.017, "x_off":  0.006},
        {"y":  0.024, "rx": 0.015, "rz": 0.014, "x_off": -0.002},
    ], sides=6, mat_name="Skin", offset=(0.048, -0.290, 0.030), rot_deg=(28.0, 0.0, -34.0), smooth=True)
    return pb


def build_left_thigh() -> PartBuilder:
    pb = PartBuilder("LeftThighMesh")

    # Flowing baggy pleated kung-fu trousers gathered tightly above the knee
    def leg_pleat(gx, gy, gz, angle, r_idx):
        t = math.sin(max(0.0, min(1.0, (0.040 - gy) / 0.460)) * math.pi)
        amp = 0.014 * t
        wave = math.cos(angle * 5.0) * amp + math.sin(angle * 10.0) * (amp * 0.25)
        return (gx + math.cos(angle) * wave, gy, gz + math.sin(angle) * wave)

    thigh_ctrl = [
        {"y": -0.420, "rx": 0.092, "rz": 0.086, "x_off": 0.000},  # knee gather
        {"y": -0.345, "rx": 0.148, "rz": 0.136, "x_off": 0.006},  # baggy puff
        {"y": -0.235, "rx": 0.168, "rz": 0.156, "x_off": 0.012},
        {"y": -0.105, "rx": 0.160, "rz": 0.148, "x_off": 0.010},
        {"y":  0.040, "rx": 0.132, "rz": 0.128, "x_off": 0.000},
    ]
    pb.add_loft(
        subdivide_rings(thigh_ctrl, 1),
        sides=16,
        mat_name="Robe",
        smooth=True,
        cap_smooth=False,
        mod_fn=leg_pleat,
    )
    return pb


def build_left_shin() -> PartBuilder:
    pb = PartBuilder("LeftShinMesh")

    # Athletic calf silhouette wrapped in cream puttee cloth
    calf_ctrl = [
        {"y": -0.365, "rx": 0.062, "rz": 0.058, "x_off":  0.000},
        {"y": -0.270, "rx": 0.076, "rz": 0.070, "x_off": -0.006},
        {"y": -0.175, "rx": 0.096, "rz": 0.088, "x_off": -0.014},
        {"y": -0.095, "rx": 0.106, "rz": 0.096, "x_off": -0.018},  # calf swell
        {"y": -0.020, "rx": 0.096, "rz": 0.090, "x_off":  0.002},
        {"y":  0.032, "rx": 0.090, "rz": 0.086, "x_off":  0.008},
    ]
    pb.add_loft(subdivide_rings(calf_ctrl, 1), sides=14, mat_name="Cream", smooth=True, cap_smooth=False)

    # Diagonal layered puttee criss-cross wrap strips (RobeDark)
    for y_pos, rx, rz, tilt in [
        (-0.12, 0.105, 0.096,  10.0),
        (-0.19, 0.096, 0.088, -10.0),
        (-0.26, 0.080, 0.074,   9.0),
    ]:
        pb.add_loft([
            {"y": -0.014, "rx": rx, "rz": rz},
            {"y":  0.014, "rx": rx + 0.003, "rz": rz + 0.003},
        ], sides=12, mat_name="RobeDark", offset=(-0.010, y_pos, 0.0), rot_deg=(tilt, 0.0, 0.0), smooth=True, cap_smooth=False)

    # Crimson ankle tie (Sash)
    pb.add_loft([
        {"y": -0.358, "rx": 0.068, "rz": 0.064, "x_off":  0.000},
        {"y": -0.292, "rx": 0.080, "rz": 0.074, "x_off": -0.004},
    ], sides=12, mat_name="Sash", smooth=True, cap_smooth=False)

    # Sleek curved Chinese kung-fu cloth shoe (Shoe + Cream white sole trim) pointing +X
    shoe_ctrl = [
        {"y": -0.440, "rx": 0.144, "rz": 0.064, "x_off": 0.072, "mat": "Cream"},  # crisp white sole trim
        {"y": -0.422, "rx": 0.145, "rz": 0.067, "x_off": 0.074, "mat": "Shoe"},
        {"y": -0.398, "rx": 0.126, "rz": 0.066, "x_off": 0.056, "mat": "Shoe"},   # rounded toe vamp
        {"y": -0.376, "rx": 0.092, "rz": 0.062, "x_off": 0.028, "mat": "Shoe"},
        {"y": -0.355, "rx": 0.068, "rz": 0.056, "x_off": 0.005, "mat": "Shoe"},
    ]
    pb.add_loft(shoe_ctrl, sides=14, mat_name="Shoe", smooth=True, cap_smooth=False)
    return pb


def build_monk_parts() -> list:
    left_upper = build_left_upper_arm()
    right_upper = PartBuilder("RightUpperArmMesh")
    right_upper.mirror_z_from(left_upper)

    left_forearm = build_left_forearm()
    right_forearm = PartBuilder("RightForearmMesh")
    right_forearm.mirror_z_from(left_forearm)

    left_thigh = build_left_thigh()
    right_thigh = PartBuilder("RightThighMesh")
    right_thigh.mirror_z_from(left_thigh)

    left_shin = build_left_shin()
    right_shin = PartBuilder("RightShinMesh")
    right_shin.mirror_z_from(left_shin)

    parts = [
        build_hips(),
        build_sash_front(),
        build_sash_tail_a(),
        build_sash_tail_b(),
        build_torso(),
        build_head(),
        left_upper,
        left_forearm,
        right_upper,
        right_forearm,
        left_thigh,
        left_shin,
        right_thigh,
        right_shin,
    ]
    return [p.build_object() for p in parts]


# ---------------------------------------------------------------------------
# Weapon Models (origin = hand grip center, extending along Godot +Y)
# ---------------------------------------------------------------------------
def build_bo_staff() -> bpy.types.Object:
    pb = PartBuilder("BoStaffMesh")

    # Smooth 16-sided subtly tapered ironwood shaft (y = -0.80 .. +1.30)
    shaft_ctrl = [
        {"y": -0.79, "rx": 0.025, "rz": 0.025},
        {"y": -0.50, "rx": 0.028, "rz": 0.028},
        {"y": -0.15, "rx": 0.029, "rz": 0.029},
        {"y":  0.15, "rx": 0.029, "rz": 0.029},
        {"y":  0.70, "rx": 0.028, "rz": 0.028},
        {"y":  1.29, "rx": 0.025, "rz": 0.025},
    ]
    pb.add_loft(shaft_ctrl, sides=16, mat_name="Wood", smooth=True, cap_smooth=False)

    # Raised spiral cord grip wrap (Grip) over inner sleeve
    pb.add_loft([
        {"y": -0.135, "rx": 0.031, "rz": 0.031},
        {"y":  0.135, "rx": 0.031, "rz": 0.031},
    ], sides=14, mat_name="Grip", smooth=True, cap_smooth=False)
    pb.add_helical_wrap(
        y_start=-0.128, y_end=0.128, r_start=0.032, r_end=0.032,
        turns=6.0, cord_r=0.0055, steps=30, sides=5, mat_name="Grip",
    )

    # Turned ribbed bronze collars framing grip
    for yc in (-0.145, 0.145):
        pb.add_loft([
            {"y": yc - 0.022, "rx": 0.033, "rz": 0.033},
            {"y": yc - 0.010, "rx": 0.038, "rz": 0.038},
            {"y": yc,         "rx": 0.035, "rz": 0.035},
            {"y": yc + 0.010, "rx": 0.038, "rz": 0.038},
            {"y": yc + 0.022, "rx": 0.033, "rz": 0.033},
        ], sides=16, mat_name="Gold", smooth=True, cap_smooth=False)

    # Decorative turned bronze/gold endcaps
    pb.add_loft([
        {"y": 1.16, "rx": 0.029, "rz": 0.029},
        {"y": 1.18, "rx": 0.035, "rz": 0.035},
        {"y": 1.21, "rx": 0.032, "rz": 0.032},
        {"y": 1.25, "rx": 0.036, "rz": 0.036},
        {"y": 1.30, "rx": 0.033, "rz": 0.033},
        {"y": 1.33, "rx": 0.024, "rz": 0.024},
        {"y": 1.345, "rx": 0.010, "rz": 0.010},
    ], sides=16, mat_name="Gold", smooth=True, cap_smooth=False)

    pb.add_loft([
        {"y": -0.845, "rx": 0.010, "rz": 0.010},
        {"y": -0.83, "rx": 0.024, "rz": 0.024},
        {"y": -0.80, "rx": 0.033, "rz": 0.033},
        {"y": -0.75, "rx": 0.036, "rz": 0.036},
        {"y": -0.71, "rx": 0.032, "rz": 0.032},
        {"y": -0.68, "rx": 0.035, "rz": 0.035},
        {"y": -0.66, "rx": 0.029, "rz": 0.029},
    ], sides=16, mat_name="Gold", smooth=True, cap_smooth=False)

    return pb.build_object()


def build_dao_saber() -> bpy.types.Object:
    pb = PartBuilder("DaoSaberMesh")

    # Oval wooden hilt core + ribbed spiral grip wrap
    pb.add_loft([
        {"y": -0.175, "rx": 0.022, "rz": 0.018},
        {"y": -0.100, "rx": 0.024, "rz": 0.020},
        {"y": -0.020, "rx": 0.025, "rz": 0.021},
        {"y":  0.050, "rx": 0.023, "rz": 0.019},
    ], sides=12, mat_name="Wood", smooth=True, cap_smooth=False)
    pb.add_helical_wrap(
        y_start=-0.160, y_end=0.038, r_start=0.024, r_end=0.025,
        turns=5.5, cord_r=0.0045, steps=26, sides=5, mat_name="Grip", rz_scale=0.84,
    )

    # Brass collar & smooth torus ring pommel
    pb.add_loft([
        {"y": -0.202, "rx": 0.029, "rz": 0.025},
        {"y": -0.184, "rx": 0.031, "rz": 0.027},
        {"y": -0.165, "rx": 0.026, "rz": 0.022},
    ], sides=14, mat_name="Gold", smooth=True, cap_smooth=False)
    pb.add_torus_ring(
        major_r=0.034, minor_r=0.009, major_seg=14, minor_seg=7,
        mat_name="Gold", offset=(0.0, -0.230, 0.0), smooth=True,
    )

    # Multi-strand flowing crimson silk tassel
    pb.add_uv_sphere(radius=0.018, segs=8, rings=4, mat_name="Tassel", offset=(0.0, -0.258, 0.0), smooth=True)
    for tz, tx_off, drop in [(-0.010, -0.006, 0.0), (0.0, 0.0, -0.025), (0.010, -0.004, 0.008)]:
        pb.add_ribbon([
            {"y": -0.262, "x":  0.000 + tx_off, "z": tz,        "half_w": 0.010, "half_t": 0.009},
            {"y": -0.350, "x": -0.030 + tx_off, "z": tz * 1.6,  "half_w": 0.014, "half_t": 0.010},
            {"y": -0.465 + drop, "x": -0.072 + tx_off, "z": tz * 2.1, "half_w": 0.008, "half_t": 0.006},
        ], mat_name="Tassel", smooth=True, subdivisions=2, cross_points=6)

    # Ornate cupped brass disc guard with rim lip
    pb.add_loft([
        {"y": 0.044, "rx": 0.056, "rz": 0.048},
        {"y": 0.056, "rx": 0.072, "rz": 0.062},
        {"y": 0.066, "rx": 0.076, "rz": 0.066},  # outer flared lip
        {"y": 0.078, "rx": 0.070, "rz": 0.060},
        {"y": 0.072, "rx": 0.048, "rz": 0.036},
        {"y": 0.064, "rx": 0.036, "rz": 0.024},
    ], sides=16, mat_name="Gold", smooth=True, cap_smooth=False)

    # Smooth curved beveled single-edged broadsword blade with fuller groove
    pb.add_beveled_blade([
        {"y": 0.072, "x_spine": -0.028, "x_bevel": 0.014, "x_edge": 0.034, "z_half_spine": 0.010, "z_half_bevel": 0.007},
        {"y": 0.240, "x_spine": -0.024, "x_bevel": 0.022, "x_edge": 0.046, "z_half_spine": 0.009, "z_half_bevel": 0.007},
        {"y": 0.440, "x_spine": -0.004, "x_bevel": 0.048, "x_edge": 0.076, "z_half_spine": 0.008, "z_half_bevel": 0.006},
        {"y": 0.640, "x_spine":  0.036, "x_bevel": 0.092, "x_edge": 0.126, "z_half_spine": 0.007, "z_half_bevel": 0.005},
        {"y": 0.790, "x_spine":  0.088, "x_bevel": 0.134, "x_edge": 0.164, "z_half_spine": 0.005, "z_half_bevel": 0.004},
        {"y": 0.895, "x_spine":  0.146, "x_bevel": 0.156, "x_edge": 0.166, "z_half_spine": 0.002, "z_half_bevel": 0.002},
    ], flat_mat="Steel", edge_mat="Edge", spine_mat="Gold", subdivisions=2, fuller=True)

    return pb.build_object()


def build_guandao() -> bpy.types.Object:
    pb = PartBuilder("GuanDaoMesh")

    # Heavy turned lacquered polearm shaft (y = -0.68 .. +1.22)
    pb.add_loft([
        {"y": -0.68, "rx": 0.033, "rz": 0.033},
        {"y": -0.35, "rx": 0.031, "rz": 0.031},
        {"y":  0.00, "rx": 0.032, "rz": 0.032},
        {"y":  0.55, "rx": 0.031, "rz": 0.031},
        {"y":  1.05, "rx": 0.033, "rz": 0.033},
        {"y":  1.22, "rx": 0.034, "rz": 0.034},
    ], sides=14, mat_name="Wood", smooth=True, cap_smooth=False)

    # Rear multi-faceted bronze counterweight collar + steel spike
    pb.add_loft([
        {"y": -0.76, "rx": 0.036, "rz": 0.036},
        {"y": -0.72, "rx": 0.046, "rz": 0.046},
        {"y": -0.68, "rx": 0.042, "rz": 0.042},
        {"y": -0.64, "rx": 0.037, "rz": 0.037},
    ], sides=14, mat_name="Gold", smooth=True, cap_smooth=False)
    pb.add_loft([
        {"y": -0.95, "rx": 0.003, "rz": 0.003},
        {"y": -0.87, "rx": 0.016, "rz": 0.016},
        {"y": -0.80, "rx": 0.028, "rz": 0.028},
        {"y": -0.75, "rx": 0.035, "rz": 0.035},
    ], sides=8, mat_name="Steel", smooth=False)

    # Sculpted bronze dragon-head collar (Gold) with snout, jaw, horns & crest
    pb.add_loft([
        {"y": 1.14, "rx": 0.042, "rz": 0.038},
        {"y": 1.20, "rx": 0.064, "rz": 0.052, "x_off":  0.008},
        {"y": 1.27, "rx": 0.078, "rz": 0.048, "x_off":  0.022},
        {"y": 1.32, "rx": 0.066, "rz": 0.038, "x_off":  0.034},
        {"y": 1.35, "rx": 0.048, "rz": 0.028, "x_off":  0.042},
    ], sides=14, mat_name="Gold", smooth=True, cap_smooth=False)
    # Dragon lower snout lip
    pb.add_box((0.054, 0.055, 0.034), "Gold", offset=(0.060, 1.31, 0.0), rot_deg=(0.0, 0.0, 18.0), smooth=True, bevel=0.006)
    # Dragon swept-back horns
    for side in (-1.0, 1.0):
        pb.add_loft([
            {"y": -0.045, "rx": 0.014, "rz": 0.012},
            {"y":  0.000, "rx": 0.010, "rz": 0.009},
            {"y":  0.045, "rx": 0.004, "rz": 0.004},
        ], sides=6, mat_name="Gold", offset=(-0.038, 1.29, side * 0.042), rot_deg=(side * 24.0, 0.0, -48.0), smooth=True)
    # Dragon dorsal crest
    pb.add_box((0.15, 0.072, 0.036), "Gold", offset=(-0.056, 1.26, 0.0), rot_deg=(0.0, 0.0, -18.0), smooth=True, bevel=0.006)

    # Multi-strand flowing crimson tassel beneath dragon mouth
    pb.add_uv_sphere(radius=0.022, segs=8, rings=4, mat_name="Tassel", offset=(-0.054, 1.195, 0.0), smooth=True)
    for tz, drop in [(-0.014, 0.01), (0.0, -0.025), (0.014, 0.008)]:
        pb.add_ribbon([
            {"y": 1.19, "x": -0.056, "z": tz,       "half_w": 0.013, "half_t": 0.011},
            {"y": 1.06, "x": -0.098, "z": tz * 1.5, "half_w": 0.018, "half_t": 0.013},
            {"y": 0.89 + drop, "x": -0.150, "z": tz * 2.0, "half_w": 0.010, "half_t": 0.007},
        ], mat_name="Tassel", smooth=True, subdivisions=2, cross_points=6)

    # Sweeping heavy crescent Guan Dao blade with beveled steel edge & fuller
    pb.add_beveled_blade([
        {"y": 1.31, "x_spine": -0.036, "x_bevel": 0.050, "x_edge": 0.088, "z_half_spine": 0.015, "z_half_bevel": 0.010},
        {"y": 1.48, "x_spine": -0.038, "x_bevel": 0.096, "x_edge": 0.148, "z_half_spine": 0.014, "z_half_bevel": 0.010},
        {"y": 1.68, "x_spine": -0.020, "x_bevel": 0.148, "x_edge": 0.214, "z_half_spine": 0.012, "z_half_bevel": 0.009},
        {"y": 1.88, "x_spine":  0.024, "x_bevel": 0.168, "x_edge": 0.228, "z_half_spine": 0.010, "z_half_bevel": 0.007},
        {"y": 2.04, "x_spine":  0.096, "x_bevel": 0.164, "x_edge": 0.202, "z_half_spine": 0.007, "z_half_bevel": 0.005},
        {"y": 2.15, "x_spine":  0.168, "x_bevel": 0.178, "x_edge": 0.188, "z_half_spine": 0.003, "z_half_bevel": 0.002},
    ], flat_mat="Steel", edge_mat="Edge", spine_mat="Gold", subdivisions=2, fuller=True)

    # Jade inlay strip hugging the blade spine
    jade_ctrl = [
        {"y": 1.36, "rx": 0.022, "rz": 0.016, "x_off": -0.018},
        {"y": 1.56, "rx": 0.028, "rz": 0.016, "x_off": -0.014},
        {"y": 1.76, "rx": 0.026, "rz": 0.015, "x_off":  0.012},
        {"y": 1.94, "rx": 0.018, "rz": 0.012, "x_off":  0.056},
    ]
    pb.add_loft(subdivide_rings(jade_ctrl, 1), sides=10, mat_name="Jade", smooth=True, cap_smooth=False)

    # Dorsal hook on back of blade
    pb.add_box((0.094, 0.042, 0.022), "Gold", offset=(-0.060, 1.70, 0.0), rot_deg=(0.0, 0.0, 28.0), smooth=True, bevel=0.005)

    return pb.build_object()


# ---------------------------------------------------------------------------
# Export & Verification Helpers
# ---------------------------------------------------------------------------
def export_selected_glb(filepath: str, objects: list) -> None:
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.export_scene.gltf(
        filepath=filepath,
        export_format='GLB',
        export_yup=True,
        export_apply=True,
        use_selection=True,
        export_normals=True,
        export_texcoords=True,
        export_materials='EXPORT',
    )


def inspect_glb(filepath: str) -> dict:
    """Parse GLB JSON chunk to report exact node names, triangle counts, and file size."""
    size_bytes = os.path.getsize(filepath)
    with open(filepath, "rb") as f:
        magic, version, length = struct.unpack("<III", f.read(12))
        assert magic == 0x46546C67, f"Invalid GLB magic in {filepath}"
        chunk_len, chunk_type = struct.unpack("<II", f.read(8))
        gltf = json.loads(f.read(chunk_len).decode("utf-8"))

    accessors = gltf.get("accessors", [])
    meshes = gltf.get("meshes", [])
    nodes = gltf.get("nodes", [])
    materials = [m.get("name", "") for m in gltf.get("materials", [])]

    total_tris = 0
    obj_tris = {}
    for m in meshes:
        tris = 0
        for prim in m.get("primitives", []):
            if "indices" in prim:
                tris += accessors[prim["indices"]]["count"] // 3
            elif "POSITION" in prim.get("attributes", {}):
                tris += accessors[prim["attributes"]["POSITION"]]["count"] // 3
        obj_tris[m.get("name", "unnamed")] = tris
        total_tris += tris

    return {
        "file": os.path.basename(filepath),
        "bytes": size_bytes,
        "nodes": [n.get("name", "") for n in nodes],
        "materials": materials,
        "obj_tris": obj_tris,
        "total_tris": total_tris,
    }


# ---------------------------------------------------------------------------
# Main Build
# ---------------------------------------------------------------------------
def main() -> None:
    print("=== ShaolinClash PS2 Hero Asset Builder (Blender 5.3.1) ===")

    # 1. Build & save Shaolin Monk (.blend in tools/blender/source/, .glb in assets/models/)
    reset_scene()
    monk_objs = build_monk_parts()
    monk_blend = os.path.join(SOURCE_DIR, "shaolin_monk.blend")
    monk_glb = os.path.join(OUT_DIR, "shaolin_monk.glb")
    bpy.ops.wm.save_as_mainfile(filepath=monk_blend)
    export_selected_glb(monk_glb, monk_objs)

    # 2. Build & export each weapon separately
    weapon_files = []
    for filename, builder in [
        ("weapon_bo_staff.glb", build_bo_staff),
        ("weapon_dao_saber.glb", build_dao_saber),
        ("weapon_guandao.glb", build_guandao),
    ]:
        reset_scene()
        wobj = builder()
        out_path = os.path.join(OUT_DIR, filename)
        export_selected_glb(out_path, [wobj])
        weapon_files.append(out_path)

    # 3. Verify & report all generated GLBs
    print("\n=== Export Verification ===")
    for path in [monk_glb] + weapon_files:
        info = inspect_glb(path)
        print(f"\nFile: {info['file']} ({info['bytes']:,} bytes) | Total tris: {info['total_tris']}")
        print(f"  Materials: {info['materials']}")
        print(f"  Objects ({len(info['obj_tris'])}):")
        for oname, tcount in info["obj_tris"].items():
            print(f"    - {oname}: {tcount} tris")


if __name__ == "__main__":
    main()
