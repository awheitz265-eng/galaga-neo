class_name World
extends Node3D
## 3D-Darstellung: Kamera, Licht, Modelle, Geschosse und Effekte.
## Liest den Zustand aus «Game» und verändert ihn nie.

const S := 0.05            # Welt-Einheiten je Spielfeld-Pixel
const TILT := 0.24         # Kameraneigung in Radiant (rund 14°)
const FOV := 32.0
const CAP := 1500          # Leuchtpunkte je Bild
const GLOW := 2.2          # Helligkeit der Leuchtflächen (über 1 = Bloom)
const BOTTOM := 870.0      # bis hierhin reichen Strahlen (etwas unter den Feldrand)

class EnemyView:
	var node: MeshInstance3D
	var type: int
	var prev_h := 0.0
	var roll := 0.0
	var used := true

class Part:
	var p: Vector3
	var v: Vector3
	var life: float
	var max_life: float
	var size: float
	var col: Color
	var kind: int          # 0 Glutwolke, 1 Funke, 2 Blitz

class Shard:
	var node: MeshInstance3D
	var v: Vector3
	var axis: Vector3
	var spin: float
	var life := 0.0

class RingFx:
	var node: MeshInstance3D
	var mat: ShaderMaterial
	var life := 0.0
	var max_life := 1.0

class LightFx:
	var node: OmniLight3D
	var life := 0.0
	var max_life := 1.0
	var energy := 1.0

var cam: Camera3D
var _cam_pos := Vector3.ZERO
var _backdrop: MeshInstance3D
var _bd_mat: ShaderMaterial
var _star_mat: ShaderMaterial
var _scroll := 0.0
var _t := 0.0

var _meshes := {}
var _enemy_mesh: Array[Mesh] = []
var _flash_mat: ShaderMaterial
var _bug_mat: ShaderMaterial
var _wing_mat: ShaderMaterial
var _queen_bug: ShaderMaterial
var _queen_wing: ShaderMaterial
var _queen_level := 0
var _fill: DirectionalLight3D
var _atmo: ShaderMaterial
var _planet_mat: ShaderMaterial
var _zone := -1
var _zone_hue := 0.0
var _zone_planet := 0.0
var _zone_fill := Color.WHITE
var _zone_atmo := Color.WHITE
var _views := {}           # Enemy -> EnemyView
var _pool: Array = []      # je Gegnertyp freie MeshInstance3D
var _show: Array[MeshInstance3D] = []

var _mm: MultiMesh
var _n := 0
var _parts: Array[Part] = []
var _shards: Array[Shard] = []
var _shard_i := 0
var _rings: Array[RingFx] = []
var _ring_i := 0
var _lights: Array[LightFx] = []
var _light_i := 0

var _player: MeshInstance3D
var _flames: Array[MeshInstance3D] = []
var _shield: MeshInstance3D
var _drones: Array[MeshInstance3D] = []
var _boss: MeshInstance3D
var _boss_shield: MeshInstance3D
var _boss_light: OmniLight3D
var _turrets: Array[MeshInstance3D] = []
var _boss_px := 0.0
var _boss_roll := 0.0
var _hz := {}              # Hazard -> MeshInstance3D
var _mines := {}           # EBullet -> MeshInstance3D
var _ups := {}             # PowerUp -> Node3D
var _mine_pool: Array[MeshInstance3D] = []
var _font: Font
var _planet: Node3D
var _rocks: Array = []     # Einträge: [node, achse, drehtempo, flugtempo]

# Farben in linearem Farbraum (Shader rechnen linear)
var _lin := {}


static func pos(x: float, y: float, h := 0.0) -> Vector3:
	return Vector3((x - C.W * 0.5) * S, h, (y - C.H * 0.5) * S)


func _lc(c: Color) -> Color:
	if not _lin.has(c):
		_lin[c] = c.srgb_to_linear()
	return _lin[c]


func _ready() -> void:
	_font = load("res://fonts/nunito_sans_black.ttf")
	_build_scene()
	_load_models()
	_build_backdrop()
	_build_fx()
	_build_actors()

# --- Aufbau ------------------------------------------------------------------

func _build_scene() -> void:
	cam = Camera3D.new()
	cam.fov = FOV
	cam.near = 1.0
	cam.far = 700.0
	add_child(cam)
	cam.make_current()

	# Kleiner Himmel nur für Umgebungslicht und Spiegelungen auf den Metallrümpfen.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.3, 0.3, 0.85)
	sky_mat.sky_horizon_color = Color(1.0, 0.82, 0.95)
	sky_mat.ground_horizon_color = Color(1.0, 0.55, 0.3)
	sky_mat.ground_bottom_color = Color(0.1, 0.02, 0.16)
	sky_mat.sky_energy_multiplier = 1.5
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = C.DEEP
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.8
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.04
	env.glow_strength = 1.05
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-56.0, 38.0, 0.0)
	key.light_color = Color(1.0, 0.96, 0.9)
	key.light_energy = 1.5
	add_child(key)
	_fill = DirectionalLight3D.new()
	_fill.rotation_degrees = Vector3(-28.0, -135.0, 0.0)
	_fill.light_energy = 0.75
	add_child(_fill)
	# Streiflicht von hinten: lässt die Kanten der Chitinpanzer aufblitzen
	var back := DirectionalLight3D.new()
	back.rotation_degrees = Vector3(-18.0, 170.0, 0.0)
	back.light_color = Color(1.0, 0.9, 1.0)
	back.light_energy = 0.6
	add_child(back)


