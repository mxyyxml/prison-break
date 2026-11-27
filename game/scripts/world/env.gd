class_name WorldEnv
extends Node3D
## Sky, sun/moon, day-night cycle, volumetric fog, weather (rain, storms, lightning), quality settings.

var env: Environment
var we: WorldEnvironment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var rain: GPUParticles3D
var splash: GPUParticles3D
var flash = 0.0
var thunder_t = 8.0
var world: PrisonWorld
var cam: Camera3D

func setup(w: PrisonWorld) -> void:
	world = w
	env = Environment.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_curve = 0.12; sky_mat.ground_curve = 0.05; sky_mat.sun_angle_max = 25; sky_mat.sun_curve = 0.08
	var sky = Sky.new(); sky.sky_material = sky_mat; sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; env.ambient_light_sky_contribution = 0.85; env.ambient_light_energy = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES; env.tonemap_exposure = 1.0; env.tonemap_white = 6.0
	env.glow_enabled = true; env.glow_intensity = 0.55; env.glow_bloom = 0.08; env.glow_hdr_threshold = 1.4; env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.ssao_enabled = true; env.ssao_radius = 1.4; env.ssao_intensity = 2.2; env.ssao_power = 1.6; env.ssao_light_affect = 0.15
	env.ssr_enabled = true; env.ssr_max_steps = 48; env.ssr_fade_in = 0.15; env.ssr_fade_out = 2.0
	env.sdfgi_enabled = true; env.sdfgi_use_occlusion = true; env.sdfgi_cascades = 4; env.sdfgi_min_cell_size = 0.25; env.sdfgi_energy = 0.9; env.sdfgi_bounce_feedback = 0.4
	env.volumetric_fog_enabled = true; env.volumetric_fog_density = 0.012; env.volumetric_fog_albedo = Color(0.82, 0.84, 0.88); env.volumetric_fog_length = 96.0
	env.volumetric_fog_anisotropy = 0.55; env.volumetric_fog_ambient_inject = 0.35; env.volumetric_fog_sky_affect = 0.25; env.volumetric_fog_temporal_reprojection_enabled = true
	env.fog_enabled = true; env.fog_light_color = Color(0.55, 0.6, 0.68); env.fog_density = 0.0016; env.fog_aerial_perspective = 0.4; env.fog_sky_affect = 0.15
	env.adjustment_enabled = true; env.adjustment_contrast = 1.08; env.adjustment_saturation = 0.82; env.adjustment_brightness = 1.0
	we = WorldEnvironment.new(); we.environment = env
	var ca = CameraAttributesPractical.new(); ca.auto_exposure_enabled = false; ca.auto_exposure_scale = 0.35; ca.auto_exposure_speed = 0.8
	ca.auto_exposure_min_sensitivity = 60.0; ca.auto_exposure_max_sensitivity = 900.0
	we.camera_attributes = ca
	add_child(we)
	sun = DirectionalLight3D.new(); sun.shadow_enabled = true; sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 160.0; sun.shadow_blur = 1.2; sun.light_angular_distance = 0.6; sun.shadow_bias = 0.03; sun.shadow_normal_bias = 1.2
	sun.light_volumetric_fog_energy = 1.4
	add_child(sun)
	moon = DirectionalLight3D.new(); moon.light_color = Color(0.55, 0.65, 0.9); moon.light_energy = 0.12; moon.shadow_enabled = true; moon.directional_shadow_max_distance = 80.0
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS; moon.rotation = Vector3(-1.0, 0.6, 0); add_child(moon)
	_make_rain()
	apply_settings()
	Settings.changed.connect(apply_settings)

func apply_settings() -> void:
	var v: Dictionary = Settings.v
	sun.shadow_enabled = int(v.shadows) > 0
	sun.directional_shadow_max_distance = [0.0, 60.0, 110.0, 160.0, 240.0][clampi(int(v.shadows), 0, 4)]
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096, 4096, 8192][clampi(int(v.shadows), 0, 4)], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([0, 1, 2, 3, 4][clampi(int(v.shadows), 0, 4)])
	RenderingServer.positional_soft_shadow_filter_set_quality([0, 1, 2, 3, 4][clampi(int(v.shadows), 0, 4)])
	env.sdfgi_enabled = bool(v.sdfgi); env.ssao_enabled = bool(v.ssao); env.ssil_enabled = bool(v.ssil); env.ssr_enabled = bool(v.ssr)
	env.volumetric_fog_enabled = bool(v.volumetric); env.glow_enabled = bool(v.glow)
	env.adjustment_brightness = float(v.brightness)
	if world:
		for l in world.b.lights: (l as OmniLight3D).distance_fade_begin = float(v.draw) * 0.1 + 20.0
	if cam: cam.far = float(v.draw) + 200.0

