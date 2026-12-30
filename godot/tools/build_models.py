"""Erzeugt alle 3D-Modelle und Hintergrundtexturen mit Blender.

Aufruf:  python3 tools/build_models.py          (Blender als Python-Modul «bpy»)
   oder: blender -b -P tools/build_models.py

Die Umrisse stammen aus den 2D-Figuren des Browser-Spiels (Einheit: Spielfeld-Pixel,
Nase bei -y). Daraus entstehen facettierte Rümpfe mit Fasen, Kanzeln, Triebwerken
und Leuchtelementen in den PVCOMP-Farben. Ausgabe: models/*.glb, textures/*.png
"""
import math
import os
import random
import sys

import bpy  # muss vor bmesh/mathutils geladen werden
import bmesh
from mathutils import Matrix, Vector, noise

S = 0.05  # Spielfeld-Pixel -> Welt-Einheiten
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
PAL = dict(navy="005064", orange="f07c01", slate="253c48", taupe="918277", teal="027987", cyan="46bdcf",
           white="eef7f9", navy_dark="06303c", slate_dark="141f26", deep="060f14", rust="3a1d00")


def lin(hexs, mul=1.0):
    def c(v):
        v /= 255.0
        return (v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4) * mul
    n = int(hexs, 16)
    return (c(n >> 16 & 255), c(n >> 8 & 255), c(n & 255), 1.0)