func _load_models() -> void:
	var palette: Texture2D = load("res://textures/palette.png")
	_bug_mat = _shader_mat("bug")
	_bug_mat.set_shader_parameter("palette", palette)
	_wing_mat = _shader_mat("wing")
	_wing_mat.set_shader_parameter("palette", palette)
	_queen_bug = _bug_mat.duplicate()
	_queen_wing = _wing_mat.duplicate()
	_queen_wing.set_shader_parameter("amp", 0.26)
	_queen_wing.set_shader_parameter("lift", 0.1)
	var names := ["player", "drone", "queen", "guardwasp", "pod", "comb0", "comb1", "comb2", "cell0", "cell1", "cell2", "cell3"]
	for et: Dictionary in C.ETYPES:
		names.append(et.key)
	for n: String in names:
		var scene: PackedScene = load("res://models/%s.glb" % n)
		var root := scene.instantiate()
		var mesh: Mesh = (root.get_child(0) as MeshInstance3D).mesh
		root.free()
		for i in mesh.get_surface_count():
			var m := mesh.surface_get_material(i) as StandardMaterial3D
			if m == null:
				continue
			# Insekten: Körper und Flügel teilen sich je ein Shader-Material
			if m.resource_name == "bug":
				mesh.surface_set_material(i, _queen_bug if n == "queen" else _bug_mat)
			elif m.resource_name == "wing":
				mesh.surface_set_material(i, _queen_wing if n == "queen" else _wing_mat)
			elif m.emission_enabled and m.resource_name != "glass":
				m.emission_energy_multiplier = GLOW
			elif m.resource_name.begins_with("hull"):
				m.rim_enabled = true
				m.rim = 0.35
				m.rim_tint = 0.6
		_meshes[n] = mesh
	for et: Dictionary in C.ETYPES:
		_enemy_mesh.append(_meshes[et.key])
		_pool.append([])
	_flash_mat = _shader_mat("hit")


func _shader_mat(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % file)
	return m


func _mesh_node(mesh: Mesh, parent: Node = self) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n


func _build_backdrop() -> void:
	var q := QuadMesh.new()
	_bd_mat = _shader_mat("backdrop")
	_bd_mat.set_shader_parameter("tex", load("res://textures/nebula.png"))
	_backdrop = _mesh_node(q, cam)
	_backdrop.material_override = _bd_mat

	# Sternenstaub in mehreren Tiefen unter der Spielebene
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = PlaneMesh.new()
	(mm.mesh as PlaneMesh).size = Vector2.ONE
	mm.instance_count = 520
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var tints := [Color.WHITE, Color.WHITE, C.GOLD, C.PLASMA, C.SKYBLUE, C.VENOM, C.VIOLET]
	for i in mm.instance_count:
		var depth := rng.randf()
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(rng.randf_range(-70.0, 70.0), -8.0 - depth * 90.0, 0.0)))
		var c: Color = tints[rng.randi() % tints.size()]
		mm.set_instance_color(i, _lc(c) * rng.randf_range(0.5, 1.0))
		mm.set_instance_custom_data(i, Color(1.0 - depth * 0.75, rng.randf(), rng.randf_range(0.22, 0.6), rng.randf_range(-80.0, 80.0)))
	_star_mat = _shader_mat("stars")
	_star_mat.set_shader_parameter("range", 80.0)
	var stars := MultiMeshInstance3D.new()
	stars.multimesh = mm
	stars.material_override = _star_mat
	stars.custom_aabb = AABB(Vector3(-100, -120, -100), Vector3(200, 140, 200))
	add_child(stars)

	# Gasplanet mit Atmosphärenschein
	_planet = Node3D.new()
	add_child(_planet)
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	_planet_mat = _shader_mat("planet")
	_planet_mat.set_shader_parameter("tex", load("res://textures/planet.png"))
	var body := _mesh_node(sphere, _planet)
	body.material_override = _planet_mat
	body.rotation_degrees = Vector3(18.0, 0.0, 24.0)
	var atmo := _mesh_node(sphere, _planet)
	atmo.scale = Vector3.ONE * 1.07
	_atmo = _shader_mat("atmosphere")
	atmo.material_override = _atmo
	_planet.scale = Vector3.ONE * 12.0
	_planet.position = Vector3(-21.0, -110.0, -40.0)

	# Wabenbruchstücke treiben zwischen Planet und Spielebene
	for i in 9:
		var node := _mesh_node(_meshes["comb%d" % (i % 3)])
		var depth := rng.randf_range(12.0, 55.0)
		node.position = Vector3(rng.randf_range(-34.0, 34.0), -depth, rng.randf_range(-60.0, 60.0))
		node.scale = Vector3.ONE * rng.randf_range(0.8, 2.2)
		var axis := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
		_rocks.append([node, axis, rng.randf_range(0.1, 0.5), 1.6 - depth * 0.02])


