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
    "Face":      ((0.84, 0.66, 0.52, 1.0), 0.64, 0.0),
    "SkinShade": ((0.56, 0.38, 0.26, 1.0), 0.82, 0.0),
    "Cream":     ((0.92, 0.87, 0.75, 1.0), 0.84, 0.0),
    "Shoe":      ((0.12, 0.10, 0.09, 1.0), 0.82, 0.0),
    "Bead":      ((0.36, 0.20, 0.10, 1.0), 0.44, 0.0),
    "Eye":       ((0.05, 0.04, 0.04, 1.0), 0.12, 0.0),
    "Brow":      ((0.14, 0.10, 0.08, 1.0), 0.74, 0.0),
    "Hair":      ((0.10, 0.08, 0.07, 1.0), 0.42, 0.05),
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
# Shaolin Monk Fighter (16 Pivot-Local Named Meshes — Shenmue II / Sifu Realism)
# ---------------------------------------------------------------------------
def build_hips() -> PartBuilder:
    pb = PartBuilder("HipsMesh")

    # Tailored Tangzhuang / kung-fu jacket lower hem draped cleanly over hips (y = -0.175 .. +0.065)
    # No giant flared cartoon skirt — subtle vertical drape & slight side vents
    def jacket_hem_fold(gx, gy, gz, angle, r_idx):
        t = max(0.0, min(1.0, (0.065 - gy) / 0.240))
        amp = 0.002 + 0.005 * (t ** 1.2)
        wave = math.cos(angle * 6.0) * amp + math.sin(angle * 10.0 + 0.5) * (amp * 0.25)
        # Subtle side vent slit relief at +-Z near bottom edge
        sa = math.sin(angle)
        if abs(sa) > 0.90 and gy < -0.09:
            vent = ((abs(sa) - 0.90) / 0.10) * t
            wave -= 0.004 * vent
        ca = math.cos(angle)
        return (gx + ca * wave, gy, gz + sa * wave)

    hem_ctrl = [
        {"y": -0.175, "rx": 0.148, "rz": 0.200, "x_off": -0.004},
        {"y": -0.105, "rx": 0.142, "rz": 0.194, "x_off": -0.003},
        {"y": -0.035, "rx": 0.136, "rz": 0.184, "x_off": -0.004},
        {"y":  0.025, "rx": 0.131, "rz": 0.174, "x_off": -0.005},
        {"y":  0.065, "rx": 0.128, "rz": 0.168, "x_off": -0.006},
    ]
    pb.add_loft(
        subdivide_rings(hem_ctrl, 1),
        sides=18,
        mat_name="RobeDark",
        smooth=True,
        cap_smooth=False,
        mod_fn=jacket_hem_fold,
    )

    # Flat wrapped cloth waist sash (y = 0.005 .. +0.115) — snug, realistic cloth thickness
    sash_ctrl = [
        {"y": 0.005, "rx": 0.140, "rz": 0.182, "x_off": -0.005},
        {"y": 0.032, "rx": 0.147, "rz": 0.189, "x_off": -0.003},
        {"y": 0.056, "rx": 0.142, "rz": 0.184, "x_off": -0.004},  # overlapping wrap seam
        {"y": 0.084, "rx": 0.148, "rz": 0.188, "x_off": -0.002},
        {"y": 0.115, "rx": 0.136, "rz": 0.176, "x_off": -0.005},
    ]
    pb.add_loft(sash_ctrl, sides=18, mat_name="Sash", smooth=True, cap_smooth=False)

    # Compact flat cloth front knot at (0.148, 0.058, 0.0)
    pb.add_box(
        (0.022, 0.036, 0.052), "Sash",
        offset=(0.148, 0.058, 0.0), rot_deg=(0.0, 0.0, -4.0),
        smooth=True, bevel=0.006,
    )
    # Tight flat side tuck loops
    for side in (-1.0, 1.0):
        pb.add_box(
            (0.016, 0.028, 0.032), "Sash",
            offset=(0.144, 0.056, side * 0.032), rot_deg=(side * 12.0, side * 14.0, 0.0),
            smooth=True, bevel=0.005,
        )
    return pb


def build_sash_front() -> PartBuilder:
    pb = PartBuilder("SashFrontMesh")
    pb.add_ribbon([
        {"y":  0.008, "x": 0.002, "z":  0.000, "half_w": 0.028, "half_t": 0.007},
        {"y": -0.095, "x": 0.010, "z":  0.002, "half_w": 0.034, "half_t": 0.007},
        {"y": -0.215, "x": 0.015, "z": -0.002, "half_w": 0.036, "half_t": 0.006},
        {"y": -0.320, "x": 0.019, "z":  0.000, "half_w": 0.028, "half_t": 0.005},
    ], mat_name="Sash", smooth=True, subdivisions=2, cross_points=8)
    return pb


def build_sash_tail_a() -> PartBuilder:
    pb = PartBuilder("SashTailAMesh")
    pb.add_ribbon([
        {"y":  0.008, "x": -0.002, "z": 0.000, "half_w": 0.024, "half_t": 0.006},
        {"y": -0.095, "x": -0.012, "z": 0.004, "half_w": 0.030, "half_t": 0.006},
        {"y": -0.210, "x": -0.022, "z": 0.008, "half_w": 0.030, "half_t": 0.005},
        {"y": -0.315, "x": -0.030, "z": 0.012, "half_w": 0.022, "half_t": 0.004},
    ], mat_name="Sash", smooth=True, subdivisions=2, cross_points=8)
    return pb


def build_sash_tail_b() -> PartBuilder:
    pb = PartBuilder("SashTailBMesh")
    pb.add_ribbon([
        {"y":  0.008, "x": -0.002, "z":  0.000, "half_w": 0.022, "half_t": 0.006},
        {"y": -0.085, "x": -0.010, "z": -0.004, "half_w": 0.026, "half_t": 0.005},
        {"y": -0.185, "x": -0.018, "z": -0.008, "half_w": 0.026, "half_t": 0.005},
        {"y": -0.275, "x": -0.024, "z": -0.011, "half_w": 0.020, "half_t": 0.004},
    ], mat_name="Sash", smooth=True, subdivisions=2, cross_points=8)
    return pb