def material(name, col, metallic=0.0, rough=0.5, glow=None, strength=0.0, alpha=1.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = lin(PAL[col])
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = rough
    if glow:
        b.inputs["Emission Color"].default_value = lin(PAL[glow])
        b.inputs["Emission Strength"].default_value = strength
    if alpha < 1.0:
        b.inputs["Alpha"].default_value = alpha
        m.blend_method = "BLEND" if hasattr(m, "blend_method") else m.blend_method
    return m


def hull(col, metallic=0.8, rough=0.36):
    return material("hull_" + col, col, metallic, rough)


def glow(col, strength=3.5):
    return material("glow_" + col, "deep", 0.0, 0.4, col, strength)


def glass():
    return material("glass", "navy", 0.9, 0.08, "cyan", 0.9)


class Model:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []

    def _finish(self, faces, mat, smooth, bevel):
        bm = self.bm
        if mat not in self.mats:
            self.mats.append(mat)
        idx = self.mats.index(mat)
        faces = [f for f in faces if f.is_valid]
        bmesh.ops.recalc_face_normals(bm, faces=faces)
        for f in faces:
            f.material_index = idx
            f.smooth = smooth
        if bevel > 0:
            edges = {e for f in faces for e in f.edges}
            sharp = [e for e in edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(28)]
            if sharp:
                bmesh.ops.bevel(bm, geom=sharp, offset=bevel * S, offset_type="OFFSET", segments=1,
                                profile=0.5, affect="EDGES", clamp_overlap=True, material=-1)

    def loft(self, outline, levels, mat, center=(0.0, 0.0), bevel=0.45, mirror=False):
        """Umriss [x0,y0,x1,y1,...] in Pixeln; levels [(z, massstab[, dy])] von unten nach oben."""
        if mirror:
            self.loft([(-v if i % 2 == 0 else v) for i, v in enumerate(outline)], levels, mat,
                      (-center[0], center[1]), bevel)
        bm = self.bm
        pts = [(outline[i], outline[i + 1]) for i in range(0, len(outline), 2)]
        cx, cy = center
        rings = []
        for lv in levels:
            z, sc = lv[0], lv[1]
            dy = lv[2] if len(lv) > 2 else 0.0
            rings.append([bm.verts.new(((cx + (x - cx) * sc) * S, -(cy + (y - cy) * sc + dy) * S, z * S)) for x, y in pts])
        faces = []
        n = len(pts)
        for a, b in zip(rings, rings[1:]):
            for i in range(n):
                faces.append(bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])))
        faces.append(bm.faces.new(rings[0]))
        faces.append(bm.faces.new(rings[-1]))
        self._finish(faces, mat, False, bevel)

    def box(self, x0, y0, x1, y1, z0, z1, mat, bevel=0.25, mirror=False):
        self.loft([x0, y0, x1, y0, x1, y1, x0, y1], [(z0, 1.0), (z1, 1.0)], mat, bevel=bevel, mirror=mirror)

    def ellipsoid(self, x, y, z, rx, ry, rz, mat, mirror=False, seg=16):
        if mirror:
            self.ellipsoid(-x, y, z, rx, ry, rz, mat, seg=seg)
        mtx = Matrix.Translation((x * S, -y * S, z * S)) @ Matrix.Diagonal((rx * S, ry * S, rz * S, 1.0))
        r = bmesh.ops.create_uvsphere(self.bm, u_segments=seg, v_segments=seg // 2, radius=1.0, matrix=mtx)
        self._finish({f for v in r["verts"] for f in v.link_faces}, mat, True, 0)

    def cyl(self, x, y, z, r, length, mat, r2=None, mirror=False, seg=12, axis="y"):
        """Zylinder/Kegel; y = Mitte, Achse entlang der Flugrichtung (oder z = stehend)."""
        if mirror:
            self.cyl(-x, y, z, r, length, mat, r2, seg=seg, axis=axis)
        rot = Matrix.Rotation(math.radians(90), 4, "X") if axis == "y" else Matrix.Identity(4)
        mtx = Matrix.Translation((x * S, -y * S, z * S)) @ rot
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=seg, radius1=r * S,
                                    radius2=(r if r2 is None else r2) * S, depth=length * S, matrix=mtx)
        faces = {f for v in res["verts"] for f in v.link_faces}
        self._finish(faces, mat, False, 0)
        for f in faces:
            if len(f.verts) == 4:
                f.smooth = True

    def ring(self, x, y, z0, z1, r_in, r_out, mat, n=24):
        bm = self.bm
        faces = []
        vs = []
        for i in range(n):
            a = i / n * math.tau
            c, s = math.cos(a), math.sin(a)
            vs.append([bm.verts.new(((x + c * r) * S, -(y + s * r) * S, z * S)) for r, z in
                       ((r_in, z0), (r_out, z0), (r_out, z1), (r_in, z1))])
        for i in range(n):
            a, b = vs[i], vs[(i + 1) % n]
            for k in range(4):
                faces.append(bm.faces.new((a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k])))
        self._finish(faces, mat, False, 0)

    def export(self):
        mesh = bpy.data.meshes.new(self.name)
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces[:])
        self.bm.to_mesh(mesh)
        self.bm.free()
        for m in self.mats:
            mesh.materials.append(m)
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        for o in bpy.context.scene.objects:
            o.select_set(o is obj)
        bpy.context.view_layer.objects.active = obj
        path = os.path.join(ROOT, "models", self.name + ".glb")
        bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                                  export_yup=True, export_animations=False)
        bpy.data.objects.remove(obj)
        print("Modell:", self.name, len(mesh.polygons), "Dreiecke")


# --- Schiffe -----------------------------------------------------------------

def player():
    m = Model("player")
    body, paint, dark = hull("white", 0.55, 0.3), hull("orange", 0.5, 0.32), hull("slate_dark")
    m.loft([0, -23, 3.6, -11, 5.4, 2, 4.6, 16, -4.6, 16, -5.4, 2, -3.6, -11],
           [(-2.6, 0.55), (0, 1.0), (2.6, 0.72), (4.2, 0.34, 2)], body, center=(0, 2))
    m.loft([5, -2, 19, 9.5, 20, 15, 8, 12.5, 5, 10], [(-0.9, 0.92), (0.2, 1.0), (1.3, 0.86)], paint, center=(11, 9), mirror=True)
    m.loft([4.5, -6, 9, 1, 5, 3], [(-0.6, 1.0), (1.6, 0.8)], dark, center=(6, 0), mirror=True, bevel=0.3)
    m.cyl(19.2, 8, 0.4, 1.5, 13, dark, mirror=True)
    m.cyl(19.2, 0.6, 0.4, 0.9, 2.2, glow("cyan", 5), mirror=True, seg=8)
    m.cyl(3.1, 15.5, 0.6, 2.5, 6, dark, r2=2.0, mirror=True)
    m.cyl(3.1, 18.8, 0.6, 1.9, 0.8, glow("orange", 6), mirror=True)
    m.loft([-0.6, 7, 0.6, 7, 0.6, 16.5, -0.6, 16.5], [(2.4, 1.0), (7.5, 0.5, 2.5)], paint, center=(0, 15), bevel=0.2)
    m.ellipsoid(0, -6, 2.9, 2.3, 6.2, 2.1, glass())
    m.loft([8.5, 5.2, 17.2, 10.2, 17.2, 11.6, 8.5, 7.2], [(1.15, 1.0), (1.55, 1.0)], glow("cyan", 4.5), mirror=True, bevel=0)
    m.box(-0.5, -19, 0.5, -13.5, 2.0, 2.5, glow("cyan", 3), bevel=0)
    m.export()