func _build_fx() -> void:
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = PlaneMesh.new()
	(_mm.mesh as PlaneMesh).size = Vector2.ONE
	_mm.instance_count = CAP
	_mm.visible_instance_count = 0
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = _mm
	inst.material_override = _shader_mat("fx")
	inst.custom_aabb = AABB(Vector3(-60, -20, -60), Vector3(120, 60, 120))
	add_child(inst)

	var plane := PlaneMesh.new()
	plane.size = Vector2(2.0, 2.0)
	for i in 14:
		var r := RingFx.new()
		r.mat = _shader_mat("ring")
		r.node = _mesh_node(plane)
		r.node.material_override = r.mat
		r.node.visible = false
		_rings.append(r)
	for i in 5:
		var l := LightFx.new()
		l.node = OmniLight3D.new()
		l.node.visible = false
		l.node.shadow_enabled = false
		add_child(l.node)
		_lights.append(l)

	var prism := PrismMesh.new()
	prism.size = Vector3(0.34, 0.3, 0.1)
	# Panzersplitter in drei schillernden Farben
	var shard_mats: Array[StandardMaterial3D] = []
	for c: Color in [C.GOLD, C.VENOM, C.PLASMA]:
		var sm := StandardMaterial3D.new()
		sm.albedo_color = c
		sm.metallic = 0.85
		sm.roughness = 0.25
		sm.emission_enabled = true
		sm.emission = c
		sm.emission_energy_multiplier = 0.5
		shard_mats.append(sm)
	for i in 42:
		var sh := Shard.new()
		sh.node = _mesh_node(prism)
		sh.node.material_override = shard_mats[i % 3]
		sh.node.visible = false
		_shards.append(sh)


func _build_actors() -> void:
	_player = _mesh_node(_meshes.player)
	var fq := PlaneMesh.new()
	fq.size = Vector2(1.0, 1.0)
	fq.center_offset = Vector3(0.0, 0.0, 0.5)
	for sx: float in [-3.1, 3.1]:
		var f := _mesh_node(fq, _player)
		f.material_override = _shader_mat("flame")
		f.position = Vector3(sx * S, 0.03, 18.6 * S)
		_flames.append(f)
	var sph := SphereMesh.new()
	sph.radius = 27.0 * S
	sph.height = 54.0 * S
	_shield = _mesh_node(sph, _player)
	_shield.material_override = _shader_mat("shield")
	_shield.scale = Vector3(1.0, 0.6, 1.0)
	for i in 2:
		var d := _mesh_node(_meshes.drone)
		d.visible = false
		_drones.append(d)

	_boss = _mesh_node(_meshes.queen)
	_boss.visible = false
	for i in 2:
		var tu := _mesh_node(_meshes.guardwasp)
		tu.visible = false
		_turrets.append(tu)
	var bs := SphereMesh.new()
	bs.radius = 34.0 * S
	bs.height = 68.0 * S
	_boss_shield = _mesh_node(bs)
	_boss_shield.material_override = _shader_mat("shield")
	(_boss_shield.material_override as ShaderMaterial).set_shader_parameter("tint", C.SKYBLUE)
	_boss_shield.scale = Vector3(1.0, 0.55, 1.0)
	_boss_shield.visible = false
	_boss_light = OmniLight3D.new()
	_boss_light.omni_range = 9.0
	_boss_light.visible = false
	add_child(_boss_light)

	# Galerie der Gegnertypen für den Titelbildschirm
	for i in C.ETYPES.size():
		var n := _mesh_node(_enemy_mesh[i])
		n.position = pos(74.0 + (i % 2) * 262.0, 292.0 + (i / 2) * 56.0)
		n.visible = false
		_show.append(n)

# --- Kamera ------------------------------------------------------------------

## Richtet die Kamera so aus, dass das Spielfeld genau in «rect» (Pixel) liegt.
func fit(vp: Vector2, rect: Rect2) -> void:
	var basis := Basis(Vector3.RIGHT, -PI / 2 + TILT)
	var fwd := -basis.z
	var inv := basis.inverse()
	var f := vp.y * 0.5 / tan(deg_to_rad(FOV) * 0.5)
	var corners := [pos(0, 0), pos(C.W, 0), pos(0, C.H), pos(C.W, C.H)]
	var target := Vector3.ZERO
	var dist := 80.0
	for i in 40:
		var eye := target - fwd * dist
		var mn := Vector2(INF, INF)
		var mx := Vector2(-INF, -INF)
		for c: Vector3 in corners:
			var l := inv * (c - eye)
			var sp := Vector2(vp.x * 0.5 - l.x / l.z * f, vp.y * 0.5 + l.y / l.z * f)
			mn = mn.min(sp)
			mx = mx.max(sp)
		var size := mx - mn
		dist /= minf(rect.size.x / size.x, rect.size.y / size.y)
		var off := (mn + mx) * 0.5 - rect.get_center()
		var ppu := f / dist
		target.x += off.x / ppu
		target.z += off.y / ppu
	_cam_pos = target - fwd * dist
	cam.transform = Transform3D(basis, _cam_pos)
	var far := 560.0
	var h := 2.0 * far * tan(deg_to_rad(FOV) * 0.5) * 1.06
	_backdrop.position = Vector3(0.0, 0.0, -far)
	_backdrop.scale = Vector3(h * vp.x / vp.y, h, 1.0)
	_bd_mat.set_shader_parameter("aspect", vp.x / vp.y)


