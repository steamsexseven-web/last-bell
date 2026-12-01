## Builds the whole school procedurally from SchoolLayout: structure (walls with real
## door/window openings, slabs, ceilings), four switch-back stairwells, furniture per room
## type, interactive doors and lockers, lighting, courtyard and exterior.
class_name SchoolBuilder
extends RefCounted

const L := preload("res://scripts/school/school_layout.gd")
const DoorScript := preload("res://scripts/interactions/door.gd")
const LockerScript := preload("res://scripts/interactions/locker.gd")

var root: Node3D
var rng := RandomNumberGenerator.new()
var hider_spawns: Array[Vector3] = []
var seeker_spawn := Vector3(32, 0.1, 6.0)
var waiting_room := Vector3(-30, 0.1, 6.0)
var doors: Array = []
var lockers: Array = []
var lights: Array = []          # [OmniLight3D, room_type, floor]
var rooms: Array = []           # dictionaries describing every room (for tasks, QA, minimap)
var _b: Batch

# ------------------------------------------------------------------ entry
func build(parent: Node3D, seed_val: int) -> Node3D:
	rng.seed = seed_val
	root = Node3D.new()
	root.name = "School"
	parent.add_child(root)
	_exterior()
	for f in L.FLOORS:
		_floor(f)
	for s in _stairwells():
		_stairwell(s)
	_roof()
	_waiting_room()
	return root

func _chunk(name: String) -> Batch:
	return Batch.new(root, name)

# ------------------------------------------------------------------ walls
## A straight wall. horiz: runs along X at z=line, else along Z at x=line.
## holes: [[from, to, bottom, top, kind]] along the wall axis (absolute coords).
## ext: 0 interior, +1/-1 exterior with the outside on the +/- normal side.
func _wall(b: Batch, horiz: bool, line: float, a: float, c: float, f: int, holes: Array, paint: Material, ext := 0) -> void:
	var y0 := f * L.FH
	holes.sort_custom(func(p, q): return p[0] < q[0])
	var pos := a
	var spans: Array = []
	for h in holes:
		if h[0] > pos:
			spans.append([pos, h[0], 0.0, L.CH])
		spans.append([h[0], h[1], 0.0, h[2]])
		spans.append([h[0], h[1], h[3], L.CH])
		pos = h[1]
	if pos < c:
		spans.append([pos, c, 0.0, L.CH])
	var t := L.EXT_T if ext != 0 else L.WT
	for s in spans:
		if s[3] - s[2] < 0.01 or s[1] - s[0] < 0.01:
			continue
		# collision: one box for the full thickness
		_wbox(b, horiz, line, s[0], s[1], y0 + s[2], y0 + s[3], -t * 0.5, t * 0.5, null, true)
		if ext == 0:
			_layered(b, horiz, line, s, y0, -t * 0.5, t * 0.5, paint)
		else:
			var inner0 := -t * 0.5 if ext > 0 else t * 0.5 - 0.1
			var inner1 := inner0 + 0.1
			_layered(b, horiz, line, s, y0, inner0, inner1, paint)
			var o0 := inner1 if ext > 0 else -t * 0.5
			var o1 := t * 0.5 if ext > 0 else inner0
			var base_top := 0.7 if f == 0 else 0.0
			if s[2] < base_top:
				_wbox(b, horiz, line, s[0], s[1], y0 + s[2], y0 + min(base_top, s[3]), o0, o1, Mats.facade_base(), false)
			if s[3] > base_top:
				_wbox(b, horiz, line, s[0], s[1], y0 + max(base_top, s[2]), y0 + s[3], o0, o1, Mats.facade(), false)
	for h in holes:
		if h[4] == "window":
			_window(b, horiz, line, h, y0, t)
		elif h[4] == "door":
			_door_trim(b, horiz, line, h, y0, t)

func _layered(b: Batch, horiz: bool, line: float, s: Array, y0: float, n0: float, n1: float, paint: Material) -> void:
	var split := 1.45
	if s[2] < split:
		_wbox(b, horiz, line, s[0], s[1], y0 + s[2], y0 + min(split, s[3]), n0, n1, paint, false)
	if s[3] > split:
		_wbox(b, horiz, line, s[0], s[1], y0 + max(split, s[2]), y0 + s[3], n0, n1, Mats.wall_upper(), false)
	if s[2] < 0.01:  # dark skirting board on both faces
		_wbox(b, horiz, line, s[0], s[1], y0, y0 + 0.1, n0 - 0.012, n1 + 0.012, Mats.wood_dark(), false)

func _wbox(b: Batch, horiz: bool, line: float, p: float, q: float, ya: float, yb: float, n0: float, n1: float, mat: Material, col: bool) -> void:
	var lo: Vector3
	var hi: Vector3
	if horiz:
		lo = Vector3(p, ya, line + n0)
		hi = Vector3(q, yb, line + n1)
	else:
		lo = Vector3(line + n0, ya, p)
		hi = Vector3(line + n1, yb, q)
	if mat == null:
		var size := hi - lo
		if size.x > 0.001 and size.y > 0.001 and size.z > 0.001:
			b.shape(Transform3D(Basis(), (lo + hi) * 0.5), size)
	else:
		b.aabb(mat, lo, hi, col)

func _window(b: Batch, horiz: bool, line: float, h: Array, y0: float, t: float) -> void:
	var fr := Mats.white_enamel()
	var y_a: float = y0 + h[2]
	var y_b: float = y0 + h[3]
	# glass + invisible collision so nobody walks through the opening
	_wbox(b, horiz, line, h[0], h[1], y_a, y_b, -0.01, 0.01, Mats.glass(), false)
	_wbox(b, horiz, line, h[0], h[1], y_a, y_b, -t * 0.5, t * 0.5, null, true)
	_wbox(b, horiz, line, h[0], h[1], y_a - 0.05, y_a, -t * 0.5 - 0.06, t * 0.5 + 0.06, fr, false)
	_wbox(b, horiz, line, h[0], h[1], y_b - 0.05, y_b, -0.04, 0.04, fr, false)
	_wbox(b, horiz, line, h[0], h[0] + 0.06, y_a, y_b, -0.04, 0.04, fr, false)
	_wbox(b, horiz, line, h[1] - 0.06, h[1], y_a, y_b, -0.04, 0.04, fr, false)
	var mid: float = (h[0] + h[1]) * 0.5
	_wbox(b, horiz, line, mid - 0.03, mid + 0.03, y_a, y_b, -0.04, 0.04, fr, false)
	_wbox(b, horiz, line, h[0], h[1], y_b - 0.5, y_b - 0.45, -0.04, 0.04, fr, false)

func _door_trim(b: Batch, horiz: bool, line: float, h: Array, y0: float, t: float) -> void:
	var m := Mats.wood_dark()
	_wbox(b, horiz, line, h[0] - 0.07, h[0], y0, y0 + h[3] + 0.07, -t * 0.5 - 0.02, t * 0.5 + 0.02, m, false)
	_wbox(b, horiz, line, h[1], h[1] + 0.07, y0, y0 + h[3] + 0.07, -t * 0.5 - 0.02, t * 0.5 + 0.02, m, false)
	_wbox(b, horiz, line, h[0], h[1], y0 + h[3], y0 + h[3] + 0.07, -t * 0.5 - 0.02, t * 0.5 + 0.02, m, false)