def drone():
    m = Model("drone")
    m.loft([0, -9, 6, 4, 0, 1.5, -6, 4], [(-1.2, 0.75), (0, 1.0), (1.8, 0.45)], hull("navy"), center=(0, 0), bevel=0.3)
    m.ellipsoid(0, -1.5, 1.6, 1.5, 2.6, 1.2, glow("orange", 5), seg=10)
    m.box(-5.2, 2.6, -2.2, 3.4, 0.7, 1.0, glow("cyan", 4), bevel=0, mirror=True)
    m.export()


def mite():
    m = Model("mite")
    hexa = []
    for i in range(6):
        a = i / 6 * math.tau + math.pi / 6
        hexa += [math.cos(a) * 8.5, math.sin(a) * 8.5]
    m.loft(hexa, [(-3.2, 0.6), (0, 1.0), (2.4, 0.78), (4.4, 0.36)], hull("slate"))
    m.loft([5, -3, 18, -10, 16.5, 6.5, 5, 5], [(-0.8, 0.9), (0.3, 1.0), (1.4, 0.82)], hull("navy_dark"), center=(11, 0), mirror=True)
    m.loft([9, -4.6, 16.6, -8.6, 16.2, -7, 9, -3.2], [(1.4, 1.0), (1.8, 1.0)], glow("cyan", 4), mirror=True, bevel=0)
    m.ellipsoid(0, 0, 3.6, 3.2, 3.2, 2.4, glow("orange", 5))
    m.cyl(16.6, -1.5, 0.3, 1.0, 9, hull("slate_dark"), mirror=True, seg=8)
    m.export()


def dart():
    m = Model("dart")
    m.loft([0, -18, 11.5, 11.5, 0, 4.5, -11.5, 11.5], [(-1.8, 0.7), (0, 1.0), (2.2, 0.62, -1), (3.8, 0.22, -2)],
           material("hull_rust", "rust", 0.75, 0.34), center=(0, 0))
    m.loft([1, -13, 10.4, 10.2, 9.2, 10.6, 0.8, -9], [(2.25, 1.0), (2.7, 1.0)], glow("orange", 4.5), mirror=True, bevel=0, center=(5, 0))
    m.box(-0.55, -11, 0.55, 1, 3.3, 3.9, glow("cyan", 4.5), bevel=0)
    m.cyl(0, 5.2, 0.6, 2.0, 4, hull("slate_dark"), r2=1.5)
    m.cyl(0, 7.4, 0.6, 1.4, 0.7, glow("white", 6))
    m.export()


def weaver():
    m = Model("weaver")
    m.ellipsoid(0, 0, 0.6, 9.2, 9.2, 4.4, hull("navy_dark", 0.85, 0.28), seg=20)
    m.ring(0, 0, 1.6, 2.6, 8.6, 10.2, hull("teal", 0.7, 0.3), n=20)
    arm = [8, -3.5, 14.5, -10.5, 20, -6, 18.5, 3.5, 16.2, 9.5, 13.4, 3.2, 8, 3.2]
    m.loft(arm, [(-0.9, 0.9), (0.4, 1.0), (1.7, 0.8)], hull("teal", 0.7, 0.3), center=(14.5, 0), mirror=True)
    m.loft([14.8, -9, 19, -5.6, 17.6, 3, 16.4, 3, 17.6, -5.2, 14.4, -7.8], [(1.7, 1.0), (2.1, 1.0)], glow("cyan", 4),
           mirror=True, bevel=0)
    m.ellipsoid(0, 0, 4.2, 3.6, 3.6, 2.2, glow("cyan", 5.5))
    m.export()


