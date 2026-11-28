extends Node
## Persistent settings (user://settings.cfg): display, graphics, audio, controls, gameplay + input map.

signal changed

const PATH := "user://settings.cfg"
const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
const PRESETS := {
	"Low": {"shadows": 1, "sdfgi": false, "ssao": false, "ssil": false, "ssr": false, "volumetric": false, "glow": true, "scale": 0.75, "msaa": 0, "taa": false, "draw": 220.0},
	"Medium": {"shadows": 2, "sdfgi": false, "ssao": true, "ssil": false, "ssr": false, "volumetric": true, "glow": true, "scale": 0.9, "msaa": 0, "taa": false, "draw": 320.0},
	"High": {"shadows": 3, "sdfgi": true, "ssao": true, "ssil": false, "ssr": true, "volumetric": true, "glow": true, "scale": 1.0, "msaa": 1, "taa": false, "draw": 450.0},
	"Ultra": {"shadows": 4, "sdfgi": true, "ssao": true, "ssil": true, "ssr": true, "volumetric": true, "glow": true, "scale": 1.0, "msaa": 2, "taa": true, "draw": 600.0},
}
const ACTIONS := {  # action: [label, keys..., joypad]
	"move_forward": ["Move Forward", KEY_W], "move_back": ["Move Back", KEY_S], "move_left": ["Move Left", KEY_A], "move_right": ["Move Right", KEY_D],
	"sprint": ["Sprint", KEY_SHIFT], "crouch": ["Crouch", KEY_C], "jump": ["Jump / Vault / Climb", KEY_SPACE], "interact": ["Interact", KEY_E],
	"attack": ["Attack", -MOUSE_BUTTON_LEFT], "heavy": ["Heavy Attack", KEY_F], "block": ["Block", -MOUSE_BUTTON_RIGHT], "dodge": ["Dodge", KEY_Q],
	"inventory": ["Inventory", KEY_TAB], "map": ["Map", KEY_M], "journal": ["Journal", KEY_J], "missions": ["Missions", KEY_O],
	"use_item": ["Quick Heal", KEY_H], "flashlight": ["Flashlight", KEY_L], "camera_toggle": ["Switch Camera", KEY_V], "pause": ["Pause", KEY_ESCAPE],
	"choice_1": ["Dialogue 1", KEY_1], "choice_2": ["Dialogue 2", KEY_2], "choice_3": ["Dialogue 3", KEY_3], "choice_4": ["Dialogue 4", KEY_4],
	"quicksave": ["Quick Save", KEY_F5], "quickload": ["Quick Load", KEY_F9],
}
const PAD := {"jump": JOY_BUTTON_A, "crouch": JOY_BUTTON_B, "interact": JOY_BUTTON_X, "inventory": JOY_BUTTON_Y, "attack": JOY_BUTTON_RIGHT_SHOULDER,
	"block": JOY_BUTTON_LEFT_SHOULDER, "sprint": JOY_BUTTON_LEFT_STICK, "pause": JOY_BUTTON_START, "map": JOY_BUTTON_BACK, "dodge": JOY_BUTTON_RIGHT_STICK,
	"use_item": JOY_BUTTON_DPAD_DOWN, "flashlight": JOY_BUTTON_DPAD_UP, "journal": JOY_BUTTON_DPAD_LEFT, "missions": JOY_BUTTON_DPAD_RIGHT}

var v = {
	"window_mode": "Fullscreen", "resolution": 3, "vsync": true, "max_fps": 0, "preset": "High", "fov": 72.0,
	"shadows": 3, "sdfgi": true, "ssao": true, "ssil": false, "ssr": true, "volumetric": true, "glow": true, "scale": 1.0, "msaa": 1, "taa": false, "draw": 450.0,
	"master": 0.85, "music": 0.6, "sfx": 0.9, "ambience": 0.8, "voice": 0.9,
	"sens": 1.0, "pad_sens": 1.0, "invert_y": false, "subtitles": true, "hints": true, "shake": true, "time_scale": 1.0, "difficulty": "Normal", "brightness": 1.0,
	"binds": {}, "mp_address": "127.0.0.1", "mp_name": "Inmate",
}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_cfg(); build_input(); apply_display(); apply_audio()

