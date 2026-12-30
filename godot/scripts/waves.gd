class_name Waves
extends RefCounted
## Wellenaufbau: Aufstellung, Einfluggruppen und Einflugbahnen.

class Group:
	var list: Array
	var path: int
	var mirror: bool
	var next_t: float
	var idx := 0
	func _init(p_list: Array, p_path: int, p_mirror: bool, p_at: float) -> void:
		list = p_list
		path = p_path
		mirror = p_mirror
		next_t = p_at

# normalisierte Kontrollpunkte (x, y abwechselnd); werden für rechts gespiegelt
const ENTRY_PATHS := [
	[-0.08, 0.22, 0.25, 0.42, 0.52, 0.6, 0.42, 0.76, 0.26, 0.62, 0.32, 0.44],
	[0.42, -0.05, 0.4, 0.26, 0.16, 0.52, 0.24, 0.7, 0.46, 0.56, 0.4, 0.38],
	[-0.08, 0.72, 0.28, 0.62, 0.5, 0.42, 0.32, 0.26],
	[0.18, -0.05, 0.2, 0.38, 0.48, 0.64, 0.78, 0.44, 0.62, 0.3],
	[-0.08, 0.5, 0.3, 0.5, 0.6, 0.35, 0.45, 0.15, 0.3, 0.3],
]


static func entry_path(idx: int, mirror: bool, end: Vector2) -> PackedVector2Array:
	var c: Array = ENTRY_PATHS[idx]
	var pts: Array[Vector2] = []
	for i in range(0, c.size(), 2):
		pts.append(Vector2((1.0 - c[i] if mirror else c[i]) * C.W, c[i + 1] * C.H))
	pts.append(end)
	return _catmull(pts)


static func _cr(a: float, b: float, c: float, d: float, t: float) -> float:
	return 0.5 * (2.0 * b + (-a + c) * t + (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t + (-a + 3.0 * b - 3.0 * c + d) * t * t * t)


static func _catmull(points: Array[Vector2], step := 6.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var p: Array[Vector2] = [points[0]]
	p.append_array(points)
	p.append(points[points.size() - 1])
	for i in range(1, p.size() - 2):
		var n := maxi(2, ceili(p[i + 1].distance_to(p[i]) / step))
		for j in n:
			var t := j / float(n)
			out.append(Vector2(_cr(p[i - 1].x, p[i].x, p[i + 1].x, p[i + 2].x, t), _cr(p[i - 1].y, p[i].y, p[i + 1].y, p[i + 2].y, t)))
	out.append(points[points.size() - 1])
	return out


static func _row(cols: int, weights: Array) -> Array:
	var r: Array = []
	for c in cols:
		r.append(C.weighted_pick(weights))
	return r


static func _roster(n: int) -> Array:
	var cols := 8 if n < 4 else 10
	# Reihe 0: Hornissen (Mitte) + Mantis (Flanken), später Käfer aussen
	var r0: Array = []
	r0.resize(cols)
	r0.fill(-1)
	var mid := cols / 2
	for c in range(mid - 2, mid + 2):
		r0[c] = C.ET.COMMANDER
	if n >= 5:
		r0[mid - 3] = C.ET.WARDEN
		r0[mid + 2] = C.ET.WARDEN
	if n >= 14:
		r0[mid - 4] = C.ET.GUARD
		r0[mid + 3] = C.ET.GUARD
	var rows: Array = [r0]
	rows.append(_row(cols, [[C.ET.DART, 5.0], [C.ET.LANCER, (2.0 + minf(1.5, n * 0.04)) if n >= 9 else 0.0], [C.ET.GUARD, 1.4 if n >= 4 else 0.0]]))
	if n >= 2:
		rows.append(_row(cols, [[C.ET.WEAVER, 5.0], [C.ET.DART, 1.5], [C.ET.GUARD, 1.0 if n >= 6 else 0.0]]))
	rows.append(_row(cols, [[C.ET.MITE, 5.0], [C.ET.BOMBER, 1.6 if n >= 7 else 0.0]]))
	rows.append(_row(cols, [[C.ET.MITE, 5.0], [C.ET.DART, 1.5 if n >= 25 else 0.0], [C.ET.BOMBER, 1.0 if n >= 35 else 0.0]]))
	# symmetrisch machen (sieht besser aus)
	for r: Array in rows:
		for c in cols / 2:
			r[cols - 1 - c] = r[c]
	return rows


static func build(g: Game, n: int) -> Array:
	var rows := _roster(n)
	var cols: int = rows[0].size()
	g.formation.reset(cols)
	var groups: Array = []
	var at := 0.6
	for ri in rows.size():
		# Gruppen: jeweils linke/rechte Hälfte einer Reihe
		var l: Array = []
		var r: Array = []
		for c in cols:
			var t: int = rows[ri][c]
			if t < 0:
				continue
			var e := Enemy.new(g, t, c, ri)
			# dickere Panzer in den späteren Zonen
			if e.hp >= 2:
				e.hp += (n - 1) / 20
			elif n > 40:
				e.hp += 1
			if randf() < g.d.elite:
				e.make_elite()
			if c < cols / 2:
				l.append(e)
			else:
				r.append(e)
		var path := (n + ri) % ENTRY_PATHS.size()
		var together := n >= 4 or ri % 2 == 0
		groups.append(Group.new(l, path, false, at))
		groups.append(Group.new(r, path, true, at if together else at + g.d.group_gap * 0.5))
		at += g.d.group_gap
	return groups