def build_torso() -> PartBuilder:
    pb = PartBuilder("TorsoMesh")

    # Realistic athletic martial artist torso / tailored Tangzhuang jacket (y = -0.045 .. +0.565)
    # Shoulder half-width max ±0.240m, natural waist ±0.165m
    def torso_tailoring(gx, gy, gz, angle, r_idx):
        ca, sa = math.cos(angle), math.sin(angle)
        dx = 0.0
        dz = 0.0
        # Subtle cloth compression folds above waist sash (y < 0.16)
        if gy < 0.16:
            wt = max(0.0, (0.16 - gy) / 0.205)
            fold = math.cos(angle * 8.0 + gy * 18.0) * 0.0032 * wt
            dx += ca * fold
            dz += sa * fold
        # Grounded natural chest contour (no inflated heroic balloons)
        if 0.20 < gy < 0.48 and ca > 0.20:
            pt = math.sin(((gy - 0.20) / 0.28) * math.pi)
            pec_lobe = math.sin(min(1.0, abs(sa) * 1.45) * math.pi)
            dx += (0.011 * pt * (ca ** 1.1)) * (0.35 + 0.65 * pec_lobe)
            # Subtle sternum plane flattening
            if abs(sa) < 0.20:
                dx -= 0.003 * pt * (1.0 - abs(sa) / 0.20)
        # Subtle shoulder-blade / upper back plane & spinal dip
        if 0.18 < gy < 0.50 and ca < -0.25:
            bt = math.sin(((gy - 0.18) / 0.32) * math.pi)
            spine = max(0.0, 1.0 - abs(sa) * 3.4)
            scapula = math.sin(min(1.0, max(0.0, (abs(sa) - 0.18) * 1.8)) * math.pi)
            dx += 0.006 * bt * spine - 0.005 * bt * scapula * abs(ca)
        # Slight horizontal tension crease near armpit/chest
        if 0.32 < gy < 0.42 and abs(sa) > 0.45:
            ct = math.sin(((gy - 0.32) / 0.10) * math.pi)
            dz += math.copysign(0.003 * ct * math.cos(gy * 65.0), sa)
        return (gx + dx, gy, gz + dz)

    torso_ctrl = [
        {"y": -0.045, "rx": 0.128, "rz": 0.168, "x_off": -0.004},  # hip overlap
        {"y":  0.050, "rx": 0.120, "rz": 0.164, "x_off": -0.006},  # natural waist
        {"y":  0.155, "rx": 0.130, "rz": 0.182, "x_off":  0.000},  # lower ribcage
        {"y":  0.285, "rx": 0.146, "rz": 0.214, "x_off":  0.008},  # mid chest
        {"y":  0.415, "rx": 0.152, "rz": 0.240, "x_off":  0.012},  # athletic shoulders (±0.24m)
        {"y":  0.495, "rx": 0.126, "rz": 0.196, "x_off":  0.004},  # collarbone / traps
        {"y":  0.545, "rx": 0.088, "rz": 0.104, "x_off": -0.002},  # neck base
        {"y":  0.565, "rx": 0.064, "rz": 0.068, "x_off": -0.004},  # inside collar
    ]
    pb.add_loft(
        subdivide_rings(torso_ctrl, 1),
        sides=20,
        mat_name="Robe",
        smooth=True,
        cap_smooth=False,
        mod_fn=torso_tailoring,
    )

    # Tailored stand-up Mandarin collar (0.038m tall, RobeDark trim)
    collar_ctrl = [
        {"y": 0.526, "rx": 0.086, "rz": 0.094, "x_off": -0.002},
        {"y": 0.538, "rx": 0.076, "rz": 0.080, "x_off": -0.003},
        {"y": 0.564, "rx": 0.073, "rz": 0.076, "x_off": -0.003},
        {"y": 0.570, "rx": 0.070, "rz": 0.073, "x_off": -0.003},
    ]
    pb.add_loft(collar_ctrl, sides=18, mat_name="RobeDark", smooth=True, cap_smooth=False)

    # Subtle Cream inner undershirt visible right at the collar front notch
    pb.add_box(
        (0.012, 0.026, 0.022), "Cream",
        offset=(0.068, 0.548, 0.0), rot_deg=(0.0, 0.0, 6.0),
        smooth=True, bevel=0.002,
    )

    # Clean center front Tangzhuang placket strip (RobeDark)
    pb.add_ribbon([
        {"y": 0.025, "x": 0.123, "z": 0.0, "half_w": 0.014, "half_t": 0.006},
        {"y": 0.155, "x": 0.132, "z": 0.0, "half_w": 0.014, "half_t": 0.006},
        {"y": 0.285, "x": 0.158, "z": 0.0, "half_w": 0.014, "half_t": 0.006},
        {"y": 0.415, "x": 0.168, "z": 0.0, "half_w": 0.014, "half_t": 0.006},
        {"y": 0.500, "x": 0.126, "z": 0.0, "half_w": 0.013, "half_t": 0.006},
        {"y": 0.545, "x": 0.082, "z": 0.0, "half_w": 0.012, "half_t": 0.005},
    ], mat_name="RobeDark", smooth=True, subdivisions=2, cross_points=6)

    # 5 traditional Chinese frog buttons (pankou) — small ~0.010m thin dark cord loops
    pankou_positions = [
        (0.500, 0.131),
        (0.405, 0.172),
        (0.305, 0.165),
        (0.205, 0.146),
        (0.105, 0.129),
    ]
    for py, px in pankou_positions:
        # Horizontal thin cord bar crossing the placket
        pb.add_box(
            (0.007, 0.008, 0.032), "Shoe",
            offset=(px, py, 0.0), smooth=True, bevel=0.002,
        )
        # Tiny knotted frog ball center
        pb.add_uv_sphere(
            radius=0.0055, segs=6, rings=3, mat_name="Sash",
            offset=(px + 0.004, py, 0.0), smooth=True,
        )

    # Small realistic dark seam piping around shoulder yolk (subtle RobeDark trim)
    pb.add_loft([
        {"y": 0.492, "rx": 0.132, "rz": 0.206, "x_off": 0.005},
        {"y": 0.512, "rx": 0.118, "rz": 0.176, "x_off": 0.002},
    ], sides=18, mat_name="RobeDark", smooth=True, cap_smooth=False)

    # Realistic small sandalwood prayer beads (r = 0.009m) draped neatly around the collar
    bead_count = 24
    tilt_rad = math.radians(-22.0)
    ct, st = math.cos(tilt_rad), math.sin(tilt_rad)
    for i in range(bead_count):
        a = (i / bead_count) * math.tau
        lx = math.cos(a) * 0.114
        lz = math.sin(a) * 0.116
        gx = 0.036 + lx * ct
        gy = 0.484 + lx * st
        gz = lz
        if i == 0:
            # Slightly larger carved guru bead at center front
            pb.add_uv_sphere(
                radius=0.012, segs=8, rings=4, mat_name="Bead",
                offset=(gx + 0.003, gy - 0.003, gz), scale=(1.0, 1.15, 1.0), smooth=True,
            )
        else:
            pb.add_uv_sphere(
                radius=0.009, segs=6, rings=3, mat_name="Bead",
                offset=(gx, gy, gz), smooth=True,
            )

    return pb