## Bildschirmposition (Pixel) eines Punktes auf dem Spielfeld.
func to_screen(x: float, y: float, h := 0.0) -> Vector2:
	return cam.unproject_position(pos(x, y, h))

# --- Effekte (von der Spiellogik ausgelöst) ----------------------------------

func _add_part(p: Vector3, v: Vector3, life: float, size: float, col: Color, kind: int) -> void:
	if _parts.size() >= 700:
		return
	var q := Part.new()
	q.p = p
	q.v = v
	q.life = life
	q.max_life = life
	q.size = size
	q.col = _lc(col)
	q.kind = kind
	_parts.append(q)


static func _rand_dir() -> Vector3:
	var a := randf() * TAU
	var up := randf_range(-0.35, 0.9)
	var k := sqrt(1.0 - up * up)
	return Vector3(cos(a) * k, up, sin(a) * k)


func explode(x: float, y: float, col: Color, big: bool) -> void:
	var p := pos(x, y, 0.2)
	_add_part(p, Vector3.ZERO, 0.22 if big else 0.14, 64.0 if big else 30.0, col.lerp(C.WHITE, 0.5), 2)
	for i in (26 if big else 12):
		var hot := col if randf() < 0.6 else (C.GOLD if randf() < 0.5 else Color(col.g, col.b, col.r))
		_add_part(p, _rand_dir() * randf_range(40.0, 330.0 if big else 200.0) * S, randf_range(0.4, 1.1 if big else 0.75),
				randf_range(9.0, 26.0 if big else 15.0), hot, 0)
	for i in (20 if big else 8):
		_add_part(p, _rand_dir() * randf_range(180.0, 560.0 if big else 400.0) * S, randf_range(0.25, 0.7), 2.4, C.WHITE if randf() < 0.3 else col, 1)
	ring(x, y, col, 150.0 if big else 62.0, 0.55 if big else 0.36)
	if big:
		ring(x, y, C.WHITE, 90.0, 0.3)
	for i in (7 if big else 3):
		var sh := _shards[_shard_i]
		_shard_i = (_shard_i + 1) % _shards.size()
		sh.node.position = p
		sh.node.scale = Vector3.ONE * randf_range(0.7, 1.9 if big else 1.2)
		sh.node.visible = true
		sh.v = _rand_dir() * randf_range(60.0, 260.0) * S
		sh.axis = _rand_dir()
		sh.spin = randf_range(4.0, 14.0)
		sh.life = randf_range(0.6, 1.3)
	var l := _lights[_light_i]
	_light_i = (_light_i + 1) % _lights.size()
	l.node.position = p + Vector3(0.0, 1.6, 0.0)
	l.node.light_color = col.lerp(C.WHITE, 0.3)
	l.node.omni_range = 14.0 if big else 7.0
	l.energy = 7.0 if big else 3.5
	l.max_life = 0.45 if big else 0.28
	l.life = l.max_life
	l.node.visible = true


func spark(x: float, y: float, col: Color, n: int) -> void:
	var p := pos(x, y, 0.25)
	for i in n:
		_add_part(p, _rand_dir() * randf_range(70.0, 320.0) * S, randf_range(0.18, 0.45), 2.0, col, 1)


func ring(x: float, y: float, col: Color, r: float, life: float) -> void:
	var q := _rings[_ring_i]
	_ring_i = (_ring_i + 1) % _rings.size()
	q.node.position = pos(x, y, 0.1)
	q.node.scale = Vector3(r * S, 1.0, r * S)
	q.node.visible = true
	q.mat.set_shader_parameter("tint", col)
	q.mat.set_shader_parameter("progress", 0.0)
	q.life = life
	q.max_life = life


func reset_fx() -> void:
	_parts.clear()
	for sh: Shard in _shards:
		sh.life = 0.0
		sh.node.visible = false
	for r: RingFx in _rings:
		r.life = 0.0
		r.node.visible = false

# --- Leuchtpunkte ------------------------------------------------------------

func _fx(p: Vector3, sx: float, sz: float, rot: float, col: Color, a: float, core := 0.0, shape := 0.0) -> void:
	if _n >= CAP or a <= 0.0:
		return
	var b := Basis(Vector3.UP, rot)
	b.x *= sx
	b.z *= sz
	_mm.set_instance_transform(_n, Transform3D(b, p))
	_mm.set_instance_color(_n, Color(col.r, col.g, col.b, a))
	_mm.set_instance_custom_data(_n, Color(core, shape, 0.0, 0.0))
	_n += 1