func _make_rain() -> void:
	rain = GPUParticles3D.new(); rain.amount = 14000; rain.lifetime = 1.1; rain.visibility_aabb = AABB(Vector3(-30, -20, -30), Vector3(60, 40, 60)); rain.local_coords = false
	var pm = ParticleProcessMaterial.new(); pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX; pm.emission_box_extents = Vector3(28, 1, 28)
	pm.direction = Vector3(0.12, -1, 0.05); pm.spread = 2.0; pm.initial_velocity_min = 22; pm.initial_velocity_max = 28; pm.gravity = Vector3(0, -9.8, 0)
	pm.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	rain.process_material = pm
	var qm = QuadMesh.new(); qm.size = Vector2(0.006, 0.32)
	var rm = StandardMaterial3D.new(); rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; rm.albedo_color = Color(0.7, 0.75, 0.82, 0.18); rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y; rm.billboard_keep_scale = true
	qm.material = rm; rain.draw_pass_1 = qm; rain.emitting = false; rain.position = Vector3(0, 18, 0)
	add_child(rain)
	var col = GPUParticlesCollisionHeightField3D.new(); col.size = Vector3(60, 40, 60); col.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512; col.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	col.follow_camera_enabled = true; add_child(col)

## Called every frame with the camera; time comes from GS.
func update(dt: float, camera: Camera3D, indoors: bool) -> void:
	cam = camera
	var m = GS.minute(); var h = m / 60.0
	# sun path: rises ~06:00 in the east (+x), sets ~19:30 west
	var day_t = (h - 6.0) / 13.5
	var elev = sin(clampf(day_t, -0.2, 1.2) * PI) * 1.15
	sun.rotation = Vector3(-maxf(elev, 0.02), deg_to_rad(-60) + day_t * PI * 0.9, 0)
	var dl = GS.daylight()
	var dusk = clampf(1.0 - absf(day_t - 0.5) * 2.0, 0, 1)
	var warm = Color(1.0, 0.62, 0.38).lerp(Color(1.0, 0.95, 0.88), smoothstep(0.0, 0.35, dusk))
	var storm: float = GS.weather.storm; var rainv: float = GS.weather.rain
	sun.light_color = warm
	sun.light_energy = dl * 2.4 * (1.0 - 0.75 * storm) * (1.0 - 0.45 * rainv) + flash * 6.0
	sun.visible = dl > 0.01 or flash > 0
	moon.light_energy = (1.0 - dl) * 0.3 * (1.0 - 0.5 * storm)
	moon.visible = dl < 0.6
	var sky_top = Color(0.08, 0.2, 0.42).lerp(Color(0.32, 0.4, 0.5), rainv).lerp(Color(0.03, 0.04, 0.07), 1.0 - dl)
	var horizon = Color(0.62, 0.66, 0.7).lerp(Color(0.85, 0.5, 0.3), (1.0 - dusk) * dl).lerp(Color(0.07, 0.08, 0.1), 1.0 - dl).lerp(Color(0.25, 0.27, 0.3) * maxf(dl, 0.1), rainv * 0.8)
	sky_mat.sky_top_color = sky_top + Color(1, 1, 1) * flash; sky_mat.sky_horizon_color = horizon + Color(1, 1, 1) * flash * 0.6
	sky_mat.ground_horizon_color = horizon * 0.8; sky_mat.ground_bottom_color = horizon * 0.2
	env.ambient_light_energy = lerpf(0.32, 0.85, dl) * (1.0 - 0.2 * storm)
	env.fog_light_color = horizon
	env.fog_density = 0.0005 + GS.weather.fog * 0.003 + rainv * 0.003
	env.volumetric_fog_density = 0.003 + GS.weather.fog * 0.01 + rainv * 0.01 + (1.0 - dl) * 0.006
	env.volumetric_fog_albedo = Color(0.85, 0.87, 0.9).lerp(Color(0.5, 0.55, 0.7), 1.0 - dl)
	env.adjustment_saturation = lerpf(0.82, 0.6, rainv) * lerpf(1.0, 0.75, 1.0 - dl)
	# rain follows the camera
	rain.emitting = rainv > 0.05 and not (camera.global_position.y < -1.5)
	rain.amount_ratio = clampf(rainv, 0.05, 1.0)
	rain.global_position = camera.global_position + Vector3(0, 16, 0)
	# lightning
	flash = maxf(0.0, flash - dt * 3.5)
	if storm > 0.3:
		thunder_t -= dt
		if thunder_t <= 0:
			thunder_t = randf_range(6, 18); flash = 1.0
			get_tree().create_timer(randf_range(0.4, 2.5)).timeout.connect(func(): Sound.play("thunder", null, -2.0 if not indoors else -10.0))
	# interior / exterior lights
	var blk = GS.blackout()
	for l: OmniLight3D in world.b.lights:
		var kind: String = l.get_meta("kind")
		var base: float = l.get_meta("base")
		if blk and kind != "tunnel": l.light_energy = base * (0.08 if kind == "indoor" else 0.0); l.light_color = Color(1, 0.15, 0.1) if kind == "indoor" else l.light_color
		elif kind == "pole" or kind == "outdoor": l.light_energy = base * clampf(1.2 - dl * 1.6, 0, 1)
		elif kind == "indoor": l.light_energy = base * (0.35 if m < 360 or m > 1320 else 0.95)
	# searchlights sweep at night
	var night = dl < 0.15 and not blk
	for s in world.searchlights:
		var sl: SpotLight3D = s.light
		sl.light_energy = 60.0 if night else 0.0
		if night:
			s.phase += dt * s.speed
			var base: Vector3 = s.base
			var target = Vector3(base.x * 0.55 + sin(s.phase) * 40.0, 0, base.z * 0.5 + cos(s.phase * 0.73) * 32.0)
			s.aim = target
			sl.look_at(target, Vector3.UP)
