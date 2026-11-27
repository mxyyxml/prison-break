class_name Door
extends Node3D
## Swinging doors, sliding cell doors and gates. Physical collider follows the open state.

var kind = "swing"            # swing | bars | gate
var axis = "x"                # x: panel spans X; z: panel spans Z
var width = 1.2
var height = 2.4
var locked = ""               # "" or lock id
var door_name = "Door"
var auto = false              # opens itself for NPCs
var schedule = ""             # "cell" -> follows cell schedule
var cell = ""
var is_open = false
var t = 0.0
var close_timer = 0.0
var nav_a: Dictionary = {}
var nav_b: Dictionary = {}
var pivot: Node3D
var body: StaticBody3D
var shape: CollisionShape3D

func setup(b: LevelBuilder, center: Vector3, ax: String, w: float, h: float, k: String, opts := {}) -> Door:
	kind = k; axis = ax; width = w; height = h
	locked = opts.get("locked", ""); door_name = opts.get("name", "Door"); auto = opts.get("auto", false)
	schedule = opts.get("schedule", ""); cell = opts.get("cell", "")
	position = center
	if axis == "z": rotation.y = -PI / 2
	pivot = Node3D.new(); pivot.position = Vector3(-w / 2.0, 0, 0); add_child(pivot)
	match kind:
		"bars": b.prop_node("cell_door", Transform3D(Basis().scaled(Vector3(w / 1.1, h / 3.2, 1)), Vector3.ZERO), pivot)
		"gate": b.prop_node("gate_sliding", Transform3D(Basis().scaled(Vector3(w / 4.0, h / 4.0, 1)), Vector3(w / 2.0, 0, 0)), pivot)
		_: b.prop_node("metal_door", Transform3D(Basis().scaled(Vector3(w / 1.0, h / 2.2, 1)), Vector3.ZERO), pivot)
	body = StaticBody3D.new(); body.collision_layer = 8 if kind != "swing" else 1; body.collision_mask = 0
	shape = CollisionShape3D.new(); var bs = BoxShape3D.new(); bs.size = Vector3(w, h, 0.16); shape.shape = bs; shape.position = Vector3(w / 2.0, h / 2.0, 0)
	body.add_child(shape); pivot.add_child(body)
	body.set_meta("door", self)
	if not opts.get("no_nav", false):
		var n = basis.z
		nav_a = b.nav(center.x + n.x * 1.1, center.y, center.z + n.z * 1.1, "door"); nav_b = b.nav(center.x - n.x * 1.1, center.y, center.z - n.z * 1.1, "door")
		b.link(nav_a, nav_b); nav_a.door = self; nav_b.door = self
	b.doors.append(self)
	return self

func set_open(v: bool, sound := true) -> void:
	if v == is_open: return
	is_open = v
	if sound: Sound.play("cell_door" if kind == "bars" else "gate" if kind == "gate" else ("door_open" if v else "door_slam"), global_position + Vector3(0, 1.2, 0), -2.0)
	if v: close_timer = 4.0

func _process(dt: float) -> void:
	var target = 1.0 if is_open else 0.0
	if t != target:
		t = move_toward(t, target, dt * (0.7 if kind != "swing" else 2.2))
		var e = t * t * (3.0 - 2.0 * t)
		if kind == "swing": pivot.rotation.y = -e * 1.55
		else: pivot.position.x = -width / 2.0 + e * width * 0.95
		shape.disabled = t > 0.6
	if auto and is_open and close_timer > 0:
		close_timer -= dt
		if close_timer <= 0: set_open(false)
