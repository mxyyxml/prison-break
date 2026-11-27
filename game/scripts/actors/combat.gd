class_name Combat
## Shared melee resolution for the player and NPCs.

const MOVES := {
	"jab": {"dmg": 7.0, "reach": 1.35, "stam": 8.0, "impact": 0.16, "dur": 0.42, "anim": "jab"},
	"cross": {"dmg": 10.0, "reach": 1.4, "stam": 11.0, "impact": 0.2, "dur": 0.5, "anim": "cross"},
	"hook": {"dmg": 14.0, "reach": 1.25, "stam": 15.0, "impact": 0.28, "dur": 0.6, "anim": "hook"},
	"uppercut": {"dmg": 18.0, "reach": 1.2, "stam": 20.0, "impact": 0.3, "dur": 0.65, "anim": "uppercut"},
	"baton": {"dmg": 16.0, "reach": 1.6, "stam": 10.0, "impact": 0.3, "dur": 0.65, "anim": "baton"},
}
static var fighters: Array = []   # nodes with: hp, blocking, dodge_t, facing(), take_hit(dmg, attacker, kind)

static func register(f: Node) -> void:
	if not fighters.has(f): fighters.append(f)
static func unregister(f: Node) -> void: fighters.erase(f)

## Returns the target hit (or null). Called at the impact frame of an attack.
static func resolve(attacker: Node3D, kind: String, bonus := 0.0) -> Node3D:
	var mv: Dictionary = MOVES[kind]
	var fwd: Vector3 = attacker.facing()
	var best: Node3D = null; var bd = 9.0
	for f in fighters:
		if f == attacker or not is_instance_valid(f) or f.hp <= 0: continue
		var to: Vector3 = f.global_position - attacker.global_position; to.y = 0
		var d = to.length()
		if d > mv.reach + 0.35 or absf(f.global_position.y - attacker.global_position.y) > 1.2: continue
		if d > 0.05 and fwd.dot(to / d) < 0.45: continue
		if d < bd: bd = d; best = f
	if best == null:
		Sound.play("whoosh", attacker.global_position + Vector3(0, 1.4, 0), -6.0)
		return null
	var dmg: float = mv.dmg + bonus
	if best.dodge_t > 0.0:
		Sound.play("whoosh", best.global_position + Vector3(0, 1.4, 0), -4.0); return null
	var to_att: Vector3 = (attacker.global_position - best.global_position).normalized()
	if best.blocking and best.facing().dot(to_att) > 0.3:
		Sound.play("block", best.global_position + Vector3(0, 1.4, 0)); best.take_hit(dmg * 0.15, attacker, "blocked"); return best
	Sound.play("heavy_hit" if dmg >= 14 else "punch", best.global_position + Vector3(0, 1.5, 0))
	best.take_hit(dmg, attacker, kind)
	return best