## Runder Leuchtpunkt in Spielfeld-Koordinaten; r in Pixeln.
func _dot(x: float, y: float, r: float, col: Color, a := 1.0, core := 0.0, h := 0.0) -> void:
	var d := r * 2.5 * S
	_fx(pos(x, y, h), d, d, 0.0, _lc(col), a, core)

# --- Abgleich mit dem Spielzustand -------------------------------------------

## dt = 0, solange das Spiel pausiert ist.
func sync(g: Game, dt: float) -> void:
	_t += dt
	_n = 0
	var title := g.state == C.GS.TITLE
	_scroll += dt * (1.0 + g.warp * 9.0)
	_bd_mat.set_shader_parameter("scroll", _scroll * 0.012)
	_star_mat.set_shader_parameter("scroll", _scroll * 9.0)
	_star_mat.set_shader_parameter("warp", g.warp)
	_backdrop_objects(dt * (1.0 + g.warp * 9.0))
	_sync_zone(0 if title else C.zone_of(g.wave), dt)

	var sh := g.shake * 0.5 * S
	cam.position = _cam_pos + (Vector3(randf_range(-sh, sh), 0.0, randf_range(-sh, sh)) if g.shake > 0.0 and dt > 0.0 else Vector3.ZERO)

	for i in _show.size():
		var n := _show[i]
		n.visible = title
		if title:
			n.basis = (Basis(Vector3.UP, PI + sin(_t * 0.9 + i * 1.7) * 0.5) * Basis(Vector3.BACK, sin(_t * 1.3 + i) * 0.35) \
					* Basis(Vector3.RIGHT, 0.25)).scaled(Vector3.ONE * 1.35)

	_sync_enemies(g, dt, not title)
	_sync_boss(g, dt, not title)
	_sync_player(g, dt, not title)
	_sync_bullets(g, not title)
	_sync_powerups(g, not title)
	_sync_hazards(g, not title)
	_update_fx(dt)
	_mm.visible_instance_count = _n


## Jede Zone (zehn Level) hat eigene Nebel-, Planeten- und Lichtfarben; der Wechsel blendet weich über.
func _sync_zone(zone: int, dt: float) -> void:
	var z: Dictionary = C.ZONES[zone]
	var first := _zone < 0
	if zone == _zone and is_equal_approx(_zone_hue, z.hue):
		return
	_zone = zone
	var k := 1.0 if first else minf(1.0, dt * 0.9)
	_zone_hue = z.hue if first or absf(_zone_hue - z.hue) < 0.002 else lerpf(_zone_hue, z.hue, k)
	_zone_planet = z.planet if _zone_hue == z.hue else lerpf(_zone_planet, z.planet, k)
	_zone_fill = _zone_fill.lerp(z.fill, k)
	_zone_atmo = _zone_atmo.lerp(z.atmo, k)
	_bd_mat.set_shader_parameter("hue", _zone_hue)
	_planet_mat.set_shader_parameter("hue", _zone_planet)
	_atmo.set_shader_parameter("tint", _zone_atmo)
	_fill.light_color = _zone_fill


func _backdrop_objects(dt: float) -> void:
	_planet.position.z += dt * 0.35
	_planet.rotate_y(dt * 0.01)
	if _planet.position.z > 130.0:
		_planet.position = Vector3(randf_range(18.0, 30.0) * (1.0 if randf() < 0.5 else -1.0), -110.0, -150.0)
		_planet.scale = Vector3.ONE * randf_range(9.0, 15.0)
	for r: Array in _rocks:
		var node: MeshInstance3D = r[0]
		node.rotate(r[1], r[2] * dt)
		node.position.z += r[3] * dt
		if node.position.z > 75.0:
			node.position.z = -75.0
			node.position.x = randf_range(-34.0, 34.0)


func _sync_enemies(g: Game, dt: float, show: bool) -> void:
	for v: EnemyView in _views.values():
		v.used = false
	if show:
		for e: Enemy in g.enemies:
			if e.dead:
				continue
			var v: EnemyView = _views.get(e)
			if v == null:
				v = EnemyView.new()
				v.type = e.type
				var free_nodes: Array = _pool[e.type]
				v.node = free_nodes.pop_back() if not free_nodes.is_empty() else _mesh_node(_enemy_mesh[e.type])
				v.node.visible = true
				v.prev_h = e.heading
				_views[e] = v
			v.used = true
			if dt > 0.0:
				var turn := wrapf(e.heading - v.prev_h, -PI, PI) / dt
				v.prev_h = e.heading
				v.roll = lerpf(v.roll, clampf(turn * 0.22, -1.0, 1.0), minf(1.0, dt * 7.0))
			var bob := sin(e.anim * 3.0) * 0.12 if e.state == C.ES.FORM else 0.0
			var sc := 1.14 if e.elite else 1.0
			v.node.transform = Transform3D(
					(Basis(Vector3.UP, -e.heading - PI / 2) * Basis(Vector3.BACK, v.roll + bob * 0.6)).scaled(Vector3.ONE * sc),
					pos(e.x, e.y, bob))
			v.node.material_overlay = _flash_mat if e.flash > 0.0 else null
			if e.elite:
				_dot(e.x, e.y, e.r * 1.8, C.VIOLET, 0.42 + 0.16 * sin(e.anim * 6.0), 0.0, -0.4)
			if not e.loot.is_empty():
				_dot(e.x, e.y, e.r * 2.6, C.GOLD, 0.7 + 0.4 * sin(e.anim * 10.0), 0.0, -0.4)
			if dt > 0.0 and (e.state == C.ES.DIVE or e.state == C.ES.ESCORT) and randf() < dt * 46.0:
				# Leuchtspur im Sturzflug
				_add_part(pos(e.x - cos(e.heading) * e.r, e.y - sin(e.heading) * e.r, 0.05), Vector3.ZERO, 0.3, 3.2, C.ETYPES[e.type].col, 0)
	for e: Enemy in _views.keys():
		var v: EnemyView = _views[e]
		if not v.used:
			v.node.visible = false
			v.node.material_overlay = null
			_pool[v.type].append(v.node)
			_views.erase(e)