def guard():
    m = Model("guard")
    m.loft([-14.5, -10.5, 14.5, -10.5, 13.5, 5.5, 0, 15.5, -13.5, 5.5], [(-3.2, 0.82), (0, 1.0), (3.4, 0.9), (5.2, 0.62)],
           hull("taupe", 0.85, 0.3), bevel=0.7)
    m.loft([-8.5, -5.5, 8.5, -5.5, 7.5, 3.5, 0, 9.5, -7.5, 3.5], [(5.0, 1.0), (6.8, 0.82)], hull("slate"), bevel=0.4)
    m.box(-2.2, -3.4, 2.2, 3.2, 6.6, 7.2, glow("cyan", 5), bevel=0)
    m.box(-13.6, -11.6, -9.6, -9.6, -1, 3.0, hull("slate_dark"), mirror=True)
    m.box(-12.6, -12.0, -10.6, -11.4, 0.4, 1.6, glow("orange", 4), bevel=0, mirror=True)
    m.export()


def bomber():
    m = Model("bomber")
    m.ellipsoid(0, 0, 0.5, 16.5, 9.5, 5.2, hull("navy_dark", 0.85, 0.3), seg=20)
    m.ring(0, 0, 3.0, 4.2, 0, 6.5, hull("teal", 0.7, 0.32), n=16)
    m.ellipsoid(13.5, 5.5, -0.6, 4.8, 4.8, 4.2, material("hull_rust", "rust", 0.75, 0.34), mirror=True, seg=12)
    m.ring(13.5, 5.5, -0.4, 0.5, 4.5, 5.4, glow("orange", 4.5), n=14)
    m.ring(-13.5, 5.5, -0.4, 0.5, 4.5, 5.4, glow("orange", 4.5), n=14)
    m.box(-8.5, -3.2, 8.5, -2.0, 4.4, 4.9, glow("cyan", 4.5), bevel=0)
    m.cyl(0, 9.6, 0.5, 2.6, 3, hull("slate_dark"))
    m.export()


def lancer():
    m = Model("lancer")
    m.loft([0, -22, 4.2, -2, 9.5, 8.5, 3.2, 6.2, 3.2, 14.5, -3.2, 14.5, -3.2, 6.2, -9.5, 8.5, -4.2, -2],
           [(-2.0, 0.7), (0, 1.0), (2.2, 0.66), (3.6, 0.3)], hull("navy_dark"), center=(0, 0))
    m.cyl(0, -12, 2.6, 1.3, 16, hull("slate"), seg=8)
    m.ellipsoid(0, -17, 2.8, 3.0, 3.4, 2.6, glow("orange", 6))
    m.loft([4.6, 0, 9, 7.6, 8, 7.9, 4, 1.4], [(1.3, 1.0), (1.7, 1.0)], glow("cyan", 4.5), mirror=True, bevel=0)
    m.box(-2.2, 13.8, 2.2, 14.8, -0.6, 1.2, glow("cyan", 5), bevel=0)
    m.export()


def warden():
    m = Model("warden")
    m.loft([0, -18.5, 17.5, 0, 0, 18.5, -17.5, 0], [(-3.2, 0.7), (0, 1.0), (2.6, 0.78), (4.4, 0.4)], hull("slate_dark", 0.85, 0.3), bevel=0.6)
    m.loft([0, -18.5, 17.5, 0, 0, 18.5, -17.5, 0, 0, -18.5, 0, -16.4, -15.4, 0, 0, 16.4, 15.4, 0, 0, -16.4],
           [(0.0, 1.0), (0.5, 1.0)], glow("orange", 4), bevel=0)
    m.ring(0, 0, 3.4, 4.9, 7.2, 9.0, glow("teal", 5), n=24)
    for i in range(4):
        a = i / 4 * math.tau + math.pi / 4
        m.ellipsoid(math.cos(a) * 12, math.sin(a) * 12, 2.2, 2.2, 2.2, 1.8, glow("cyan", 5), seg=10)
    m.ellipsoid(0, 0, 4.6, 3.2, 3.2, 2.4, glow("white", 5))
    m.export()