func _windows_along(a: float, c: float, spacing := 3.2, w := 1.6, bot := 0.85, top := 2.75) -> Array:
	var out: Array = []
	var n := int(floor((c - a) / spacing))
	if n < 1:
		if c - a > w + 0.8:
			var m0 := (a + c) * 0.5
			out.append([m0 - w * 0.5, m0 + w * 0.5, bot, top, "window"])
		return out
	var step := (c - a) / n
	for i in n:
		var m := a + step * (i + 0.5)
		out.append([m - w * 0.5, m + w * 0.5, bot, top, "window"])
	return out

func _spawn_door(f: int, horiz: bool, line: float, from: float, to: float, kind := "room") -> void:
	var d := Node3D.new()
	d.set_script(DoorScript)
	root.add_child(d)
	d.setup(f * L.FH, horiz, line, from, to, kind)
	d.name = "Door_%d" % doors.size()
	d.door_id = doors.size()
	doors.append(d)

# ------------------------------------------------------------------ floors
func _slab(b: Batch, r: Rect2, f: int, floor_mat: Material, surface: String) -> void:
	var y0 := f * L.FH
	b.aabb(floor_mat, Vector3(r.position.x, y0 - 0.05, r.position.y), Vector3(r.end.x, y0, r.end.y), true, surface)
	if f > 0:
		b.aabb(Mats.ceiling(), Vector3(r.position.x, y0 - (L.FH - L.CH), r.position.y), Vector3(r.end.x, y0 - 0.05, r.end.y), false)
	else:
		b.aabb(Mats.concrete_dark(), Vector3(r.position.x, -0.4, r.position.y), Vector3(r.end.x, -0.05, r.end.y), false)

func _floor_mat(t: String) -> Material:
	match L.floor_mat_name(t):
		"wood": return Mats.floor_wood()
		"gym": return Mats.floor_gym()
		"concrete": return Mats.floor_concrete()
		"lino": return Mats.floor_lino()
	return Mats.floor_tile()

func _floor(f: int) -> void:
	var y0 := f * L.FH
	# --- bar rooms (exterior to the north, corridor to the south)
	var bar: Array = L.BAR[f]
	for i in bar.size():
		var e: Array = bar[i]
		var r := Rect2(e[0], 0.0, e[1] - e[0], 8.5)
		_room(f, e[2], r, "n", "s")
	# --- wings
	for e in L.LEFT[f]:
		_room(f, e[2], Rect2(0.0, e[0], 8.5, e[1] - e[0]), "w", "e")
	for e in L.RIGHT[f]:
		_room(f, e[2], Rect2(55.5, e[0], 8.5, e[1] - e[0]), "e", "w")
	_room(f, L.CORNER_L[f], Rect2(0.0, 0.0, 8.5, 6.0), "nw", "s")
	_room(f, L.CORNER_R[f], Rect2(55.5, 0.0, 8.5, 6.0), "ne", "s")
	# --- corridors
	var b := _chunk("F%d_Corridors" % f)
	var paint := Mats.wall_paint(L.WALL_PAINT["corridor"])
	for r in [L.BAR_CORR, L.L_CORR, L.R_CORR]:
		_slab(b, r, f, Mats.floor_tile(), "tile")
	# courtyard-side walls with big windows (and the courtyard door on floor 0)
	var holes := _windows_along(12.0, 52.0, 3.6, 2.2, 0.8, 2.85)
	if f == 0:
		holes = holes.filter(func(h): return h[1] < L.COURTYARD_DOOR_X.x - 0.2 or h[0] > L.COURTYARD_DOOR_X.y + 0.2)
		holes.append([L.COURTYARD_DOOR_X.x, L.COURTYARD_DOOR_X.y, 0.0, L.DOOR_H + 0.25, "door"])
	_wall(b, true, 12.0, 12.0, 52.0, f, holes, paint, 1)
	_wall(b, false, 12.0, 12.0, 50.0, f, _windows_along(12.0, 50.0, 3.6, 2.2, 0.8, 2.85), paint, 1)
	_wall(b, false, 52.0, 12.0, 50.0, f, _windows_along(12.0, 50.0, 3.6, 2.2, 0.8, 2.85), paint, -1)
	_wall(b, true, 50.0, 8.5, 12.0, f, [[9.4, 11.1, 0.9, 2.8, "window"]], paint, 1)
	_wall(b, true, 50.0, 52.0, 55.5, f, [[52.9, 54.6, 0.9, 2.8, "window"]], paint, 1)
	if f == 0:
		_spawn_door(0, true, 12.0, L.COURTYARD_DOOR_X.x, L.COURTYARD_DOOR_X.y, "exit_courtyard")
	# structural dividers that belong to no single room
	_wall(b, false, 8.5, 0.0, 8.5, f, [], paint)
	_wall(b, false, 55.5, 0.0, 8.5, f, [], paint)
	_wall(b, true, 12.0, 0.0, 8.5, f, [], paint)
	_wall(b, true, 12.0, 55.5, 64.0, f, [], paint)
	_wall(b, true, 44.0, 0.0, 8.5, f, [], paint)
	_wall(b, true, 44.0, 55.5, 64.0, f, [], paint)
	_wall(b, true, 6.0, 0.0, 8.5, f, [[6.9, 7.9, 0.0, L.DOOR_H, "door"]], paint)
	_wall(b, true, 6.0, 55.5, 64.0, f, [[56.6, 57.6, 0.0, L.DOOR_H, "door"]], paint)
	_spawn_door(f, true, 6.0, 6.9, 7.9)
	_spawn_door(f, true, 6.0, 56.6, 57.6)
	# wall between corridor and stairwells C/D, with a wide opening
	_wall(b, false, 8.5, 44.0, 50.0, f, [[44.6, 49.4, 0.0, 2.6, "open"]], paint)
	_wall(b, false, 55.5, 44.0, 50.0, f, [[44.6, 49.4, 0.0, 2.6, "open"]], paint)
	_corridor_dressing(b, f)
	b.commit(0.0)
	_corridor_lights(f)

