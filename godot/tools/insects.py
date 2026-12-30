"""Insektenmodelle für Nova Swarm 3D (wird von build_models.py aufgerufen).

Jedes Insekt ist EIN Mesh mit zwei Materialien:
  «bug»  – Körper. Farbe und Oberflächenart stecken in den UV-Koordinaten:
           UV.x wählt die Farbe aus textures/palette.png, UV.y die Art
           (Chitin, Chrom, Leuchten, matt). So genügt ein Draw-Call je Körper.
  «wing» – Flügelmembran. UV.x = Farbindex + Lage entlang der Spannweite,
           UV.y = 4 + Flügelpaar * 2 + Lage entlang der Flügeltiefe; UV2 = (Abstand der
           Flügelwurzel von der Körperachse, Schlagtempo). Der Flügelschlag
           entsteht im Vertex-Shader (shaders/wing.gdshader).

Einheit wie im Spiel: Pixel, Kopf bei -y, z nach oben.
"""
import math
import os
import random

import bpy  # muss vor bmesh/mathutils geladen werden
import bmesh
from mathutils import Matrix, Vector

S = 0.05
CELLS = 64
CHITIN, CHROME, GLOW, MATT = 0, 1, 2, 3
_palette = []

BLK = "15131c"
STEEL = "dfe5f0"


def _cell(hexs):
    if hexs not in _palette:
        _palette.append(hexs)
        assert len(_palette) <= CELLS
    return _palette.index(hexs)


def _mat(name):
    m = bpy.data.materials.get(name)
    if not m:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
    return m


def blob(y0, y1, r, n=9, skew=1.0):
    """Profil eines Ellipsoids; skew < 1 schiebt die dickste Stelle nach vorn."""
    out = []
    for i in range(n + 1):
        t = i / n
        u = 2.0 * (t ** skew) - 1.0
        out.append((y0 + (y1 - y0) * t, r * math.sqrt(max(0.0, 1.0 - u * u))))
    return out


def segments(y0, y1, r, cols, front=0.5, tip=0.15, peak=0.35, ridge=0.1):
    """Profil eines gegliederten Hinterleibs; liefert (Profil, Farben je Abschnitt)."""
    def env(t):
        if t < peak:
            return r * (front + (1.0 - front) * math.sin(math.pi / 2 * t / peak))
        return r * (1.0 + (tip - 1.0) * (1.0 - math.cos(math.pi * (t - peak) / (1.0 - peak))) / 2)
    n = len(cols)
    prof, out_cols = [(y0, 0.02)], [cols[0]]
    for i in range(n):
        for k, f in ((0.0, 1.0 - ridge), (0.3, 1.0), (0.7, 1.0), (1.0, 1.0 - ridge)):
            t = (i + k) / n
            prof.append((y0 + (y1 - y0) * t, env(t) * f))
            out_cols.append(cols[i])
    prof.append((y1 + (y1 - y0) * 0.02, 0.02))
    return prof, out_cols


def wing_shape(hx, y0, length, width, sweep, n=9):
    """Tropfenförmiger Flügelumriss (rechte Seite); sweep in Grad, 0 = quer, 90 = nach hinten."""
    a = math.radians(sweep)
    dx, dy = math.cos(a), math.sin(a)
    lead, trail = [], []
    for i in range(n + 1):
        s = i / n
        w = width * max(0.14, math.sin(math.pi * s ** 0.62) ** 0.75) if i < n else 0.0
        cx, cy = hx + dx * length * s, y0 + dy * length * s
        lead.append((cx + dy * w * 0.34, cy - dx * w * 0.34))
        trail.append((cx - dy * w * 0.66, cy + dx * w * 0.66))
    return lead + trail[-2::-1]


