extends Node
## Audio: buses (with reverb send), pooled 2D/3D one-shots, crossfaded ambience beds, adaptive music.

const SFX_DIR := "res://assets/audio/sfx/"
var _cache = {}
var _variants = {}
var _pool2d: Array[AudioStreamPlayer] = []
var amb = {}            # name -> AudioStreamPlayer
var amb_target = {}
var music_players: Array[AudioStreamPlayer] = []
var music_cur = ""
var music_idx = 0
var world: Node3D

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in ["Music", "SFX", "Ambience", "Voice", "Reverb"]:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus(); var i = AudioServer.bus_count - 1; AudioServer.set_bus_name(i, b); AudioServer.set_bus_send(i, "Master")
	var rv = AudioEffectReverb.new(); rv.room_size = 0.75; rv.damping = 0.4; rv.wet = 0.55; rv.dry = 0.0; rv.spread = 0.8
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Reverb"), rv)
	AudioServer.set_bus_send(AudioServer.get_bus_index("Reverb"), "SFX")
	var lp = AudioEffectLowPassFilter.new(); lp.cutoff_hz = 20000
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Master"), lp)
	var comp = AudioEffectCompressor.new(); comp.threshold = -10; comp.ratio = 3
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Master"), comp)
	Settings.apply_audio()
	for i in 12:
		var p = AudioStreamPlayer.new(); p.bus = "SFX"; add_child(p); _pool2d.append(p)
	for i in 2:
		var m = AudioStreamPlayer.new(); m.bus = "Music"; m.volume_db = -80; add_child(m); music_players.append(m)
	for n in ["block", "cafeteria", "wind", "yard", "rain", "tunnel", "night", "solitary", "river", "office"]:
		var a = AudioStreamPlayer.new(); a.bus = "Ambience"; a.stream = _loop("res://assets/audio/amb/amb_%s.wav" % n); a.volume_db = -80; add_child(a); amb[n] = a; amb_target[n] = 0.0

func _loop(path: String) -> AudioStream:
	var s = load(path)
	if s is AudioStreamWAV:
		s = s.duplicate(); s.loop_mode = AudioStreamWAV.LOOP_FORWARD; s.loop_begin = 0; s.loop_end = int(s.get_length() * s.mix_rate)
	return s

func stream(name: String) -> AudioStream:
	if not _variants.has(name):
		var list = []
		if ResourceLoader.exists(SFX_DIR + name + ".wav"): list.append(load(SFX_DIR + name + ".wav"))
		var i = 0
		while ResourceLoader.exists(SFX_DIR + "%s_%d.wav" % [name, i]):
			list.append(load(SFX_DIR + "%s_%d.wav" % [name, i])); i += 1
		_variants[name] = list
	var l: Array = _variants[name]
	return null if l.is_empty() else l[randi() % l.size()]

## Play a sound. With pos: positional (3D) in the active world, else 2D UI/global.
func play(name: String, pos = null, vol_db := 0.0, pitch := 1.0, unit_size := 6.0, bus := "SFX") -> void:
	var s = stream(name)
	if s == null: return
	if pos != null and world and is_instance_valid(world):
		var p = AudioStreamPlayer3D.new(); p.stream = s; p.bus = bus; p.volume_db = vol_db; p.pitch_scale = pitch * randf_range(0.95, 1.05)
		p.unit_size = unit_size; p.max_distance = unit_size * 18.0; p.attenuation_filter_cutoff_hz = 6000; p.attenuation_filter_db = -18
		world.add_child(p); p.global_position = pos; p.play(); p.finished.connect(p.queue_free)
		return
	for p in _pool2d:
		if not p.playing:
			p.stream = s; p.volume_db = vol_db; p.pitch_scale = pitch; p.bus = bus; p.play(); return

func ui(name: String) -> void: play(name, null, -6.0)

func set_ambience(levels: Dictionary) -> void:
	for k in amb_target: amb_target[k] = levels.get(k, 0.0)

func music(state: String) -> void:
	if state == music_cur: return
	music_cur = state
	var nxt = music_players[(music_idx + 1) % 2]; var cur = music_players[music_idx]
	music_idx = (music_idx + 1) % 2
	if state != "":
		nxt.stream = _loop("res://assets/audio/music/%s.wav" % state); nxt.volume_db = -40; nxt.play()
	var tw = create_tween().set_parallel(true)
	tw.tween_property(cur, "volume_db", -80.0, 2.5)
	if state != "": tw.tween_property(nxt, "volume_db", -6.0, 3.0)

func muffle(on: bool) -> void:
	var fx = AudioServer.get_bus_effect(AudioServer.get_bus_index("Master"), 0) as AudioEffectLowPassFilter
	create_tween().tween_property(fx, "cutoff_hz", 900.0 if on else 20000.0, 0.4)

func _process(dt: float) -> void:
	for k in amb:
		var p: AudioStreamPlayer = amb[k]; var t: float = amb_target[k]
		var cur = db_to_linear(p.volume_db)
		var nv = move_toward(cur, t, dt * 0.5)
		p.volume_db = linear_to_db(maxf(nv, 0.00001))
		if nv > 0.001 and not p.playing: p.play(randf() * 10.0)
		elif nv <= 0.001 and p.playing: p.stop()