# ------------------------------------------------------------------ rooms
func _room(f: int, t: String, r: Rect2, ext: String, corr: String) -> void:
	var b := _chunk("F%d_%s_%d_%d" % [f, t, int(r.position.x), int(r.position.y)])
	var paint := Mats.wall_paint(L.WALL_PAINT.get(t, Color(0.6, 0.6, 0.55)))
	_slab(b, r, f, _floor_mat(t), L.surface_for(t))
	var x0 := r.position.x
	var z0 := r.position.y
	var x1 := r.end.x
	var z1 := r.end.y
	# exterior walls
	if ext.contains("n"):
		var holes := _windows_along(x0 + 0.4, x1 - 0.4)
		if f == 0 and t == "hall":
			holes = [[27.0, 28.8, 0.9, 2.8, "window"], [35.2, 37.0, 0.9, 2.8, "window"], [L.ENTRANCE_X.x, L.ENTRANCE_X.y, 0.0, 2.6, "door"]]
		_wall(b, true, 0.0, x0, x1, f, holes, paint, -1)
	if ext.contains("w"):
		var h2 := _windows_along(z0 + 0.4, z1 - 0.4)
		if t == "gym":
			h2 = _windows_along(z0 + 0.4, z1 - 0.4, 3.2, 1.8, 1.9, 3.0)
		_wall(b, false, 0.0, z0, z1, f, h2, paint, -1)
	if ext.contains("e"):
		var h3 := _windows_along(z0 + 0.4, z1 - 0.4)
		if t == "gym":
			h3 = _windows_along(z0 + 0.4, z1 - 0.4, 3.2, 1.8, 1.9, 3.0)
			h3 = h3.filter(func(h): return h[1] < 20.0 or h[0] > 22.0)
			h3.append([20.0, 21.6, 0.0, L.DOOR_H + 0.2, "door"])
		_wall(b, false, 64.0, z0, z1, f, h3, paint, 1)
		if t == "gym":
			_spawn_door(0, false, 64.0, 20.0, 21.6, "exit_gym")
	# corridor-side wall + doors
	var big: bool = L.BIG.has(t) or (r.size.x if corr == "s" else r.size.y) >= 14.0
	var dw := 1.5 if big else 1.0
	if corr == "s" and ext.length() == 1:
		if t != "hall":
			var dpos: Array = [[x1 - 1.6 - dw, x1 - 1.6]]
			if big:
				dpos.append([x0 + 1.6, x0 + 1.6 + dw])
			var holes2: Array = []
			for d in dpos:
				holes2.append([d[0], d[1], 0.0, L.DOOR_H, "door"])
			_wall(b, true, 8.5, x0, x1, f, holes2, paint)
			for d in dpos:
				_spawn_door(f, true, 8.5, d[0], d[1])
		else:
			_wall(b, true, 8.5, x0, x0 + 1.0, f, [], paint)
			_wall(b, true, 8.5, x1 - 1.0, x1, f, [], paint)
		if x1 < 55.4 and not (x1 == 55.5):
			_wall(b, false, x1, z0, z1, f, [], paint)
	elif corr == "e" or corr == "w":
		var line := 8.5 if corr == "e" else 55.5
		var dz: Array = [[z0 + 1.2, z0 + 1.2 + dw]]
		if big:
			dz.append([z1 - 1.2 - dw, z1 - 1.2])
		var holes3: Array = []
		for d in dz:
			holes3.append([d[0], d[1], 0.0, L.DOOR_H, "door"])
		_wall(b, false, line, z0, z1, f, holes3, paint)
		for d in dz:
			_spawn_door(f, false, line, d[0], d[1])
		if z1 < 43.9:
			var xa := 0.0 if corr == "e" else 55.5
			_wall(b, true, z1, xa, xa + 8.5, f, [], paint)
	var info := {"floor": f, "type": t, "rect": r, "name": L.ROOM_NAMES.get(t, t)}
	rooms.append(info)
	_dress(b, f, t, r, ext, corr)
	b.commit(38.0)
	_room_light(f, t, r)

# ------------------------------------------------------------------ stairwells
func _stairwells() -> Array:
	return [
		{"o": Vector2(0, 6), "flip": false, "ext": "w"},
		{"o": Vector2(55.5, 6), "flip": true, "ext": "e"},
		{"o": Vector2(0, 44), "flip": false, "ext": "ws"},
		{"o": Vector2(55.5, 44), "flip": true, "ext": "es"},
	]

func _sp(s: Dictionary, lx: float, y: float, lz: float) -> Vector3:
	var o: Vector2 = s["o"]
	var x: float = o.x + (8.5 - lx if s["flip"] else lx)
	return Vector3(x, y, o.y + lz)

func _sbox(b: Batch, s: Dictionary, mat: Material, a: Vector3, c: Vector3, col := true, surf := "") -> void:
	b.aabb(mat, _sp(s, a.x, a.y, a.z), _sp(s, c.x, c.y, c.z), col, surf)

func _stairwell(s: Dictionary) -> void:
	var b := _chunk("Stairwell_%d_%d" % [int(s["o"].x), int(s["o"].y)])
	var paint := Mats.wall_paint(L.WALL_PAINT["stairs"])
	var conc := Mats.concrete()
	for f in L.FLOORS:
		var y0 := f * L.FH
		if f == 0:
			_sbox(b, s, Mats.floor_tile(), Vector3(0, -0.05, 0), Vector3(8.5, 0, 6), true, "tile")
		else:
			_sbox(b, s, Mats.floor_tile(), Vector3(6.5, y0 - 0.05, 0), Vector3(8.5, y0, 6), true, "tile")
			_sbox(b, s, Mats.ceiling(), Vector3(6.5, y0 - 0.3, 0), Vector3(8.5, y0 - 0.05, 6), false)
		# exterior wall with windows at landing height
		var o: Vector2 = s["o"]
		var ext: String = s["ext"]
		var land_win := [[o.y + 1.6, o.y + 4.4, 1.0, 2.9, "window"]]
		if ext.contains("w"):
			_wall(b, false, 0.0, o.y, o.y + 6.0, f, land_win, paint, -1)
		if ext.contains("e"):
			_wall(b, false, 64.0, o.y, o.y + 6.0, f, land_win, paint, 1)
		if ext.contains("s"):
			var xa := o.x
			_wall(b, true, 50.0, xa, xa + 8.5, f, [[xa + 3.0, xa + 5.5, 1.0, 2.8, "window"]], paint, 1)
		# guard rail where the floor strip meets the void
		if f > 0:
			var rails: Array = [[0.0, 0.2], [5.8, 6.0]]
			if f == L.FLOORS - 1:
				rails.append([0.2, 2.6])
			for rr in rails:
				_rail(b, s, 6.5, rr[0], rr[1], y0)
		if f < L.FLOORS - 1:
			_flight(b, s, y0, 6.5, 2.9, 0.2, 2.6)
			_flight(b, s, y0 + L.FH * 0.5, 2.9, 6.5, 3.4, 5.8)
			_sbox(b, s, conc, Vector3(0.2, y0 + L.FH * 0.5 - 0.25, 0.2), Vector3(2.9, y0 + L.FH * 0.5, 5.8), true, "concrete")
			_rail(b, s, 0.25, 0.2, 5.8, y0 + L.FH * 0.5, true)
	# central spine wall between the flights, full height
	_sbox(b, s, paint, Vector3(2.9, 0, 2.6), Vector3(6.5, L.FH * 2 + 1.1, 3.4), true)
	b.commit(0.0)
	var lamp := OmniLight3D.new()
	lamp.position = _sp(s, 4.5, L.FH * 2 + 3.0, 3.0)
	lamp.light_color = Color(1.0, 0.85, 0.65)
	lamp.light_energy = 0.5
	lamp.omni_range = 9.0
	root.add_child(lamp)

