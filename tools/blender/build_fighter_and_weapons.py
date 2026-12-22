"""
ShaolinClash — Authentic Low-Poly PS1-Era Character & Weapon Generator
Blender 5.3.1 headless build script.

Generates both .blend and .glb assets in assets/models/:
  - shaolin_monk.blend / shaolin_monk.glb  (14 separate pivot-local named meshes)
  - weapon_bo_staff.glb
  - weapon_dao_saber.glb
  - weapon_guandao.glb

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
os.makedirs(OUT_DIR, exist_ok=True)


# ---------------------------------------------------------------------------
# Coordinate Conversion (Godot local space -> Blender Z-up space)
# ---------------------------------------------------------------------------
def to_blender(gx: float, gy: float, gz: float) -> Vector:
    return Vector((gx, -gz, gy))


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


# ---------------------------------------------------------------------------
# Material Library
# ---------------------------------------------------------------------------
MATERIAL_SPECS = {
    # Fighter materials
    "Robe":      ((0.92, 0.50, 0.09, 1.0), 0.88, 0.0),
    "RobeDark":  ((0.68, 0.34, 0.06, 1.0), 0.90, 0.0),
    "Sash":      ((0.76, 0.11, 0.11, 1.0), 0.82, 0.0),
    "Skin":      ((0.86, 0.65, 0.48, 1.0), 0.74, 0.0),
    "SkinShade": ((0.56, 0.38, 0.26, 1.0), 0.86, 0.0),
    "Cream":     ((0.92, 0.87, 0.75, 1.0), 0.88, 0.0),
    "Shoe":      ((0.12, 0.10, 0.09, 1.0), 0.86, 0.0),
    "Bead":      ((0.36, 0.20, 0.10, 1.0), 0.58, 0.0),
    "Eye":       ((0.06, 0.05, 0.05, 1.0), 0.35, 0.0),
    "Brow":      ((0.14, 0.10, 0.08, 1.0), 0.78, 0.0),
    # Weapon materials
    "Wood":      ((0.38, 0.20, 0.10, 1.0), 0.68, 0.0),
    "Grip":      ((0.70, 0.12, 0.12, 1.0), 0.80, 0.0),
    "Gold":      ((0.93, 0.74, 0.22, 1.0), 0.28, 0.84),
    "Steel":     ((0.82, 0.86, 0.90, 1.0), 0.22, 0.90),
    "Edge":      ((0.96, 0.98, 1.00, 1.0), 0.12, 0.96),
    "Tassel":    ((0.86, 0.10, 0.12, 1.0), 0.72, 0.0),
    "Jade":      ((0.24, 0.78, 0.58, 1.0), 0.22, 0.42),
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
    ):
        """
        Build a lofted ring mesh in Godot coordinates.
        Each ring dict supports:
          y, rx, rz, x_off (default 0), z_off (default 0), mat (optional override),
          mod (optional per-ring callable (angle) -> (dx, dy, dz) radial/height delta),
          scale_x_pos, scale_x_neg (optional asymmetric front/back scaling)
        """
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
                f.material_index = mi
                f.smooth = smooth
                created_faces.append(f)
            except ValueError:
                pass
        if cap_top and len(ring_verts[-1]) >= 3:
            try:
                f = self.bm.faces.new(ring_verts[-1])
                f.material_index = self.mat_idx(rings[-1].get("mat", mat_name))
                f.smooth = smooth
                created_faces.append(f)
            except ValueError:
                pass
        return created_faces

    def add_box(
        self,
        size: tuple,
        mat_name: str,
        offset=(0.0, 0.0, 0.0),
        rot_deg=(0.0, 0.0, 0.0),
        smooth: bool = False,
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
            (0, 3, 2, 1),  # bottom
            (4, 5, 6, 7),  # top
            (0, 1, 5, 4),  # left (-Z)
            (2, 3, 7, 6),  # right (+Z)
            (1, 2, 6, 5),  # front (+X)
            (3, 0, 4, 7),  # back (-X)
        ]
        for q in quads:
            try:
                f = self.bm.faces.new([vs[i] for i in q])
                f.material_index = mi
                f.smooth = smooth
            except ValueError:
                pass

    def add_ribbon(
        self,
        sections: list,
        mat_name: str,
        offset=(0.0, 0.0, 0.0),
        rot_deg=(0.0, 0.0, 0.0),
        smooth: bool = True,
    ):
        """
        Build a thick curved cloth ribbon along sections:
        each dict: y, x, z, half_w (Z half-width), half_t (X half-thickness)
        Adds a subtle central ridge for authentic PS1 cloth folds.
        """
        mi = self.mat_idx(mat_name)
        rings = []
        for s in sections:
            x, y, z = s["x"], s["y"], s["z"]
            hw = s["half_w"]
            ht = s["half_t"]
            # 6-point diamond-oval cross-section for sculpted cloth fold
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
            f0.smooth = smooth
            f1 = self.bm.faces.new(rings[-1])
            f1.material_index = mi
            f1.smooth = smooth
        except ValueError:
            pass

    def add_beveled_blade(
        self,
        sections: list,
        flat_mat: str,
        edge_mat: str,
        spine_mat: str = None,
        offset=(0.0, 0.0, 0.0),
        rot_deg=(0.0, 0.0, 0.0),
    ):
        """
        Build a single-edged curved Chinese blade (Dao / Guan Dao).
        Each section dict: y, x_spine, x_bevel, x_edge, z_half_spine, z_half_bevel
        Cutting edge is along +X; spine is along -X.
        """
        m_flat = self.mat_idx(flat_mat)
        m_edge = self.mat_idx(edge_mat)
        m_spine = self.mat_idx(spine_mat if spine_mat else flat_mat)

        rings = []
        for s in sections:
            y = s["y"]
            xs = s["x_spine"]
            xb = s["x_bevel"]
            xe = s["x_edge"]
            zs = s["z_half_spine"]
            zb = s["z_half_bevel"]
            pts = [
                Vector((xs, y,  zs)),  # 0 spine right
                Vector((xb, y,  zb)),  # 1 bevel right
                Vector((xe, y,  0.0)), # 2 sharp edge
                Vector((xb, y, -zb)),  # 3 bevel left
                Vector((xs, y, -zs)),  # 4 spine left
            ]
            rings.append([self.bm.verts.new(self._transform_pt(p, offset, rot_deg)) for p in pts])

        face_mats = [m_flat, m_edge, m_edge, m_flat, m_spine]
        for i in range(len(rings) - 1):
            r0, r1 = rings[i], rings[i + 1]
            for k in range(5):
                kn = (k + 1) % 5
                try:
                    f = self.bm.faces.new((r0[k], r0[kn], r1[kn], r1[k]))
                    f.material_index = face_mats[k]
                    f.smooth = False
                except ValueError:
                    pass
        # Bottom cap
        try:
            fb = self.bm.faces.new(list(reversed(rings[0])))
            fb.material_index = m_spine
            fb.smooth = False
        except ValueError:
            pass
        # Top cap (clipped tip)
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
            # Blender Y corresponds to -Godot Z, so mirroring across Godot Z means negating Blender Y
            v_map[v] = self.bm.verts.new(Vector((v.co.x, -v.co.y, v.co.z)))
        for f in other.bm.faces:
            # Reverse winding to preserve outward normals after reflection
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
# Shaolin Monk Fighter (14 Pivot-Local Named Meshes)
# ---------------------------------------------------------------------------
def build_hips() -> PartBuilder:
    pb = PartBuilder("HipsMesh")

    # Flared pleated Shaolin kung-fu robe skirt (y = -0.27 .. +0.06)
    def pleat_mod(amp: float):
        def _m(angle: float):
            wave = math.cos(angle * 5.0) * amp
            return (math.cos(angle) * wave, 0.0, math.sin(angle) * wave)
        return _m

    pb.add_loft([
        {"y": -0.27, "rx": 0.248, "rz": 0.308, "x_off": -0.004, "mod": pleat_mod(0.018)},
        {"y": -0.16, "rx": 0.214, "rz": 0.268, "x_off": -0.002, "mod": pleat_mod(0.012)},
        {"y":  0.06, "rx": 0.156, "rz": 0.205, "x_off": -0.008},
    ], sides=8, mat_name="RobeDark", smooth=True)

    # Wrapped crimson sash belt (y = -0.01 .. +0.14)
    pb.add_loft([
        {"y": -0.010, "rx": 0.192, "rz": 0.240, "x_off": -0.006},
        {"y":  0.065, "rx": 0.208, "rz": 0.254, "x_off": -0.002},
        {"y":  0.140, "rx": 0.168, "rz": 0.214, "x_off": -0.008},
    ], sides=8, mat_name="Sash", smooth=True)

    # Sculpted front sash knot at (0.20, 0.06, 0.0)
    pb.add_loft([
        {"y": -0.042, "rx": 0.036, "rz": 0.046, "x_off": 0.000},
        {"y":  0.000, "rx": 0.056, "rz": 0.068, "x_off": 0.008},
        {"y":  0.042, "rx": 0.040, "rz": 0.050, "x_off": 0.002},
    ], sides=5, mat_name="Sash", offset=(0.20, 0.06, 0.0), smooth=True)
    return pb


def build_sash_front() -> PartBuilder:
    pb = PartBuilder("SashFrontMesh")
    pb.add_ribbon([
        {"y":  0.01, "x": 0.006, "z": 0.0, "half_w": 0.068, "half_t": 0.018},
        {"y": -0.18, "x": 0.022, "z": 0.0, "half_w": 0.082, "half_t": 0.019},
        {"y": -0.38, "x": 0.038, "z": 0.0, "half_w": 0.056, "half_t": 0.012},
    ], mat_name="Sash", smooth=True)
    return pb


def build_sash_tail_a() -> PartBuilder:
    pb = PartBuilder("SashTailAMesh")
    pb.add_ribbon([
        {"y":  0.01, "x": -0.008, "z": 0.000, "half_w": 0.046, "half_t": 0.014},
        {"y": -0.19, "x": -0.034, "z": 0.010, "half_w": 0.056, "half_t": 0.015},
        {"y": -0.40, "x": -0.064, "z": 0.018, "half_w": 0.032, "half_t": 0.010},
    ], mat_name="Sash", smooth=True)
    return pb


def build_sash_tail_b() -> PartBuilder:
    pb = PartBuilder("SashTailBMesh")
    pb.add_ribbon([
        {"y":  0.01, "x": -0.008, "z":  0.000, "half_w": 0.040, "half_t": 0.012},
        {"y": -0.16, "x": -0.028, "z": -0.008, "half_w": 0.048, "half_t": 0.014},
        {"y": -0.34, "x": -0.052, "z": -0.016, "half_w": 0.028, "half_t": 0.009},
    ], mat_name="Sash", smooth=True)
    return pb


def build_torso() -> PartBuilder:
    pb = PartBuilder("TorsoMesh")

    # Sculpted anatomical V-tapered upper body (y = -0.05 .. +0.60)
    def chest_mod(pec_push: float, lat_push: float, back_groove: float):
        def _m(angle: float):
            ca, sa = math.cos(angle), math.sin(angle)
            dx = 0.0
            dz = 0.0
            if ca > 0.25:
                # Dual pectoral swell leaving slight sternum groove at z=0
                pec = math.sin(abs(sa) * math.pi)
                dx += pec_push * (ca ** 1.2) * (0.4 + 0.6 * pec)
            elif ca < -0.35:
                # Slight spinal crease & back lat fullness
                spine = max(0.0, 1.0 - abs(sa) * 3.0)
                dx += back_groove * spine
            # Broad athletic lats along +-Z
            dz += math.copysign(lat_push * (abs(sa) ** 1.5), sa)
            return (dx, 0.0, dz)
        return _m

    pb.add_loft([
        {"y": -0.05, "rx": 0.156, "rz": 0.214, "x_off": -0.005},
        {"y":  0.06, "rx": 0.136, "rz": 0.186, "x_off": -0.012},
        {"y":  0.22, "rx": 0.172, "rz": 0.252, "x_off":  0.008, "mod": chest_mod(0.018, 0.014, 0.008)},
        {"y":  0.39, "rx": 0.204, "rz": 0.320, "x_off":  0.026, "mod": chest_mod(0.026, 0.014, 0.012)},
        {"y":  0.50, "rx": 0.168, "rz": 0.286, "x_off":  0.012, "mod": chest_mod(0.010, 0.008, 0.006)},
        {"y":  0.60, "rx": 0.086, "rz": 0.104, "x_off":  0.000},
    ], sides=8, mat_name="Robe", smooth=True)

    # Cream inner tunic exposed at V-neck chest opening
    pb.add_loft([
        {"y": 0.27, "rx": 0.026, "rz": 0.068, "x_off": 0.010},
        {"y": 0.50, "rx": 0.032, "rz": 0.086, "x_off": 0.014},
    ], sides=5, mat_name="Cream", offset=(0.206, 0.0, 0.0), smooth=True)

    # Crossed Shaolin gi lapels (Sash material) hugging pectoral slope
    pb.add_box((0.044, 0.33, 0.062), "Sash", offset=(0.224, 0.36, -0.078), rot_deg=(26.0, 0.0, 8.0), smooth=False)
    pb.add_box((0.044, 0.33, 0.062), "Sash", offset=(0.224, 0.36,  0.078), rot_deg=(-26.0, 0.0, 8.0), smooth=False)

    # Shoulder vest trim (RobeDark) draping across upper shoulders & collar
    pb.add_loft([
        {"y": 0.485, "rx": 0.180, "rz": 0.300, "x_off": 0.012},
        {"y": 0.578, "rx": 0.114, "rz": 0.166, "x_off": 0.002},
    ], sides=8, mat_name="RobeDark", smooth=True)

    # 10-bead carved wooden prayer necklace draped around chest/collar
    bead_count = 10
    tilt_rad = math.radians(-30.0)
    ct, st = math.cos(tilt_rad), math.sin(tilt_rad)
    for i in range(bead_count):
        a = (i / bead_count) * math.tau
        bw = 0.040 if i == 0 else 0.028
        lx = math.cos(a) * 0.228
        lz = math.sin(a) * 0.238
        # Rotate around Godot Z axis by -30 deg
        gx = 0.056 + lx * ct
        gy = 0.460 + lx * st
        gz = lz
        pb.add_loft([
            {"y": -bw * 0.80, "rx": bw * 0.90, "rz": bw * 0.86},
            {"y":  bw * 0.80, "rx": bw * 0.90, "rz": bw * 0.86},
        ], sides=5, mat_name="Bead", offset=(gx, gy, gz),
           rot_deg=(i * 19.0, i * 37.0, 0.0), smooth=True)

    return pb


def build_head() -> PartBuilder:
    pb = PartBuilder("HeadMesh")

    # Sculpted low-poly PS1 human head (y = -0.04 .. +0.36)
    def jaw_mod(jaw_sharp: float, cheek_flare: float):
        def _m(angle: float):
            ca, sa = math.cos(angle), math.sin(angle)
            dx = 0.0
            dz = 0.0
            if ca > 0.55:
                dx += jaw_sharp * (ca - 0.55)
            if 0.05 < ca < 0.75:
                dz += math.copysign(cheek_flare * math.sin(ca * math.pi), sa)
            return (dx, 0.0, dz)
        return _m

    pb.add_loft([
        {"y": -0.040, "rx": 0.084, "rz": 0.092, "x_off": -0.008},
        {"y":  0.030, "rx": 0.072, "rz": 0.074, "x_off": -0.004},
        {"y":  0.075, "rx": 0.098, "rz": 0.090, "x_off":  0.028, "mod": jaw_mod(0.022, 0.006)},  # angular chin/jaw
        {"y":  0.145, "rx": 0.124, "rz": 0.116, "x_off":  0.020, "mod": jaw_mod(0.012, 0.014)},  # cheekbones
        {"y":  0.205, "rx": 0.138, "rz": 0.124, "x_off":  0.010, "mod": jaw_mod(0.016, 0.004)},  # brow ridge
        {"y":  0.290, "rx": 0.126, "rz": 0.114, "x_off": -0.004},                                 # upper cranium
        {"y":  0.360, "rx": 0.038, "rz": 0.034, "x_off": -0.012},                                 # crown
    ], sides=8, mat_name="Skin", smooth=True)

    # Nose bridge & subtle nostril base
    pb.add_loft([
        {"y": -0.032, "rx": 0.028, "rz": 0.024, "x_off":  0.010},
        {"y":  0.036, "rx": 0.013, "rz": 0.015, "x_off": -0.004},
    ], sides=5, mat_name="Skin", offset=(0.146, 0.148, 0.0), rot_deg=(0.0, 0.0, 12.0), smooth=True)

    # Recessed eye sockets (SkinShade)
    for sz in (-0.052, 0.052):
        pb.add_loft([
            {"y": -0.016, "rx": 0.013, "rz": 0.026},
            {"y":  0.016, "rx": 0.011, "rz": 0.024},
        ], sides=5, mat_name="SkinShade", offset=(0.132, 0.178, sz), smooth=True)
        # Focused eyes
        pb.add_box((0.018, 0.015, 0.030), "Eye", offset=(0.144, 0.176, sz), smooth=False)

    # Angled intense martial artist eyebrows
    pb.add_box((0.022, 0.014, 0.054), "Brow", offset=(0.144, 0.205, -0.054), rot_deg=(-14.0, 0.0, 0.0), smooth=False)
    pb.add_box((0.022, 0.014, 0.054), "Brow", offset=(0.144, 0.205,  0.054), rot_deg=( 14.0, 0.0, 0.0), smooth=False)

    # Sculpted ears on ±Z
    for sz in (-0.126, 0.126):
        pb.add_loft([
            {"y": -0.036, "rx": 0.024, "rz": 0.015, "x_off": -0.002},
            {"y":  0.038, "rx": 0.026, "rz": 0.016, "x_off":  0.002},
        ], sides=5, mat_name="Skin", offset=(-0.004, 0.165, sz), smooth=True)

    # Wrapped cloth headband (Sash) + rear knotted tails trailing -X
    pb.add_loft([
        {"y": 0.218, "rx": 0.145, "rz": 0.131, "x_off":  0.006},
        {"y": 0.268, "rx": 0.143, "rz": 0.129, "x_off": -0.002},
    ], sides=8, mat_name="Sash", smooth=True)

    pb.add_ribbon([
        {"y":  0.232, "x": -0.142, "z": 0.018, "half_w": 0.018, "half_t": 0.010},
        {"y":  0.204, "x": -0.205, "z": 0.034, "half_w": 0.024, "half_t": 0.010},
        {"y":  0.162, "x": -0.262, "z": 0.048, "half_w": 0.016, "half_t": 0.007},
    ], mat_name="Sash", smooth=True)
    pb.add_ribbon([
        {"y":  0.224, "x": -0.142, "z": -0.018, "half_w": 0.016, "half_t": 0.009},
        {"y":  0.184, "x": -0.194, "z": -0.034, "half_w": 0.020, "half_t": 0.009},
        {"y":  0.132, "x": -0.238, "z": -0.044, "half_w": 0.014, "half_t": 0.006},
    ], mat_name="Sash", smooth=True)
    return pb


def build_left_upper_arm() -> PartBuilder:
    pb = PartBuilder("LeftUpperArmMesh")
    # Sculpted deltoid cap + rolled Shaolin sleeve cuff (y = +0.07 .. -0.29)
    pb.add_loft([
        {"y": -0.290, "rx": 0.070, "rz": 0.064, "x_off": -0.002, "mat": "RobeDark"},
        {"y": -0.235, "rx": 0.088, "rz": 0.080, "x_off":  0.004, "mat": "RobeDark"},
        {"y": -0.155, "rx": 0.092, "rz": 0.082, "x_off":  0.014, "mat": "Robe"},     # bicep bulge
        {"y":  0.018, "rx": 0.104, "rz": 0.100, "x_off":  0.004, "mat": "Robe"},     # deltoid cap
        {"y":  0.070, "rx": 0.056, "rz": 0.056, "x_off":  0.000, "mat": "Robe"},
    ], sides=6, mat_name="Robe", smooth=True)
    return pb


def build_left_forearm() -> PartBuilder:
    pb = PartBuilder("LeftForearmMesh")
    # Muscular tapered forearm (Skin) y = +0.02 .. -0.255
    pb.add_loft([
        {"y": -0.255, "rx": 0.048, "rz": 0.044, "x_off":  0.000},
        {"y": -0.140, "rx": 0.066, "rz": 0.060, "x_off":  0.006},
        {"y": -0.045, "rx": 0.076, "rz": 0.070, "x_off":  0.008},
        {"y":  0.020, "rx": 0.064, "rz": 0.060, "x_off": -0.004},
    ], sides=6, mat_name="Skin", smooth=True)

    # Wrapped cloth wrist bracer (Cream) + Sash tie
    pb.add_loft([
        {"y": -0.252, "rx": 0.054, "rz": 0.050, "x_off": 0.000},
        {"y": -0.155, "rx": 0.069, "rz": 0.063, "x_off": 0.004},
    ], sides=6, mat_name="Cream", smooth=True)
    pb.add_loft([
        {"y": -0.244, "rx": 0.058, "rz": 0.054, "x_off": 0.000},
        {"y": -0.220, "rx": 0.062, "rz": 0.058, "x_off": 0.001},
    ], sides=6, mat_name="Sash", smooth=True)

    # Sculpted clenched martial arts fist with palm, knuckle ridge & inward thumb
    pb.add_loft([
        {"y": -0.350, "rx": 0.042, "rz": 0.036, "x_off": 0.008},
        {"y": -0.308, "rx": 0.060, "rz": 0.052, "x_off": 0.014},  # knuckle ridge forward
        {"y": -0.248, "rx": 0.044, "rz": 0.040, "x_off": 0.000},
    ], sides=6, mat_name="Skin", offset=(0.006, 0.0, 0.0), smooth=True)
    pb.add_loft([
        {"y": -0.024, "rx": 0.018, "rz": 0.016, "x_off":  0.004},
        {"y":  0.024, "rx": 0.016, "rz": 0.014, "x_off": -0.002},
    ], sides=4, mat_name="Skin", offset=(0.046, -0.290, 0.030), rot_deg=(24.0, 0.0, -32.0), smooth=True)
    return pb


def build_left_thigh() -> PartBuilder:
    pb = PartBuilder("LeftThighMesh")
    # Baggy pleated Shaolin kung-fu trousers tapering sharply into knee gather (y = +0.04 .. -0.42)
    def leg_pleat(amp: float):
        def _m(angle: float):
            wave = math.cos(angle * 4.0) * amp
            return (math.cos(angle) * wave, 0.0, math.sin(angle) * wave)
        return _m

    pb.add_loft([
        {"y": -0.420, "rx": 0.094, "rz": 0.088, "x_off": 0.000},
        {"y": -0.280, "rx": 0.162, "rz": 0.150, "x_off": 0.008, "mod": leg_pleat(0.012)},
        {"y": -0.130, "rx": 0.164, "rz": 0.152, "x_off": 0.012, "mod": leg_pleat(0.012)},
        {"y":  0.040, "rx": 0.132, "rz": 0.128, "x_off": 0.000},
    ], sides=8, mat_name="Robe", smooth=True)
    return pb


def build_left_shin() -> PartBuilder:
    pb = PartBuilder("LeftShinMesh")
    # Athletic wrapped calf (Cream) with subtle criss-cross cloth bands
    pb.add_loft([
        {"y": -0.365, "rx": 0.062, "rz": 0.058, "x_off":  0.000},
        {"y": -0.220, "rx": 0.086, "rz": 0.078, "x_off": -0.010},
        {"y": -0.095, "rx": 0.104, "rz": 0.095, "x_off": -0.018},  # calf muscle swell
        {"y":  0.030, "rx": 0.090, "rz": 0.086, "x_off":  0.008},
    ], sides=6, mat_name="Cream", smooth=True)

    # Diagonal criss-cross leg wrap bands & ankle tie (Sash)
    for y_pos, r_add, tilt in [(-0.14, 0.005, 8.0), (-0.23, 0.005, -8.0)]:
        pb.add_loft([
            {"y": -0.014, "rx": 0.092 + r_add, "rz": 0.084 + r_add},
            {"y":  0.014, "rx": 0.095 + r_add, "rz": 0.087 + r_add},
        ], sides=6, mat_name="RobeDark", offset=(-0.010, y_pos, 0.0), rot_deg=(tilt, 0.0, 0.0), smooth=True)

    pb.add_loft([
        {"y": -0.358, "rx": 0.068, "rz": 0.064, "x_off":  0.000},
        {"y": -0.290, "rx": 0.079, "rz": 0.073, "x_off": -0.004},
    ], sides=6, mat_name="Sash", smooth=True)

    # Sculpted flat-soled Chinese kung-fu cloth shoe (Shoe + Cream sole trim) pointing +X
    pb.add_loft([
        {"y": -0.440, "rx": 0.142, "rz": 0.062, "x_off": 0.070, "mat": "Cream"},  # thin white sole trim
        {"y": -0.415, "rx": 0.142, "rz": 0.066, "x_off": 0.072, "mat": "Shoe"},
        {"y": -0.382, "rx": 0.095, "rz": 0.062, "x_off": 0.032, "mat": "Shoe"},
        {"y": -0.355, "rx": 0.068, "rz": 0.056, "x_off": 0.005, "mat": "Shoe"},
    ], sides=6, mat_name="Shoe", smooth=True)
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

    # 2.1m octagonal ironwood shaft (y = -0.80 .. +1.30)
    pb.add_loft([
        {"y": -0.78, "rx": 0.029, "rz": 0.029},
        {"y": -0.15, "rx": 0.028, "rz": 0.028},
        {"y":  0.15, "rx": 0.028, "rz": 0.028},
        {"y":  1.28, "rx": 0.029, "rz": 0.029},
    ], sides=8, mat_name="Wood", smooth=False)

    # Ribbed crimson center grip wrap
    grip_rings = []
    for i in range(9):
        t = i / 8.0
        y = -0.13 + t * 0.26
        r = 0.034 if (i % 2 == 1) else 0.031
        grip_rings.append({"y": y, "rx": r, "rz": r})
    pb.add_loft(grip_rings, sides=8, mat_name="Grip", smooth=True)

    # Gold collars framing grip
    for yc in (-0.14, 0.14):
        pb.add_loft([
            {"y": yc - 0.020, "rx": 0.035, "rz": 0.035},
            {"y": yc,         "rx": 0.038, "rz": 0.038},
            {"y": yc + 0.020, "rx": 0.035, "rz": 0.035},
        ], sides=8, mat_name="Gold", smooth=False)

    # Tapered bronze/gold endcaps with subtle grooves
    pb.add_loft([
        {"y": 1.18, "rx": 0.033, "rz": 0.033},
        {"y": 1.21, "rx": 0.035, "rz": 0.035},
        {"y": 1.24, "rx": 0.031, "rz": 0.031},
        {"y": 1.29, "rx": 0.033, "rz": 0.033},
        {"y": 1.32, "rx": 0.024, "rz": 0.024},
    ], sides=8, mat_name="Gold", smooth=False)

    pb.add_loft([
        {"y": -0.82, "rx": 0.024, "rz": 0.024},
        {"y": -0.79, "rx": 0.033, "rz": 0.033},
        {"y": -0.74, "rx": 0.031, "rz": 0.031},
        {"y": -0.71, "rx": 0.035, "rz": 0.035},
        {"y": -0.68, "rx": 0.033, "rz": 0.033},
    ], sides=8, mat_name="Gold", smooth=False)

    return pb.build_object()


def build_dao_saber() -> bpy.types.Object:
    pb = PartBuilder("DaoSaberMesh")

    # Wrapped grip (y = -0.17 .. +0.05)
    pb.add_loft([
        {"y": -0.17, "rx": 0.022, "rz": 0.019},
        {"y": -0.10, "rx": 0.024, "rz": 0.021},
        {"y": -0.02, "rx": 0.025, "rz": 0.022},
        {"y":  0.05, "rx": 0.024, "rz": 0.020},
    ], sides=8, mat_name="Wood", smooth=True)

    # Brass collar & ring pommel
    pb.add_loft([
        {"y": -0.20, "rx": 0.028, "rz": 0.024},
        {"y": -0.165, "rx": 0.026, "rz": 0.022},
    ], sides=8, mat_name="Gold", smooth=False)
    pb.add_torus_ring(major_r=0.034, minor_r=0.009, major_seg=10, minor_seg=6,
                      mat_name="Gold", offset=(0.0, -0.228, 0.0), smooth=True)

    # Flowing crimson silk tassel hanging from ring pommel
    pb.add_ribbon([
        {"y": -0.252, "x":  0.000, "z": 0.0, "half_w": 0.016, "half_t": 0.014},
        {"y": -0.340, "x": -0.028, "z": 0.0, "half_w": 0.026, "half_t": 0.018},
        {"y": -0.460, "x": -0.068, "z": 0.0, "half_w": 0.018, "half_t": 0.012},
    ], mat_name="Tassel", smooth=True)

    # Cupped dish handguard (Gold)
    pb.add_loft([
        {"y": 0.048, "rx": 0.064, "rz": 0.054},
        {"y": 0.062, "rx": 0.072, "rz": 0.062},
        {"y": 0.078, "rx": 0.066, "rz": 0.056},
        {"y": 0.068, "rx": 0.042, "rz": 0.030},
    ], sides=10, mat_name="Gold", smooth=False)

    # True curved, widening beveled single-edged steel blade with clipped tip
    pb.add_beveled_blade([
        {"y": 0.075, "x_spine": -0.028, "x_bevel": 0.014, "x_edge": 0.034, "z_half_spine": 0.009, "z_half_bevel": 0.007},
        {"y": 0.250, "x_spine": -0.024, "x_bevel": 0.022, "x_edge": 0.046, "z_half_spine": 0.009, "z_half_bevel": 0.007},
        {"y": 0.450, "x_spine": -0.004, "x_bevel": 0.048, "x_edge": 0.076, "z_half_spine": 0.008, "z_half_bevel": 0.006},
        {"y": 0.650, "x_spine":  0.036, "x_bevel": 0.092, "x_edge": 0.126, "z_half_spine": 0.007, "z_half_bevel": 0.005},
        {"y": 0.790, "x_spine":  0.088, "x_bevel": 0.132, "x_edge": 0.162, "z_half_spine": 0.005, "z_half_bevel": 0.004},
        {"y": 0.895, "x_spine":  0.146, "x_bevel": 0.156, "x_edge": 0.166, "z_half_spine": 0.002, "z_half_bevel": 0.002},
    ], flat_mat="Steel", edge_mat="Edge", spine_mat="Gold")

    return pb.build_object()


def build_guandao() -> bpy.types.Object:
    pb = PartBuilder("GuanDaoMesh")

    # Heavy lacquered shaft (y = -0.68 .. +1.22)
    pb.add_loft([
        {"y": -0.68, "rx": 0.032, "rz": 0.032},
        {"y":  0.00, "rx": 0.031, "rz": 0.031},
        {"y":  1.22, "rx": 0.033, "rz": 0.033},
    ], sides=8, mat_name="Wood", smooth=False)

    # Rear bronze counterweight collar + steel spike
    pb.add_loft([
        {"y": -0.76, "rx": 0.036, "rz": 0.036},
        {"y": -0.71, "rx": 0.044, "rz": 0.044},
        {"y": -0.65, "rx": 0.038, "rz": 0.038},
    ], sides=8, mat_name="Gold", smooth=False)
    pb.add_loft([
        {"y": -0.94, "rx": 0.004, "rz": 0.004},
        {"y": -0.84, "rx": 0.020, "rz": 0.020},
        {"y": -0.75, "rx": 0.034, "rz": 0.034},
    ], sides=6, mat_name="Steel", smooth=False)

    # Sculpted bronze dragon-mouth collar (Gold)
    pb.add_loft([
        {"y": 1.15, "rx": 0.044, "rz": 0.040},
        {"y": 1.22, "rx": 0.068, "rz": 0.052, "x_off":  0.010},
        {"y": 1.30, "rx": 0.076, "rz": 0.046, "x_off":  0.024},
        {"y": 1.34, "rx": 0.052, "rz": 0.030, "x_off":  0.036},
    ], sides=8, mat_name="Gold", smooth=False)
    # Dragon crest / dorsal fin on collar
    pb.add_box((0.14, 0.075, 0.042), "Gold", offset=(-0.052, 1.26, 0.0), rot_deg=(0.0, 0.0, -16.0), smooth=False)

    # Flowing crimson tassel beneath dragon mouth
    pb.add_ribbon([
        {"y": 1.20, "x": -0.055, "z": 0.0, "half_w": 0.024, "half_t": 0.018},
        {"y": 1.07, "x": -0.095, "z": 0.0, "half_w": 0.032, "half_t": 0.022},
        {"y": 0.90, "x": -0.145, "z": 0.0, "half_w": 0.020, "half_t": 0.012},
    ], mat_name="Tassel", smooth=True)

    # Sweeping heavy crescent Guan Dao blade with jade-inlaid spine
    pb.add_beveled_blade([
        {"y": 1.31, "x_spine": -0.036, "x_bevel": 0.050, "x_edge": 0.088, "z_half_spine": 0.014, "z_half_bevel": 0.010},
        {"y": 1.48, "x_spine": -0.038, "x_bevel": 0.096, "x_edge": 0.148, "z_half_spine": 0.014, "z_half_bevel": 0.010},
        {"y": 1.68, "x_spine": -0.020, "x_bevel": 0.148, "x_edge": 0.214, "z_half_spine": 0.012, "z_half_bevel": 0.009},
        {"y": 1.88, "x_spine":  0.024, "x_bevel": 0.168, "x_edge": 0.226, "z_half_spine": 0.010, "z_half_bevel": 0.007},
        {"y": 2.04, "x_spine":  0.096, "x_bevel": 0.164, "x_edge": 0.200, "z_half_spine": 0.007, "z_half_bevel": 0.005},
        {"y": 2.15, "x_spine":  0.168, "x_bevel": 0.178, "x_edge": 0.188, "z_half_spine": 0.003, "z_half_bevel": 0.002},
    ], flat_mat="Steel", edge_mat="Edge", spine_mat="Gold")

    # Jade inlay strip hugging the blade spine
    pb.add_loft([
        {"y": 1.36, "rx": 0.024, "rz": 0.016, "x_off": -0.018},
        {"y": 1.56, "rx": 0.030, "rz": 0.016, "x_off": -0.014},
        {"y": 1.76, "rx": 0.026, "rz": 0.014, "x_off":  0.012},
        {"y": 1.92, "rx": 0.018, "rz": 0.012, "x_off":  0.052},
    ], sides=6, mat_name="Jade", smooth=False)

    # Dorsal hook on back of blade
    pb.add_box((0.088, 0.044, 0.022), "Gold", offset=(-0.058, 1.70, 0.0), rot_deg=(0.0, 0.0, 28.0), smooth=False)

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
    print("=== ShaolinClash Asset Builder (Blender 5.3.1) ===")

    # 1. Build & save Shaolin Monk (.blend + .glb)
    reset_scene()
    monk_objs = build_monk_parts()
    monk_blend = os.path.join(OUT_DIR, "shaolin_monk.blend")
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