def build_head() -> PartBuilder:
    pb = PartBuilder("HeadMesh")

    # True 7.5-8 head realistic human proportions (~0.22m chin-to-crown, ~0.23m total)
    # Neck: -0.04 .. +0.045, Chin: +0.055, Crown: +0.275
    # Width: rz ~ 0.078-0.085, Front-back: rx ~ 0.095-0.105
    def face_planes(gx, gy, gz, angle, r_idx):
        ca, sa = math.cos(angle), math.sin(angle)
        dx = 0.0
        dz = 0.0
        # Defined jaw & chin (y = 0.055 .. 0.105)
        if 0.055 < gy < 0.108 and ca > 0.25:
            jt = math.sin(((gy - 0.055) / 0.053) * math.pi)
            dx += 0.009 * jt * ((ca - 0.25) / 0.75)
            # Subtle mandibular corner taper
            dz -= math.copysign(0.004 * jt * (abs(sa) ** 1.3), sa)
        # Cheekbones (zygomatic arch, y = 0.130 .. 0.172)
        if 0.130 < gy < 0.172 and 0.15 < ca < 0.85:
            ct = math.sin(((gy - 0.130) / 0.042) * math.pi)
            dz += math.copysign(0.006 * ct * math.sin(ca * math.pi), sa)
            dx += 0.004 * ct * math.sin(ca * math.pi)
        # Recessed eye sockets plane right under brow (y = 0.158 .. 0.184)
        if 0.158 < gy < 0.184 and ca > 0.65:
            eye_sep = abs(abs(sa) - 0.36)
            if eye_sep < 0.20:
                et = math.sin(((gy - 0.158) / 0.026) * math.pi) * (1.0 - eye_sep / 0.20)
                dx -= 0.008 * et
        # Crisp subtle brow ridge (y = 0.182 .. 0.205)
        if 0.182 < gy < 0.205 and ca > 0.55:
            bt = math.sin(((gy - 0.182) / 0.023) * math.pi)
            dx += 0.007 * bt * ((ca - 0.55) / 0.45)
        # Natural occipital curve at back of skull
        if 0.135 < gy < 0.245 and ca < -0.55:
            ot = math.sin(((gy - 0.135) / 0.110) * math.pi)
            dx -= 0.006 * ot * abs(ca)
        return (gx + dx, gy, gz + dz)

    head_ctrl = [
        {"y": -0.040, "rx": 0.062, "rz": 0.064, "x_off": -0.006},  # neck base
        {"y":  0.015, "rx": 0.056, "rz": 0.055, "x_off": -0.004},  # mid neck
        {"y":  0.046, "rx": 0.058, "rz": 0.056, "x_off":  0.000},  # upper throat
        {"y":  0.060, "rx": 0.072, "rz": 0.054, "x_off":  0.018},  # chin
        {"y":  0.092, "rx": 0.088, "rz": 0.069, "x_off":  0.016},  # jaw / lower cheek
        {"y":  0.128, "rx": 0.096, "rz": 0.077, "x_off":  0.012},  # mid face / mouth
        {"y":  0.165, "rx": 0.102, "rz": 0.082, "x_off":  0.008},  # cheekbones / eyes
        {"y":  0.198, "rx": 0.105, "rz": 0.084, "x_off":  0.003},  # brow / temples
        {"y":  0.236, "rx": 0.099, "rz": 0.081, "x_off": -0.004},  # forehead / cranium
        {"y":  0.264, "rx": 0.070, "rz": 0.058, "x_off": -0.008},  # upper skull
        {"y":  0.275, "rx": 0.028, "rz": 0.024, "x_off": -0.010},  # crown
    ]
    pb.add_loft(
        subdivide_rings(head_ctrl, 1),
        sides=20,
        mat_name="Skin",
        smooth=True,
        mod_fn=face_planes,
    )

    # Straight sculpted nose bridge + realistic tip + alar wings (nostrils)
    pb.add_loft([
        {"y": -0.024, "rx": 0.015, "rz": 0.012, "x_off":  0.010},
        {"y": -0.010, "rx": 0.018, "rz": 0.013, "x_off":  0.012},  # tip
        {"y":  0.008, "rx": 0.012, "rz": 0.009, "x_off":  0.006},  # bridge
        {"y":  0.028, "rx": 0.008, "rz": 0.008, "x_off": -0.001},  # nasion
    ], sides=8, mat_name="Skin", offset=(0.106, 0.150, 0.0), rot_deg=(0.0, 0.0, 10.0), smooth=True)
    for sz in (-0.011, 0.011):
        pb.add_uv_sphere(
            radius=0.0075, segs=6, rings=3, mat_name="Skin",
            offset=(0.108, 0.130, sz), scale=(1.0, 0.72, 0.90), smooth=True,
        )

    # Compact realistic ears (~0.055m tall) hugging the skull
    for sz in (-0.082, 0.082):
        side = 1.0 if sz > 0 else -1.0
        pb.add_loft([
            {"y": -0.026, "rx": 0.013, "rz": 0.007, "x_off":  0.002},
            {"y":  0.000, "rx": 0.019, "rz": 0.009, "x_off":  0.000},
            {"y":  0.028, "rx": 0.016, "rz": 0.008, "x_off": -0.002},
        ], sides=8, mat_name="Skin", offset=(-0.006, 0.162, sz), smooth=True)
        pb.add_torus_ring(
            major_r=0.017, minor_r=0.0038, major_seg=8, minor_seg=4,
            mat_name="Skin", offset=(-0.008, 0.164, sz + side * 0.003),
            rot_deg=(0.0, 90.0, 0.0), smooth=True,
        )

    # Sleek pulled-back martial-artist dark hair cap hugging top, sides & back of cranium
    # Converges smoothly toward the ponytail tie at (-0.105, 0.215, 0.0)
    def hair_cap_sculpt(gx, gy, gz, angle, r_idx):
        ca, sa = math.cos(angle), math.sin(angle)
        dx = 0.0
        dy = 0.0
        dz = 0.0
        # Subtle swept-back silk hair strand flutes converging toward the back
        flute = math.cos(angle * 11.0 + 0.3) * 0.0018 + math.sin(angle * 17.0) * 0.0009
        t_back = max(0.0, (-ca + 0.25) / 1.25)
        dx += ca * flute * (0.45 + 0.55 * t_back)
        dz += sa * flute * (0.45 + 0.55 * t_back)
        # Keep the front hairline cleanly tucked behind the brow/headband while letting
        # the hair sweep down naturally behind the ears to the nape
        if ca > 0.15:
            front_t = min(1.0, (ca - 0.15) / 0.85)
            # Lift front lower edge above forehead (gy >= 0.218)
            min_y = 0.196 + 0.025 * (front_t ** 0.85)
            if gy < min_y:
                dy += (min_y - gy) * 0.92
            # Tuck slightly inward under the front of the headband
            dx -= 0.0025 * front_t * max(0.0, 1.0 - (gy - 0.218) / 0.045)
        # Subtle occipital volume pull toward the ponytail tie (-0.105, 0.215, 0.0)
        if ca < -0.35 and 0.165 < gy < 0.245:
            pull_t = math.sin(((gy - 0.165) / 0.080) * math.pi) * ((-ca - 0.35) / 0.65)
            dx -= 0.0055 * pull_t
        return (gx + dx, gy + dy, gz + dz)

    hair_cap_ctrl = [
        {"y": 0.135, "rx": 0.095, "rz": 0.072, "x_off": -0.015},  # lower nape hairline
        {"y": 0.168, "rx": 0.106, "rz": 0.084, "x_off": -0.010},  # back of skull / behind ears
        {"y": 0.200, "rx": 0.110, "rz": 0.088, "x_off": -0.006},  # mid cranium / occipital swell
        {"y": 0.222, "rx": 0.107, "rz": 0.086, "x_off": -0.005},  # tucked neatly beneath headband
        {"y": 0.244, "rx": 0.099, "rz": 0.082, "x_off": -0.006},  # emerging cleanly above headband
        {"y": 0.266, "rx": 0.079, "rz": 0.066, "x_off": -0.009},  # upper pulled-back crown
        {"y": 0.281, "rx": 0.040, "rz": 0.034, "x_off": -0.011},  # rounded crown apex
    ]
    pb.add_loft(
        subdivide_rings(hair_cap_ctrl, 1),
        sides=22,
        mat_name="Hair",
        smooth=True,
        mod_fn=hair_cap_sculpt,
    )

    # Smooth swept-back hair gather converging from the crown & nape into (-0.105, 0.215, 0.0)
    pb.add_loft([
        {"y": -0.032, "rx": 0.042, "rz": 0.056, "x_off":  0.000},
        {"y": -0.012, "rx": 0.034, "rz": 0.044, "x_off":  0.002},
        {"y":  0.010, "rx": 0.025, "rz": 0.030, "x_off":  0.002},
        {"y":  0.024, "rx": 0.020, "rz": 0.021, "x_off":  0.000},
    ], sides=14, mat_name="Hair", offset=(-0.086, 0.216, 0.0), rot_deg=(0.0, 0.0, 86.0), smooth=True)

    # Thin natural cloth headband (Sash) wrapping cleanly over forehead/hairline
    hb_ctrl = [
        {"y": 0.218, "rx": 0.112, "rz": 0.092, "x_off": -0.001},
        {"y": 0.231, "rx": 0.111, "rz": 0.091, "x_off": -0.003},
        {"y": 0.244, "rx": 0.103, "rz": 0.085, "x_off": -0.005},
    ]
    pb.add_loft(hb_ctrl, sides=22, mat_name="Sash", smooth=True, cap_smooth=False)

    # Slim realistic rear headband knot & tails trailing -X
    pb.add_box(
        (0.016, 0.020, 0.026), "Sash",
        offset=(-0.109, 0.232, 0.0), smooth=True, bevel=0.004,
    )
    pb.add_ribbon([
        {"y": 0.232, "x": -0.111, "z": 0.008, "half_w": 0.011, "half_t": 0.004},
        {"y": 0.202, "x": -0.158, "z": 0.024, "half_w": 0.013, "half_t": 0.004},
        {"y": 0.158, "x": -0.196, "z": 0.036, "half_w": 0.010, "half_t": 0.003},
    ], mat_name="Sash", smooth=True, subdivisions=1, cross_points=6)
    pb.add_ribbon([
        {"y": 0.228, "x": -0.111, "z": -0.008, "half_w": 0.010, "half_t": 0.004},
        {"y": 0.192, "x": -0.150, "z": -0.022, "half_w": 0.012, "half_t": 0.0035},
        {"y": 0.143, "x": -0.182, "z": -0.032, "half_w": 0.009, "half_t": 0.003},
    ], mat_name="Sash", smooth=True, subdivisions=1, cross_points=6)
    return pb