func _flight(b: Batch, s: Dictionary, y: float, xa: float, xb: float, za: float, zb: float) -> void:
	var steps := 12
	var rise := L.FH * 0.5 / steps
	var run: float = absf(xb - xa) / steps
	var dir := signf(xb - xa)
	for i in steps:
		var x_from := xa + dir * run * i
		var x_to := xa + dir * run * (i + 1)
		_sbox(b, s, Mats.concrete(), Vector3(min(x_from, x_to), y, za), Vector3(max(x_from, x_to), y + rise * (i + 1), zb), false)
		_sbox(b, s, Mats.wood_dark(), Vector3(min(x_from, x_to), y + rise * (i + 1) - 0.02, za), Vector3(max(x_from, x_to), y + rise * (i + 1) + 0.005, zb), false)
	# smooth ramp collision along the flight
	var p0 := _sp(s, xa, y, (za + zb) * 0.5)
	var p1 := _sp(s, xb, y + L.FH * 0.5, (za + zb) * 0.5)
	var mid := (p0 + p1) * 0.5
	var along := p1 - p0
	var length := along.length()
	var fwd := along.normalized()
	var side := Vector3(0, 0, 1)
	var up := side.cross(fwd).normalized()
	if up.y < 0:
		up = -up
		side = -side
	var basis := Basis(fwd, up, side)
	b.shape(Transform3D(basis, mid - up * 0.05), Vector3(length + 0.25, 0.1, absf(zb - za)), "concrete")
	# hand rail on the outer side of the flight
	var rail_z := za + 0.06 if za < 1.0 else zb - 0.06
	var rp0 := _sp(s, xa, y + 0.95, rail_z)
	var rp1 := _sp(s, xb, y + L.FH * 0.5 + 0.95, rail_z)
	var rm := (rp0 + rp1) * 0.5
	var rv := rp1 - rp0
	b.box(Mats.wood_dark(), Transform3D(Basis(rv.normalized(), up, side), rm), Vector3(rv.length(), 0.05, 0.07))
	for k in 4:
		var t := (k + 0.5) / 4.0
		var pp := rp0.lerp(rp1, t)
		b.box(Mats.black_metal(), Transform3D(Basis(), pp - Vector3(0, 0.47, 0)), Vector3(0.03, 0.95, 0.03))

func _rail(b: Batch, s: Dictionary, lx: float, za: float, zb: float, y: float, inner := false) -> void:
	if zb - za < 0.05:
		return
	var off := 0.05 if not inner else 0.0
	_sbox(b, s, Mats.wood_dark(), Vector3(lx - 0.04 - off, y + 0.95, za), Vector3(lx + 0.04 - off, y + 1.02, zb), false)
	_sbox(b, s, Mats.black_metal(), Vector3(lx - 0.015 - off, y, za), Vector3(lx + 0.015 - off, y + 0.95, zb), false)
	# invisible but solid barrier
	b.shape(Transform3D(Basis(), _sp(s, lx - off, y + 0.6, (za + zb) * 0.5)), Vector3(0.1, 1.2, zb - za))

# ------------------------------------------------------------------ roof, exterior
func _roof() -> void:
	var b := _chunk("Roof")
	var y := L.FLOORS * L.FH
	for r in [Rect2(0, 0, 64, 12), Rect2(0, 12, 12, 38), Rect2(52, 12, 12, 38)]:
		b.aabb(Mats.ceiling(), Vector3(r.position.x, y - 0.3, r.position.y), Vector3(r.end.x, y - 0.05, r.end.y), true)
		b.aabb(Mats.concrete_dark(), Vector3(r.position.x - 0.3, y - 0.05, r.position.y - 0.3), Vector3(r.end.x + 0.3, y + 0.6, r.end.y + 0.3), false)
	b.commit(0.0, true)

func _exterior() -> void:
	var b := _chunk("Exterior")
	# ground
	b.aabb(Mats.asphalt(), Vector3(-40, -0.45, -30), Vector3(110, -0.06, 0), true, "concrete")
	b.aabb(Mats.grass(), Vector3(-40, -0.45, 0), Vector3(0, -0.06, 75), true, "concrete")
	b.aabb(Mats.grass(), Vector3(64, -0.45, 0), Vector3(110, -0.06, 75), true, "concrete")
	b.aabb(Mats.grass(), Vector3(0, -0.45, 50), Vector3(64, -0.06, 75), true, "concrete")
	b.aabb(Mats.grass(), Vector3(12, -0.45, 12), Vector3(52, -0.06, 50), true, "concrete")
	b.aabb(Mats.asphalt(), Vector3(28, -0.06, 12), Vector3(36, -0.02, 50), true, "concrete")
	b.aabb(Mats.asphalt(), Vector3(12, -0.06, 28), Vector3(52, -0.02, 33), true, "concrete")
	# entrance steps and canopy
	b.aabb(Mats.concrete(), Vector3(27, -0.06, -2.4), Vector3(37, -0.03, 0), true, "concrete")
	b.aabb(Mats.concrete_dark(), Vector3(26.5, 3.0, -3.0), Vector3(37.5, 3.25, 0), true)
	for x in [27.0, 37.0]:
		b.box(Mats.black_metal(), Transform3D(Basis(), Vector3(x, 1.5, -2.8)), Vector3(0.12, 3.0, 0.12), true)
	# courtyard: trees, benches, flag pole
	for i in 10:
		var p := Vector3(rng.randf_range(15, 49), 0, rng.randf_range(15, 47))
		if abs(p.x - 32) < 5 or abs(p.z - 30.5) < 4:
			continue
		_tree(b, p)
	for p in [Vector3(25, 0, 30.5), Vector3(39, 0, 30.5), Vector3(32, 0, 22), Vector3(32, 0, 40)]:
		_bench(b, Transform3D(Basis(Vector3.UP, PI * 0.5 if p.z != 30.5 else 0.0), p + Vector3(0, 0, 0)))
	b.cyl(Mats.steel(), Transform3D(Basis(), Vector3(32, 4, 30.5)), 0.05, 8.0, 8, true)
	# fence + gate around courtyard (south) and the site boundary
	for x in range(12, 52, 2):
		if x >= 30 and x < 34:
			continue
		b.box(Mats.black_metal(), Transform3D(Basis(), Vector3(x + 1, 1.0, 50.0)), Vector3(2.0, 2.0, 0.05), true)
	b.box(Mats.black_metal(), Transform3D(Basis(), Vector3(32, 1.0, 50.0)), Vector3(4.0, 2.0, 0.05), true)
	for edge in [[Vector3(-30, 1.5, -20), Vector3(100, 1.5, -20)], [Vector3(-30, 1.5, 70), Vector3(100, 1.5, 70)], [Vector3(-30, 1.5, -20), Vector3(-30, 1.5, 70)], [Vector3(100, 1.5, -20), Vector3(100, 1.5, 70)]]:
		var a: Vector3 = edge[0]
		var c: Vector3 = edge[1]
		b.aabb(Mats.metal_green(), a - Vector3(0.05, 1.5, 0.05), c + Vector3(0.05, 1.0, 0.05), true)
	b.commit(0.0)
	# sky, moon, rain mood are handled by Environment in the game scene