def commander():
    m = Model("commander")
    m.loft([-19.5, 5, -14, -11.5, -6, -4, 0, -15.5, 6, -4, 14, -11.5, 19.5, 5, 8, 13.5, -8, 13.5],
           [(-3.0, 0.75), (0, 1.0), (2.6, 0.8), (4.6, 0.46)], hull("navy", 0.8, 0.3), center=(0, 1), bevel=0.6)
    m.loft([-6.5, 2, 0, -7.5, 6.5, 2, 0, 8.5], [(4.2, 1.0), (6.4, 0.7)], hull("slate_dark"), center=(0, 1), bevel=0.4)
    m.ring(0, 1, 6.2, 6.9, 0, 2.6, glow("white", 5), n=12)
    m.loft([13.6, -10.2, 19, 4.6, 17.6, 4.8, 13.2, -7.4], [(2.0, 1.0), (2.5, 1.0)], glow("orange", 4.5), mirror=True, bevel=0)
    m.loft([8, 12.4, 16.8, 6.2, 17.6, 7, 8.2, 13.4], [(1.8, 1.0), (2.3, 1.0)], glow("orange", 4.5), mirror=True, bevel=0)
    m.loft([-5.2, 1.6, 0, -5.9, 5.2, 1.6, 4.3, 1.6, 0, -4.6, -4.3, 1.6], [(6.3, 1.0), (6.7, 1.0)], glow("cyan", 4.5), center=(0, 1), bevel=0)
    m.cyl(5, 13.2, 0.3, 2.2, 3.4, hull("slate_dark"), mirror=True)
    m.cyl(5, 15.1, 0.3, 1.6, 0.6, glow("orange", 6), mirror=True)
    m.export()


def turret():
    m = Model("turret")
    m.cyl(0, 0, 2.5, 13.5, 5, hull("slate"), r2=11, seg=16, axis="z")
    m.ring(0, 0, 5.0, 5.8, 8.6, 10.4, hull("taupe", 0.85, 0.3), n=16)
    m.box(-3, 3, 3, 19, 2.2, 6.2, hull("navy_dark"))
    m.box(-1.4, 16, 1.4, 19.6, 3.2, 5.2, glow("orange", 5), bevel=0)
    m.ellipsoid(0, 0, 5.6, 5, 5, 3.2, glow("orange", 5))
    m.export()