def _sweep_hair_strand(
    pb: PartBuilder,
    ctrl_points: list,
    sides: int,
    mat_name: str,
    subdivisions: int = 3,
    flutes: int = 8,
    flute_amp: float = 0.09,
    cap_start: bool = True,
    cap_end: bool = True,
) -> None:
    """
    Sweep a sculpted, fluted elliptical hair strand along a 3D Catmull-Rom curve.
    Each dict in ctrl_points has: x, y, z, rx (vertical half-thickness), rz (width half-thickness).
    """
    pts = subdivide_dict_curve(ctrl_points, ("x", "y", "z", "rx", "rz"), subdivisions)
    n_pts = len(pts)
    if n_pts < 2:
        return
    mi = pb.mat_idx(mat_name)
    centers = [Vector((p["x"], p["y"], p["z"])) for p in pts]
    rings = []

    for i in range(n_pts):
        if i == 0:
            tangent = (centers[1] - centers[0]).normalized()
        elif i == n_pts - 1:
            tangent = (centers[-1] - centers[-2]).normalized()
        else:
            tangent = (centers[i + 1] - centers[i - 1]).normalized()
        if tangent.length < 1e-6:
            tangent = Vector((-1.0, 0.0, 0.0))

        # Keep Z axis as lateral width direction so the ponytail stays nicely oriented
        width_dir = Vector((0.0, 0.0, 1.0))
        thick_dir = width_dir.cross(tangent).normalized()
        if thick_dir.length < 1e-6:
            thick_dir = Vector((0.0, 1.0, 0.0))
        width_dir = tangent.cross(thick_dir).normalized()

        rx = max(0.001, pts[i]["rx"])
        rz = max(0.001, pts[i]["rz"])
        t = i / float(max(1, n_pts - 1))
        # Subtle hair-strand flutes fade near the tie and sharpen toward the flowing end
        f_env = flute_amp * (0.45 + 0.55 * math.sin(t * math.pi * 0.85))
        c = centers[i]
        rv = []
        for s in range(sides):
            a = (s / sides) * math.tau
            flute = 1.0 + math.cos(a * flutes) * f_env + math.sin(a * (flutes + 3) + t * 2.5) * (f_env * 0.25)
            local = thick_dir * (math.cos(a) * rx * flute) + width_dir * (math.sin(a) * rz * flute)
            rv.append(pb.bm.verts.new(pb._transform_pt(c + local)))
        rings.append(rv)

    for i in range(n_pts - 1):
        r0, r1 = rings[i], rings[i + 1]
        for s in range(sides):
            sn = (s + 1) % sides
            try:
                f = pb.bm.faces.new((r0[s], r0[sn], r1[sn], r1[s]))
                f.material_index = mi
                f.smooth = True
            except ValueError:
                pass
    if cap_start:
        try:
            f0 = pb.bm.faces.new(list(reversed(rings[0])))
            f0.material_index = mi
            f0.smooth = True
        except ValueError:
            pass
    if cap_end:
        try:
            f1 = pb.bm.faces.new(rings[-1])
            f1.material_index = mi
            f1.smooth = True
        except ValueError:
            pass


def build_ponytail_upper() -> PartBuilder:
    """
    Upper articulated ponytail segment.
    Origin (0, 0, 0) attaches at (-0.105, 0.215, 0.0) on HeadMesh.
    Flows smoothly backward (-X) and gently downward (-Y) to (-0.18, -0.06, 0.0).
    """
    pb = PartBuilder("PonytailUpperMesh")

    # Neat cloth hair-tie wrap (Sash) right at (0, 0, 0), radius ~0.022m
    pb.add_loft([
        {"y": -0.014, "rx": 0.021, "rz": 0.022},
        {"y": -0.005, "rx": 0.0235, "rz": 0.0245},
        {"y":  0.005, "rx": 0.0235, "rz": 0.0245},
        {"y":  0.014, "rx": 0.021, "rz": 0.022},
    ], sides=16, mat_name="Sash", offset=(0.0, 0.0, 0.0), rot_deg=(0.0, 0.0, 72.0), smooth=True, cap_smooth=False)

    # Full, sleek, tapered sculpted ponytail strand flaring slightly past the tie then tapering to 0.024m
    _sweep_hair_strand(
        pb,
        [
            {"x":  0.008, "y":  0.003, "z": 0.0, "rx": 0.018, "rz": 0.019},
            {"x": -0.015, "y": -0.004, "z": 0.0, "rx": 0.023, "rz": 0.026},
            {"x": -0.058, "y": -0.014, "z": 0.0, "rx": 0.032, "rz": 0.037},
            {"x": -0.108, "y": -0.030, "z": 0.0, "rx": 0.030, "rz": 0.035},
            {"x": -0.150, "y": -0.047, "z": 0.0, "rx": 0.026, "rz": 0.029},
            {"x": -0.180, "y": -0.060, "z": 0.0, "rx": 0.023, "rz": 0.024},
        ],
        sides=16,
        mat_name="Hair",
        subdivisions=3,
        flutes=9,
        flute_amp=0.10,
    )
    return pb


def build_ponytail_lower() -> PartBuilder:
    """
    Lower articulated ponytail segment.
    Origin (0, 0, 0) attaches at (-0.18, -0.06, 0.0) on PonytailUpperMesh.
    Continues seamlessly from radius ~0.024m down/back to a sharp sleek tip at (-0.16, -0.17, 0.0).
    """
    pb = PartBuilder("PonytailLowerMesh")

    # Main tapered flowing strand seamlessly matching PonytailUpperMesh tip
    _sweep_hair_strand(
        pb,
        [
            {"x":  0.012, "y":  0.006, "z": 0.0, "rx": 0.023, "rz": 0.024},
            {"x": -0.018, "y": -0.010, "z": 0.0, "rx": 0.022, "rz": 0.024},
            {"x": -0.060, "y": -0.042, "z": 0.0, "rx": 0.019, "rz": 0.021},
            {"x": -0.105, "y": -0.088, "z": 0.0, "rx": 0.013, "rz": 0.014},
            {"x": -0.140, "y": -0.136, "z": 0.0, "rx": 0.006, "rz": 0.0065},
            {"x": -0.160, "y": -0.170, "z": 0.0, "rx": 0.0018, "rz": 0.0018},
        ],
        sides=14,
        mat_name="Hair",
        subdivisions=3,
        flutes=8,
        flute_amp=0.11,
    )

    # Two subtle flanking wispy hair tip locks for a natural layered silhouette
    for side in (-1.0, 1.0):
        _sweep_hair_strand(
            pb,
            [
                {"x": -0.040, "y": -0.026, "z": side * 0.011, "rx": 0.010, "rz": 0.009},
                {"x": -0.088, "y": -0.072, "z": side * 0.016, "rx": 0.007, "rz": 0.0065},
                {"x": -0.128, "y": -0.124, "z": side * 0.012, "rx": 0.0035, "rz": 0.003},
                {"x": -0.148, "y": -0.156, "z": side * 0.008, "rx": 0.0012, "rz": 0.0012},
            ],
            sides=8,
            mat_name="Hair",
            subdivisions=2,
            flutes=5,
            flute_amp=0.07,
        )
    return pb