class Bug:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.uv2 = self.bm.loops.layers.uv.new("Flap")   # nur Flügel: x = Wurzelabstand, y = Schlagtempo
        self.hx = 3.0
        self.flap = 70.0

    @staticmethod
    def P(x, y, z):
        return Vector((x * S, -y * S, z * S))

    def _paint(self, faces, col, cls, smooth=True):
        u, v = (_cell(col) + 0.5) / CELLS, 1.0 - (cls + 0.5) / 4.0
        for f in faces:
            f.material_index = 0
            f.smooth = smooth
            for loop in f.loops:
                loop[self.uv].uv = (u, v)

    def lathe(self, prof, col, cls=CHITIN, wx=1.0, wz=1.0, z=0.0, seg=12, cols=None, x=0.0, zf=None):
        """Rotationskörper entlang der Flugachse mit elliptischem Querschnitt."""
        bm = self.bm
        rings = []
        for y, r in prof:
            zc = z + (zf(y) if zf else 0.0)
            r = max(r, 0.02)
            rings.append([bm.verts.new(self.P(x + math.cos(i / seg * math.tau) * r * wx, y, zc + math.sin(i / seg * math.tau) * r * wz))
                          for i in range(seg)])
        for i, (a, b) in enumerate(zip(rings, rings[1:])):
            faces = [bm.faces.new((a[j], a[(j + 1) % seg], b[(j + 1) % seg], b[j])) for j in range(seg)]
            self._paint(faces, cols[min(i, len(cols) - 1)] if cols else col, cls)
        self._paint([bm.faces.new(rings[0]), bm.faces.new(rings[-1])], cols[0] if cols else col, cls)

    def ell(self, x, y, z, rx, ry, rz, col, cls=CHITIN, seg=12, mirror=False, flat=False):
        if mirror:
            self.ell(-x, y, z, rx, ry, rz, col, cls, seg, flat=flat)
        mtx = Matrix.Translation(self.P(x, y, z)) @ Matrix.Diagonal((rx * S, ry * S, rz * S, 1.0))
        r = bmesh.ops.create_uvsphere(self.bm, u_segments=seg, v_segments=max(4, seg // 2 + 1), radius=1.0, matrix=mtx)
        self._paint({f for v in r["verts"] for f in v.link_faces}, col, cls, not flat)

    def eye(self, x, y, z, r, col, mirror=True, ry=None):
        """Facettenauge: flach schattierte Ikosphäre, leuchtend."""
        if mirror:
            self.eye(-x, y, z, r, col, False, ry)
        mtx = Matrix.Translation(self.P(x, y, z)) @ Matrix.Diagonal((r * S, (ry or r) * S, r * S, 1.0))
        res = bmesh.ops.create_icosphere(self.bm, subdivisions=2, radius=1.0, matrix=mtx)
        self._paint({f for v in res["verts"] for f in v.link_faces}, col, GLOW, False)

    def tube(self, pts, radii, col, cls=CHROME, seg=6, mirror=False):
        """Schlauch entlang eines Linienzugs (Beine, Fühler, Stachel, Zangen)."""
        if mirror:
            self.tube([(-x, y, z) for x, y, z in pts], radii, col, cls, seg)
        bm = self.bm
        p = [self.P(*q) for q in pts]
        n = len(p)
        rings = []
        for i in range(n):
            t = (p[min(i + 1, n - 1)] - p[max(i - 1, 0)]).normalized()
            up = Vector((0, 0, 1)) if abs(t.z) < 0.95 else Vector((1, 0, 0))
            side = t.cross(up).normalized()
            top = side.cross(t)
            r = max(radii[i], 0.03) * S
            rings.append([bm.verts.new(p[i] + (side * math.cos(k / seg * math.tau) + top * math.sin(k / seg * math.tau)) * r)
                          for k in range(seg)])
        faces = []
        for a, b in zip(rings, rings[1:]):
            faces += [bm.faces.new((a[j], a[(j + 1) % seg], b[(j + 1) % seg], b[j])) for j in range(seg)]
        faces += [bm.faces.new(rings[0]), bm.faces.new(rings[-1])]
        self._paint(faces, col, cls)

    def legs(self, col, specs, r=0.7, cls=CHROME):
        """specs: je Beinpaar drei Punkte (Hüfte, Knie, Fuss) der rechten Seite."""
        for hip, knee, foot in specs:
            mid = tuple((a + b) / 2 for a, b in zip(knee, foot))
            self.tube([hip, knee, mid, foot], [r, r * 0.85, r * 0.6, r * 0.3], col, cls, 5, True)

    def wing(self, outline, z, tint, pair=0, dihedral=0.1):
        hx = self.hx
        xs = [x for x, _ in outline]
        ys = [y for _, y in outline]
        span = max(xs) - hx
        idx = _cell(tint)
        for sgn in (1, -1):
            vs = [self.bm.verts.new(self.P(sgn * x, y, z + max(0.0, x - hx) * dihedral)) for x, y in outline]
            f = self.bm.faces.new(vs)
            f.material_index = 1
            f.smooth = False
            for loop, (x, y) in zip(f.loops, outline):
                u = idx + min(0.999, max(0.0, (x - hx) / span))
                v = 4 + pair * 2 + (y - min(ys)) / (max(ys) - min(ys))
                loop[self.uv].uv = (u, 1.0 - v)
                loop[self.uv2].uv = (hx * S, 1.0 - self.flap)

    def export(self, root):
        bm = self.bm
        body = [f for f in bm.faces if f.material_index == 0]
        bmesh.ops.recalc_face_normals(bm, faces=body)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        mesh = bpy.data.meshes.new(self.name)
        bm.to_mesh(mesh)
        bm.free()
        mesh.materials.append(_mat("bug"))
        mesh.materials.append(_mat("wing"))
        obj = bpy.data.objects.new(self.name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        for o in bpy.context.scene.objects:
            o.select_set(o is obj)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.export_scene.gltf(filepath=os.path.join(root, "models", self.name + ".glb"), export_format="GLB",
                                  use_selection=True, export_apply=True, export_yup=True, export_animations=False)
        bpy.data.objects.remove(obj)
        print("Insekt:", self.name, len(mesh.polygons), "Dreiecke")


def antennae(b, base, mid, tip, col=BLK, r=0.42):
    b.tube([base, mid, tip], [r, r * 0.85, r * 0.5], col, CHROME, 5, True)


# --- Die acht Gegnerarten -----------------------------------------------------

def fly():
    """Goldfliege: klein, smaragdgrün bis blau, riesige rote Augen."""
    b = Bug("fly")
    b.hx = 3.4
    b.flap = 95.0
    b.ell(0, -10.4, 0.6, 3.5, 2.9, 2.9, BLK)
    b.eye(2.5, -11.2, 1.3, 2.7, "ff2a2a")
    antennae(b, (1.0, -13.0, 1.2), (1.8, -14.6, 1.8), (2.8, -15.6, 1.4), BLK, 0.32)
    b.tube([(0, -12.8, -0.4), (0, -15.2, -1.4)], [0.7, 0.4], STEEL)
    b.lathe(blob(-8.2, 1.2, 5.6), "17e88a", wz=0.86, z=0.7)
    prof, cols = segments(0.4, 12.6, 6.2, ["12d6a4", "10b8d8", "1b8cff", "2d5bff"], front=0.7, tip=0.3)
    b.lathe(prof, None, cols=cols, wz=0.8, z=0.3)
    b.ell(0, 12.6, 0.2, 1.7, 1.3, 1.2, "7dffb0", GLOW, 8)
    b.ell(1.9, -4.5, 4.9, 0.7, 1.7, 0.5, "b6ffe0", GLOW, 6, True)
    b.wing(wing_shape(b.hx, -3.0, 15.5, 6.6, 34), 3.2, "bfe9ff")
    b.legs(BLK, [((3, -6.5, 0), (7, -9.5, 1.8), (9.5, -12.5, -1.6)), ((4, -3.5, 0), (9.5, -3.5, 2.0), (12.6, -1.0, -1.6)),
                 ((3.5, -0.5, 0), (8, 4, 1.8), (10.4, 9, -1.6))], 0.62)
    return b


def wasp():
    """Wespe: schlank, gelb-schwarz gestreift, Wespentaille und Stachel."""
    b = Bug("wasp")
    b.hx = 3.0
    b.flap = 82.0
    yel = "ffd400"
    b.ell(0, -13.2, 0.6, 3.2, 2.7, 2.6, yel)
    b.eye(2.5, -13.5, 1.0, 2.0, "ff8a00", ry=2.5)
    b.tube([(1.2, -15.4, 0), (1.9, -17.2, 0), (0.4, -18.2, 0)], [0.6, 0.5, 0.15], STEEL, mirror=True)
    antennae(b, (1.2, -15.0, 1.4), (3.6, -19.5, 2.4), (5.8, -22.5, 1.4))
    b.lathe(blob(-11.2, -2.0, 4.6), BLK, wz=0.9, z=0.7)
    b.ell(2.7, -8.6, 3.2, 1.2, 1.7, 0.8, yel, mirror=True, seg=8)
    b.ell(0, -3.4, 4.0, 1.6, 1.1, 0.7, yel, seg=8)
    b.tube([(0, -2.4, 0.5), (0, 0.6, 0.4)], [1.3, 1.2], BLK)
    prof, cols = segments(0.0, 15.0, 4.9, [yel, BLK, yel, BLK, yel, BLK], front=0.35, tip=0.12)
    b.lathe(prof, None, cols=cols, wz=0.92, z=0.3)
    b.tube([(0, 14.8, 0.2), (0, 17.5, 0.0), (0, 20.0, -0.2)], [0.9, 0.5, 0.06], "fff06a", GLOW)
    b.wing(wing_shape(b.hx, -8.2, 17.5, 5.2, 60), 3.6, "ffc94d")
    b.wing(wing_shape(b.hx, -5.2, 11.5, 4.2, 72), 3.3, "ffe08a", 1)
    b.legs(yel, [((2.5, -9, 0), (6.5, -12.5, 1.8), (9, -16.5, -1.6)), ((3, -6.5, 0), (8.5, -6.2, 2.0), (12.2, -3.5, -1.6)),
                 ((2.8, -4, 0), (8, 1, 2.0), (10.8, 8.5, -1.6))], 0.6)
    return b


def dragonfly():
    """Libelle: vier lange Flügel, Riesenaugen, langer dünner Hinterleib."""
    b = Bug("dragonfly")
    b.hx = 2.6
    b.flap = 44.0
    blue, vio = "2a7dff", "8f3dff"
    b.ell(0, -11.4, 0.7, 3.2, 2.3, 2.5, BLK)
    b.eye(2.3, -12.0, 1.1, 3.0, "33e1ff")
    b.lathe(blob(-10.2, -0.8, 4.6), blue, wz=1.0, z=0.9)
    b.ell(0, -5.6, 5.0, 1.5, 3.0, 0.8, "33e1ff", GLOW, 8)
    prof, cols = segments(-1.6, 21.0, 2.1, [vio, blue, vio, blue, vio, blue, vio, blue, "33e1ff"], front=0.95, tip=0.55, ridge=0.16)
    b.lathe(prof, None, cols=cols, z=0.6, seg=10)
    b.ell(0, 21.4, 0.6, 1.4, 1.7, 1.1, "33e1ff", GLOW, 8)
    b.tube([(0.5, 22, 0.6), (1.4, 24.5, 0.6)], [0.4, 0.1], BLK, mirror=True)
    b.wing(wing_shape(b.hx, -7.6, 20.5, 5.0, -8), 4.6, "9fd8ff")
    b.wing(wing_shape(b.hx, -3.6, 19.5, 5.8, 13), 4.3, "c9b6ff", 1)
    b.legs(BLK, [((2, -9, 0), (5, -12, 1.2), (5.6, -15.5, -1.4)), ((2.4, -7, 0), (7, -9, 1.4), (8.6, -13, -1.4)),
                 ((2.4, -4.5, 0), (7.5, -4, 1.4), (10, -7, -1.4))], 0.5)
    return b


def beetle():
    """Nashornkäfer: gepanzert, gold-grüne Flügeldecken halb geöffnet, Chromhorn."""
    b = Bug("beetle")
    b.hx = 5.0
    b.flap = 58.0
    green, gold = "18d66b", "ffc400"
    b.ell(0, -12.2, 0.5, 3.4, 2.6, 2.4, BLK)
    b.eye(2.9, -12.4, 0.9, 1.3, "ff3b30")
    b.tube([(0, -13.6, 1.2), (0, -17.8, 2.4), (0, -20.5, 5.4), (0, -19.4, 7.4)], [1.5, 1.1, 0.7, 0.25], STEEL, seg=8)
    b.tube([(1.7, -14.0, 0), (3.4, -17.6, 0), (1.9, -19.8, 0)], [0.85, 0.65, 0.2], STEEL, mirror=True)
    antennae(b, (2.4, -13.6, 0.8), (5.2, -15.4, 1.2), (6.6, -14.2, 1.2), BLK, 0.4)
    b.ell(0, -7.4, 1.3, 7.4, 4.2, 3.9, gold, seg=14)
    b.ell(0, -4.4, 4.6, 1.4, 1.4, 0.8, "f4ff7a", GLOW, 8)
    b.ell(0, 5.0, 0.2, 6.6, 9.2, 3.0, BLK, seg=12)
    for sgn in (1, -1):   # Flügeldecken, leicht aufgeklappt
        prof = blob(-3.4, 16.5, 5.6, 10, 0.75)
        b.lathe(prof, green, wx=0.9, wz=0.7, z=2.2, x=sgn * 4.9, seg=12)
        for k in (-1.8, 0.2, 2.2):  # Längsrippen
            b.tube([(sgn * (4.9 + k), -1.0, 5.9 - abs(k - 0.2) * 0.5), (sgn * (4.9 + k * 0.8), 6.5, 6.3 - abs(k - 0.2) * 0.5),
                    (sgn * (4.9 + k * 0.4), 14.2, 4.2)], [0.3, 0.42, 0.2], "9dffc8", CHITIN, 4)
    b.wing(wing_shape(b.hx, 3.5, 16.0, 7.5, 48), 1.4, "ffe2a8")
    b.legs(BLK, [((4, -9, 0), (9, -12, 1.8), (11.5, -16, -1.8)), ((5.5, -4, 0), (11.5, -4.5, 2.0), (15.5, -2, -1.8)),
                 ((5, 2, 0), (11, 6, 2.0), (13.5, 12.5, -1.8))], 1.0)
    return b


def bumblebee():
    """Hummel: dick und rund, schwarz-gelb mit rotem Hinterende, leuchtende Bombenkapseln."""
    b = Bug("bumblebee")
    b.hx = 5.2
    b.flap = 90.0
    yel, red = "ffd400", "ff4b1f"
    b.ell(0, -13.6, 0.5, 3.8, 3.0, 3.0, BLK)
    b.eye(3.0, -13.9, 1.0, 1.9, "9a6bff", ry=2.4)
    antennae(b, (1.4, -15.6, 1.2), (3.2, -18.4, 2.0), (4.8, -19.6, 1.2))
    b.lathe(blob(-12.6, -0.4, 8.0, 10), None, cols=[yel, yel, yel, yel, BLK, BLK, BLK, yel, yel, yel], wz=0.82, z=1.2, seg=14)
    prof, cols = segments(-1.0, 15.0, 9.6, [BLK, yel, BLK, red, red], front=0.6, tip=0.25, ridge=0.07)
    b.lathe(prof, None, cols=cols, wz=0.84, z=0.6, seg=14)
    b.ell(6.6, 7.0, -2.2, 2.7, 2.7, 2.3, "ff3df2", GLOW, 8, True)
    b.ell(0, 15.2, 0.2, 2.0, 1.4, 1.4, "ff3df2", GLOW, 8)
    b.wing(wing_shape(b.hx, -8.0, 15.5, 6.6, 50), 5.2, "d6f0ff")
    b.wing(wing_shape(b.hx, -5.0, 10.5, 5.0, 66), 4.8, "ffe6fb", 1)
    b.legs(BLK, [((4.5, -10, 0), (9, -13, 1.8), (11, -16.5, -1.8)), ((6.5, -6, 0), (12, -5.5, 2.0), (15.5, -3, -1.8)),
                 ((6, -2, 0), (11.5, 3, 2.0), (13.5, 9.5, -1.8))], 0.85)
    return b


def mosquito():
    """Moskito: karminrot, langer Stechrüssel als Lanze, sehr lange dünne Beine."""
    b = Bug("mosquito")
    b.hx = 2.2
    b.flap = 105.0
    crim, rose = "ff2e63", "ff8fb1"
    b.ell(0, -10.0, 0.9, 2.4, 2.2, 2.2, BLK)
    b.eye(1.8, -10.4, 1.3, 1.8, "00ffc8")
    b.tube([(0, -11.6, 0.5), (0, -19.5, -0.1), (0, -24.5, -0.5)], [0.75, 0.5, 0.12], STEEL, seg=6)
    b.ell(0, -24.2, -0.5, 0.9, 1.8, 0.9, crim, GLOW, 8)
    antennae(b, (1.0, -11.6, 1.6), (3.8, -15.0, 2.8), (6.0, -17.6, 2.0), BLK, 0.36)
    b.tube([(0.8, -11.8, 0.2), (2.4, -15.5, 0.0)], [0.4, 0.15], BLK, mirror=True)
    b.lathe(blob(-9.6, -1.4, 4.4, 9, 0.85), crim, wz=1.05, z=1.6)
    prof, cols = segments(-1.8, 15.0, 3.3, [crim, rose, crim, rose, crim, rose, crim], front=0.75, tip=0.3, ridge=0.14)
    b.lathe(prof, None, cols=cols, z=0.6, seg=10)
    b.ell(0, 5.5, 2.6, 1.5, 4.6, 1.1, "ff1744", GLOW, 8)
    b.wing(wing_shape(b.hx, -6.0, 19.5, 4.4, 40), 4.6, "ffd1e0")
    b.legs(BLK, [((2, -8, 0.5), (8, -13, 4.5), (13.5, -20.5, -2.0)), ((2.2, -5.5, 0.5), (11, -6, 5.5), (19.5, -2, -2.0)),
                 ((2, -3, 0.5), (10, 3, 5.5), (16.5, 13.5, -2.0))], 0.46)
    return b


def mantis():
    """Mantis: Dreieckskopf, langer Hals, mächtige Fangarme in Pink, limettengrüner Leib."""
    b = Bug("mantis")
    b.hx = 2.6
    b.flap = 50.0
    lime, pink, dark = "8dff2a", "ff5ad1", "0d6b3f"
    b.lathe([(-20.6, 0.3), (-19.4, 3.0), (-18.0, 3.8), (-16.4, 1.4)], lime, wz=0.62, z=1.8, seg=10)
    b.eye(3.3, -18.9, 2.0, 2.0, pink)
    antennae(b, (0.9, -20.2, 2.4), (3.2, -24.5, 4.0), (6.6, -26.5, 2.6), dark, 0.3)
    b.lathe([(-16.6, 1.3), (-14.0, 1.9), (-9.0, 2.2), (-5.0, 3.3), (-2.4, 3.1), (-1.6, 1.8)], lime, z=1.5, seg=10)
    for sgn in (1, -1):   # Fangarme: Schenkel, Schiene mit Dornen, Klaue
        arm = [(sgn * 2.0, -13.4, 1.2), (sgn * 7.6, -12.0, 2.8), (sgn * 9.0, -19.5, 2.8), (sgn * 5.4, -23.8, 1.6)]
        b.tube(arm, [1.2, 1.7, 1.35, 0.25], pink, CHITIN, 7)
        for k in range(4):
            y = -13.6 - k * 1.7
            b.tube([(sgn * 8.2, y, 2.8), (sgn * 5.9, y - 1.0, 2.6)], [0.4, 0.05], STEEL, CHROME, 4)
    prof, cols = segments(-2.0, 17.5, 5.3, [lime, dark, lime, dark, lime, pink], front=0.55, tip=0.2)
    b.lathe(prof, None, cols=cols, wz=0.78, z=0.6)
    b.ell(0, 17.6, 0.4, 1.5, 1.5, 1.1, pink, GLOW, 8)
    b.wing(wing_shape(b.hx, -1.6, 17.5, 5.6, 66), 3.4, "c8ff8a")
    b.wing(wing_shape(b.hx, 0.4, 15.5, 8.4, 48), 3.0, "ffb3ec", 1)
    b.legs(lime, [((2.5, -3, 0.5), (9.5, -5.5, 3.4), (14.5, -1.5, -1.8)), ((2.5, 0.5, 0.5), (9.5, 5.5, 3.4), (13.5, 13.5, -1.8))], 0.66)
    return b


def hornet():
    """Hornisse: gross und wuchtig, bernstein/rot/kastanienbraun, Chromzangen, Stachel."""
    b = Bug("hornet")
    b.hx = 4.0
    b.flap = 72.0
    amb, red, mar = "ffb300", "ff3d2e", "5c1016"
    b.ell(0, -16.6, 0.9, 4.6, 3.6, 3.4, amb)
    b.eye(3.6, -16.8, 1.3, 2.4, "ff2d55", ry=3.0)
    for k in (-1.0, 0.0, 1.0):   # Punktaugen
        b.ell(k * 1.1, -16.2 - (0.6 if k == 0 else 0), 4.1, 0.45, 0.45, 0.35, "ffe14d", GLOW, 6)
    b.tube([(1.8, -19.6, 0), (2.9, -22.4, 0), (0.5, -24.0, 0)], [1.0, 0.8, 0.2], STEEL, mirror=True)
    antennae(b, (1.6, -19.2, 1.8), (4.6, -24.5, 3.0), (7.4, -28.5, 1.8), mar, 0.52)
    b.lathe(blob(-14.2, -2.4, 6.3, 10), mar, wz=0.9, z=0.9, seg=14)
    b.ell(3.6, -10.4, 4.3, 1.6, 2.3, 0.9, amb, mirror=True, seg=8)
    b.ell(1.7, -6.0, 5.4, 0.7, 1.7, 0.5, "ffe14d", GLOW, 6, True)
    b.tube([(0, -2.8, 0.6), (0, 0.8, 0.5)], [1.7, 1.6], mar)
    prof, cols = segments(0.0, 20.0, 6.9, [amb, mar, amb, red, amb, red], front=0.4, tip=0.1)
    b.lathe(prof, None, cols=cols, wz=0.92, z=0.4, seg=14)
    b.tube([(0, 19.8, 0.3), (0, 23.0, 0.0), (0, 26.0, -0.3)], [1.1, 0.6, 0.08], "fff06a", GLOW)
    b.wing(wing_shape(b.hx, -10.2, 24.5, 7.2, 57), 4.8, "ffb340")
    b.wing(wing_shape(b.hx, -6.6, 15.5, 5.6, 70), 4.4, "ffd98a", 1)
    b.legs(amb, [((3.5, -12, 0), (9, -16, 2.2), (12.5, -21.5, -2.0)), ((4.2, -8.5, 0), (12, -8, 2.5), (17, -4.5, -2.0)),
                 ((4, -5, 0), (11.5, 2, 2.5), (15, 12, -2.0))], 0.8)
    return b


# --- Boss, Wächter, Minen, Waben ----------------------------------------------

def queen():
    """Hornissenkönigin: Boss. Flügelspannweite deckt den Trefferbereich des Rumpfs (±115)."""
    b = Bug("queen")
    b.hx = 11.0
    b.flap = 15.0
    amb, red, mar, gold = "ffb300", "ff3d2e", "5c1016", "ffe14d"
    b.ell(0, -41.0, 2.5, 10.5, 8.4, 7.4, amb, seg=16)
    b.eye(8.4, -42.0, 3.4, 5.4, "ff2d55", ry=6.6)
    for k in (-1.0, 0.0, 1.0):
        b.ell(k * 2.6, -40.0 - (1.4 if k == 0 else 0), 9.4, 1.0, 1.0, 0.8, gold, GLOW, 8)
    for sgn in (1, -1):   # Krone aus Chromhörnern und mächtige Zangen
        b.tube([(sgn * 4.0, -37.0, 8.0), (sgn * 6.5, -33.5, 13.5), (sgn * 5.0, -30.0, 18.5)], [1.6, 1.1, 0.2], STEEL, CHROME, 6)
        b.tube([(sgn * 8.5, -39.0, 6.5), (sgn * 13.5, -36.0, 10.5), (sgn * 15.5, -31.0, 13.5)], [1.4, 1.0, 0.2], STEEL, CHROME, 6)
        b.tube([(sgn * 4.4, -48.0, 0.5), (sgn * 8.0, -54.5, 0.5), (sgn * 5.0, -59.5, 0.0), (sgn * 1.2, -60.5, 0.0)],
               [2.4, 2.1, 1.3, 0.3], STEEL, CHROME, 8)
        for k in range(3):
            b.tube([(sgn * 6.4, -52.5 - k * 2.4, 0.5), (sgn * 3.6, -53.5 - k * 2.4, 0.5)], [0.6, 0.08], STEEL, CHROME, 4)
    antennae(b, (3.8, -47.5, 5.0), (12.0, -58.0, 8.5), (20.5, -66.0, 4.0), mar, 1.15)
    b.lathe(blob(-34.0, -3.0, 15.6, 12), mar, wz=0.82, z=2.4, seg=18)
    for sgn in (1, -1):   # goldene Panzerplatten
        b.ell(sgn * 8.8, -25.0, 10.6, 4.0, 5.6, 2.0, amb, seg=10)
        b.ell(sgn * 5.2, -12.0, 12.2, 2.0, 4.4, 1.2, gold, GLOW, 8)
    b.lathe([(-10.0, 4.5), (-8.0, 7.0), (-4.0, 7.6), (0.0, 6.4), (1.6, 3.5)], "ff4df0", GLOW, wz=0.5, z=11.0, seg=14)  # Herz
    b.tube([(0, -4.0, 1.5), (0, 2.0, 1.5)], [5.0, 4.6], mar, CHITIN, 10)
    prof, cols = segments(0.0, 60.0, 23.5, [amb, mar, amb, red, amb, mar, amb, red, mar], front=0.5, tip=0.22, peak=0.3, ridge=0.07)
    b.lathe(prof, None, cols=cols, wz=0.8, z=1.0, seg=22)
    for i, y in enumerate((9.0, 20.0, 31.0, 42.0, 51.0)):   # leuchtende Brutkammern
        rx = (19.0, 22.5, 21.5, 17.0, 11.5)[i]
        b.ell(rx * 0.7, y, 12.6 - i * 1.3, 3.0, 3.0, 1.8, gold, GLOW, 8, True)
        b.ell(0, y, 18.4 - i * 1.6, 1.6, 2.6, 1.0, "ff4df0", GLOW, 8)
    b.tube([(0, 59.0, 0.8), (0, 67.0, 0.2), (0, 76.0, -0.8)], [3.6, 2.0, 0.15], "fff06a", GLOW, 8)
    b.wing(wing_shape(b.hx, -24.0, 108.0, 31.0, 14, 12), 11.0, "ffb340", 0, 0.06)
    b.wing(wing_shape(b.hx, -13.0, 84.0, 27.0, 39, 12), 10.0, "ffd98a", 1, 0.06)
    b.legs(amb, [((9, -29, 0), (26, -40, 7), (37, -54, -5)), ((12, -20, 0), (36, -20, 8), (52, -10, -5)),
                 ((11, -10, 0), (33, 6, 8), (45, 30, -5))], 2.3)
    return b


def guardwasp():
    """Wächterwespe an der Seite der Königin (ersetzt die Geschütze): violett-gold gepanzert."""
    b = Bug("guardwasp")
    b.hx = 3.6
    b.flap = 76.0
    vio, gold = "a44dff", "ffe14d"
    b.ell(0, -14.0, 0.8, 3.8, 3.0, 2.9, gold)
    b.eye(2.9, -14.4, 1.3, 2.2, "ff2d55", ry=2.7)
    b.tube([(1.5, -16.6, 0), (2.6, -19.4, 0), (0.5, -21.0, 0)], [0.9, 0.7, 0.18], STEEL, mirror=True)
    b.tube([(0, -16.4, 0.6), (0, -20.5, 0.6)], [1.0, 0.7], "fff06a", GLOW)
    antennae(b, (1.3, -16.2, 1.8), (4.2, -20.5, 3.0), (6.6, -23.5, 1.8), BLK, 0.45)
    b.lathe(blob(-11.8, -1.6, 5.6, 10), BLK, wz=0.9, z=0.9, seg=12)
    b.ell(0, -7.0, 4.6, 3.6, 4.2, 1.6, vio, seg=10)
    b.ell(0, -7.0, 6.0, 1.2, 1.2, 0.6, gold, GLOW, 8)
    prof, cols = segments(-1.0, 15.0, 5.6, [vio, BLK, vio, BLK, gold], front=0.45, tip=0.14)
    b.lathe(prof, None, cols=cols, wz=0.9, z=0.4)
    b.tube([(0, 14.8, 0.3), (0, 19.0, -0.1)], [0.9, 0.08], "fff06a", GLOW)
    b.wing(wing_shape(b.hx, -8.4, 18.5, 5.8, 58), 4.2, "d9b3ff")
    b.wing(wing_shape(b.hx, -5.4, 12.0, 4.6, 70), 3.9, "ffe9a8", 1)
    b.legs(gold, [((3, -9.5, 0), (7.5, -13, 2.0), (10, -17.5, -1.8)), ((3.6, -6.5, 0), (10, -6.5, 2.2), (14, -3.5, -1.8)),
                  ((3.4, -3.5, 0), (9.5, 2, 2.2), (12.5, 10, -1.8))], 0.7)
    return b


def pod():
    """Mine als stachelige Eikapsel mit leuchtenden Kammern."""
    b = Bug("pod")
    b.ell(0, 0, 0, 5.0, 5.0, 5.0, "2a1238", seg=12)
    for i in range(6):
        a = i / 6 * math.tau
        b.ell(math.cos(a) * 3.3, math.sin(a) * 3.3, 2.4, 1.6, 1.6, 1.5, "ff3df2", GLOW, 8)
        b.tube([(math.cos(a + 0.5) * 4.2, math.sin(a + 0.5) * 4.2, 0.4), (math.cos(a + 0.5) * 8.2, math.sin(a + 0.5) * 8.2, 0.9)],
               [0.9, 0.06], STEEL, CHROME, 5)
    b.ell(0, 0, 4.2, 2.0, 2.0, 1.6, "ffe14d", GLOW, 8)
    b.tube([(0, 0, 4.6), (0, 0, 8.6)], [0.8, 0.06], STEEL, CHROME, 5)
    return b


def comb(idx, seed):
    """Wabenbruchstück als Hintergrundobjekt."""
    rng = random.Random(seed)
    b = Bug("comb%d" % idx)
    r = 6.0
    cells = [(q, s) for q in range(-2, 3) for s in range(-2, 3) if abs(q + s) <= 2 and rng.random() < 0.74]
    for q, s in cells or [(0, 0)]:
        cx, cy = r * 1.5 * q, r * math.sqrt(3) * (s + q / 2)
        depth = rng.uniform(4.0, 7.5)
        hexa = lambda rad, z: [b.bm.verts.new(b.P(cx + math.cos(i / 6 * math.tau) * rad, cy + math.sin(i / 6 * math.tau) * rad, z))
                               for i in range(6)]
        top, bot, rim, floor = hexa(r * 0.98, depth), hexa(r * 0.98, -depth), hexa(r * 0.74, depth), hexa(r * 0.74, depth - 2.6)
        wall = []
        for i in range(6):
            j = (i + 1) % 6
            wall.append(b.bm.faces.new((bot[i], bot[j], top[j], top[i])))
            wall.append(b.bm.faces.new((top[i], top[j], rim[j], rim[i])))
            wall.append(b.bm.faces.new((rim[i], rim[j], floor[j], floor[i])))
        wall.append(b.bm.faces.new(bot))
        b._paint(wall, "ffae1a" if rng.random() < 0.7 else "ff8a3d", CHITIN, False)
        honey = rng.random()
        b._paint([b.bm.faces.new(floor)], "ffd75e" if honey < 0.6 else "7a4a12",
                 GLOW if honey < 0.2 else (CHITIN if honey < 0.6 else MATT), False)
    return b


def cell(idx, col):
    """Power-up als Wabenzelle: Chromrahmen, leuchtende Füllung in der Farbe des Extras."""
    b = Bug("cell%d" % idx)
    r = 13.0
    hexa = lambda rad, z: [b.bm.verts.new(b.P(math.cos((i + 0.5) / 6 * math.tau) * rad, math.sin((i + 0.5) / 6 * math.tau) * rad, z))
                           for i in range(6)]
    top, bot, rim, floor, under = hexa(r, 3.0), hexa(r * 1.06, -3.0), hexa(r * 0.78, 3.0), hexa(r * 0.78, 1.2), hexa(r * 0.7, -4.2)
    frame, glow = [], []
    for i in range(6):
        j = (i + 1) % 6
        frame.append(b.bm.faces.new((bot[i], bot[j], top[j], top[i])))
        frame.append(b.bm.faces.new((top[i], top[j], rim[j], rim[i])))
        glow.append(b.bm.faces.new((rim[i], rim[j], floor[j], floor[i])))
        frame.append(b.bm.faces.new((under[i], under[j], bot[j], bot[i])))
    glow.append(b.bm.faces.new(floor))
    frame.append(b.bm.faces.new(under))
    b._paint(frame, STEEL, CHROME, False)
    b._paint(glow, col, GLOW, False)
    for i in range(6):
        a = (i + 0.5) / 6 * math.tau
        b.ell(math.cos(a) * r * 1.02, math.sin(a) * r * 1.02, 0.0, 1.7, 1.7, 3.6, col, GLOW, 6)
    return b


POWERUPS = ("ff3df2", "3d8bff", "5dff6a", "ffe14d")   # Waffe, Schild, Drohne, Bombe


def build_all(root):
    from PIL import Image
    for make in (fly, wasp, dragonfly, beetle, bumblebee, mosquito, mantis, hornet, queen, guardwasp, pod):
        make().export(root)
    for i, seed in enumerate((5, 12, 31)):
        comb(i, seed).export(root)
    for i, col in enumerate(POWERUPS):
        cell(i, col).export(root)
    img = Image.new("RGB", (CELLS, 1))
    for i, h in enumerate(_palette):
        img.putpixel((i, 0), tuple(int(h[k:k + 2], 16) for k in (0, 2, 4)))
    img.save(os.path.join(root, "textures", "palette.png"))
    print("Palette:", len(_palette), "Farben")