func _sync_boss(g: Game, dt: float, show: bool) -> void:
	var b := g.boss
	var on := show and b != null and not b.dead
	_boss.visible = on
	_boss_light.visible = on
	if not on:
		_boss_shield.visible = false
		for tu: MeshInstance3D in _turrets:
			tu.visible = false
		return
	var jx := randf_range(-3.0, 3.0) if b.dying > 0.0 and dt > 0.0 else 0.0
	if dt > 0.0:
		_boss_roll = lerpf(_boss_roll, clampf((b.x - _boss_px) / dt * 0.0022, -0.3, 0.3), minf(1.0, dt * 4.0))
		_boss_px = b.x
	if b.level != _queen_level:
		_queen_level = b.level
		var hue: float = C.BOSSES[clampi(b.level - 1, 0, C.BOSSES.size() - 1)].hue
		_queen_bug.set_shader_parameter("hue", hue)
		_queen_wing.set_shader_parameter("hue", hue)
	var basis := Basis(Vector3.BACK, -_boss_roll)
	var origin := pos(b.x + jx, b.y, -0.2)
	# Die Königin blickt zum Spieler (Modellkopf zeigt nach -Z, daher halbe Drehung)
	_boss.transform = Transform3D(basis * Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, -0.12), origin)
	_boss.material_overlay = _flash_mat if b.flash > 0.0 else null
	for i in 2:
		var tu: Boss.Turret = b.turrets[i]
		var node := _turrets[i]
		node.visible = tu.hp > 0.0
		if tu.hp > 0.0:
			var tx := b.x + tu.dx
			var ty := b.y + tu.dy
			var rot := atan2(g.player.y - ty, g.player.x - tx) + PI / 2
			node.transform = Transform3D(Basis(Vector3.UP, -rot) * Basis(Vector3.BACK, sin(b.t * 2.0 + i * 2.0) * 0.2),
					origin + basis * Vector3(tu.dx * S, 1.0 + 0.12 * sin(b.t * 3.0 + i), tu.dy * S))
			node.material_overlay = _flash_mat if tu.flash > 0.0 else null
	var shielded := b.turrets_alive() > 0
	var col := C.SKYBLUE if shielded else C.PLASMA
	var r := (22.0 if shielded else 28.0) * (0.7 + 0.3 * sin(b.t * 6.0)) + (8.0 if b.flash > 0.0 else 0.0)
	_dot(b.x + jx, b.y + 4.0, r * 0.85, col, 0.9, 0.25, 1.3)
	_boss_light.position = pos(b.x, b.y + 4.0, 2.2)
	_boss_light.light_color = col
	_boss_light.light_energy = 2.0 + r * 0.06
	_boss_shield.visible = shielded and b.vulnerable()
	_boss_shield.position = pos(b.x + jx, b.y + 4.0, 0.9)