def assign_face_material_and_uvs(head_obj: bpy.types.Object) -> int:
    """
    Assign the dedicated 'Face' material slot to front-facing Skin polygons on HeadMesh
    and write exact front-planar UV coordinates aligned to PS1Materials._fill_face().

    Coordinate mapping (Blender Z-up -> Godot Y-up):
      gx, gy, gz = bx, bz, -by
      nx, ny, nz = bnx, bnz, -bny

    Planar UV (pre-glTF Y-flip, since glTF exporter sets v_gltf = 1.0 - v_blender):
      u         = clamp(0.5 + gz / 0.170, 0.02, 0.98)
      v_blender = clamp((gy - 0.052) / 0.210, 0.02, 0.98)
      -> after glTF export: v_godot = 0.0 at forehead top (gy=0.262), 1.0 at chin (gy=0.052).
    """
    mesh = head_obj.data
    face_mat = get_material("Face")
    mat_names = [m.name if m else "" for m in mesh.materials]
    if "Face" in mat_names:
        face_slot = mat_names.index("Face")
    else:
        mesh.materials.append(face_mat)
        face_slot = len(mesh.materials) - 1

    uv_layer = mesh.uv_layers.get("UVMap")
    if uv_layer is None:
        uv_layer = mesh.uv_layers.new(name="UVMap")

    assigned_count = 0
    for poly in mesh.polygons:
        cur_mat = mesh.materials[poly.material_index].name if poly.material_index < len(mesh.materials) and mesh.materials[poly.material_index] else ""
        if cur_mat != "Skin":
            continue
        # Convert polygon normal & center from Blender (bx, by, bz) to Godot (gx, gy, gz)
        nx = poly.normal.x
        cgx, cgy, cgz = poly.center.x, poly.center.z, -poly.center.y
        if nx > 0.28 and 0.052 <= cgy <= 0.260 and abs(cgz) < 0.088:
            poly.material_index = face_slot
            assigned_count += 1
            for li in poly.loop_indices:
                v = mesh.vertices[mesh.loops[li].vertex_index].co
                gy, gz = v.z, -v.y
                u = max(0.02, min(0.98, 0.5 + gz / 0.170))
                v_blender = max(0.02, min(0.98, (gy - 0.052) / 0.210))
                uv_layer.data[li].uv = (u, v_blender)
    return assigned_count


def build_left_upper_arm() -> PartBuilder:
    pb = PartBuilder("LeftUpperArmMesh")
    # Relaxed, anatomically contoured upper arm with tailored kung-fu sleeve,
    # rounded deltoid shoulder dome bridging into the torso socket (y up to +0.075),
    # and a rounded lower elbow condyle cap (y down to -0.285) so bends up to 135 deg
    # never expose a flat cut or seam gap.
    def sleeve_drape(gx, gy, gz, angle, r_idx):
        # Soft cloth drape folds over bicep/tricep & gentle gather above the cuff
        t = max(0.0, min(1.0, (0.015 - gy) / 0.255))
        env = math.sin(t * math.pi)
        fold = math.cos(angle * 5.0 + 0.4) * 0.0022 * env + math.sin(angle * 7.0 - gy * 16.0) * 0.0011 * env
        return (gx + math.cos(angle) * fold, gy, gz + math.sin(angle) * fold)

    ctrl = [
        {"y": -0.285, "rx": 0.045, "rz": 0.043, "x_off":  0.000, "z_off": 0.000, "scale_x_pos": 1.00, "scale_x_neg": 1.00, "mat": "RobeDark"},  # tucked elbow joint entry
        {"y": -0.264, "rx": 0.056, "rz": 0.053, "x_off":  0.002, "z_off": 0.000, "scale_x_pos": 1.02, "scale_x_neg": 0.98, "mat": "RobeDark"},  # soft rolled cuff fold
        {"y": -0.236, "rx": 0.055, "rz": 0.052, "x_off":  0.002, "z_off": 0.000, "scale_x_pos": 1.03, "scale_x_neg": 0.97, "mat": "RobeDark"},  # cuff upper crease
        {"y": -0.185, "rx": 0.059, "rz": 0.055, "x_off":  0.004, "z_off": 0.001, "scale_x_pos": 1.06, "scale_x_neg": 0.97, "mat": "Robe"},      # lower bicep taper
        {"y": -0.125, "rx": 0.063, "rz": 0.058, "x_off":  0.006, "z_off": 0.003, "scale_x_pos": 1.08, "scale_x_neg": 0.98, "mat": "Robe"},      # relaxed bicep/tricep drape
        {"y": -0.052, "rx": 0.066, "rz": 0.061, "x_off":  0.004, "z_off": 0.008, "scale_x_pos": 1.05, "scale_x_neg": 1.00, "mat": "Robe"},      # upper arm fullness
        {"y":  0.012, "rx": 0.071, "rz": 0.067, "x_off":  0.002, "z_off": 0.018, "scale_x_pos": 1.02, "scale_x_neg": 1.00, "mat": "Robe"},      # deltoid peak
        {"y":  0.048, "rx": 0.058, "rz": 0.056, "x_off":  0.000, "z_off": 0.026, "scale_x_pos": 1.00, "scale_x_neg": 1.00, "mat": "Robe"},      # deltoid curve inward
        {"y":  0.075, "rx": 0.028, "rz": 0.030, "x_off": -0.001, "z_off": 0.032, "scale_x_pos": 1.00, "scale_x_neg": 1.00, "mat": "Robe"},      # rounded shoulder dome apex
    ]
    pb.add_loft(
        subdivide_rings(ctrl, 2),
        sides=16,
        mat_name="Robe",
        smooth=True,
        cap_smooth=True,
        mod_fn=sleeve_drape,
    )

    # Rounded deltoid shoulder cap bridging seamlessly into the torso socket
    pb.add_uv_sphere(
        radius=0.067, segs=14, rings=8, mat_name="Robe",
        offset=(0.001, 0.008, 0.022), scale=(1.04, 1.00, 1.02), smooth=True,
    )

    # Rounded lower elbow condyle cap so high elbow bends (up to 135 deg) stay seamless
    pb.add_uv_sphere(
        radius=0.045, segs=14, rings=8, mat_name="RobeDark",
        offset=(0.000, -0.278, 0.000), scale=(1.02, 0.88, 0.96), smooth=True,
    )
    return pb