func load_cfg() -> void:
	var c = ConfigFile.new()
	if c.load(PATH) != OK: return
	for k in v.keys():
		if c.has_section_key("s", k): v[k] = c.get_value("s", k)

func save_cfg() -> void:
	var c = ConfigFile.new()
	for k in v.keys(): c.set_value("s", k, v[k])
	c.save(PATH)

func set_value(k: String, val) -> void:
	v[k] = val
	if k in ["window_mode", "resolution", "vsync", "max_fps", "scale", "msaa", "taa"]: apply_display()
	if k in ["master", "music", "sfx", "ambience", "voice"]: apply_audio()
	save_cfg(); changed.emit()

func apply_preset(name: String) -> void:
	v.preset = name
	for k in PRESETS[name]: v[k] = PRESETS[name][k]
	apply_display(); save_cfg(); changed.emit()

func apply_display() -> void:
	if DisplayServer.get_name() == "headless": return
	var w = get_window()
	match v.window_mode:
		"Fullscreen": w.mode = Window.MODE_FULLSCREEN
		"Exclusive Fullscreen": w.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		"Borderless": w.mode = Window.MODE_WINDOWED; w.borderless = true; w.size = DisplayServer.screen_get_size(); w.position = Vector2i.ZERO
		_:
			w.mode = Window.MODE_WINDOWED; w.borderless = false
			var r: Vector2i = RESOLUTIONS[clampi(int(v.resolution), 0, RESOLUTIONS.size() - 1)]
			w.size = r; w.position = (DisplayServer.screen_get_size() - r) / 2
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if v.vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = int(v.max_fps)
	var vp = get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if float(v.scale) < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = float(v.scale)
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(int(v.msaa), 0, 2)]
	vp.use_taa = bool(v.taa)
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if not v.taa else Viewport.SCREEN_SPACE_AA_DISABLED

func apply_audio() -> void:
	for b in ["Master", "Music", "SFX", "Ambience", "Voice"]:
		var i = AudioServer.get_bus_index(b)
		if i >= 0: AudioServer.set_bus_volume_db(i, linear_to_db(maxf(0.0001, float(v[b.to_lower()]))))

# ---------------------------------------------------------------- input
func build_input() -> void:
	for a in ACTIONS:
		if not InputMap.has_action(a): InputMap.add_action(a, 0.3)
		InputMap.action_erase_events(a)
		var code = v.binds.get(a, ACTIONS[a][1])
		InputMap.action_add_event(a, make_event(code))
		if PAD.has(a):
			var jb = InputEventJoypadButton.new(); jb.button_index = PAD[a]; InputMap.action_add_event(a, jb)
	for pair in [["move_forward", JOY_AXIS_LEFT_Y, -1.0], ["move_back", JOY_AXIS_LEFT_Y, 1.0], ["move_left", JOY_AXIS_LEFT_X, -1.0], ["move_right", JOY_AXIS_LEFT_X, 1.0], ["sprint", JOY_AXIS_TRIGGER_LEFT, 1.0], ["attack", JOY_AXIS_TRIGGER_RIGHT, 1.0]]:
		var ja = InputEventJoypadMotion.new(); ja.axis = pair[1]; ja.axis_value = pair[2]; InputMap.action_add_event(pair[0], ja)
	for extra in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var jb = InputEventJoypadButton.new(); jb.button_index = extra[1]; InputMap.action_add_event(extra[0], jb)

func make_event(code) -> InputEvent:
	if int(code) < 0:
		var m = InputEventMouseButton.new(); m.button_index = -int(code); return m
	var k = InputEventKey.new(); k.physical_keycode = int(code); return k

func rebind(action: String, ev: InputEvent) -> void:
	var code = 0
	if ev is InputEventKey: code = ev.physical_keycode if ev.physical_keycode != 0 else ev.keycode
	elif ev is InputEventMouseButton: code = -ev.button_index
	else: return
	v.binds[action] = code; build_input(); save_cfg(); changed.emit()

func reset_binds() -> void:
	v.binds = {}; build_input(); save_cfg(); changed.emit()

func bind_label(action: String) -> String:
	var code = v.binds.get(action, ACTIONS[action][1])
	if int(code) < 0: return ["", "LMB", "RMB", "MMB"][clampi(-int(code), 0, 3)] if -int(code) <= 3 else "Mouse %d" % -int(code)
	return OS.get_keycode_string(int(code))
