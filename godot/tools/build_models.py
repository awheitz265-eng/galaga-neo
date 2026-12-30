"""Erzeugt alle 3D-Modelle und Hintergrundtexturen mit Blender.

Aufruf:  python3 tools/build_models.py          (Blender als Python-Modul «bpy»)
   oder: blender -b -P tools/build_models.py

Spielerschiff und Drohne entstehen hier als facettierte Rümpfe mit Fasen
(Einheit: Spielfeld-Pixel, Nase bei -y). Gegner, Boss, Minen, Waben und Power-ups kommen aus
insects.py. Ausgabe: models/*.glb, textures/*.png
"""
import math
import os
import random
import sys

import bpy  # muss vor bmesh/mathutils geladen werden
import bmesh
from mathutils import Matrix, Vector, noise

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import insects  # noqa: E402

S = 0.05  # Spielfeld-Pixel -> Welt-Einheiten
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
PAL = dict(navy="005064", orange="f07c01", slate="253c48", taupe="918277", teal="027987", cyan="46bdcf",
           white="eef7f9", navy_dark="06303c", slate_dark="141f26", deep="060f14", rust="3a1d00")


def lin(hexs, mul=1.0):
    hexs = PAL.get(hexs, hexs)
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
    b.inputs["Base Color"].default_value = lin(col)
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = rough
    if glow:
        b.inputs["Emission Color"].default_value = lin(glow)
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
    """Kachelbarer Nebel: tiefes Indigo mit Magenta-, Blau- und Goldschleiern."""
    def build(nt, color_in):
        vec, w, _ = _tile_coords(nt, 0.26, 0.26)
        K = lambda h, m=1.0: lin(h, m)
        base = _ramp(nt, _noise(nt, vec, w, 1.0, 5, 0.55, 0.7), [
            (0.34, K("05030f", 1.0)), (0.50, K("1a0f4d", 0.8)), (0.62, K("3b1a8c", 0.8)), (0.76, K("7a1fb8", 0.8)), (0.92, K("ff3dbb", 0.6))])
        blue = _ramp(nt, _noise(nt, vec, w, 1.3, 5, 0.6, 1.1, 11.0), [(0.56, (0, 0, 0, 1)), (0.86, K("1f6bff", 0.5))])
        gold = _ramp(nt, _noise(nt, vec, w, 0.7, 3, 0.5, 0.4, 37.0), [(0.60, (0, 0, 0, 1)), (0.90, K("ffb300", 0.32))])
        dust = _ramp(nt, _noise(nt, vec, w, 1.9, 7, 0.66, 1.6, 23.0), [(0.34, (0.2, 0.2, 0.2, 1)), (0.6, (1, 1, 1, 1))])
        col = _mix(nt, "ADD", 1.0, base, blue)
        col = _mix(nt, "ADD", 1.0, col, gold)
        col = _mix(nt, "MULTIPLY", 1.0, col, dust)
        nt.links.new(col, color_in)
    _render_plane(os.path.join(ROOT, "textures", "nebula.png"), 1024, 1024, build)


def planet():
    def build(nt, color_in):
        vec, w, sep = _tile_coords(nt, 0.05, 0.0)
        s2 = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(vec, s2.inputs[0])

        def coords(u_mul, lat_mul):
            c = nt.nodes.new("ShaderNodeCombineXYZ")
            nt.links.new(_math(nt, "MULTIPLY", s2.outputs[0], u_mul), c.inputs[0])
            nt.links.new(_math(nt, "MULTIPLY", s2.outputs[1], u_mul), c.inputs[1])
            nt.links.new(_math(nt, "MULTIPLY", sep.outputs[1], lat_mul), c.inputs[2])
            return c.outputs[0]

        K = lambda h, m=1.0: lin(h, m)
        bands = _noise(nt, coords(1.0, 3.2), w, 1.6, 6, 0.55, 0.5, 5.0)
        col = _ramp(nt, bands, [(0.28, K("2a0f5c")), (0.40, K("8a2be2")), (0.50, K("ff4fa3")), (0.58, K("ffb347")),
                                (0.66, K("fff1c1", 0.8)), (0.74, K("ff7a1a", 0.8)), (0.86, K("5a1a8c"))])
        storms = _ramp(nt, _noise(nt, coords(5.0, 4.0), w, 3.0, 8, 0.65, 1.4, 19.0), [(0.3, (0.6, 0.6, 0.6, 1)), (0.7, (1.15, 1.15, 1.15, 1))])
        nt.links.new(_mix(nt, "MULTIPLY", 1.0, col, storms), color_in)
    _render_plane(os.path.join(ROOT, "textures", "planet.png"), 1024, 512, build)


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    os.makedirs(os.path.join(ROOT, "models"), exist_ok=True)
    os.makedirs(os.path.join(ROOT, "textures"), exist_ok=True)
    if "--textures-only" not in sys.argv:
        for f in (player, drone):
            f()
        insects.build_all(ROOT)
    if "--models-only" not in sys.argv:
        nebula()
        planet()


main()