def build_left_forearm() -> PartBuilder:
    pb = PartBuilder("LeftForearmMesh")

    # Rounded spherical elbow joint cap overlapping cleanly inside the upper arm's
    # elbow pivot (y = 0.0) so the joint looks seamless when bent or straight
    pb.add_uv_sphere(
        radius=0.041, segs=14, rings=8, mat_name="Skin",
        offset=(-0.001, -0.004, 0.000), scale=(0.98, 0.72, 0.92), smooth=True,
    )

    # Anatomically contoured forearm: broader brachioradialis near the elbow tapering
    # smoothly to a distinctly oval wrist (wider front-to-back rx than side-to-side rz)
    fore_ctrl = [
        {"y": -0.252, "rx": 0.031, "rz": 0.022, "x_off":  0.000, "scale_x_pos": 1.00, "scale_x_neg": 1.00},  # oval wrist
        {"y": -0.215, "rx": 0.033, "rz": 0.025, "x_off":  0.000, "scale_x_pos": 1.01, "scale_x_neg": 0.99},  # lower forearm taper
        {"y": -0.165, "rx": 0.039, "rz": 0.031, "x_off":  0.001, "scale_x_pos": 1.03, "scale_x_neg": 0.98},  # mid forearm
        {"y": -0.105, "rx": 0.045, "rz": 0.038, "x_off":  0.002, "scale_x_pos": 1.06, "scale_x_neg": 0.97},  # brachioradialis swell
        {"y": -0.052, "rx": 0.047, "rz": 0.041, "x_off":  0.002, "scale_x_pos": 1.05, "scale_x_neg": 0.98},  # upper forearm peak
        {"y": -0.010, "rx": 0.043, "rz": 0.039, "x_off":  0.000, "scale_x_pos": 1.00, "scale_x_neg": 1.00},  # elbow base
        {"y":  0.025, "rx": 0.026, "rz": 0.025, "x_off": -0.001, "scale_x_pos": 1.00, "scale_x_neg": 1.00},  # rounded elbow cap apex
    ]
    pb.add_loft(subdivide_rings(fore_ctrl, 2), sides=16, mat_name="Skin", smooth=True, cap_smooth=True)

    # Snug oval cloth wrist wrap (Cream) + slim tie band (Sash) hugging the forearm contour
    wrap_ctrl = [
        {"y": -0.246, "rx": 0.034, "rz": 0.025, "x_off": 0.000},
        {"y": -0.210, "rx": 0.036, "rz": 0.028, "x_off": 0.000},
        {"y": -0.172, "rx": 0.041, "rz": 0.033, "x_off": 0.001},
    ]
    pb.add_loft(subdivide_rings(wrap_ctrl, 2), sides=16, mat_name="Cream", smooth=True, cap_smooth=False)
    pb.add_helical_wrap(
        y_start=-0.242, y_end=-0.176, r_start=0.035, r_end=0.041,
        turns=2.5, cord_r=0.0032, steps=16, sides=5, mat_name="Cream",
        offset=(0.000, 0.0, 0.0), rz_scale=0.78,
    )
    pb.add_loft([
        {"y": -0.243, "rx": 0.036, "rz": 0.027, "x_off": 0.000},
        {"y": -0.227, "rx": 0.037, "rz": 0.028, "x_off": 0.000},
    ], sides=16, mat_name="Sash", smooth=True, cap_smooth=False)

    # Natural relaxed martial-arts fist aligned smoothly with the oval wrist
    fist_ctrl = [
        {"y": -0.324, "rx": 0.024, "rz": 0.019, "x_off": 0.002},  # knuckle bottom edge
        {"y": -0.295, "rx": 0.030, "rz": 0.022, "x_off": 0.003},  # mid palm/knuckles
        {"y": -0.264, "rx": 0.031, "rz": 0.022, "x_off": 0.001},  # palm heel
        {"y": -0.248, "rx": 0.029, "rz": 0.021, "x_off": 0.000},  # wrist junction
    ]
    pb.add_loft(subdivide_rings(fist_ctrl, 2), sides=12, mat_name="Skin", offset=(0.000, 0.0, 0.0), smooth=True, cap_smooth=True)

    # 4 articulated curled finger/knuckle ridges aligned cleanly with the palm
    for i, fz in enumerate((-0.0145, -0.0048, 0.0048, 0.0145)):
        flen = 0.015 if i in (1, 2) else 0.013
        pb.add_box(
            (0.017, flen, 0.0092), "Skin",
            offset=(0.026, -0.303 + (1.5 - abs(i - 1.5)) * 0.002, fz),
            rot_deg=(0.0, 0.0, -6.0), smooth=True, bevel=0.0022,
        )

    # Natural tucked thumb crossing curled fingers
    pb.add_loft([
        {"y": -0.017, "rx": 0.0085, "rz": 0.0075, "x_off":  0.001},
        {"y":  0.000, "rx": 0.0095, "rz": 0.0085, "x_off":  0.002},
        {"y":  0.017, "rx": 0.0075, "rz": 0.0068, "x_off": -0.001},
    ], sides=6, mat_name="Skin", offset=(0.025, -0.285, 0.014), rot_deg=(28.0, 0.0, -32.0), smooth=True)
    return pb


def build_left_thigh() -> PartBuilder:
    pb = PartBuilder("LeftThighMesh")

    # Straight-tapered relaxed martial arts trousers (r ~0.088-0.105m — NO ballooning!)
    def leg_drape(gx, gy, gz, angle, r_idx):
        t = math.sin(max(0.0, min(1.0, (0.035 - gy) / 0.455)) * math.pi)
        amp = 0.0045 * t
        wave = math.cos(angle * 5.0) * amp + math.sin(angle * 9.0) * (amp * 0.25)
        return (gx + math.cos(angle) * wave, gy, gz + math.sin(angle) * wave)

    thigh_ctrl = [
        {"y": -0.415, "rx": 0.068, "rz": 0.064, "x_off": 0.000},  # neat gather at knee
        {"y": -0.340, "rx": 0.088, "rz": 0.084, "x_off": 0.003},
        {"y": -0.220, "rx": 0.098, "rz": 0.093, "x_off": 0.005},
        {"y": -0.095, "rx": 0.105, "rz": 0.098, "x_off": 0.004},
        {"y":  0.035, "rx": 0.102, "rz": 0.096, "x_off": 0.000},
    ]
    pb.add_loft(
        subdivide_rings(thigh_ctrl, 1),
        sides=16,
        mat_name="Robe",
        smooth=True,
        cap_smooth=False,
        mod_fn=leg_drape,
    )
    return pb


