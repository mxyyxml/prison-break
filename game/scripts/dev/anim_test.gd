extends SceneTree
## Dev harness: renders a character playing clips. godot --path . -s scripts/dev/anim_test.gd -- <char> <out_dir> [clip,clip...]
var cm: CharModel
var cam: Camera3D
var queue: Array = []
var t := 0.0
var shots := []
var out := ""
func _init():
	var args := OS.get_cmdline_user_args()
	var who: String = args[0] if args.size() > 0 else "malik"
	out = args[1] if args.size() > 1 else "/tmp/anim"
	DirAccess.make_dir_recursive_absolute(out)
	queue = (args[2].split(",") if args.size() > 2 else ["idle", "walk", "run", "sprint", "crouch_walk", "jab", "hook", "sit", "getup", "pickup", "lean", "guard_idle"]) as Array
	var root := Node3D.new(); get_root().add_child(root)
	var we := WorldEnvironment.new(); var env := Environment.new(); env.background_mode = Environment.BG_COLOR; env.background_color = Color(0.35, 0.37, 0.4)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.ambient_light_color = Color(0.5, 0.5, 0.55); env.ambient_light_energy = 0.6; env.tonemap_mode = Environment.TONE_MAPPER_ACES
	we.environment = env; root.add_child(we)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-40, 30, 0); sun.light_energy = 1.6; sun.shadow_enabled = true; root.add_child(sun)
	var fl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(20, 20); fl.mesh = pm; root.add_child(fl)
	cm = CharModel.new(); root.add_child(cm); cm.setup(who)
	cam = Camera3D.new(); root.add_child(cam); cam.fov = 40
	cm.look_target = Vector3(0.6, 1.7, -3)
	_next()
func _next():
	if queue.is_empty(): quit(); return
	var c: String = queue.pop_front(); t = 0.0
	if AnimLib.meta.get("loops", []).has(c): cm.play(c, 0.0) 
	else: cm.play("idle", 0.0); cm.shot(c)
	shots = [[0.35, c + "_a"], [0.8, c + "_b"]]
	if c == "idle": shots.append([1.2, "face_idle"]); shots.append([1.5, "face_talk"]); cm.say("I am not going to die in here, man.")
	if c in ["walk", "run", "sprint"]: shots = [[0.4, c + "_a"], [0.55, c + "_b"], [0.7, c + "_side"]]
func _process(dt: float) -> bool:
	t += dt
	var side := shots.size() > 0 and String(shots[0][1]).ends_with("_side")
	var face := shots.size() > 0 and String(shots[0][1]).begins_with("face")
	var hy: float = cm.info.get("height", 1.8) - 0.12
	cam.position = Vector3(0.25, hy + 0.02, -0.75) if face else (Vector3(5.5, 1.0, 0) if side else Vector3(2.0, 1.0, -5.2))
	cam.look_at(Vector3(0, hy, 0) if face else Vector3(0, 0.95, 0))
	if shots.size() > 0 and t >= shots[0][0]:
		var img := get_root().get_texture().get_image(); img.save_png("%s/%s.png" % [out, shots[0][1]]); shots.pop_front()
		if shots.is_empty(): _next()
	return false