func _sync_player(g: Game, dt: float, show: bool) -> void:
	var p := g.player
	var on := show and p.alive
	if not on:
		_player.visible = false
		for d: MeshInstance3D in _drones:
			d.visible = false
		return
	var blink := p.inv > 0.0 and int(g.t * 18.0) % 2 == 0
	_player.visible = true
	_player.transparency = 0.7 if blink else 0.0
	_player.transform = Transform3D(Basis(Vector3.UP, -p.tilt * 0.25) * Basis(Vector3.BACK, -p.tilt * 0.95), pos(p.x, p.y))
	var boost := 1.0 + (0.7 if p.vy < -50.0 else 0.0) + (0.6 if g.od_t > 0.0 else 0.0)
	for f: MeshInstance3D in _flames:
		f.scale = Vector3(0.34, 1.0, (0.9 + 0.2 * sin(g.t * 40.0)) * boost)
		(f.material_override as ShaderMaterial).set_shader_parameter("power", 0.5 if blink else 1.0)
	_dot(p.x, p.y + 20.0, 11.0 * boost, C.JET, 0.9, 0.0, -0.1)
	_dot(p.x, p.y + 2.0, 3.4, C.WHITE, 1.0, 1.0, 0.45)   # Trefferzone sichtbar machen
	_shield.visible = p.shield
	if p.dash_t > 0.0 and dt > 0.0:
		for i in 3:
			_add_part(pos(p.x + randf_range(-10.0, 10.0), p.y + randf_range(-12.0, 14.0), 0.1), Vector3(-p.dash_dir * 3.0, 0.0, 0.0),
					0.3, 12.0, C.BOLT, 0)
	if g.od_t > 0.0:
		_dot(p.x, p.y, 30.0, C.GOLD, 0.35 + 0.15 * sin(g.t * 20.0), 0.0, -0.3)
	for i in 2:
		var d := _drones[i]
		d.visible = i < p.drones
		if d.visible:
			d.transform = Transform3D(Basis(Vector3.BACK, sin(g.t * 3.0 + i) * 0.3), pos(p.drone_x[i], p.drone_y[i], 0.1 + 0.08 * sin(g.t * 4.0 + i)))
			_dot(p.drone_x[i], p.drone_y[i] + 6.0, 5.0, C.BOLT, 0.9, 0.0, -0.1)


func _sync_bullets(g: Game, show: bool) -> void:
	if not show:
		for m: MeshInstance3D in _mines.values():
			m.visible = false
			_mine_pool.append(m)
		_mines.clear()
		return
	var bolt := _lc(C.GOLD if g.od_t > 0.0 else C.BOLT)
	for b: Game.PBullet in g.p_bullets:
		var k := 0.7 if b.small else 1.0
		_fx(pos(b.x, b.y, 0.15), 0.5 * k, 2.1 * k, -b.ang, bolt, 1.7, 1.0)
	var venom := _lc(C.VENOM)
	var plasma := _lc(C.PLASMA)
	var seen := {}
	for b: Game.EBullet in g.e_bullets:
		match b.kind:
			C.BK.MINE:
				seen[b] = true
				var m: MeshInstance3D = _mines.get(b)
				if m == null:
					m = _mine_pool.pop_back() if not _mine_pool.is_empty() else _mesh_node(_meshes.pod)
					m.visible = true
					_mines[b] = m
				var pulse := 1.0 + 0.12 * sin(g.t * (40.0 if b.fuse - b.t < 0.5 else 8.0))
				m.transform = Transform3D((Basis(Vector3.UP, g.t * 2.0) * Basis(Vector3.RIGHT, 0.5)).scaled(Vector3.ONE * pulse), pos(b.x, b.y, 0.1))
				var blink := sin(g.t * (50.0 if b.fuse - b.t < 0.5 else 10.0)) > 0.0
				_dot(b.x, b.y, 15.0, C.CRIMSON if blink else C.VIOLET, 1.0, 0.0, -0.2)
				var rr := (10.0 + sin(g.t * 12.0) * 1.5) * 2.5 * S
				_fx(pos(b.x, b.y, 0.4), rr, rr, 0.0, plasma, 1.2, 0.0, 1.0)
			C.BK.RING:
				_fx(pos(b.x, b.y, 0.15), 1.3, 1.3, 0.0, plasma, 1.6, 1.0)
			_:
				# Giftstachel: in Flugrichtung gestreckt
				_fx(pos(b.x, b.y, 0.15), 1.05, 2.0, atan2(b.vx, b.vy), venom, 1.8, 1.0)
	for b: Game.EBullet in _mines.keys():
		if not seen.has(b):
			var m: MeshInstance3D = _mines[b]
			m.visible = false
			_mine_pool.append(m)
			_mines.erase(b)


func _sync_powerups(g: Game, show: bool) -> void:
	var seen := {}
	if show:
		for u: Game.PowerUp in g.powerups:
			seen[u] = true
			var n: Node3D = _ups.get(u)
			if n == null:
				n = Node3D.new()
				add_child(n)
				_mesh_node(_meshes["cell%d" % u.type], n)
				var lab := Label3D.new()
				lab.text = C.PUPS[u.type].label
				lab.font = _font
				lab.font_size = 96
				lab.pixel_size = 0.0085
				lab.outline_size = 0
				lab.shaded = false
				lab.no_depth_test = true
				lab.modulate = Color(1.6, 1.6, 1.6)
				lab.rotation.x = -PI / 2
				lab.position = Vector3(0.0, 0.32, 0.06)
				n.add_child(lab)
				_ups[u] = n
			n.position = pos(u.x, u.y, 0.1)
			var mesh_node: MeshInstance3D = n.get_child(0)
			mesh_node.basis = Basis(Vector3.UP, sin(u.t * 1.5) * 0.5) * Basis(Vector3.RIGHT, sin(u.t * 2.4) * 0.35)
			_dot(u.x, u.y, 26.0, C.PUPS[u.type].col, 0.75 + 0.3 * sin(u.t * 6.0), 0.0, -0.3)
	for u: Game.PowerUp in _ups.keys():
		if not seen.has(u):
			(_ups[u] as Node3D).queue_free()
			_ups.erase(u)