def build_left_shin() -> PartBuilder:
    pb = PartBuilder("LeftShinMesh")

    # Slim realistic cloth shin wraps / puttees (Cream, r ~0.042m ankle to 0.058m calf)
    calf_ctrl = [
        {"y": -0.375, "rx": 0.043, "rz": 0.040, "x_off":  0.000},  # ankle
        {"y": -0.280, "rx": 0.048, "rz": 0.044, "x_off": -0.003},
        {"y": -0.180, "rx": 0.057, "rz": 0.052, "x_off": -0.008},
        {"y": -0.100, "rx": 0.062, "rz": 0.056, "x_off": -0.009},  # natural calf contour
        {"y": -0.020, "rx": 0.060, "rz": 0.056, "x_off":  0.001},
        {"y":  0.030, "rx": 0.062, "rz": 0.058, "x_off":  0.003},
    ]
    pb.add_loft(subdivide_rings(calf_ctrl, 1), sides=16, mat_name="Cream", smooth=True, cap_smooth=False)

    # Subtle diagonal puttee tie bands (RobeDark)
    for y_pos, rx, rz, tilt in [
        (-0.125, 0.061, 0.056,  8.0),
        (-0.205, 0.055, 0.050, -8.0),
        (-0.285, 0.049, 0.045,  7.0),
    ]:
        pb.add_loft([
            {"y": -0.010, "rx": rx, "rz": rz},
            {"y":  0.010, "rx": rx + 0.002, "rz": rz + 0.002},
        ], sides=14, mat_name="RobeDark", offset=(-0.006, y_pos, 0.0), rot_deg=(tilt, 0.0, 0.0), smooth=True, cap_smooth=False)

    # Slim crimson ankle tie (Sash)
    pb.add_loft([
        {"y": -0.365, "rx": 0.046, "rz": 0.043, "x_off":  0.000},
        {"y": -0.335, "rx": 0.049, "rz": 0.046, "x_off": -0.002},
    ], sides=14, mat_name="Sash", smooth=True, cap_smooth=False)

    # Low-profile traditional black canvas kung-fu shoes (~0.26m long, ~0.065m tall, thin 0.010m off-white sole)
    shoe_ctrl = [
        {"y": -0.440, "rx": 0.130, "rz": 0.048, "x_off": 0.062, "mat": "Cream"},  # 0.010m off-white sole
        {"y": -0.430, "rx": 0.130, "rz": 0.049, "x_off": 0.062, "mat": "Shoe"},
        {"y": -0.412, "rx": 0.118, "rz": 0.048, "x_off": 0.052, "mat": "Shoe"},   # sleek vamp
        {"y": -0.392, "rx": 0.088, "rz": 0.045, "x_off": 0.028, "mat": "Shoe"},
        {"y": -0.375, "rx": 0.052, "rz": 0.042, "x_off": 0.004, "mat": "Shoe"},
    ]
    pb.add_loft(shoe_ctrl, sides=16, mat_name="Shoe", smooth=True, cap_smooth=False)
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
        build_ponytail_upper(),
        build_ponytail_lower(),
        left_upper,
        left_forearm,
        right_upper,
        right_forearm,
        left_thigh,
        left_shin,
        right_thigh,
        right_shin,
    ]
    objs = [p.build_object() for p in parts]
    for obj in objs:
        if obj.name == "HeadMesh":
            face_polys = assign_face_material_and_uvs(obj)
            print(f"  HeadMesh: assigned {face_polys} front-planar polygons to 'Face' material slot")
    return objs


# ---------------------------------------------------------------------------
# Weapon Models (origin = hand grip center, extending along Godot +Y)
# Grounded Real-World Proportions (Shenmue II Realism)
# ---------------------------------------------------------------------------
def build_bo_staff() -> bpy.types.Object:
    pb = PartBuilder("BoStaffMesh")

    # Slender waxwood staff (r = 0.016m, L = 1.90m: y = -0.80 .. +1.10)
    shaft_ctrl = [
        {"y": -0.80, "rx": 0.0145, "rz": 0.0145},
        {"y": -0.45, "rx": 0.0158, "rz": 0.0158},
        {"y":  0.00, "rx": 0.0162, "rz": 0.0162},
        {"y":  0.55, "rx": 0.0158, "rz": 0.0158},
        {"y":  1.10, "rx": 0.0145, "rz": 0.0145},
    ]
    pb.add_loft(shaft_ctrl, sides=16, mat_name="Wood", smooth=True, cap_smooth=False)

    # Subtle dark cotton grip wrap (Grip)
    pb.add_loft([
        {"y": -0.145, "rx": 0.0172, "rz": 0.0172},
        {"y":  0.145, "rx": 0.0172, "rz": 0.0172},
    ], sides=14, mat_name="Grip", smooth=True, cap_smooth=False)
    pb.add_helical_wrap(
        y_start=-0.140, y_end=0.140, r_start=0.0176, r_end=0.0176,
        turns=7.5, cord_r=0.0028, steps=36, sides=5, mat_name="Grip",
    )

    # Understated aged brass collars framing grip
    for yc in (-0.152, 0.152):
        pb.add_loft([
            {"y": yc - 0.012, "rx": 0.0182, "rz": 0.0182},
            {"y": yc,         "rx": 0.0196, "rz": 0.0196},
            {"y": yc + 0.012, "rx": 0.0182, "rz": 0.0182},
        ], sides=16, mat_name="Gold", smooth=True, cap_smooth=False)

    # Understated aged brass endcaps
    pb.add_loft([
        {"y": 1.03, "rx": 0.0158, "rz": 0.0158},
        {"y": 1.05, "rx": 0.0176, "rz": 0.0176},
        {"y": 1.10, "rx": 0.0168, "rz": 0.0168},
        {"y": 1.115, "rx": 0.0110, "rz": 0.0110},
    ], sides=16, mat_name="Gold", smooth=True, cap_smooth=False)

    pb.add_loft([
        {"y": -0.815, "rx": 0.0110, "rz": 0.0110},
        {"y": -0.80, "rx": 0.0168, "rz": 0.0168},
        {"y": -0.75, "rx": 0.0176, "rz": 0.0176},
        {"y": -0.73, "rx": 0.0158, "rz": 0.0158},
    ], sides=16, mat_name="Gold", smooth=True, cap_smooth=False)

    return pb.build_object()


def build_dao_saber() -> bpy.types.Object:
    pb = PartBuilder("DaoSaberMesh")

    # Slim oval wooden hilt + worn cord wrap
    pb.add_loft([
        {"y": -0.155, "rx": 0.016, "rz": 0.012},
        {"y": -0.090, "rx": 0.0175, "rz": 0.013},
        {"y": -0.020, "rx": 0.018, "rz": 0.0135},
        {"y":  0.048, "rx": 0.0165, "rz": 0.0125},
    ], sides=12, mat_name="Wood", smooth=True, cap_smooth=False)
    pb.add_helical_wrap(
        y_start=-0.146, y_end=0.040, r_start=0.017, r_end=0.018,
        turns=6.5, cord_r=0.0028, steps=30, sides=5, mat_name="Grip", rz_scale=0.78,
    )

    # Understated brass collar & ring pommel
    pb.add_loft([
        {"y": -0.175, "rx": 0.019, "rz": 0.015},
        {"y": -0.160, "rx": 0.021, "rz": 0.016},
        {"y": -0.148, "rx": 0.018, "rz": 0.014},
    ], sides=14, mat_name="Gold", smooth=True, cap_smooth=False)
    pb.add_torus_ring(
        major_r=0.022, minor_r=0.0055, major_seg=14, minor_seg=7,
        mat_name="Gold", offset=(0.0, -0.194, 0.0), smooth=True,
    )

    # Understated slim crimson tassel
    pb.add_uv_sphere(radius=0.011, segs=8, rings=4, mat_name="Tassel", offset=(0.0, -0.212, 0.0), smooth=True)
    for tz, tx_off, drop in [(-0.006, -0.003, 0.0), (0.0, 0.0, -0.018), (0.006, -0.002, 0.006)]:
        pb.add_ribbon([
            {"y": -0.214, "x":  0.000 + tx_off, "z": tz,        "half_w": 0.006, "half_t": 0.005},
            {"y": -0.280, "x": -0.018 + tx_off, "z": tz * 1.4,  "half_w": 0.008, "half_t": 0.005},
            {"y": -0.365 + drop, "x": -0.044 + tx_off, "z": tz * 1.8, "half_w": 0.005, "half_t": 0.003},
        ], mat_name="Tassel", smooth=True, subdivisions=2, cross_points=6)

    # Slim realistic cupped brass disc guard
    pb.add_loft([
        {"y": 0.044, "rx": 0.036, "rz": 0.030},
        {"y": 0.052, "rx": 0.048, "rz": 0.040},
        {"y": 0.059, "rx": 0.050, "rz": 0.042},
        {"y": 0.065, "rx": 0.046, "rz": 0.038},
        {"y": 0.061, "rx": 0.028, "rz": 0.018},
    ], sides=16, mat_name="Gold", smooth=True, cap_smooth=False)

    # Realistic slim single-edged Dao blade (~0.006m spine thickness -> z_half_spine=0.003m)
    pb.add_beveled_blade([
        {"y": 0.062, "x_spine": -0.019, "x_bevel": 0.010, "x_edge": 0.022, "z_half_spine": 0.0032, "z_half_bevel": 0.0022},
        {"y": 0.220, "x_spine": -0.017, "x_bevel": 0.014, "x_edge": 0.028, "z_half_spine": 0.0030, "z_half_bevel": 0.0021},
        {"y": 0.420, "x_spine": -0.005, "x_bevel": 0.028, "x_edge": 0.046, "z_half_spine": 0.0026, "z_half_bevel": 0.0018},
        {"y": 0.610, "x_spine":  0.020, "x_bevel": 0.056, "x_edge": 0.078, "z_half_spine": 0.0022, "z_half_bevel": 0.0015},
        {"y": 0.745, "x_spine":  0.056, "x_bevel": 0.088, "x_edge": 0.108, "z_half_spine": 0.0016, "z_half_bevel": 0.0011},
        {"y": 0.825, "x_spine":  0.098, "x_bevel": 0.106, "x_edge": 0.114, "z_half_spine": 0.0010, "z_half_bevel": 0.0008},
    ], flat_mat="Steel", edge_mat="Edge", spine_mat="Gold", subdivisions=2, fuller=True)

    return pb.build_object()


