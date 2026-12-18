"""Armature R15 sous Blender (bpy) : mêmes décalages C0/C1 que Roblox (r15.py), pièces en boîtes aux tailles réelles,
skis / planche / bâtons pour la lisibilité. Sert à (1) rendre des planches de poses (moteur Workbench, sans GPU),
(2) vérifier que les données EXPORTÉES, relues comme le jeu les appliquera, redonnent la même pose que la cinématique
directe Roblox (comparaison pièce par pièce, tolérance 1 cm).

Passage de repère Roblox -> Blender : (x, y, z) -> (x, -z, y). Matrice de rotation CMAT (déterminant +1).
Chaque os a pour repère de repos les axes Roblox (colonnes de CMAT) : la rotation locale d'un os vaut donc exactement le
Transform du Motor6D, sans conversion de composantes. Prérequis du rendu : libegl1 libgl1 libgl1-mesa-dri libglx-mesa0.
"""
import math
import numpy as np
import bpy
from mathutils import Matrix, Vector, Quaternion
import r15
from r15 import JOINTS, PART1, PARENT_JOINT, SIZES

CMAT = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))


def to_b(v):
    return Vector((v[0], -v[2], v[1]))


def m_to_b(m4):
    """Matrice 4x4 numpy Roblox -> mathutils Blender."""
    R = Matrix(m4[:3, :3].tolist())
    M = CMAT @ R @ CMAT.transposed()
    out = M.to_4x4()
    out.translation = CMAT @ Vector(m4[:3, 3].tolist())
    return out