func _tree(b: Batch, p: Vector3) -> void:
	b.cyl(Mats.wood_dark(), Transform3D(Basis(), p + Vector3(0, 1.6, 0)), 0.16, 3.2, 8, true)
	for k in 4:
		var off := Vector3(rng.randf_range(-0.8, 0.8), 3.2 + k * 0.55, rng.randf_range(-0.8, 0.8))
		b.box(Mats.plant(), Transform3D(Basis(Vector3.UP, rng.randf() * PI).scaled(Vector3.ONE * (1.6 - k * 0.25)), p + off), Vector3(1.6, 1.0, 1.6))

func _waiting_room() -> void:
	var b := _chunk("SeekerWaitingRoom")
	var c := waiting_room
	b.aabb(Mats.floor_lino(), c + Vector3(-3, -0.15, -3), c + Vector3(3, -0.1, 3), true, "linoleum")
	b.aabb(Mats.ceiling(), c + Vector3(-3, 3.0, -3), c + Vector3(3, 3.2, 3), true)
	var paint := Mats.wall_paint(Color(0.3, 0.32, 0.36))
	b.aabb(paint, c + Vector3(-3.2, -0.1, -3.2), c + Vector3(-3.0, 3.0, 3.2), true)
	b.aabb(paint, c + Vector3(3.0, -0.1, -3.2), c + Vector3(3.2, 3.0, 3.2), true)
	b.aabb(paint, c + Vector3(-3.0, -0.1, -3.2), c + Vector3(3.0, 3.0, -3.0), true)
	b.aabb(paint, c + Vector3(-3.0, -0.1, 3.0), c + Vector3(3.0, 3.0, 3.2), true)
	_bench(b, Transform3D(Basis(), c + Vector3(0, -0.1, 2.4)))
	b.commit(0.0)
	var l := OmniLight3D.new()
	l.position = c + Vector3(0, 2.7, 0)
	l.light_energy = 0.8
	l.omni_range = 7.0
	l.light_color = Color(1, 0.4, 0.3)
	root.add_child(l)

# ------------------------------------------------------------------ lighting
func _lamp_fixture(b: Batch, p: Vector3, on: bool, long := true) -> void:
	var size := Vector3(1.25, 0.07, 0.3) if long else Vector3(0.5, 0.06, 0.5)
	b.box(Mats.metal(), Transform3D(Basis(), p), size + Vector3(0.04, 0.0, 0.04))
	b.box(Mats.lamp_on() if on else Mats.lamp_off(), Transform3D(Basis(), p - Vector3(0, 0.04, 0)), size * Vector3(0.95, 0.4, 0.8))

func _room_light(f: int, t: String, r: Rect2) -> void:
	var on := rng.randf() < 0.28 or t == "hall"
	var l := OmniLight3D.new()
	l.position = Vector3(r.get_center().x, f * L.FH + L.CH - 0.35, r.get_center().y)
	l.omni_range = max(r.size.x, r.size.y) * 0.75 + 2.0
	l.light_energy = 0.9 if on else 0.0
	l.light_color = Color(1.0, 0.93, 0.8) if t != "gym" else Color(0.9, 0.95, 1.0)
	l.shadow_enabled = false
	l.distance_fade_enabled = true
	l.distance_fade_begin = 30.0
	l.distance_fade_length = 8.0
	l.set_meta("room", t)
	root.add_child(l)
	lights.append([l, t, f, on])
	var b := _chunk("Lamps_F%d_%d_%d" % [f, int(r.position.x), int(r.position.y)])
	var nx := maxi(1, int(r.size.x / 3.0))
	var nz := maxi(1, int(r.size.y / 3.0))
	for i in nx:
		for k in nz:
			var p := Vector3(r.position.x + (i + 0.5) * r.size.x / nx, f * L.FH + L.CH - 0.04, r.position.y + (k + 0.5) * r.size.y / nz)
			_lamp_fixture(b, p, on)
	b.commit(30.0, false)

func _corridor_lights(f: int) -> void:
	var b := _chunk("CorridorLamps_F%d" % f)
	var pts: Array = []
	for x in range(12, 54, 8):
		pts.append(Vector3(x, 0, 10.25))
	for z in range(16, 50, 8):
		pts.append(Vector3(10.25, 0, z))
		pts.append(Vector3(53.75, 0, z))
	for p in pts:
		var on := rng.randf() < 0.55
		var pos := Vector3(p.x, f * L.FH + L.CH - 0.04, p.z)
		_lamp_fixture(b, pos, on)
		if on:
			var l := OmniLight3D.new()
			l.position = pos - Vector3(0, 0.3, 0)
			l.light_energy = 0.55
			l.omni_range = 7.5
			l.light_color = Color(1.0, 0.86, 0.62)
			l.distance_fade_enabled = true
			l.distance_fade_begin = 28.0
			l.distance_fade_length = 8.0
			if rng.randf() < 0.3:
				l.set_meta("flicker", true)
			root.add_child(l)
			lights.append([l, "corridor", f, true])
	b.commit(36.0, false)

# ------------------------------------------------------------------ props
func _desk(b: Batch, xf: Transform3D, w := 1.2) -> void:
	b.box(Mats.wood(), xf * Transform3D(Basis(), Vector3(0, 0.74, 0)), Vector3(w, 0.035, 0.52), false)
	b.box(Mats.wood(), xf * Transform3D(Basis(), Vector3(0, 0.6, -0.2)), Vector3(w - 0.1, 0.02, 0.12), false)
	for sx in [-1, 1]:
		b.box(Mats.black_metal(), xf * Transform3D(Basis(), Vector3(sx * (w * 0.5 - 0.05), 0.37, 0)), Vector3(0.035, 0.74, 0.42), false)
	b.box(Mats.black_metal(), xf * Transform3D(Basis(), Vector3(0, 0.1, 0)), Vector3(w - 0.1, 0.03, 0.03), false)
	b.shape(xf * Transform3D(Basis(), Vector3(0, 0.38, 0)), Vector3(w, 0.76, 0.5))

func _chair(b: Batch, xf: Transform3D) -> void:
	var tilt := Basis(Vector3.UP, rng.randf_range(-0.2, 0.2))
	var x := xf * Transform3D(tilt, Vector3.ZERO)
	b.box(Mats.wood(), x * Transform3D(Basis(), Vector3(0, 0.45, 0)), Vector3(0.4, 0.025, 0.38), false)
	b.box(Mats.wood(), x * Transform3D(Basis(Vector3.RIGHT, -0.12), Vector3(0, 0.72, 0.19)), Vector3(0.4, 0.22, 0.02), false)
	for p in [Vector2(-0.17, -0.16), Vector2(0.17, -0.16), Vector2(-0.17, 0.17), Vector2(0.17, 0.17)]:
		b.box(Mats.black_metal(), x * Transform3D(Basis(), Vector3(p.x, 0.225 if p.y < 0 else 0.45, p.y)), Vector3(0.025, 0.45 if p.y < 0 else 0.9, 0.025), false)
	b.shape(x * Transform3D(Basis(), Vector3(0, 0.3, 0)), Vector3(0.4, 0.6, 0.38))

