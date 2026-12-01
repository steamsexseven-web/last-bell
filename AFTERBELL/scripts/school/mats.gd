## Shared material library (PBR, world-triplanar). Materials are cached so the
## whole school uses a small, fixed set of materials (good for batching on mobile).
class_name Mats
extends RefCounted

static var _cache := {}

static func _tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path)
	return null

static func pbr(key: String, tex: String, tint := Color.WHITE, scale := 0.5, metal := 0.0, normal_strength := 0.9) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.resource_name = key
	var base := "res://assets/textures/" + tex
	m.albedo_texture = _tex(base + "_a.png")
	m.albedo_color = tint
	var n := _tex(base + "_n.png")
	if n:
		m.normal_enabled = true
		m.normal_texture = n
		m.normal_scale = normal_strength
	var r := _tex(base + "_r.png")
	if r:
		m.roughness_texture = r
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	m.roughness = 1.0
	m.metallic = metal
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = m
	return m

static func solid(key: String, c: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.resource_name = key
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	_cache[key] = m
	return m

static func glow(key: String, c: Color, energy := 1.0) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.resource_name = key
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	_cache[key] = m
	return m

static func glass() -> StandardMaterial3D:
	if _cache.has("glass"):
		return _cache["glass"]
	var m := StandardMaterial3D.new()
	m.resource_name = "glass"
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.55, 0.65, 0.75, 0.18)
	m.roughness = 0.05
	m.metallic = 0.3
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cache["glass"] = m
	return m

# ---- named materials used by the builder ----
static func floor_tile() -> Material: return pbr("floor_tile", "floor_terrazzo", Color.WHITE, 0.33)
static func floor_lino() -> Material: return pbr("floor_lino", "floor_linoleum", Color.WHITE, 0.3)
static func floor_wood() -> Material: return pbr("floor_wood", "wood_parquet", Color.WHITE, 0.35)
static func floor_gym() -> Material: return pbr("floor_gym", "wood_gym", Color.WHITE, 0.25)
static func floor_concrete() -> Material: return pbr("floor_concrete", "concrete", Color.WHITE, 0.25)
static func wall_upper() -> Material: return pbr("wall_upper", "wall_plaster", Color(1, 0.98, 0.93), 0.4)
static func wall_paint(c: Color) -> Material: return pbr("paint_" + c.to_html(false), "wall_plaster", c, 0.4, 0.0, 0.4)
static func ceiling() -> Material: return pbr("ceiling", "ceiling_tile", Color.WHITE, 0.5)
static func concrete() -> Material: return pbr("concrete", "concrete", Color.WHITE, 0.3)
static func concrete_dark() -> Material: return pbr("concrete_dark", "concrete_dark", Color.WHITE, 0.3)
static func facade() -> Material: return pbr("facade", "facade_plaster", Color.WHITE, 0.25)
static func facade_base() -> Material: return pbr("facade_base", "facade_plaster", Color(0.55, 0.42, 0.38), 0.25)
static func wood() -> Material: return pbr("wood", "wood_furniture", Color.WHITE, 1.2)
static func wood_dark() -> Material: return pbr("wood_dark", "wood_dark", Color.WHITE, 1.2)
static func locker() -> Material: return pbr("locker", "metal_locker", Color.WHITE, 1.0, 0.35)
static func metal() -> Material: return pbr("metal", "metal_grey", Color.WHITE, 1.0, 0.5)
static func metal_green() -> Material: return pbr("metal_green", "metal_green", Color.WHITE, 1.0, 0.3)
static func chalkboard() -> Material: return pbr("chalkboard", "chalkboard", Color.WHITE, 0.6)
static func curtain() -> Material: return pbr("curtain", "fabric_curtain", Color.WHITE, 0.8)
static func asphalt() -> Material: return pbr("asphalt", "asphalt", Color.WHITE, 0.15)
static func grass() -> Material: return pbr("grass", "grass", Color.WHITE, 0.2)
static func black_metal() -> Material: return solid("black_metal", Color(0.06, 0.06, 0.065), 0.45, 0.6)
static func steel() -> Material: return solid("steel", Color(0.6, 0.62, 0.64), 0.35, 0.8)
static func plastic_dark() -> Material: return solid("plastic_dark", Color(0.08, 0.08, 0.09), 0.5)
static func plastic_beige() -> Material: return solid("plastic_beige", Color(0.78, 0.75, 0.68), 0.55)
static func white_enamel() -> Material: return solid("white_enamel", Color(0.86, 0.86, 0.83), 0.35)
static func radiator() -> Material: return solid("radiator", Color(0.82, 0.81, 0.78), 0.5, 0.2)
static func rubber() -> Material: return solid("rubber", Color(0.12, 0.12, 0.13), 0.9)
static func mat_blue() -> Material: return solid("mat_blue", Color(0.12, 0.22, 0.42), 0.85)
static func paper() -> Material: return solid("paper", Color(0.88, 0.86, 0.8), 0.9)
static func book(i: int) -> Material:
	var cols := [Color(0.42, 0.1, 0.08), Color(0.1, 0.2, 0.38), Color(0.12, 0.3, 0.15), Color(0.5, 0.38, 0.12), Color(0.25, 0.22, 0.2), Color(0.55, 0.5, 0.42)]
	return solid("book" + str(i % cols.size()), cols[i % cols.size()], 0.85)
static func lamp_on() -> Material: return glow("lamp_on", Color(1.0, 0.96, 0.86), 2.2)
static func lamp_off() -> Material: return solid("lamp_off", Color(0.75, 0.75, 0.72), 0.3)
static func screen_off() -> Material: return solid("screen_off", Color(0.02, 0.025, 0.03), 0.15, 0.2)
static func screen_on() -> Material: return glow("screen_on", Color(0.35, 0.6, 0.75), 1.4)
static func plant() -> Material: return solid("plant", Color(0.16, 0.3, 0.12), 0.8)
static func soil() -> Material: return solid("soil", Color(0.2, 0.14, 0.1), 1.0)
static func red_paint() -> Material: return solid("red_paint", Color(0.6, 0.06, 0.05), 0.4, 0.2)
