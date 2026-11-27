class_name MatLib
## Material library: baked Blender PBR sets -> world-triplanar StandardMaterial3D, plus special materials.

const TEX := "res://assets/textures/"
static var cache = {}

## name: [texture set, world-space scale (tiles per metre), tint]
const DEF := {
	"concrete_floor": ["concrete_floor", 0.25, Color(1, 1, 1)], "concrete_raw": ["concrete_raw", 0.2, Color(1.3, 1.28, 1.25)], "concrete_dark": ["concrete_dark", 0.25, Color(1, 1, 1)],
	"cinder_paint": ["cinder_paint", 0.5, Color(1, 1, 1)], "cinder_cream": ["cinder_paint", 0.5, Color(1.0, 0.95, 0.82)], "cinder_green": ["cinder_paint", 0.5, Color(0.42, 0.6, 0.5)],
	"cinder_blue": ["cinder_paint", 0.5, Color(0.42, 0.52, 0.7)], "cinder_white": ["cinder_paint", 0.5, Color(0.95, 0.96, 0.95)], "cinder_grey": ["cinder_paint", 0.5, Color(0.62, 0.62, 0.6)],
	"cinder_rust": ["cinder_paint", 0.5, Color(0.7, 0.5, 0.35)], "metal_paint": ["metal_paint", 0.5, Color(1, 1, 1)], "metal_bare": ["metal_bare", 0.6, Color(1, 1, 1)],
	"metal_yellow": ["metal_paint", 0.5, Color(2.6, 2.0, 0.4)], "metal_red": ["metal_paint", 0.5, Color(1.9, 0.45, 0.35)], "metal_green": ["metal_paint", 0.5, Color(0.75, 1.15, 0.8)],
	"tiles_white": ["tiles_white", 0.5, Color(1, 1, 1)], "tiles_green": ["tiles_green", 0.5, Color(1, 1, 1)], "brick": ["brick", 0.33, Color(1, 1, 1)],
	"asphalt": ["asphalt", 0.15, Color(1, 1, 1)], "grass": ["grass", 0.12, Color(1, 1, 1)], "dirt": ["dirt", 0.2, Color(1, 1, 1)], "wood": ["wood", 0.5, Color(1, 1, 1)],
	"wood_dark": ["wood", 0.5, Color(0.45, 0.4, 0.38)], "fabric": ["fabric", 1.5, Color(1, 1, 1)], "mattress": ["fabric", 1.2, Color(0.75, 0.72, 0.6)],
	"blanket": ["fabric", 1.2, Color(0.28, 0.32, 0.25)], "linen": ["fabric", 1.2, Color(0.95, 0.94, 0.9)], "tunnel_brick": ["tunnel_brick", 0.33, Color(1, 1, 1)],
	"roof": ["roof", 0.2, Color(1, 1, 1)], "cardboard": ["concrete_raw", 1.0, Color(1.3, 0.95, 0.6)], "leather": ["fabric", 2.0, Color(0.15, 0.1, 0.07)],
	"blue_paint": ["metal_paint", 0.5, Color(0.35, 0.6, 1.6)], "car_paint": ["metal_bare", 0.3, Color(0.5, 0.08, 0.08)], "rock": ["concrete_raw", 0.5, Color(0.85, 0.83, 0.8)],
	"bark": ["wood", 0.8, Color(0.35, 0.28, 0.22)], "book": ["fabric", 2.0, Color(0.5, 0.2, 0.15)], "court": ["asphalt", 0.15, Color(1.9, 1.5, 1.2)],
}

static func get_mat(name: String) -> Material:
	if cache.has(name): return cache[name]
	var m: Material = _make(name)
	cache[name] = m
	return m

static func _tex(set_name: String, kind: String) -> Texture2D:
	var p = TEX + "%s_%s.png" % [set_name, kind]
	return load(p) if ResourceLoader.exists(p) else null