func _shelf(b: Batch, xf: Transform3D, w := 1.0, h := 2.0, books := true, mat: Material = null) -> void:
	var m := mat if mat else Mats.wood_dark()
	b.box(m, xf * Transform3D(Basis(), Vector3(0, h * 0.5, -0.17)), Vector3(w, h, 0.02), false)
	for sx in [-1, 1]:
		b.box(m, xf * Transform3D(Basis(), Vector3(sx * (w * 0.5 - 0.01), h * 0.5, 0)), Vector3(0.02, h, 0.36), false)
	var n := int(h / 0.38)
	for i in n + 1:
		var y := 0.04 + i * (h - 0.06) / n
		b.box(m, xf * Transform3D(Basis(), Vector3(0, y, 0)), Vector3(w, 0.025, 0.36), false)
		if books and i < n:
			var x := -w * 0.5 + 0.04
			while x < w * 0.5 - 0.06:
				var bw := rng.randf_range(0.025, 0.06)
				var bh := rng.randf_range(0.2, 0.3)
				if rng.randf() < 0.88:
					b.box(Mats.book(rng.randi()), xf * Transform3D(Basis(Vector3.FORWARD, rng.randf_range(-0.05, 0.05)), Vector3(x + bw * 0.5, y + 0.015 + bh * 0.5, 0.0)), Vector3(bw, bh, rng.randf_range(0.18, 0.26)), false)
				x += bw + 0.003
	b.shape(xf * Transform3D(Basis(), Vector3(0, h * 0.5, 0)), Vector3(w, h, 0.36))

func _cabinet(b: Batch, xf: Transform3D, w := 0.9, h := 1.9, mat: Material = null) -> void:
	var m := mat if mat else Mats.wood()
	b.box(m, xf * Transform3D(Basis(), Vector3(0, h * 0.5, 0)), Vector3(w, h, 0.45), true)
	b.box(Mats.steel(), xf * Transform3D(Basis(), Vector3(0.04, h * 0.55, 0.235)), Vector3(0.02, 0.14, 0.02), false)
	b.box(Mats.steel(), xf * Transform3D(Basis(), Vector3(-0.04, h * 0.55, 0.235)), Vector3(0.02, 0.14, 0.02), false)
	b.box(Mats.black_metal(), xf * Transform3D(Basis(), Vector3(0, h * 0.5, 0.226)), Vector3(0.005, h - 0.04, 0.005), false)

func _table(b: Batch, xf: Transform3D, w: float, d: float, h := 0.76, mat: Material = null) -> void:
	var m := mat if mat else Mats.wood()
	b.box(m, xf * Transform3D(Basis(), Vector3(0, h, 0)), Vector3(w, 0.04, d), false)
	for p in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		b.box(Mats.black_metal(), xf * Transform3D(Basis(), Vector3(p.x * (w * 0.5 - 0.06), h * 0.5, p.y * (d * 0.5 - 0.06))), Vector3(0.04, h, 0.04), false)
	b.shape(xf * Transform3D(Basis(), Vector3(0, h * 0.5, 0)), Vector3(w, h, d))

func _bench(b: Batch, xf: Transform3D, w := 1.8) -> void:
	b.box(Mats.wood(), xf * Transform3D(Basis(), Vector3(0, 0.44, 0)), Vector3(w, 0.04, 0.32), false)
	for sx in [-1, 1]:
		b.box(Mats.black_metal(), xf * Transform3D(Basis(), Vector3(sx * (w * 0.5 - 0.15), 0.22, 0)), Vector3(0.04, 0.44, 0.3), false)
	b.shape(xf * Transform3D(Basis(), Vector3(0, 0.23, 0)), Vector3(w, 0.46, 0.32))

func _radiator(b: Batch, xf: Transform3D, w := 1.2) -> void:
	var n := int(w / 0.07)
	for i in n:
		b.box(Mats.radiator(), xf * Transform3D(Basis(), Vector3(-w * 0.5 + i * 0.07 + 0.035, 0.45, 0)), Vector3(0.05, 0.6, 0.09), false)
	b.box(Mats.radiator(), xf * Transform3D(Basis(), Vector3(0, 0.72, 0)), Vector3(w, 0.03, 0.04), false)

func _computer(b: Batch, xf: Transform3D, on := false) -> void:
	b.box(Mats.plastic_beige(), xf * Transform3D(Basis(), Vector3(0, 0.98, 0.05)), Vector3(0.42, 0.34, 0.3), false)
	b.box(Mats.screen_on() if on else Mats.screen_off(), xf * Transform3D(Basis(), Vector3(0, 0.99, -0.101)), Vector3(0.34, 0.25, 0.01), false)
	b.box(Mats.plastic_beige(), xf * Transform3D(Basis(), Vector3(0, 0.79, -0.25)), Vector3(0.44, 0.025, 0.15), false)
	b.box(Mats.plastic_beige(), xf * Transform3D(Basis(), Vector3(0.45, 0.95, 0.0)), Vector3(0.18, 0.4, 0.42), false)

func _blackboard(b: Batch, xf: Transform3D, w := 3.6) -> void:
	b.box(Mats.wood_dark(), xf * Transform3D(Basis(), Vector3(0, 1.6, 0.0)), Vector3(w + 0.1, 1.3, 0.04), false)
	b.box(Mats.chalkboard(), xf * Transform3D(Basis(), Vector3(0, 1.6, 0.025)), Vector3(w, 1.2, 0.01), false)
	b.box(Mats.wood_dark(), xf * Transform3D(Basis(), Vector3(0, 0.93, 0.06)), Vector3(w, 0.03, 0.1), false)

func _box_stack(b: Batch, xf: Transform3D) -> void:
	var y := 0.0
	for i in rng.randi_range(1, 3):
		var s := Vector3(rng.randf_range(0.4, 0.6), rng.randf_range(0.25, 0.4), rng.randf_range(0.35, 0.5))
		b.box(Mats.plastic_beige() if rng.randf() < 0.5 else Mats.wood(), xf * Transform3D(Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)), Vector3(0, y + s.y * 0.5, 0)), s, false)
		y += s.y
	b.shape(xf * Transform3D(Basis(), Vector3(0, y * 0.5, 0)), Vector3(0.55, y, 0.5))

func _plant(b: Batch, p: Vector3) -> void:
	b.cyl(Mats.plastic_beige(), Transform3D(Basis(), p + Vector3(0, 0.15, 0)), 0.16, 0.3, 10, true)
	for k in 5:
		var a := k * TAU / 5 + rng.randf()
		b.box(Mats.plant(), Transform3D(Basis(Vector3(cos(a), 0, sin(a)), 0.5), p + Vector3(cos(a) * 0.12, 0.55, sin(a) * 0.12)), Vector3(0.08, 0.5, 0.02), false)