def boss():
    m = Model("boss")
    main = [0, -48, 30, -40, 58, -20, 108, -6, 120, 14, 92, 22, 60, 18, 40, 40, 14, 50,
            -14, 50, -40, 40, -60, 18, -92, 22, -120, 14, -108, -6, -58, -20, -30, -40]
    m.loft(main, [(-11, 0.86), (-3, 1.0), (5, 0.97)], hull("slate", 0.85, 0.32), center=(0, 2), bevel=1.2)
    m.loft([0, -43, 27, -35, 50, -17, 40, 18, 35, 35, 12, 44, -12, 44, -35, 35, -40, 18, -50, -17, -27, -35],
           [(5, 1.0), (12, 0.88), (17, 0.66)], hull("navy_dark", 0.85, 0.3), center=(0, 2), bevel=1.0)
    m.loft([58, -16, 104, -3.5, 114, 11.5, 92, 18, 62, 14], [(5, 1.0), (8.5, 0.9)], hull("slate_dark"), center=(86, 4), mirror=True, bevel=0.8)
    m.ring(0, 4, 16.5, 20.5, 20, 26, hull("taupe", 0.85, 0.3), n=28)
    m.cyl(0, 4, 14, 20.5, 6, hull("slate_dark"), seg=28, axis="z")
    m.cyl(84, 20, 7, 18, 5, hull("slate_dark"), r2=16, seg=18, axis="z", mirror=True)
    # Leuchtbänder
    m.loft([94, 16.6, 118, 10.6, 118.6, 13, 94, 19.4], [(5.2, 1.0), (6.2, 1.0)], glow("orange", 5), mirror=True, bevel=0)
    m.box(-14, 45, 14, 47.4, 11.2, 12.6, glow("orange", 5), bevel=0)
    m.loft([59, -19.2, 106, -6.6, 106, -4.4, 59, -16.8], [(5.2, 1.0), (6.0, 1.0)], glow("cyan", 4.5), mirror=True, bevel=0)
    m.loft([28.4, -35.4, 49, -18.4, 47.4, -17.4, 27.6, -33.6], [(15.2, 0.9), (16.0, 0.9)], glow("cyan", 4.5), center=(0, 2), mirror=True, bevel=0)
    m.loft([41, 19, 36, 34, 34.4, 33.6, 39.4, 19], [(15.2, 0.9), (16.0, 0.9)], glow("teal", 4.5), center=(0, 2), mirror=True, bevel=0)
    # Aufbauten
    for bx, by, w, d, z in ((16, -26, 9, 6, 17), (24, -6, 6, 12, 15.5), (15, 28, 8, 7, 16.4), (70, 2, 10, 5, 8.4), (98, 6, 7, 4, 8.2)):
        m.box(bx - w / 2, by - d / 2, bx + w / 2, by + d / 2, z - 3, z + 1.6, hull("slate"), mirror=True, bevel=0.5)
    # Triebwerke hinten
    for ex, ey, r in ((12, -45, 5.2), (36, -33, 4.4)):
        m.cyl(ex, ey, 3, r, 12, hull("slate_dark"), r2=r * 0.8, mirror=True, seg=14)
        m.cyl(ex, ey - 6.3, 3, r * 0.72, 1.0, glow("cyan", 6), mirror=True, seg=14)
    m.export()


def powerup():
    m = Model("powerup")
    hexa = []
    for i in range(6):
        a = i / 6 * math.tau
        hexa += [math.cos(a) * 12, math.sin(a) * 12]
    m.loft(hexa, [(-2.4, 0.78), (0, 1.0), (2.4, 0.78)], hull("slate_dark", 0.9, 0.25), bevel=0.5)
    rim = material("rim", "deep", 0.0, 0.4, "white", 4.0)
    m.ring(0, 0, -0.7, 0.7, 12.4, 14.2, rim, n=6)
    m.export()


def mine():
    m = Model("mine")
    m.ellipsoid(0, 0, 0, 5.2, 5.2, 5.2, hull("slate_dark", 0.9, 0.3), seg=12)
    m.ring(0, 0, -0.8, 0.8, 5.0, 6.2, hull("taupe", 0.85, 0.3), n=10)
    for i in range(6):
        a = i / 6 * math.tau
        m.loft([-0.9, -0.9, 0.9, -0.9, 0.9, 0.9, -0.9, 0.9], [(-0.9, 1.0), (0.9, 1.0)], hull("taupe", 0.85, 0.3),
               center=(0, 0), bevel=0)
        # Stachel: Würfel an den Rand verschieben
        for v in m.bm.verts[-8:]:
            v.co.x += math.cos(a) * 7.4 * S
            v.co.y += math.sin(a) * 7.4 * S
    m.export()


def asteroid(idx, seed):
    random.seed(seed)
    m = Model("asteroid%d" % idx)
    r = bmesh.ops.create_icosphere(m.bm, subdivisions=3, radius=1.0)
    off = Vector((random.uniform(-50, 50), random.uniform(-50, 50), random.uniform(-50, 50)))
    stretch = Vector((random.uniform(0.75, 1.3), random.uniform(0.75, 1.3), random.uniform(0.6, 1.0)))
    for v in r["verts"]:
        d = v.co.normalized()
        n1 = noise.noise(d * 1.1 + off)
        n2 = noise.noise(d * 3.1 + off * 2.0)
        crater = max(0.0, noise.noise(d * 2.0 - off) - 0.25)
        v.co = Vector((d.x * stretch.x, d.y * stretch.y, d.z * stretch.z)) * (1.0 + 0.42 * n1 + 0.14 * n2 - 0.5 * crater)
    rock = material("rock", "slate", 0.1, 0.92)
    m._finish(m.bm.faces[:], rock, False, 0)
    bmesh.ops.dissolve_limit(m.bm, angle_limit=math.radians(9), verts=m.bm.verts[:], edges=m.bm.edges[:])
    m.export()