func _beam_node(h: Hazard) -> MeshInstance3D:
	var n: MeshInstance3D = _hz.get(h)
	if n == null:
		var q := PlaneMesh.new()
		q.size = Vector2.ONE
		q.center_offset = Vector3(0.0, 0.0, 0.5)
		n = _mesh_node(q)
		n.material_override = _shader_mat("tether" if h.kind == C.HK.TETHER else "beam")
		_hz[h] = n
	return n


func _sync_hazards(g: Game, show: bool) -> void:
	var seen := {}
	if show:
		for h: Hazard in g.hazards:
			if not h.placed or h.dead:
				continue
			seen[h] = true
			var n := _beam_node(h)
			var m: ShaderMaterial = n.material_override
			match h.kind:
				C.HK.BEAM, C.HK.SWEEP:
					var sweep := h.kind == C.HK.SWEEP
					var a := h.a if sweep else PI / 2
					var length := (1100.0 if sweep else BOTTOM - h.y) * S
					var charging := h.t < h.charge
					var k := clampf(h.t / h.charge, 0.0, 1.0)
					var fade := 1.0 if sweep else clampf((h.dur - h.t) / 0.15, 0.0, 1.0)
					var width := (7.0 if charging else (62.0 if sweep else 56.0)) * S
					n.transform = Transform3D(Basis(Vector3.UP, PI / 2 - a).scaled_local(Vector3(width, 1.0, length)), pos(h.x, h.y, 0.3))
					m.set_shader_parameter("mode", 0.0 if charging else 1.0)
					m.set_shader_parameter("tint", C.GOLD if charging else (C.HONEY if sweep else C.CRIMSON))
					m.set_shader_parameter("len", length)
					m.set_shader_parameter("charge", k)
					m.set_shader_parameter("fade", fade)
					if charging:
						_dot(h.x, h.y, 6.0 + k * 14.0, C.GOLD, 1.2, 0.6, 0.5)
					else:
						_dot(h.x, h.y, 34.0 if sweep else 26.0, C.HONEY if sweep else C.CRIMSON, 1.5 * fade, 1.0, 0.5)
				C.HK.TETHER:
					var length := BOTTOM - h.y
					var half := 10.0 + length * 0.17
					n.transform = Transform3D(Basis().scaled(Vector3(half * 2.0 * S, 1.0, length * S)), pos(h.x, h.y, 0.3))
					m.set_shader_parameter("on", 1.0 if h.t > 0.45 else 0.0)
					m.set_shader_parameter("fade", clampf((h.dur - h.t) / 0.25, 0.0, 1.0) * clampf(h.t / 0.45, 0.0, 1.0))
					m.set_shader_parameter("len", length * S)
					m.set_shader_parameter("apex", 10.0 / half)
					_dot(h.x, h.y, 14.0, C.PLASMA, 1.2, 0.5, 0.5)
	for h: Hazard in _hz.keys():
		if not seen.has(h):
			(_hz[h] as Node3D).queue_free()
			_hz.erase(h)


func _update_fx(dt: float) -> void:
	var i := 0
	while i < _parts.size():
		var q := _parts[i]
		q.life -= dt
		if q.life <= 0.0:
			_parts[i] = _parts[_parts.size() - 1]
			_parts.pop_back()
			continue
		i += 1
		q.p += q.v * dt
		var k := q.life / q.max_life
		match q.kind:
			0:
				q.v *= 1.0 - minf(1.0, dt * 2.6)
				var d := q.size * (1.6 - k * 0.9) * 2.5 * S
				_fx(q.p, d, d, 0.0, q.col, k * k * 1.2, k * k * k * 0.4)
			1:
				q.v *= 1.0 - minf(1.0, dt * 1.6)
				var sp := Vector2(q.v.x, q.v.z).length()
				_fx(q.p, q.size * 2.0 * S, maxf(0.12, sp * 0.085), atan2(q.v.x, q.v.z), q.col, k * 2.0, 1.0)
			_:
				var d := q.size * (1.2 - k * 0.4) * 2.5 * S
				_fx(q.p, d, d, 0.0, q.col, k * 1.3, k * 0.7)
	for sh: Shard in _shards:
		if sh.life <= 0.0:
			continue
		sh.life -= dt
		if sh.life <= 0.0:
			sh.node.visible = false
			continue
		sh.node.position += sh.v * dt
		sh.node.rotate(sh.axis, sh.spin * dt)
		if sh.life < 0.3:
			sh.node.scale *= 1.0 - minf(1.0, dt * 6.0)
	for r: RingFx in _rings:
		if r.life <= 0.0:
			continue
		r.life -= dt
		if r.life <= 0.0:
			r.node.visible = false
		else:
			r.mat.set_shader_parameter("progress", 1.0 - r.life / r.max_life)
	for l: LightFx in _lights:
		if l.life <= 0.0:
			continue
		l.life -= dt
		l.node.visible = l.life > 0.0
		l.node.light_energy = l.energy * maxf(0.0, l.life / l.max_life)