static func _make(name: String) -> Material:
	var m = StandardMaterial3D.new()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if DEF.has(name):
		var d: Array = DEF[name]
		m.albedo_texture = _tex(d[0], "albedo"); m.albedo_color = d[2]
		m.normal_enabled = true; m.normal_texture = _tex(d[0], "normal"); m.normal_scale = 1.0
		m.roughness_texture = _tex(d[0], "rough"); m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED; m.roughness = 1.0
		m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3.ONE * float(d[1]); m.uv1_triplanar_sharpness = 6.0
		if name.begins_with("metal") or name in ["car_paint"]: m.metallic = 0.55 if name != "metal_bare" else 0.85
		if name == "car_paint": m.clearcoat_enabled = true; m.clearcoat = 1.0; m.roughness = 0.6
		return m
	match name:
		"steel", "chrome":
			m.albedo_color = Color(0.62, 0.63, 0.64) if name == "steel" else Color(0.85, 0.85, 0.86); m.metallic = 1.0; m.roughness = 0.35 if name == "steel" else 0.12
			m.normal_enabled = true; m.normal_texture = _tex("metal_bare", "normal"); m.uv1_triplanar = true; m.uv1_scale = Vector3.ONE * 2.0
		"porcelain": m.albedo_color = Color(0.85, 0.85, 0.82); m.roughness = 0.08; m.clearcoat_enabled = true
		"glass":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.albedo_color = Color(0.55, 0.65, 0.68, 0.22); m.roughness = 0.05; m.metallic = 0.3
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"chainlink":
			m.albedo_texture = load(TEX + "chainlink.png"); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR; m.alpha_scissor_threshold = 0.4
			m.cull_mode = BaseMaterial3D.CULL_DISABLED; m.metallic = 0.7; m.roughness = 0.45; m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3.ONE * 0.6
		"rubber", "plastic_black": m.albedo_color = Color(0.03, 0.03, 0.03); m.roughness = 0.75
		"plastic_white": m.albedo_color = Color(0.78, 0.78, 0.75); m.roughness = 0.4
		"paper": m.albedo_color = Color(0.85, 0.82, 0.72); m.roughness = 0.9
		"foliage":
			m.albedo_color = Color(0.09, 0.15, 0.06); m.roughness = 0.9; m.normal_enabled = true; m.normal_texture = _tex("grass", "normal")
			m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3.ONE * 0.6
		"screen": m.albedo_color = Color(0.02, 0.04, 0.035); m.emission_enabled = true; m.emission = Color(0.12, 0.35, 0.3); m.emission_energy_multiplier = 0.6; m.roughness = 0.15
		"lamp", "lamp_cold": m.albedo_color = Color(1, 1, 1); m.emission_enabled = true; m.emission = Color(1.0, 0.92, 0.78) if name == "lamp" else Color(0.85, 0.93, 1.0); m.emission_energy_multiplier = 6.0
		"lamp_red": m.albedo_color = Color(1, 0.1, 0.05); m.emission_enabled = true; m.emission = Color(1, 0.08, 0.04); m.emission_energy_multiplier = 5.0
		"water":
			m.albedo_color = Color(0.05, 0.08, 0.07, 0.88); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.metallic = 0.2; m.roughness = 0.04
			m.normal_enabled = true; m.normal_texture = _tex("concrete_floor", "normal"); m.uv1_triplanar = true; m.uv1_world_triplanar = true; m.uv1_scale = Vector3.ONE * 0.08
		"blackout": m.albedo_color = Color(0, 0, 0)
		_: m.albedo_color = Color(0.5, 0.5, 0.5); m.roughness = 0.8
	return m

## Replace imported GLB surface materials by name with library materials (keeps colour for unlisted ones).
static func apply_to_mesh(mesh: Mesh) -> void:
	for i in mesh.get_surface_count():
		var om = mesh.surface_get_material(i)
		var n = om.resource_name if om else ""
		n = n.get_slice(".", 0)
		if DEF.has(n) or n in ["steel", "chrome", "porcelain", "glass", "chainlink", "rubber", "plastic_black", "plastic_white", "paper", "foliage", "screen", "lamp", "lamp_red"]:
			var lm = get_mat(n)
			if n in ["metal_paint", "metal_yellow", "metal_red", "metal_green", "wood", "wood_dark", "fabric", "mattress", "blanket", "linen", "leather", "cardboard", "blue_paint", "book", "car_paint", "bark", "rock"]:
				lm = obj_variant(n)
			mesh.surface_set_material(i, lm)

## Object-space triplanar variant (for props that move or are instanced: no texture swimming).
static func obj_variant(base: String) -> Material:
	var key = base + "#obj"
	if cache.has(key): return cache[key]
	var m: StandardMaterial3D = get_mat(base).duplicate()
	m.uv1_world_triplanar = false
	cache[key] = m
	return m

## Character materials: realistic skin (subsurface scattering), fabric, hair, eyes.
static func character_material(om: Material, tint := Color(1, 1, 1)) -> Material:
	var n = om.resource_name.get_slice(".", 0) if om else ""
	var base = Color(0.5, 0.5, 0.5)
	if om is StandardMaterial3D: base = (om as StandardMaterial3D).albedo_color
	var m = StandardMaterial3D.new()
	match n:
		"Skin", "Tattoo", "StubbleMat":
			m.albedo_color = base; m.roughness = 0.52; m.subsurf_scatter_enabled = true; m.subsurf_scatter_strength = 0.35; m.subsurf_scatter_skin_mode = true
			m.normal_enabled = true; m.normal_texture = _tex("skin_detail", "normal"); m.normal_scale = 0.35; m.uv1_triplanar = true; m.uv1_scale = Vector3.ONE * 14.0
			m.rim_enabled = true; m.rim = 0.15; m.rim_tint = 0.6; m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
		"Top", "Bottom", "Clothes", "Tie", "Stencil":
			m.albedo_color = base * tint; m.roughness = 0.92; m.normal_enabled = true; m.normal_texture = _tex("fabric", "normal"); m.normal_scale = 0.8
			m.albedo_texture = _tex("fabric", "albedo"); m.uv1_triplanar = true; m.uv1_scale = Vector3.ONE * 6.0; m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"Hair": m.albedo_color = base; m.roughness = 0.62; m.normal_enabled = true; m.normal_texture = _tex("fabric", "normal"); m.uv1_triplanar = true; m.uv1_scale = Vector3.ONE * 30.0; m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"Eye": m.albedo_color = Color(0.62, 0.58, 0.54); m.roughness = 0.04; m.clearcoat_enabled = true
		"Iris", "Pupil": m.albedo_color = base; m.roughness = 0.05; m.clearcoat_enabled = true
		"Shoes", "Leather": m.albedo_color = base; m.roughness = 0.45; m.metallic = 0.0
		"Metal": m.albedo_color = base; m.metallic = 1.0; m.roughness = 0.3
		"Mouth": m.albedo_color = base; m.roughness = 0.7
		_: m.albedo_color = base; m.roughness = 0.7
	return m