# --- Texturen (Cycles) -------------------------------------------------------

def _render_plane(path, w, h, build_nodes):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 16
    scene.cycles.use_denoising = False
    scene.render.resolution_x, scene.render.resolution_y, scene.render.resolution_percentage = w, h, 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.filepath = path
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("black")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.0

    mesh = bpy.data.meshes.new("plane")
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in ((-1, -1, 0), (1, -1, 0), (1, 1, 0), (-1, 1, 0))]
    f = bm.faces.new(vs)
    uv = bm.loops.layers.uv.new()
    for loop, co in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
        loop[uv].uv = co
    bm.to_mesh(mesh)
    bm.free()
    plane = bpy.data.objects.new("plane", mesh)
    plane.scale = (w / h, 1, 1)
    scene.collection.objects.link(plane)
    mat = bpy.data.materials.new("bake")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(em.outputs[0], out.inputs[0])
    build_nodes(nt, em.inputs["Color"])
    mesh.materials.append(mat)

    cam_data = bpy.data.cameras.new("cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 2.0 * max(w / h, 1.0)
    cam = bpy.data.objects.new("cam", cam_data)
    cam.location = (0, 0, 5)
    scene.collection.objects.link(cam)
    scene.camera = cam
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(plane)
    bpy.data.objects.remove(cam)
    print("Textur:", os.path.basename(path))


def _ramp(nt, src, stops):
    n = nt.nodes.new("ShaderNodeValToRGB")
    el = n.color_ramp.elements
    el[0].position, el[0].color = stops[0][0], stops[0][1]
    el[1].position, el[1].color = stops[-1][0], stops[-1][1]
    for pos, col in stops[1:-1]:
        e = el.new(pos)
        e.color = col
    nt.links.new(src, n.inputs["Fac"])
    return n.outputs["Color"]


def _math(nt, op, a, b=None):
    n = nt.nodes.new("ShaderNodeMath")
    n.operation = op
    for i, v in enumerate((a, b)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            n.inputs[i].default_value = v
        else:
            nt.links.new(v, n.inputs[i])
    return n.outputs[0]


def _mix(nt, mode, fac, a, b):
    n = nt.nodes.new("ShaderNodeMix")
    n.data_type = "RGBA"
    n.blend_type = mode
    if isinstance(fac, (int, float)):
        n.inputs[0].default_value = fac
    else:
        nt.links.new(fac, n.inputs[0])
    nt.links.new(a, n.inputs[6])
    nt.links.new(b, n.inputs[7])
    return n.outputs[2]


def _tile_coords(nt, radius_u, radius_v):
    """Bildet UV auf zwei Kreise ab; 4D-Rauschen darauf kachelt nahtlos in beide Richtungen."""
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["UV"], sep.inputs[0])
    au = _math(nt, "MULTIPLY", sep.outputs[0], math.tau)
    av = _math(nt, "MULTIPLY", sep.outputs[1], math.tau)
    comb = nt.nodes.new("ShaderNodeCombineXYZ")
    nt.links.new(_math(nt, "MULTIPLY", _math(nt, "COSINE", au), radius_u), comb.inputs[0])
    nt.links.new(_math(nt, "MULTIPLY", _math(nt, "SINE", au), radius_u), comb.inputs[1])
    nt.links.new(_math(nt, "MULTIPLY", _math(nt, "COSINE", av), radius_v), comb.inputs[2])
    w = _math(nt, "MULTIPLY", _math(nt, "SINE", av), radius_v)
    return comb.outputs[0], w, sep


def _noise(nt, vec, w, scale, detail, rough, distortion=0.0, offset=0.0):
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.noise_dimensions = "4D"
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    n.inputs["Roughness"].default_value = rough
    n.inputs["Distortion"].default_value = distortion
    add = nt.nodes.new("ShaderNodeVectorMath")
    add.operation = "ADD"
    add.inputs[1].default_value = (offset, offset * 1.7, -offset * 0.6)
    nt.links.new(vec, add.inputs[0])
    nt.links.new(add.outputs[0], n.inputs["Vector"])
    nt.links.new(_math(nt, "ADD", w, offset * 0.37), n.inputs["W"])
    return n.outputs[0]


def nebula():
    def build(nt, color_in):
        vec, w, _ = _tile_coords(nt, 0.26, 0.26)
        K = lambda h, m=1.0: lin(PAL[h], m)
        base = _ramp(nt, _noise(nt, vec, w, 1.0, 5, 0.55, 0.7), [
            (0.34, K("deep", 0.35)), (0.50, K("navy_dark", 0.7)), (0.62, K("navy", 0.75)), (0.76, K("teal", 0.8)), (0.92, K("cyan", 0.6))])
        veil = _ramp(nt, _noise(nt, vec, w, 1.3, 5, 0.6, 1.1, 11.0), [(0.58, (0, 0, 0, 1)), (0.86, K("orange", 0.22))])
        haze = _ramp(nt, _noise(nt, vec, w, 0.7, 3, 0.5, 0.4, 37.0), [(0.50, (0, 0, 0, 1)), (0.85, K("slate", 1.2))])
        dust = _ramp(nt, _noise(nt, vec, w, 1.9, 7, 0.66, 1.6, 23.0), [(0.34, (0.2, 0.2, 0.2, 1)), (0.6, (1, 1, 1, 1))])
        col = _mix(nt, "ADD", 1.0, base, veil)
        col = _mix(nt, "ADD", 1.0, col, haze)
        col = _mix(nt, "MULTIPLY", 1.0, col, dust)
        nt.links.new(col, color_in)
    _render_plane(os.path.join(ROOT, "textures", "nebula.png"), 1024, 1024, build)


def planet():
    def build(nt, color_in):
        vec, w, sep = _tile_coords(nt, 0.05, 0.0)
        # Breitengrad als dritte Koordinate -> waagrechte, leicht verwirbelte Bänder
        s2 = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(vec, s2.inputs[0])

        def coords(u_mul, lat_mul):
            c = nt.nodes.new("ShaderNodeCombineXYZ")
            nt.links.new(_math(nt, "MULTIPLY", s2.outputs[0], u_mul), c.inputs[0])
            nt.links.new(_math(nt, "MULTIPLY", s2.outputs[1], u_mul), c.inputs[1])
            nt.links.new(_math(nt, "MULTIPLY", sep.outputs[1], lat_mul), c.inputs[2])
            return c.outputs[0]

        K = lambda h, m=1.0: lin(PAL[h], m)
        bands = _noise(nt, coords(1.0, 3.2), w, 1.6, 6, 0.55, 0.5, 5.0)
        col = _ramp(nt, bands, [(0.28, K("navy_dark")), (0.40, K("navy")), (0.50, K("teal")), (0.58, K("taupe", 0.75)),
                                (0.66, K("white", 0.55)), (0.74, K("orange", 0.5)), (0.86, K("slate"))])
        storms = _ramp(nt, _noise(nt, coords(5.0, 4.0), w, 3.0, 8, 0.65, 1.4, 19.0), [(0.3, (0.6, 0.6, 0.6, 1)), (0.7, (1.15, 1.15, 1.15, 1))])
        nt.links.new(_mix(nt, "MULTIPLY", 1.0, col, storms), color_in)
    _render_plane(os.path.join(ROOT, "textures", "planet.png"), 1024, 512, build)


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    os.makedirs(os.path.join(ROOT, "models"), exist_ok=True)
    os.makedirs(os.path.join(ROOT, "textures"), exist_ok=True)
    if "--textures-only" not in sys.argv:
      for f in (player, drone, mite, dart, weaver, guard, bomber, lancer, warden, commander, turret, boss, powerup, mine):
        f()
      for i, seed in enumerate((3, 11, 27)):
        asteroid(i, seed)
    nebula()
    planet()


main()