class Rig:
    def __init__(self, props="ski"):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.scene = bpy.context.scene
        self.props = props
        self.objs = {}
        self._mats = {}
        self._build_armature()
        self._build_parts()
        self._build_props(props)
        self._setup_render()

    # -- armature ---------------------------------------------------------------------------------------------------
    def _build_armature(self):
        arm_data = bpy.data.armatures.new("R15")
        arm = bpy.data.objects.new("R15", arm_data)
        self.scene.collection.objects.link(arm)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.mode_set(mode="EDIT")
        jf = r15.joint_frames({})
        for j in JOINTS:
            eb = arm_data.edit_bones.new(j)
            head = CMAT @ Vector(jf[j][:3, 3].tolist())
            m = CMAT.to_4x4(); m.translation = head
            eb.head = head
            eb.tail = head + CMAT @ Vector((0, 0.35, 0))
            eb.matrix = m
            eb.length = 0.35
            if PARENT_JOINT[j]:
                eb.parent = arm_data.edit_bones[PARENT_JOINT[j]]
        bpy.ops.object.mode_set(mode="OBJECT")
        self.arm = arm
        for pb in arm.pose.bones:
            pb.rotation_mode = "QUATERNION"

    # -- pièces -----------------------------------------------------------------------------------------------------
    def _mat(self, name, rgb):
        if name not in self._mats:
            m = bpy.data.materials.new(name)
            m.diffuse_color = (*rgb, 1)
            self._mats[name] = m
        return self._mats[name]

    def _box(self, name, size_b, color, mat_name):
        bpy.ops.mesh.primitive_cube_add(size=1)
        o = bpy.context.active_object
        o.name = name
        o.scale = Vector(size_b)
        bpy.ops.object.transform_apply(scale=True)
        o.data.materials.append(self._mat(mat_name, color))
        return o

    def _parent_to_bone(self, obj, bone_name, world_rest: Matrix):
        obj.parent = self.arm
        obj.parent_type = "BONE"
        obj.parent_bone = bone_name
        bone = self.arm.data.bones[bone_name]
        tail_off = Matrix.Translation((0, bone.length, 0))
        obj.matrix_parent_inverse = (self.arm.matrix_world @ bone.matrix_local @ tail_off).inverted()
        obj.matrix_basis = world_rest

    def _build_parts(self):
        parts = r15.fk({})
        cols = {"Head": (0.88, 0.70, 0.58), "Hand": (0.88, 0.70, 0.58)}
        shade = {"LowerTorso": (0.16, 0.25, 0.45), "UpperTorso": (0.22, 0.36, 0.62), "Head": (0.88, 0.70, 0.58)}
        for j in JOINTS:
            pn = PART1[j]
            s = SIZES[pn]
            if pn in shade:
                col = shade[pn]
            elif pn.endswith("Hand"):
                col = (0.92, 0.74, 0.62)
            elif pn.endswith("Foot"):
                col = (0.12, 0.12, 0.14)
            elif "Arm" in pn:
                col = (0.30, 0.46, 0.76) if pn.startswith("Right") else (0.19, 0.31, 0.56)
            else:
                col = (0.26, 0.30, 0.52) if pn.startswith("Right") else (0.14, 0.17, 0.34)
            o = self._box(pn, (s[0], s[2], s[1]), col, "m_" + str(col))
            self._parent_to_bone(o, j, m_to_b(parts[pn]))
            self.objs[pn] = o
        # lunettes : repère visuel du devant du visage (axe -Z Roblox)
        g = self._box("lunettes", (1.0, 0.25, 0.3), (0.05, 0.05, 0.08), "goggles")
        rest = parts["Head"].copy(); rest[:3, 3] += np.array([0, 0.1, -0.62])
        self._parent_to_bone(g, "N", m_to_b(rest))

    def _build_props(self, props):
        parts = r15.fk({})
        self.static = []
        def add_static(name, size_b, loc_b, col, rot=None):
            o = self._box(name, size_b, col, "p_" + str(col))
            o.location = loc_b
            if rot:
                o.rotation_euler = rot
            self.static.append(o)
            return o
        # sol
        add_static("sol", (60, 60, 0.2), (0, 0, -3.0 - 0.1 - 0.0), (0.93, 0.95, 0.98))
        if props in ("ski", "pole", "skinopole"):
            for side, bone, ptn in (("L", "LA", "LeftFoot"), ("R", "RA", "RightFoot")):
                o = self._box("ski" + side, (0.35, 4.4, 0.18), (0.95, 0.45, 0.1), "ski")
                rest = parts[ptn].copy()
                rest[:3, 3] += np.array([0, -0.15 - 0.09, -0.4])  # sous la semelle, légèrement avancé
                self._parent_to_bone(o, bone, m_to_b(rest))
        if props == "board":
            add_static("planche", (1.1, 5.0, 0.22), (0, 0, -3.0 - 0.11), (0.95, 0.45, 0.1))
        if props in ("ski", "pole"):
            for side, bone, ptn, sx in (("L", "LW", "LeftHand", -1), ("R", "RW", "RightHand", 1)):
                o = self._box("baton" + side, (0.12, 0.12, 4.2), (0.78, 0.8, 0.85), "pole")
                rest = parts[ptn].copy()
                # bâton tenu : axe dans le repère de la main = (0, 0.45, 1) (la pointe part vers l'arrière quand l'avant-bras est
                # tendu vers l'avant) ; hypothèse de visualisation, le jeu fixe la prise de l'objet bâton
                beta = math.atan2(1.0, 0.45)
                c, s_ = math.cos(beta), math.sin(beta)
                Rx = np.array([[1, 0, 0], [0, c, -s_], [0, s_, c]])
                rest[:3, :3] = Rx
                d = np.array([0, 0.45, 1.0]); d /= np.linalg.norm(d)
                rest[:3, 3] += d * 1.3 + np.array([0, 0, 0])
                self._parent_to_bone(o, bone, m_to_b(rest))
        if props == "pole":
            pass
        # bâtons : le Box est fin selon X et Y (blender) et long selon Z (blender = haut Roblox) ; correct pour pendre

    def _setup_render(self):
        sc = self.scene
        sc.render.engine = "BLENDER_WORKBENCH"
        sh = sc.display.shading
        sh.light = "FLAT"; sh.color_type = "MATERIAL"; sh.show_cavity = False
        sh.show_object_outline = True; sh.object_outline_color = (0, 0, 0)
        sc.display.render_aa = "OFF"
        sc.render.film_transparent = False
        w = bpy.data.worlds.new("w"); w.color = (0.80, 0.88, 0.97); sc.world = w
        sc.render.image_settings.file_format = "PNG"
        cam_d = bpy.data.cameras.new("cam"); cam_d.type = "ORTHO"
        cam = bpy.data.objects.new("cam", cam_d); self.scene.collection.objects.link(cam); sc.camera = cam
        self.cam = cam

    # -- pose -------------------------------------------------------------------------------------------------------
    def set_pose(self, quats, rootp):
        """quats : (15,4) x,y,z,w ; rootp : translation du Transform de Root (repère Roblox)."""
        for i, j in enumerate(JOINTS):
            pb = self.arm.pose.bones[j]
            q = quats[i]
            pb.rotation_quaternion = Quaternion((q[3], q[0], q[1], q[2]))
            pb.location = Vector((0, 0, 0)) if j != "R" else Vector((rootp[0], rootp[1], rootp[2]))
        bpy.context.view_layer.update()

    def part_world(self):
        """Matrices monde (repère Blender) des 15 pièces."""
        dg = bpy.context.evaluated_depsgraph_get()
        out = {}
        for pn, o in self.objs.items():
            out[pn] = np.array(o.evaluated_get(dg).matrix_world)
        return out

    def render(self, path, view="side", size=(300, 420), center_z=-0.5, span=7.4, yshift=0.0):
        cam, sc = self.cam, self.scene
        sc.render.resolution_x, sc.render.resolution_y = size
        cam.data.ortho_scale = span
        if view == "side":
            cam.location = (30, yshift, center_z); cam.rotation_euler = (math.radians(90), 0, math.radians(90))
        elif view == "front":
            cam.location = (0, -30 + yshift, center_z); cam.rotation_euler = (math.radians(90), 0, 0)
        else:  # dessus 3/4
            cam.location = (22, -22, center_z + 12); cam.rotation_euler = (math.radians(65), 0, math.radians(45))
        sc.render.filepath = path
        bpy.ops.render.render(write_still=True)
