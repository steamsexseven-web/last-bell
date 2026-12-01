## Collects boxes/cylinders per material and merges them into a few ArrayMeshes.
## Materials use world triplanar UVs, so geometry only needs positions + normals.
## Collision boxes are added to one StaticBody3D per chunk.
class_name Batch
extends RefCounted

var _surf := {}        # mat_key -> SurfaceTool
var _mats := {}        # mat_key -> Material
var body: StaticBody3D
var root: Node3D

func _init(parent: Node3D, chunk_name: String) -> void:
	root = Node3D.new()
	root.name = chunk_name
	parent.add_child(root)
	body = StaticBody3D.new()
	body.name = "Collision"
	root.add_child(body)

func _st(mat: Material) -> SurfaceTool:
	var key := str(mat.get_instance_id())
	if not _surf.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surf[key] = st
		_mats[key] = mat
	return _surf[key]

## Box centred at xf.origin with given size, oriented by xf.basis.
func box(mat: Material, xf: Transform3D, size: Vector3, collide := false, surface := "") -> void:
	var st := _st(mat)
	var h := size * 0.5
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
		[Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
		[Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0)],
		[Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)],
		[Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var c := n * h
		var du := u * h
		var dv := v * h
		var p := [c - du - dv, c - du + dv, c + du + dv, c + du - dv]
		var wn := (xf.basis * n).normalized()
		var order := [0, 1, 2, 0, 2, 3]
		# keep counter-clockwise winding as seen from outside
		if n.dot(u.cross(v)) < 0:
			order = [0, 2, 1, 0, 3, 2]
		for i in order:
			st.set_normal(wn)
			st.add_vertex(xf * p[i])
	if collide:
		shape(xf, size, surface)

func shape(xf: Transform3D, size: Vector3, surface := "") -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = xf
	if surface != "":
		cs.set_meta("surface", surface)
	body.add_child(cs)

## Axis-aligned helper: box spanning min..max corners.
func aabb(mat: Material, a: Vector3, b: Vector3, collide := true, surface := "") -> void:
	var mn := Vector3(min(a.x, b.x), min(a.y, b.y), min(a.z, b.z))
	var mx := Vector3(max(a.x, b.x), max(a.y, b.y), max(a.z, b.z))
	var size := mx - mn
	if size.x <= 0.001 or size.y <= 0.001 or size.z <= 0.001:
		return
	box(mat, Transform3D(Basis(), (mn + mx) * 0.5), size, collide, surface)

func cyl(mat: Material, xf: Transform3D, radius: float, height: float, seg := 10, collide := false) -> void:
	var st := _st(mat)
	var hh := height * 0.5
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		var p0 := Vector3(cos(a0) * radius, 0, sin(a0) * radius)
		var p1 := Vector3(cos(a1) * radius, 0, sin(a1) * radius)
		var n0 := (xf.basis * Vector3(cos(a0), 0, sin(a0))).normalized()
		var n1 := (xf.basis * Vector3(cos(a1), 0, sin(a1))).normalized()
		var quad := [[p0 + Vector3(0, -hh, 0), n0], [p0 + Vector3(0, hh, 0), n0], [p1 + Vector3(0, hh, 0), n1], [p1 + Vector3(0, -hh, 0), n1]]
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_normal(quad[k][1])
			st.add_vertex(xf * quad[k][0])
		var up := (xf.basis * Vector3.UP).normalized()
		for tri in [[Vector3(0, hh, 0), p1 + Vector3(0, hh, 0), p0 + Vector3(0, hh, 0), up], [Vector3(0, -hh, 0), p0 + Vector3(0, -hh, 0), p1 + Vector3(0, -hh, 0), -up]]:
			for k in 3:
				st.set_normal(tri[3])
				st.add_vertex(xf * tri[k])
	if collide:
		var cs := CollisionShape3D.new()
		var c := CylinderShape3D.new()
		c.radius = radius
		c.height = height
		cs.shape = c
		cs.transform = xf
		body.add_child(cs)

## Merge everything into MeshInstances. vis_range > 0 enables distance culling.
func commit(vis_range := 0.0, cast_shadows := true) -> void:
	for key in _surf.keys():
		var st: SurfaceTool = _surf[key]
		var mesh := st.commit()
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _mats[key]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if vis_range > 0.0:
			mi.visibility_range_end = vis_range
			mi.visibility_range_end_margin = 4.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		root.add_child(mi)
	_surf.clear()
	_mats.clear()