def build_guandao() -> bpy.types.Object:
    pb = PartBuilder("GuanDaoMesh")

    # Balanced hardwood polearm shaft (r = 0.018m, y = -0.68 .. +1.20)
    pb.add_loft([
        {"y": -0.68, "rx": 0.018, "rz": 0.018},
        {"y": -0.35, "rx": 0.0175, "rz": 0.0175},
        {"y":  0.00, "rx": 0.018, "rz": 0.018},
        {"y":  0.55, "rx": 0.0178, "rz": 0.0178},
        {"y":  1.05, "rx": 0.0185, "rz": 0.0185},
        {"y":  1.20, "rx": 0.0195, "rz": 0.0195},
    ], sides=14, mat_name="Wood", smooth=True, cap_smooth=False)

    # Rear bronze counterweight collar + steel spike
    pb.add_loft([
        {"y": -0.74, "rx": 0.020, "rz": 0.020},
        {"y": -0.71, "rx": 0.026, "rz": 0.026},
        {"y": -0.68, "rx": 0.024, "rz": 0.024},
        {"y": -0.64, "rx": 0.020, "rz": 0.020},
    ], sides=14, mat_name="Gold", smooth=True, cap_smooth=False)
    pb.add_loft([
        {"y": -0.88, "rx": 0.002, "rz": 0.002},
        {"y": -0.82, "rx": 0.010, "rz": 0.010},
        {"y": -0.76, "rx": 0.017, "rz": 0.017},
        {"y": -0.73, "rx": 0.020, "rz": 0.020},
    ], sides=8, mat_name="Steel", smooth=False)

    # Sculpted dark bronze dragon-head collar (sleek realistic proportions)
    pb.add_loft([
        {"y": 1.14, "rx": 0.024, "rz": 0.022},
        {"y": 1.19, "rx": 0.038, "rz": 0.029, "x_off":  0.005},
        {"y": 1.25, "rx": 0.048, "rz": 0.027, "x_off":  0.012},
        {"y": 1.30, "rx": 0.040, "rz": 0.022, "x_off":  0.020},
        {"y": 1.33, "rx": 0.028, "rz": 0.016, "x_off":  0.024},
    ], sides=14, mat_name="Gold", smooth=True, cap_smooth=False)
    # Dragon lower snout lip
    pb.add_box((0.034, 0.034, 0.020), "Gold", offset=(0.036, 1.29, 0.0), rot_deg=(0.0, 0.0, 18.0), smooth=True, bevel=0.004)
    # Dragon swept-back horns
    for side in (-1.0, 1.0):
        pb.add_loft([
            {"y": -0.028, "rx": 0.008, "rz": 0.007},
            {"y":  0.000, "rx": 0.006, "rz": 0.005},
            {"y":  0.028, "rx": 0.0025, "rz": 0.0025},
        ], sides=6, mat_name="Gold", offset=(-0.022, 1.27, side * 0.024), rot_deg=(side * 22.0, 0.0, -48.0), smooth=True)
    # Dragon dorsal crest
    pb.add_box((0.088, 0.042, 0.020), "Gold", offset=(-0.032, 1.25, 0.0), rot_deg=(0.0, 0.0, -18.0), smooth=True, bevel=0.004)

    # Understated crimson tassel beneath dragon mouth
    pb.add_uv_sphere(radius=0.013, segs=8, rings=4, mat_name="Tassel", offset=(-0.034, 1.195, 0.0), smooth=True)
    for tz, drop in [(-0.008, 0.008), (0.0, -0.018), (0.008, 0.006)]:
        pb.add_ribbon([
            {"y": 1.19, "x": -0.036, "z": tz,       "half_w": 0.008, "half_t": 0.006},
            {"y": 1.08, "x": -0.062, "z": tz * 1.4, "half_w": 0.011, "half_t": 0.007},
            {"y": 0.94 + drop, "x": -0.095, "z": tz * 1.8, "half_w": 0.006, "half_t": 0.004},
        ], mat_name="Tassel", smooth=True, subdivisions=2, cross_points=6)

    # Slim realistic curved crescent Guan Dao blade with beveled steel edge & fuller
    pb.add_beveled_blade([
        {"y": 1.29, "x_spine": -0.020, "x_bevel": 0.032, "x_edge": 0.056, "z_half_spine": 0.0048, "z_half_bevel": 0.0032},
        {"y": 1.46, "x_spine": -0.022, "x_bevel": 0.062, "x_edge": 0.098, "z_half_spine": 0.0045, "z_half_bevel": 0.0030},
        {"y": 1.66, "x_spine": -0.010, "x_bevel": 0.098, "x_edge": 0.142, "z_half_spine": 0.0040, "z_half_bevel": 0.0026},
        {"y": 1.86, "x_spine":  0.018, "x_bevel": 0.112, "x_edge": 0.152, "z_half_spine": 0.0034, "z_half_bevel": 0.0022},
        {"y": 2.02, "x_spine":  0.068, "x_bevel": 0.112, "x_edge": 0.138, "z_half_spine": 0.0026, "z_half_bevel": 0.0018},
        {"y": 2.13, "x_spine":  0.118, "x_bevel": 0.125, "x_edge": 0.132, "z_half_spine": 0.0016, "z_half_bevel": 0.0012},
    ], flat_mat="Steel", edge_mat="Edge", spine_mat="Gold", subdivisions=2, fuller=True)

    # Slim jade inlay strip hugging the blade spine
    jade_ctrl = [
        {"y": 1.35, "rx": 0.012, "rz": 0.006, "x_off": -0.010},
        {"y": 1.56, "rx": 0.016, "rz": 0.006, "x_off": -0.007},
        {"y": 1.76, "rx": 0.015, "rz": 0.005, "x_off":  0.010},
        {"y": 1.93, "rx": 0.011, "rz": 0.004, "x_off":  0.040},
    ]
    pb.add_loft(subdivide_rings(jade_ctrl, 1), sides=10, mat_name="Jade", smooth=True, cap_smooth=False)

    # Modest dorsal hook on back of blade
    pb.add_box((0.056, 0.026, 0.010), "Gold", offset=(-0.036, 1.68, 0.0), rot_deg=(0.0, 0.0, 28.0), smooth=True, bevel=0.003)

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