func _locker(pos: Vector3, rot_y: float, color := Color.WHITE) -> void:
	var l := StaticBody3D.new()
	l.set_script(LockerScript)
	root.add_child(l)
	l.setup(pos, rot_y)
	l.name = "Locker_%d" % lockers.size()
	l.locker_id = lockers.size()
	lockers.append(l)

## wall-aligned transform: position along the wall of a room, facing into the room
func _against(r: Rect2, side: String, along: float, y: float, inset: float) -> Transform3D:
	match side:
		"n": return Transform3D(Basis(Vector3.UP, 0.0), Vector3(r.position.x + along, y, r.position.y + inset))
		"s": return Transform3D(Basis(Vector3.UP, PI), Vector3(r.position.x + along, y, r.end.y - inset))
		"w": return Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(r.position.x + inset, y, r.position.y + along))
		_: return Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(r.end.x - inset, y, r.position.y + along))

# ------------------------------------------------------------------ room dressing
func _dress(b: Batch, f: int, t: String, r: Rect2, ext: String, corr: String) -> void:
	var y := f * L.FH
	var c := r.get_center()
	var long_x := r.size.x >= r.size.y
	# radiators under every exterior window side
	var es: String = ext.substr(0, 1) if ext.length() > 0 else ""
	if es != "" and t != "gym":
		var span := r.size.x if es == "n" else r.size.y
		var n := int(floor((span - 0.8) / 3.2))
		for i in maxi(n, 1):
			var along := (i + 0.5) * span / maxi(n, 1)
			_radiator(b, _against(r, es, along, y, 0.28))
	match t:
		"classroom", "lab", "computer":
			# board on the wall opposite the windows' perpendicular: put it on the side wall
			var board_side := "w" if es == "n" else "n"
			var bspan := r.size.y if board_side == "w" else r.size.x
			_blackboard(b, _against(r, board_side, bspan * 0.5, y, 0.12))
			_table(b, _against(r, board_side, bspan * 0.5 + 1.2, y, 1.6), 1.4, 0.7, 0.76, Mats.wood_dark())
			_chair(b, _against(r, board_side, bspan * 0.5 + 1.2, y, 0.9))
			var rows := 4
			var cols := 3
			for i in rows:
				for k in cols:
					var depth := 3.0 + i * 1.25
					var across := (k + 0.5) * bspan / cols
					var xf := _against(r, board_side, across, y, depth)
					if t == "lab":
						_table(b, xf, 1.6, 0.7, 0.88, Mats.metal_green())
					else:
						_desk(b, xf)
						if t == "computer":
							_computer(b, xf * Transform3D(Basis(), Vector3(-0.3, 0, 0.05)), rng.randf() < 0.15)
					if rng.randf() < 0.92:
						_chair(b, xf * Transform3D(Basis(), Vector3(-0.28, 0, 0.45)))
						_chair(b, xf * Transform3D(Basis(), Vector3(0.28, 0, 0.45)))
			var back := "e" if board_side == "w" else "s"
			var back_span := r.size.y if back == "e" else r.size.x
			if back != corr:
				_cabinet(b, _against(r, back, back_span * 0.3, y, 0.3))
				_cabinet(b, _against(r, back, back_span * 0.7, y, 0.3))
			_plant(b, Vector3(r.end.x - 0.5, y, r.position.y + 0.5) if es != "e" else Vector3(r.position.x + 0.5, y, r.position.y + 0.5))
		"library":
			var along_len := r.size.x
			var x := 1.5
			while x < along_len - 1.0:
				_shelf(b, _against(r, "s", x, y, 0.3), 1.6, 2.2)
				x += 1.8
			for row in 3:
				var zz := 2.4 + row * 1.6
				var xx := 2.0
				while xx < along_len - 6.0:
					_shelf(b, _against(r, "n", xx, y, zz), 1.6, 1.9)
					_shelf(b, _against(r, "s", along_len - xx, y, r.size.y - zz + 0.4), 1.6, 1.9)
					xx += 1.75
			for k in 2:
				var tx := Transform3D(Basis(), Vector3(r.end.x - 3.0, y, r.position.y + 2.0 + k * 3.0))
				_table(b, tx, 2.0, 1.0)
				for s2 in [-0.5, 0.5]:
					_chair(b, tx * Transform3D(Basis(), Vector3(s2, 0, 0.75)))
					_chair(b, tx * Transform3D(Basis(Vector3.UP, PI), Vector3(s2, 0, -0.75)))
		"canteen":
			b.box(Mats.steel(), Transform3D(Basis(), Vector3(r.position.x + 0.5, y + 0.5, c.y)), Vector3(0.8, 1.0, r.size.y * 0.5), true)
			var z := r.position.y + 1.6
			while z < r.end.y - 1.0:
				var tx2 := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(c.x + 0.6, y, z))
				_table(b, tx2, 2.6, 0.8)
				_bench(b, tx2 * Transform3D(Basis(), Vector3(0, 0, 0.65)), 2.4)
				_bench(b, tx2 * Transform3D(Basis(), Vector3(0, 0, -0.65)), 2.4)
				z += 2.4
		"kitchen":
			for k in 3:
				b.box(Mats.steel(), Transform3D(Basis(), Vector3(r.position.x + 0.45, y + 0.45, r.position.y + 1.0 + k * 1.6)), Vector3(0.8, 0.9, 1.5), true)
			b.box(Mats.black_metal(), Transform3D(Basis(), Vector3(c.x + 0.8, y + 0.45, c.y)), Vector3(1.4, 0.9, 0.9), true)
			_shelf(b, _against(r, "s", 2.0, y, 0.3), 1.6, 1.8, false, Mats.metal())
		"gym":
			for side in ["n", "s"]:
				var xf3 := _against(r, side, r.size.x * 0.5, y, 0.25)
				b.box(Mats.white_enamel(), xf3 * Transform3D(Basis(), Vector3(0, 2.9, 0.15)), Vector3(1.8, 1.05, 0.04), false)
				b.cyl(Mats.red_paint(), xf3 * Transform3D(Basis(), Vector3(0, 2.6, 0.45)), 0.23, 0.02, 14, false)
			var z2 := r.position.y + 1.0
			while z2 < r.end.y - 1.0:
				b.box(Mats.wood(), Transform3D(Basis(), Vector3(r.position.x + 0.08, y + 1.4, z2)), Vector3(0.05, 2.8, 0.9), false)
				for k in 9:
					b.cyl(Mats.wood(), Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(r.position.x + 0.12, y + 0.2 + k * 0.3, z2)), 0.02, 0.9, 6, false)
				z2 += 1.1
			for k in 3:
				_bench(b, _against(r, "e", 4.0 + k * 6.0, y, 0.5), 2.4)
			for k in 3:
				b.box(Mats.mat_blue(), Transform3D(Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)), Vector3(c.x + rng.randf_range(-1.5, 1.5), y + 0.05 + k * 0.1, r.end.y - 2.0)), Vector3(1.0, 0.1, 2.0), true)
		"changing":
			for k in 4:
				_locker(_against(r, "s", 1.0 + k * 0.82, y, 0.3).origin, _against(r, "s", 0, y, 0).basis.get_euler().y)
			_bench(b, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(c.x, y, c.y)), 3.0)
		"medical":
			for k in 2:
				var xf4 := _against(r, "e", 1.5 + k * 2.4, y, 1.1)
				b.box(Mats.white_enamel(), xf4 * Transform3D(Basis(), Vector3(0, 0.6, 0)), Vector3(0.9, 0.12, 1.9), true)
				b.box(Mats.paper(), xf4 * Transform3D(Basis(), Vector3(0, 0.68, 0.6)), Vector3(0.7, 0.08, 0.4), false)
			_cabinet(b, _against(r, "w", 2.0, y, 0.3), 1.0, 1.9, Mats.white_enamel())
			_table(b, _against(r, "w", 5.0, y, 1.0), 1.2, 0.7)
		"teachers", "admin":
			_table(b, Transform3D(Basis(), Vector3(c.x, y, c.y + 0.5)), 3.2 if t == "teachers" else 1.6, 1.2)
			for k in 4:
				_chair(b, Transform3D(Basis(Vector3.UP, PI if k % 2 == 0 else 0.0), Vector3(c.x - 1.0 + (k / 2) * 2.0, y, c.y + 0.5 + (0.85 if k % 2 == 0 else -0.85))))
			for k in 3:
				_cabinet(b, _against(r, "w" if es != "w" else "e", 1.0 + k * 1.0, y, 0.3))
			_computer(b, Transform3D(Basis(), Vector3(c.x + 0.6, y, c.y + 0.5)))
		"assembly":
			b.aabb(Mats.wood_dark(), Vector3(r.position.x, y, r.position.y), Vector3(r.position.x + 5.0, y + 0.8, r.end.y), true, "wood")
			b.box(Mats.curtain(), Transform3D(Basis(), Vector3(r.position.x + 5.0, y + 2.0, r.position.y + 1.6)), Vector3(0.08, 2.4, 3.2), false)
			b.box(Mats.curtain(), Transform3D(Basis(), Vector3(r.position.x + 5.0, y + 2.0, r.end.y - 1.6)), Vector3(0.08, 2.4, 3.2), false)
			b.box(Mats.curtain(), Transform3D(Basis(), Vector3(r.position.x + 2.0, y + 2.1, r.end.y - 0.3)), Vector3(3.6, 2.4, 0.08), false)
			var x2 := r.position.x + 7.0
			while x2 < r.end.x - 1.5:
				for k in 6:
					_chair(b, Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(x2, y, r.position.y + 1.2 + k * 1.05)))
				x2 += 1.4
		"music":
			b.box(Mats.wood_dark(), Transform3D(Basis(), Vector3(c.x - 1.8, y + 0.65, r.position.y + 1.0)), Vector3(1.5, 1.3, 0.6), true)
			b.box(Mats.white_enamel(), Transform3D(Basis(), Vector3(c.x - 1.8, y + 0.8, r.position.y + 1.33)), Vector3(1.3, 0.04, 0.12), false)
			for k in 8:
				_chair(b, Transform3D(Basis(Vector3.UP, PI), Vector3(c.x - 1.5 + (k % 4) * 1.0, y, c.y + (k / 4) * 1.4)))
		"storage", "archive", "janitor", "sports_storage", "technical":
			var w2 := r.size.x if long_x else r.size.y
			var k2 := 0.9
			while k2 < w2 - 0.8:
				var side2 := "s" if long_x else "e"
				if side2 != corr:
					_shelf(b, _against(r, side2, k2, y, 0.3), 1.0, 2.0, t == "archive", Mats.metal())
				if rng.randf() < 0.5:
					_box_stack(b, _against(r, "n" if long_x else "w", k2, y, 0.5))
				k2 += 1.15
			if t == "technical":
				for k in 3:
					b.box(Mats.metal(), Transform3D(Basis(), Vector3(c.x - 1.0 + k * 0.8, y + 1.0, c.y)), Vector3(0.7, 2.0, 0.5), true)
				b.cyl(Mats.metal_green(), Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(c.x, y + L.CH - 0.3, r.position.y + 0.4)), 0.12, r.size.x, 10, false)
		"hall":
			b.box(Mats.wood_dark(), Transform3D(Basis(), Vector3(c.x - 3.5, y + 0.55, 5.0)), Vector3(2.4, 1.1, 0.8), true)
			_chair(b, Transform3D(Basis(Vector3.UP, PI), Vector3(c.x - 3.5, y, 4.0)))
			for p in [Vector3(27.5, 0, 6.5), Vector3(36.5, 0, 6.5)]:
				b.box(Mats.wall_upper(), Transform3D(Basis(), Vector3(p.x, y + L.CH * 0.5, 7.8)), Vector3(0.6, L.CH, 0.6), true)
			_bench(b, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(r.end.x - 0.6, y, 4.5)), 2.4)
			_cabinet(b, Transform3D(Basis(Vector3.UP, -PI * 0.5), Vector3(r.position.x + 0.3, y, 4.0)), 1.4, 1.8, Mats.wood_dark())
			_plant(b, Vector3(r.position.x + 0.7, y, 1.0))
			_plant(b, Vector3(r.end.x - 0.7, y, 1.0))

func _corridor_dressing(b: Batch, f: int) -> void:
	var y := f * L.FH
	# lockers (hideable) along the courtyard wall of the bar corridor and wing corridors
	var spots: Array = []
	for x in [16.0, 21.0, 43.0, 48.0]:
		spots.append([Vector3(x, y, 11.6), PI])
	for z in [20.0, 27.0, 38.0]:
		spots.append([Vector3(11.6, y, z), -PI * 0.5])
		spots.append([Vector3(52.4, y, z), PI * 0.5])
	for s in spots:
		if rng.randf() < 0.85:
			_locker(s[0], s[1])
	# benches, bins, fire extinguishers, plants
	for x in [24.0, 40.0]:
		_bench(b, Transform3D(Basis(), Vector3(x, y, 11.6)), 1.8)
	for z in [16.0, 33.0, 42.0]:
		b.cyl(Mats.metal(), Transform3D(Basis(), Vector3(11.7, y + 0.3, z)), 0.18, 0.6, 10, true)
		b.box(Mats.red_paint(), Transform3D(Basis(), Vector3(8.7, y + 1.0, z + 1.5)), Vector3(0.12, 0.45, 0.12), false)
		b.box(Mats.red_paint(), Transform3D(Basis(), Vector3(55.3, y + 1.0, z + 1.5)), Vector3(0.12, 0.45, 0.12), false)
	_plant(b, Vector3(13.0, y, 11.4))
	_plant(b, Vector3(51.0, y, 11.4))
	# wall clocks
	for x in [20.0, 44.0]:
		b.cyl(Mats.white_enamel(), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, y + 2.6, 8.62)), 0.16, 0.04, 16, false)
