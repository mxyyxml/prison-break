extends Node
## DEADLOCK: THE ESCAPE — cast, schedules, dialogue, missions, documents, escape routes and endings.
##
## Dialogue choices use a tiny effect/condition language:
##   conditions: "has:item:n" "flag:k" "!flag:k" "active:m" "done:m" "!done:m" "op>:id:v" "op<:id:v" "rep>:k:v" "time:a-b" "phase:p" "call:fn"
##   effects:    "flag:k" "unflag:k" "give:item:n" "take:item:n" "rep:k:v" "heat:v" "op:id:v" "start:m" "step:m:obj" "done:m" "trade" "fight" "journal:title|text" "call:fn"

var game: Node

# ======================================================================== CAST
func cast() -> Array:
	var C = []
	var add = func(d: Dictionary): C.append(d)
	add.call({"id": "tomas", "name": "Tomas Vega", "model": "tomas", "role": "inmate", "cell": "A-105", "job": "kitchen", "faction": "", "named": true, "pitch": 1.15, "pers": {"aggr": 0.1, "soc": 0.9, "brave": 0.2, "loyal": 0.4}})
	add.call({"id": "ray", "name": "Raymond \"Old Ray\" Delacroix", "model": "ray", "role": "inmate", "cell": "B-101", "job": "library", "faction": "lifers", "named": true, "pitch": 0.8, "speed": 0.8, "pers": {"aggr": 0.0, "soc": 0.6, "brave": 0.7, "loyal": 0.9}})
	add.call({"id": "lou", "name": "Louis \"Big Lou\" Mercer", "model": "lou", "role": "inmate", "cell": "B-114", "job": "kitchen", "faction": "kitchen", "named": true, "pitch": 0.85, "rank": 2, "pers": {"aggr": 0.4, "soc": 0.7, "brave": 0.6, "loyal": 0.6}, "hp": 130.0, "skill": 0.5})
	add.call({"id": "kane", "name": "Darnell \"Kane\" Kane", "model": "kane", "role": "inmate", "cell": "A-214", "faction": "saints", "named": true, "pitch": 0.75, "rank": 3, "hp": 160.0, "skill": 0.8, "power": 4.0, "pers": {"aggr": 0.9, "soc": 0.5, "brave": 1.0, "loyal": 0.8}})
	add.call({"id": "bruno", "name": "Bruno Kessler", "model": "inmate_e", "role": "inmate", "cell": "A-216", "faction": "saints", "named": true, "pitch": 0.8, "rank": 1, "hp": 120.0, "skill": 0.55, "pers": {"aggr": 0.8, "soc": 0.3, "brave": 0.8, "loyal": 0.8}})
	add.call({"id": "curtis", "name": "Curtis \"Twitch\" Hale", "model": "curtis", "role": "inmate", "cell": "B-209", "faction": "", "named": true, "pitch": 1.1, "hp": 60.0, "pers": {"aggr": 0.05, "soc": 0.2, "brave": 0.05, "loyal": 0.2}})
	add.call({"id": "amos", "name": "Brother Amos", "model": "amos", "role": "inmate", "cell": "B-103", "faction": "lifers", "named": true, "pitch": 0.9, "pers": {"aggr": 0.0, "soc": 0.8, "brave": 0.6, "loyal": 0.7}})
	add.call({"id": "roach", "name": "Roach", "model": "inmate_d", "role": "inmate", "cell": "B-118", "faction": "kitchen", "named": true, "pitch": 1.05, "pers": {"aggr": 0.3, "soc": 0.6, "brave": 0.3, "loyal": 0.3}})
	add.call({"id": "voss", "name": "Captain Harlan Voss", "model": "voss", "role": "guard", "named": true, "pitch": 0.8, "sharp": true, "hp": 150.0, "skill": 0.7, "power": 4.0, "job": "voss"})
	add.call({"id": "briggs", "name": "Officer \"Moose\" Briggs", "model": "briggs", "role": "guard", "named": true, "pitch": 0.7, "sharp": true, "hp": 150.0, "skill": 0.6, "power": 5.0, "patrol": true, "area": "Yard"})
	add.call({"id": "reyes", "name": "Officer Dana Reyes", "model": "reyes", "role": "guard", "named": true, "pitch": 1.4, "hp": 110.0, "skill": 0.6})
	add.call({"id": "doyle", "name": "Officer Pete Doyle", "model": "doyle", "role": "guard", "named": true, "pitch": 0.9, "hp": 110.0, "speed": 0.85})
	add.call({"id": "okafor", "name": "Dr. Imani Okafor", "model": "okafor", "role": "staff", "job": "doctor", "named": true, "pitch": 1.45})
	add.call({"id": "crane", "name": "Warden Alistair Crane", "model": "crane", "role": "staff", "job": "warden", "named": true, "pitch": 0.95})
	var inmate_models = ["inmate_a", "inmate_b", "inmate_c", "inmate_d", "inmate_e", "inmate_f", "inmate_g", "inmate_h"]
	var first = ["Andre", "Luis", "Dwayne", "Marcus", "Terrell", "Hector", "Jimmy", "Earl", "Reggie", "Vince", "Oscar", "Darius", "Paulie", "Ty", "Cedric", "Wade", "Manny", "Gus", "Leon", "Felix", "Jamal", "Rico", "Sonny", "Benny", "Lamar", "Otis", "Duke", "Rafael", "Clint", "Moe"]
	var last = ["Gibbs", "Ortega", "Hollis", "Price", "Banks", "Ruiz", "Doyle", "Mack", "Pruitt", "Santos", "Whitlock", "Cole", "Fenn", "Ward", "Bishop", "Lyle", "Cruz", "Pike", "Hart", "Shaw"]
	var jobs = ["kitchen", "workshop", "workshop", "warehouse", "", "", "", "workshop", "kitchen", ""]
	var tints = [Color(1, 1, 1), Color(0.92, 0.88, 0.85), Color(1.05, 1.0, 0.95), Color(0.85, 0.82, 0.8)]
	for i in 30:
		var fac = "saints" if i % 5 == 0 else ("kitchen" if i % 7 == 0 else ("lifers" if i % 9 == 0 else ""))
		add.call({"id": "inmate_%d" % i, "name": "%s %s" % [first[i], last[(i * 7) % last.size()]], "model": inmate_models[i % inmate_models.size()], "role": "inmate", "job": jobs[i % jobs.size()],
			"faction": fac, "pitch": randf_range(0.8, 1.2), "tint": tints[i % tints.size()], "skill": randf_range(0.2, 0.6),
			"pers": {"aggr": randf_range(0.05, 0.9) if fac != "saints" else randf_range(0.5, 1.0), "soc": randf(), "brave": randf(), "loyal": randf()}})
	var guard_models = ["guard_a", "guard_b", "guard_c", "guard_d"]
	var gnames = ["Ofc. Hendricks", "Ofc. Malone", "Ofc. Tran", "Ofc. Okoye", "Ofc. Brandt", "Ofc. Silva", "Ofc. Kowalski", "Ofc. Jefferson", "Ofc. Price", "Ofc. Dunn", "Ofc. Larkin", "Ofc. Moreno"]
	for i in 12:
		var g = {"id": "guard_%d" % i, "name": gnames[i], "model": guard_models[i % 4], "role": "guard", "pitch": randf_range(0.8, 1.1), "skill": 0.55, "power": 3.0}
		if i < 4: g.tower = true
		elif i < 8: g.patrol = true
		add.call(g)
	return C

func custom_activity(n: NPC) -> Dictionary:
	var m = GS.minute(); var ph = GS.phase(); var w: PrisonWorld = game.world
	var sp = func(type: String, zone: String, extra := ""):
		for s in w.b.spots:
			if s.type == type and s.zone == zone and (s.taken == null or s.taken == n) and (extra == "" or s.get("act", "") == extra or s.get("job", "") == extra): return s
		return null
	match n.id:
		"ray":
			if GS.f("ray_hospital"):
				for s in w.b.spots:
					if s.type == "bed" and s.get("med", false): return {"act": "sleep", "spot": s, "dur": 600.0}
			if GS.f("ray_dead") or GS.f("ray_escaped"): return {"act": "idle", "pos": Vector3(-500, -50, -500), "dur": 9999.0}
			if ph in ["work", "yard", "free"] and m < 1200:
				var s = sp.call("work", "Library", "library")
				if s != null: return {"act": "work", "spot": s, "dur": 240.0}
		"lou", "tomas":
			if ph in ["breakfast", "lunch", "dinner", "work"]:
				var s = sp.call("work", "Kitchen", "kitchen")
				if s != null: return {"act": "work", "spot": s, "dur": 120.0}
		"kane", "bruno":
			if ph in ["yard", "work"]:
				var s = sp.call("stand", "Weight Pit", "lean" if n.id == "kane" else "watch")
				if n.id == "kane" and m >= 780 and m < 840: s = sp.call("stand", "Weight Pit", "lean")
				if s != null: return {"act": "lean", "spot": s, "dur": 120.0}
		"curtis":
			if ph in ["yard", "work"]:
				var s = sp.call("sit", "Bleachers")
				if s != null: return {"act": "sit", "spot": s, "dur": 200.0}
		"amos":
			if ph in ["free", "yard"]:
				for s in w.b.spots:
					if s.zone == "Chapel" and s.type == "stand" and (s.taken == null or s.taken == n): return {"act": "preach", "spot": s, "dur": 200.0}
		"voss":
			if m >= 780 and m < 840:
				for s in w.b.spots:
					if s.get("voss_meet", false): return {"act": "lean", "pos": s.p + Vector3(1.2, 0, 0.6), "dur": 60.0}
			if m >= 1380 or m < 300:
				var s = sp.call("work", "Captain's Office", "voss")
				if s != null: return {"act": "nap", "spot": s, "dur": 300.0}
			if randf() < 0.5:
				var s = sp.call("work", "Captain's Office", "voss")
				if s != null: return {"act": "work", "spot": s, "dur": 90.0}
			return {"act": "patrol", "pos": game.pop.nav.random_near(Vector3(randf_range(-40, 40), 0, randf_range(-50, 40)), 8.0), "dur": 5.0}
		"doyle":
			if m >= 120 and m < 210:
				for s in w.b.spots:
					if s.type == "nap": return {"act": "nap", "spot": s, "dur": 90.0}
		"reyes":
			if m >= 1380 or m < 360: return {"act": "post", "pos": Vector3(-79, 0, -26), "dur": 300.0}
		"okafor", "crane":
			if m < 480 or m > 1140: return {"act": "idle", "pos": Vector3(0, -50, -500), "dur": 9999.0}
	return {}

# ======================================================================== BARKS
const BARKS_NEUTRAL := ["New fish. Keep your head down.", "You lost, man?", "Don't look at me like that.", "Count's in ten. Don't be late.", "Food today tastes like wet cardboard.", "Heard Voss is in a mood.", "You got a smoke?", "Mind your business, I'll mind mine."]
const BARKS_GOOD := ["Malik! My man.", "You good, brother?", "Anything you need, you holler.", "Respect.", "Heard what you did. Solid."]
const BARKS_BAD := ["Keep walking.", "You and me got problems.", "Watch yourself in the showers.", "Snitch-lookin' motherf—", "Don't turn your back."]
const BARKS_SAINTS := ["Saints run this yard.", "Kane's watching you.", "Tribute ain't optional, fish."]
const CHATTER := ["...so I told him, you want the bottom bunk, you earn it.", "Twenty-two years. Twenty-two years and they still put raisins in everything.", "My lawyer says the appeal's moving. My lawyer says a lot of things.",
	"You hear the storm drain flooded back in '74? Old Ray was there.", "Doyle sleeps on night shift. Everybody knows it.", "They found Reed hanging in seg. Reed was scared of heights.", "Lou's got coffee if you got cigarettes.",
	"Visiting day Saturday. My girl ain't coming.", "Kane and the captain, man. Thick as thieves.", "Laundry truck comes every weekday at ten. Like clockwork.", "Lights out in an hour.", "I swear the walls get closer every year.",
	"Somebody's been in the tunnels. You can hear it at night.", "Reyes is alright. For a cop.", "Twitch won't stop shaking. Man's got ghosts."]
func bark(n: NPC) -> String:
	var op = GS.opinion(n.id)
	if GS.wearing == "uniform": return "...Hendricks? You get shorter?"
	if n.faction == "saints" and op < 20 and randf() < 0.5: return BARKS_SAINTS[randi() % BARKS_SAINTS.size()]
	if op > 35 or GS.rep.respect > 40: return BARKS_GOOD[randi() % BARKS_GOOD.size()]
	if op < -30: return BARKS_BAD[randi() % BARKS_BAD.size()]
	if GS.health < 35: return "Damn, man. Who did that to your face?"
	return BARKS_NEUTRAL[randi() % BARKS_NEUTRAL.size()]
func chatter(n: NPC) -> String: return CHATTER[randi() % CHATTER.size()]
func guard_line(kind: String) -> String:
	match kind:
		"suspicious": return ["Hey. You. Stay right there.", "Where do you think you're going?", "Something's off...", "Did you hear that?"][randi() % 4]
		"chase": return ["Stop! Get on the ground!", "Runner! I got a runner!", "Don't make this worse!", "Code red, code red!"][randi() % 4]
		"lost": return ["Lost him. Keep looking.", "He's around here somewhere.", "Check the corners."][randi() % 3]
	return "Move along."
func ally_line() -> String: return ["I got you, Malik!", "Not today!", "Back off him!"][randi() % 3]
func fight_taunt() -> String: return ["You looking at me?!", "That's MY seat!", "You owe me, punk!", "Saints don't forget!"][randi() % 4]

# ======================================================================== MISSIONS
const MISSIONS := {
	"m_arrival": {"title": "Fresh Fish", "kind": "main", "desc": "Day one at Ashgrove. Find your cell and meet the man you'll share it with.", "obj": [["cell", "Find your cell (A-105, Block A, lower west tier)"], ["tomas", "Meet your cellmate"]]},
	"m_toll": {"title": "The Toll", "kind": "main", "desc": "The Iron Saints tax every new arrival. Kane holds court at the weight pit during yard time.", "obj": [["kane", "Talk to Kane at the weight pit (yard time, 12:30–16:30)"], ["settle", "Settle the toll — pay, fight, or refuse"]]},
	"m_librarian": {"title": "The Librarian", "kind": "main", "desc": "An old lifer in the library has been asking about you by name.", "obj": [["ray", "Talk to Old Ray in the library"]]},
	"m_witness": {"title": "Ghost Witness", "kind": "main", "desc": "Curtis Hale testified he saw you run from the garage. He's here. In Block B.", "obj": [["find", "Find Curtis \"Twitch\" Hale (yard bleachers)"], ["meds", "Get him what he needs (sedatives)"], ["confess", "Get his confession"]]},
	"m_ways": {"title": "Four Ways Out", "kind": "main", "desc": "Ray says every prison has four ways out. Pick one — or find the truth and walk out the front door.", "obj": [["choose", "Prepare an escape route (see Journal → Escape Plans)"]]},
	"m_rat": {"title": "The Rat", "kind": "main", "desc": "Someone close to you is feeding Captain Voss.", "obj": [["confront", "Confront the informant"]]},
	"m_oldbones": {"title": "Old Bones", "kind": "main", "desc": "Ray collapsed in the library. The infirmary doesn't stock his heart medication — but the pharmacy does.", "obj": [["meds", "Get heart medication (pharmacy, or Lou)"], ["give", "Bring it to Ray in the infirmary ward before tomorrow night"]]},
	"m_truth": {"title": "The Truth", "kind": "main", "desc": "Prove the frame. Voss's ledger, Danny's statement, and Curtis's confession — together they can't be buried.", "obj": [["ledger", "Steal Voss's ledger (Captain's office)"], ["statement", "Open the warden's safe"], ["confession", "Get Curtis's confession"], ["reyes", "Bring the evidence to someone you can trust"]]},
	"m_hold": {"title": "Hold the Line", "kind": "main", "desc": "The evidence is out. Voss knows. Survive the night until the State Police arrive at dawn.", "obj": [["survive", "Survive until 06:00"]]},
	"s_debt": {"title": "Kitchen Debts", "kind": "side", "desc": "Roach owes Lou fifteen cigarettes. Lou wants them collected.", "obj": [["collect", "Collect 15 cigarettes from Roach (Block B)"], ["return", "Bring them to Lou"]]},
	"s_package": {"title": "Special Delivery", "kind": "side", "desc": "Lou wants a taped package delivered to Roach. Don't open it. Don't get caught.", "obj": [["deliver", "Deliver the package to Roach"]]},
	"s_hooch": {"title": "Pruno", "kind": "side", "desc": "Lou will cook a batch of prison wine if you bring the ingredients.", "obj": [["ingredients", "Bring Lou sugar and yeast (kitchen pantry)"]]},
	"s_ring": {"title": "Fight Night", "kind": "side", "desc": "Free time in the gym, the ring decides who matters. Win a bout.", "obj": [["fight", "Win a fight in the gym ring (free time, 18:00–21:00)"]]},
	"s_call": {"title": "Collect Call", "kind": "side", "desc": "Nia is nine. She thinks you're working far away.", "obj": [["call", "Call home from a block payphone"]]},
	"s_chapel": {"title": "Sanctuary", "kind": "side", "desc": "Brother Amos preaches in the chapel during free time. People tell him things.", "obj": [["amos", "Speak with Brother Amos in the chapel"]]},
}
const ROUTES := {
	"drain": {"title": "The Drain", "who": "Ray", "steps": [["screwdriver", "A screwdriver for the vent in your cell (workshop)"], ["tunnels", "Find a way down from the pipe chase"], ["flashlight", "A light for the dark (the old service tunnel holds one)"], ["cutters", "Bolt cutters for the grate (warehouse)"], ["river", "Follow the storm drain to the river"]]},
	"laundry": {"title": "Clean Sheets", "who": "Lou", "steps": [["trust", "Earn Big Lou's trust (Kitchen Crew rep 30+)"], ["dock", "Get on the warehouse dock detail (ask Lou)"], ["cart", "Weekdays 09:00–10:30: hide in a laundry cart unseen"]]},
	"uniform": {"title": "Blue Line", "who": "Amos", "steps": [["uniform", "A guard uniform (locker #14, guard locker room)"], ["keycard", "Voss's keycard (pickpocket him at the weight pit, 13:00–14:00)"], ["gate", "Walk out through Admin and the front gate — calm, no running"]]},
	"wall": {"title": "Blackout", "who": "Ray", "steps": [["rope", "Climbing rope (gym)"], ["cutters", "Bolt cutters (warehouse)"], ["fuse", "Insulated fuse puller (workshop)"], ["power", "Kill the power at night (power house, maintenance key)"], ["climb", "Library roof → rope to the wall → cut the wire"]]},
}
func mission_title(id: String) -> String: return MISSIONS[id].title if MISSIONS.has(id) else id

func start(id: String) -> void:
	if GS.missions.has(id): return
	GS.missions[id] = {"state": "active", "done": []}
	if GS.tracked == "" or MISSIONS[id].kind == "main": GS.tracked = id
	game.notify_mission("NEW " + ("OBJECTIVE" if MISSIONS[id].kind == "main" else "SIDE JOB"), MISSIONS[id].title)
	Sound.ui("mission")

func step(id: String, obj: String) -> void:
	if not GS.missions.has(id) or GS.missions[id].state != "active": return
	if obj in GS.missions[id].done: return
	GS.missions[id].done.append(obj)
	var all = true
	for o in MISSIONS[id].obj:
		if not o[0] in GS.missions[id].done: all = false
	if all: complete(id)
	else: GS.notify.emit("Objective complete", "good")

func complete(id: String) -> void:
	if not GS.missions.has(id): GS.missions[id] = {"state": "active", "done": []}
	if GS.missions[id].state == "done": return
	GS.missions[id].state = "done"
	game.notify_mission("COMPLETE", MISSIONS[id].title); Sound.ui("mission")
	if GS.tracked == id:
		GS.tracked = ""
		for k in GS.missions:
			if GS.missions[k].state == "active": GS.tracked = k; break
	_on_complete(id)
	game.checkpoint()

func fail(id: String) -> void:
	if GS.missions.has(id): GS.missions[id].state = "failed"; game.notify_mission("FAILED", MISSIONS[id].title); Sound.ui("fail")

func active(id: String) -> bool: return GS.missions.has(id) and GS.missions[id].state == "active"
func done(id: String) -> bool: return GS.missions.has(id) and GS.missions[id].state == "done"

func _on_complete(id: String) -> void:
	match id:
		"m_arrival": start("m_toll"); GS.journal_add("Day One", "Cell A-105. Tomas Vega has the top bunk and too many questions. The man next door hasn't stopped coughing. Twenty-five to life starts now.")
		"m_toll": start("m_librarian")
		"m_librarian": start("m_witness"); start("m_ways"); start("m_truth"); start("s_call")
		"m_witness": step("m_truth", "confession")
		"s_ring": GS.give("cigarettes", 10)
		"m_oldbones": GS.add_rep("lifers", 20, "You saved Ray"); GS.add_opinion("ray", 40)

## Objective markers for the HUD compass / map.
func marker(id: String) -> Variant:
	var pop = game.pop
	var npcp = func(nid: String):
		var n = pop.get_npc(nid); return n.global_position if n else null
	match id:
		"m_arrival": return game.world.cells[PrisonWorld.PLAYER_CELL].inside.p if not "cell" in GS.missions[id].done else npcp.call("tomas")
		"m_toll": return npcp.call("kane")
		"m_librarian": return npcp.call("ray")
		"m_witness": return npcp.call("curtis")
		"m_rat": return npcp.call("tomas")
		"m_oldbones": return npcp.call("ray") if GS.has("heartmeds") else Vector3(95, 0, 56)
		"m_truth":
			if not GS.has("ledger"): return Vector3(15, 0, -84)
			if not GS.has("statement"): return Vector3(27, 0, -79.5)
			if not GS.has("confession"): return npcp.call("curtis")
			return npcp.call("reyes")
		"s_debt": return npcp.call("roach") if not "collect" in GS.missions[id].done else npcp.call("lou")
		"s_package": return npcp.call("roach")
		"s_hooch": return npcp.call("lou")
		"s_ring": return Vector3(87, 0, -1)
		"s_call": return Vector3(-78, 0, -10.5)
		"s_chapel": return npcp.call("amos")
		"m_hold": return null
	return null

func check(dt: float) -> void:
	# continuous objective checks
	var z: Dictionary = game.zone_at(game.player.global_position)
	if active("m_arrival") and z.get("cell", "") == PrisonWorld.PLAYER_CELL: step("m_arrival", "cell")
	if active("m_truth"):
		if GS.has("ledger"): step("m_truth", "ledger")
		if GS.has("statement"): step("m_truth", "statement")
		if GS.has("confession"): step("m_truth", "confession")
	if active("m_oldbones") and GS.has("heartmeds"): step("m_oldbones", "meds")
	if active("m_hold") and GS.minute() >= 360 and GS.minute() < 400 and GS.f("hold_started"): game.ending("truth")
	# timed story beats
	var d = GS.day(); var m = GS.minute()
	if done("m_librarian") and d >= 3 and not GS.f("ray_collapsed") and m > 600 and m < 900 and not GS.f("ray_escaped"):
		GS.flag("ray_collapsed"); GS.flag("ray_hospital"); GS.flag("ray_deadline", GS.time + 1440 + 480)
		start("m_oldbones"); game.toast("Word travels fast: Old Ray collapsed in the library. They carried him to the infirmary.")
		var r = game.pop.get_npc("ray"); if r: r.global_position = game.world.named.med_bed; r._choose()
	if active("m_oldbones") and GS.time > float(GS.flags.get("ray_deadline", 1e12)):
		fail("m_oldbones"); GS.flag("ray_dead"); GS.flag("ray_hospital", false)
		game.toast("Raymond Delacroix died in the infirmary at 2:14 a.m. Forty-nine years inside. He never saw the river again.")
		GS.journal_add("Ray", "They wrapped him in the same grey blanket they give everyone. Amos said a prayer. I couldn't say anything.")
	if done("m_librarian") and d >= 2 and not GS.f("rat_hint") and m > 780 and m < 900:
		GS.flag("rat_hint"); game.toast("Across the yard you see Tomas at the weight pit, talking low with Captain Voss. He doesn't see you.")
		GS.journal_add("Tomas and Voss", "Tomas was talking to Voss. Not the way you talk to a guard. The way you talk to someone you owe.")
	if GS.f("rat_hint") and GS.f("read_voss_memo") and not GS.missions.has("m_rat"): start("m_rat")
	if not GS.missions.has("s_chapel") and d >= 2: start("s_chapel")
	if not GS.missions.has("s_ring") and d >= 2 and GS.phase() == "free": start("s_ring")

# ======================================================================== NOTES & DOCUMENTS
const NOTES := {
	"letter_nia": ["Letter from Nia", "Daddy,\n\nMama says you are working far away and that is why you can't come to my recital. I am playing the song you hum when you fix cars. I practice every day so you can hear it when you come back.\n\nI drew you a picture. It's you and me at the river. The fish is bigger than it really was.\n\nLove you to the moon,\nNia (9 years old)"],
	"file_carter": ["Inmate File: CARTER, Malik J.", "DOC #4471-226 · Sentence: 25 years to life · Offense: Murder 2nd (victim: Daniel Pike)\n\nArresting officer: Det. Glenn VOSS, Harlow PD.\nKey witness: Curtis HALE (statement attached — page missing).\n\nTransfer request: 'High risk. House under Captain H. Voss's supervision.' — signed G.V.\n\nHandwritten in the margin: 'Why does the arresting detective get to pick the prison?'"],
	"voss_memo": ["Memo on Voss's desk", "H —\n\nThe kid in A-105 is cooperating. Says the new fish talks in his sleep about the garage. Keep Vega's sister off the deportation list as promised.\n\nHarlow Linen moves Thursday as usual. Tell Kane to keep his boys off the dock.\n\n— G.", "read_voss_memo"],
	"warden_calendar": ["Warden's desk calendar", "Circled in red: MARGARET'S BIRTHDAY — 04/19.\nA sticky note in the warden's handwriting: 'Change the safe combination. Stop using birthdays, Alistair.'\nIt has not been changed.", "safe_hint"],
	"shu_log": ["Segregation log", "03/02 — Inmate REED, M. placed in iso #3 per Capt. Voss. No reason given.\n03/02 — 23:40 Capt. Voss and Ofc. Briggs entered iso #3. Cameras 'down for maintenance.'\n03/03 — 06:15 Inmate REED found unresponsive. Ruled suicide.\n\nThe next page has been torn out."],
	"okafor_notes": ["Dr. Okafor's notes", "Reed, Marcus — fractured hyoid, defensive bruising on both forearms, three broken fingers. That is not a suicide. I filed my findings. The warden filed them in the basement.\n\nDelacroix, Raymond — congestive heart failure. Nitroglycerin is in the pharmacy but the captain has frozen 'non-essential' requisitions. People are going to die in here so Voss can balance his books."],
	"flood_1974": ["Ashgrove County History, p. 211", "In April 1974 the Big Muddy River flooded the lower county. At the state penitentiary, the old storm drain beneath the industrial yard backed up and collapsed a section of the boiler room. The drain, which once emptied into the river south of the prison, was ordered sealed. Records do not indicate the work was completed."],
	"ray_1974": ["Work order (1974)", "WORK ORDER #74-118 — Seal storm drain at boiler room south wall. Crew: R. Delacroix (inmate), J. Pike (civilian contractor).\nStatus: Grate installed. Concrete seal: NOT DONE — budget.\n\nPike. Danny's father. Ray knew him."],
	"tunnel_carving": ["Carved into the brick", "R.D. 1974 — THE WATER KNOWS THE WAY.\n\nBelow it, newer scratches: 'M.R. — they're coming for me. Tell the doctor.'"],
	"kite_wall": ["A kite tucked in the wall", "To whoever finds this: the laundry truck isn't just laundry. Watch the driver hand Voss's man an envelope every Thursday. They bring the poison in with the clean sheets. — A friend"],
}
func read_note(id: String) -> void:
	if not NOTES.has(id): return
	var n: Array = NOTES[id]
	game.show_document(n[0], n[1])
	if not id in GS.notes_read:
		GS.notes_read.append(id); GS.stats.notes += 1
		GS.journal_add(n[0], n[1], "note")
	if n.size() > 2: GS.flag(n[2])
	if id == "flood_1974" or id == "ray_1974": GS.flag("knows_drain")

# ======================================================================== DIALOGUE
func dialogue(n: NPC) -> Dictionary:
	if has_method("d_" + n.id): return call("d_" + n.id)
	return d_guard_generic(n) if n.role == "guard" else d_inmate_generic(n)

func d_tomas() -> Dictionary:
	var start = "hub"
	if active("m_arrival"): start = "intro"
	if active("m_rat"): start = "rat"
	return {"start": start, "nodes": {
		"intro": {"t": "You're the new guy? Tomas. Tomas Vega. Top bunk's mine but— okay, you look like you want the top bunk. Take it. Seriously, take it.", "ch": [
			["Keep your bunk. I'm Malik.", "intro2", "", "op:tomas:10"], ["I don't want trouble. Or friends.", "intro2", "", "op:tomas:-5"]]},
		"intro2": {"t": "Look, rules. Count's at six and four-thirty. Stand at your door or Voss writes you up. Don't sit at the Saints' tables. Don't take anything from anybody unless you know what it costs. And don't let Kane catch you alone.", "ch": [
			["Who's Kane?", "kane", "", ""], ["What are you in for?", "why", "", ""], ["Thanks, Tomas.", "", "", "done:m_arrival"]]},
		"kane": {"t": "Iron Saints. Runs the weight pit, runs half the yard. Every new fish pays the toll. Cigarettes, favors, sometimes blood. He'll find you. Better you find him first.", "ch": [["Got it.", "", "", "done:m_arrival"]]},
		"why": {"t": "Joyride. Cousin's idea. Cop ended up in the hospital. I was driving. I'm twenty-two, man. My sister's nineteen. She's... it's complicated with her papers.", "ch": [["I'm sorry.", "", "", "op:tomas:5;done:m_arrival"]]},
		"hub": {"t": "What's up, Malik?", "ch": [
			["Heard anything useful?", "rumor", "", ""],
			["Any way out of here, you think?", "plan", "!flag:told_tomas", ""],
			["Want to trade?", "", "", "trade"],
			["Nothing. Later.", "", "", ""]]},
		"rumor": {"t": "Lou's got everything if you got cigarettes. And the laundry truck comes every weekday at ten. Lou's guys load it. Just saying.", "ch": [["Thanks.", "", "", ""]]},
		"plan": {"t": "Out? You mean OUT out? Man... if you're planning something, you can tell me. I'd help. I swear.", "ch": [
			["I'm thinking the drain under the boiler room.", "plan_told", "", "flag:told_tomas;flag:told_route:drain"],
			["Laundry truck. Lou's in.", "plan_told", "", "flag:told_tomas;flag:told_route:laundry"],
			["Guard's uniform. Walk out the front.", "plan_told", "", "flag:told_tomas;flag:told_route:uniform"],
			["Over the wall when the lights die.", "plan_told", "", "flag:told_tomas;flag:told_route:wall"],
			["No plan. Just talk.", "", "", ""]]},
		"plan_told": {"t": "...Okay. Okay. I won't say nothing. You can trust me, Malik.", "ch": [["I hope so.", "", "", ""]]},
		"rat": {"t": "Malik? Why are you looking at me like that?", "ch": [
			["I saw you with Voss. I read his memo. 'The kid in A-105.'", "rat2", "", ""],
			["Never mind.", "", "", ""]]},
		"rat2": {"t": "...He's got my sister's name on a list, man. ICE list. One call and she's gone. He said all I had to do was listen. I'm sorry. I'm so sorry.", "ch": [
			["Then you'll keep listening — and feed him what I tell you.", "rat_ally", "", "flag:tomas_double;op:tomas:40;done:m_rat;journal:Tomas|Tomas confessed. Voss owns him through his sister. Now he works for me — Voss will hear whatever I want him to hear."],
			["You sold me out. Get out of my sight.", "rat_cold", "", "flag:tomas_exposed;op:tomas:-40;rep:respect:5;done:m_rat"],
			["[Hit him]", "", "", "flag:tomas_exposed;op:tomas:-60;rep:respect:8;rep:saints:5;done:m_rat;call:beat_tomas"]]},
		"rat_ally": {"t": "Yeah. Yeah, I can do that. Whatever you need. I'll tell him you're planning something else.", "ch": [["Good. Don't make me regret it.", "", "", ""]]},
		"rat_cold": {"t": "...I'll ask for a cell transfer. I'm sorry, Malik.", "ch": [["Go.", "", "", ""]]},
	}}

func d_ray() -> Dictionary:
	var start = "hub"
	if active("m_librarian") or not done("m_librarian"): start = "meet"
	if GS.f("ray_hospital") and active("m_oldbones"): start = "sick"
	return {"start": start, "nodes": {
		"meet": {"t": "Malik Carter. You've got your daddy's hands, you know that? Sit. I knew John Pike. Danny's father. Built half this county's pipes with him back when they let me out on work crews.", "ch": [
			["You knew Danny?", "danny", "", ""], ["Why were you asking about me?", "danny", "", ""]]},
		"danny": {"t": "Watched him grow up. Danny didn't have an enemy in the world, and he'd never — he called me, son. Week before he died. Said he found something in a truck at your garage. Said he was taking it to a detective.", "ch": [
			["What detective?", "glenn", "", ""]]},
		"glenn": {"t": "Glenn Voss. Brother of our own Captain Harlan Voss. Now you tell me — the detective on your case, the captain of your prison, same blood. That's not luck. That's a cage built with your name on it.", "ch": [
			["The witness who put me here — Curtis Hale.", "curtis", "", ""]]},
		"curtis": {"t": "Twitch. He's here. Block B. Picked up a possession charge three months after your trial and somehow got sent to the one prison Voss runs. Man shakes like a leaf in a hurricane. Go see him. Gently.", "ch": [
			["And if the truth doesn't get me out?", "ways", "", ""]]},
		"ways": {"t": "Then you go out the hard way. Every prison has four doors they don't put on the map. Water under, sheets out, blue walks free, and lights go dark. I'll tell you what I know about each, when you're ready.", "ch": [
			["I'm listening.", "", "", "done:m_librarian;journal:Old Ray|Ray knew Danny's father. Danny went to a detective named Glenn Voss — Captain Voss's brother. The witness who buried me, Curtis Hale, is in Block B."]]},
		"hub": {"t": "Sit down, son. The books don't mind company.", "ch": [
			["Tell me about the drain.", "drain", "", ""], ["How would someone go over the wall?", "wall", "", ""], ["What do you know about Voss?", "voss", "", ""],
			["Come with me when I go.", "come", "done:m_oldbones;!flag:ray_coming", ""], ["Take care, Ray.", "", "", ""]]},
		"drain": {"t": "1974. I helped put a grate in that drain. Never sealed it — county ran out of money. Starts at the boiler room under this very library, runs south under the wall, spits you out at the river. Get into the pipe chase behind your cell and you'll find a hatch. Bring something that cuts iron. And a light.", "ch": [["Thank you.", "hub", "", "flag:knows_drain;journal:The Drain|Ray: the 1974 storm drain starts in the boiler room under the library and runs to the river. Way down: the pipe chase behind my cell (the vent). Need bolt cutters for the grate and a light."]]},
		"wall": {"t": "When the power dies, the searchlights die. Power house in the industry yard, main breaker. Pull it without the right tools and you'll cook. From the library roof the wall's a rope throw away. Wire on top — you'll need cutters. Do it on a stormy night and God Himself won't see you.", "ch": [["Got it.", "hub", "", "flag:knows_wall"]]},
		"voss": {"t": "He runs drugs through this place in clean sheets. The warden knows and takes his envelope. The ones who talked — Marcus Reed — they don't talk anymore. If you go after Voss with paper instead of fists, you'll need three things: his books, something from the warden's safe, and a witness. And someone honest to hand it to. There's maybe one honest badge in here.", "ch": [["Who?", "hub", "", "flag:knows_reyes;journal:One Honest Badge|Ray thinks Officer Reyes is clean."]]},
		"sick": {"t": "Malik... the chest feels like an anvil. The doc says the pills are in her cabinet but Voss froze the orders. Don't you get yourself caught over an old man.", "ch": [
			["I brought your medicine.", "saved", "has:heartmeds", "take:heartmeds;flag:ray_saved;flag:ray_hospital:false;step:m_oldbones:give"],
			["Hold on. I'll get it.", "", "", ""]]},
		"saved": {"t": "...Well. Look at that. Still got some river left in me after all. You're a good man, Malik Carter. Better than this place deserves.", "ch": [["Rest, Ray.", "", "", ""]]},
		"come": {"t": "Me? Out there? ...I've been in here since Nixon. The river's cold and I'm slow. But I'd like to see it, once. If you take the drain, I'll be waiting in the boiler room the night you go.", "ch": [["It's a deal.", "", "", "flag:ray_coming;journal:Ray|Ray will come with me — but only through the drain."]]},
	}}

func d_lou() -> Dictionary:
	return {"start": "hub", "nodes": {
		"hub": {"t": "Malik. You hungry, thirsty, bored, or in trouble? 'Cause I sell solutions to all four.", "ch": [
			["Let's trade.", "", "", "trade"],
			["Need work?", "work", "!active:s_debt;!done:s_debt", ""],
			["Roach paid up.", "debt_done", "active:s_debt;has:cigarettes:15", "take:cigarettes:15;step:s_debt:return;rep:kitchen:15;op:lou:15"],
			["Got your sugar and yeast.", "hooch", "has:sugar;has:yeast", "take:sugar;take:yeast;give:hooch;rep:kitchen:8;done:s_hooch"],
			["I need the dock detail.", "dock", "rep>:kitchen:29;!flag:dock_job", ""],
			["About that laundry truck...", "truck", "rep>:kitchen:29", ""],
			["I need heart medicine. For Ray.", "meds", "active:m_oldbones;!has:heartmeds", ""],
			["Later, Lou.", "", "", ""]]},
		"work": {"t": "Roach in Block B owes me fifteen smokes. Two weeks late. Go remind him what late costs. And if you want a second job — take this package to him. Don't open it, don't get frisked.", "ch": [
			["I'll collect.", "", "", "start:s_debt;rep:kitchen:2"], ["I'll do both.", "", "", "start:s_debt;start:s_package;give:package"]]},
		"debt_done": {"t": "Look at you. Efficient. Kitchen crew remembers its friends.", "ch": [["Pleasure doing business.", "hub", "", "give:coffee"]]},
		"hooch": {"t": "Give it a week in the bag and— okay, here's last week's batch. Worth its weight in cigarettes.", "ch": [["Cheers.", "hub", "", ""]]},
		"dock": {"t": "Dock detail, huh. Warehouse work, nine to five, lots of laundry carts. I'll talk to the work officer. You owe me.", "ch": [["I owe you.", "hub", "", "flag:dock_job;flag:job:warehouse;journal:Dock Detail|Lou got me on the warehouse dock. The laundry truck comes weekdays around ten."]]},
		"truck": {"t": "Harlow Linen. Comes ten a.m. weekdays, backs up to the dock, my boys load the carts. Driver doesn't look in the carts. Guards don't look either — Voss pays them not to. A man who climbed into the right cart at the right time... well. I didn't say that.", "ch": [["You didn't say that.", "hub", "", "flag:knows_laundry;rep:kitchen:3"]]},
		"meds": {"t": "Nitro? That's pharmacy stuff. ...Fine. For Ray. Twenty smokes, and I never saw you.", "ch": [
			["Deal.", "hub", "has:cigarettes:20", "take:cigarettes:20;give:heartmeds"], ["I'll find another way.", "hub", "", ""]]},
	}}

func d_roach() -> Dictionary:
	return {"start": "hub", "nodes": {
		"hub": {"t": "What you want, man?", "ch": [
			["Lou wants his fifteen smokes.", "debt", "active:s_debt;!step_done:s_debt:collect", ""],
			["Package from Lou.", "pkg", "has:package", "take:package;done:s_package;rep:kitchen:10;give:cigarettes:5"],
			["Nothing.", "", "", ""]]},
		"debt": {"t": "Man, tell Lou I'm good for it next week, I swear—", "ch": [
			["[Intimidate] Now, Roach.", "paid", "rep>:respect:14", "give:cigarettes:15;step:s_debt:collect;op:roach:-10"],
			["[Pay it yourself, cover for him]", "covered", "has:cigarettes:15", "op:roach:30;step:s_debt:collect"],
			["Then we do this the hard way.", "", "", "fight"]]},
		"paid": {"t": "...Alright, alright! Here. Fifteen. Tell Lou we're square.", "ch": [["We're square.", "", "", ""]]},
		"covered": {"t": "...You'd do that? I won't forget it, Malik.", "ch": [["Pay me back sometime.", "", "", ""]]},
	}}

func d_kane() -> Dictionary:
	var start = "hub" if done("m_toll") else "toll"
	return {"start": start, "nodes": {
		"toll": {"t": "Look who wandered into my house. The mechanic. Every new fish pays the Saints for the privilege of breathing our air. Ten smokes a week. Or you can try your luck with Bruno.", "ch": [
			["[Pay 10 cigarettes]", "paid", "has:cigarettes:10", "take:cigarettes:10;rep:saints:10;rep:respect:-3;step:m_toll:kane;step:m_toll:settle"],
			["I'll fight your dog.", "fight", "", "step:m_toll:kane"],
			["I don't pay anybody.", "refuse", "", "step:m_toll:kane;step:m_toll:settle;rep:saints:-20;rep:respect:6;flag:saints_hunt"]]},
		"paid": {"t": "Smart man. Smart men live longer in here.", "ch": [["...", "", "", ""]]},
		"fight": {"t": "Ha! BRUNO. The fish wants to dance.", "ch": [["[Fight Bruno]", "", "", "call:fight_bruno"]]},
		"refuse": {"t": "...Brave. Brave men are my favorite. They make the loudest noise when they fall. Watch the showers, mechanic.", "ch": [["I'll be watching.", "", "", ""]]},
		"hub": {"t": "Mechanic.", "ch": [
			["What's between you and Voss?", "voss", "", ""], ["Trade?", "", "rep>:saints:9", "trade"], ["Nothing.", "", "", ""]]},
		"voss": {"t": "Captain keeps the dogs off my business, I keep his yard quiet. Everybody eats. You thinking of messing with that? Don't.", "ch": [["Just asking.", "", "", ""]]},
	}}

func d_bruno() -> Dictionary:
	return {"start": "hub", "nodes": {"hub": {"t": "Kane says jump, I say how high. You got business, take it to Kane.", "ch": [["Fine.", "", "", ""], ["How about you and me in the ring tonight?", "", "phase:free", "call:ring_bout"]]}}}

func d_curtis() -> Dictionary:
	var start = "hub"
	if active("m_witness") and not "find" in GS.missions.m_witness.done: start = "meet"
	return {"start": start, "nodes": {
		"meet": {"t": "N-no. No no no. You're — you're HIM. I didn't — they made me, man, I didn't want to — please don't —", "ch": [
			["Breathe, Curtis. I'm not here to hurt you.", "calm", "", "step:m_witness:find;op:curtis:15"],
			["You put me in here. Talk.", "scared", "", "step:m_witness:find;op:curtis:-10"]]},
		"calm": {"t": "...I can't sleep. Every night I see that garage. I need my meds, man — the doc won't give me the strong ones no more. Sedatives. Get me those and I'll tell you everything. I'll write it down. Swear to God.", "ch": [["I'll get them.", "", "", ""]]},
		"scared": {"t": "I-I can't, they'll kill me— I need my meds first. Sedatives. Please.", "ch": [["Fine.", "", "", ""]]},
		"hub": {"t": "M-Malik. You got them? The meds?", "ch": [
			["Here. Sedatives.", "confess", "has:sedative", "take:sedative;step:m_witness:meds"],
			["Not yet.", "", "", ""]]},
		"confess": {"t": "...Glenn Voss came to my place with two grand. Told me what I saw. Told me what you were wearing. I never saw nobody. I was high in my car three blocks away. Here — I wrote it. I signed it. I'm so sorry, man. I'm so sorry about your little girl.", "ch": [
			["Thank you, Curtis.", "", "", "give:confession;step:m_witness:confess;op:curtis:30;journal:The Confession|Curtis signed it: Glenn Voss paid him $2,000 to lie."]]},
	}}

func d_amos() -> Dictionary:
	return {"start": "hub", "nodes": {
		"hub": {"t": "Peace, brother. The Lord keeps late hours in here. So do I.", "ch": [
			["What do people tell you, Amos?", "secrets", "", "step:s_chapel:amos"],
			["Pray for me.", "pray", "", "flag:prayed"],
			["Goodbye.", "", "", ""]]},
		"secrets": {"t": "Confession's sacred, so I'll tell you only what the walls already know. Officer Doyle sleeps in the yard shack from two till half past three, with the maintenance keys on his belt. Locker fourteen in the guard locker room belongs to a man on long leave. And the captain meets Kane at the weight pit every day at one, back to the yard, wallet in his pocket.", "ch": [["Bless you, Amos.", "", "", "flag:knows_doyle;flag:knows_locker;flag:knows_pickpocket;journal:Amos's Secrets|Doyle naps in the yard shack 02:00–03:30 with the maintenance key. Locker #14 (guard locker room) belongs to an officer on leave. Voss meets Kane at the weight pit at 13:00 — back turned, keycard on him."]]},
		"pray": {"t": "Lord, this man carries a weight that isn't his. Let the truth find daylight. Amen.", "ch": [["Amen.", "", "", "rep:lifers:3"]]},
	}}

func d_voss() -> Dictionary:
	return {"start": "hub", "nodes": {
		"hub": {"t": "Carter. You need something, you fill out a form. You need something from ME, you'd better be bleeding.", "ch": [
			["Your brother sends his regards.", "brother", "done:m_librarian", "heat:10;op:voss:-15"],
			["Just passing, Captain.", "", "", ""]]},
		"brother": {"t": "...Careful, Carter. Men in here slip in the showers all the time. Ask Marcus Reed. Oh — you can't.", "ch": [["...", "", "", ""]]},
	}}

func d_reyes() -> Dictionary:
	var ev = int(GS.has("ledger")) + int(GS.has("statement")) + int(GS.has("confession"))
	return {"start": "hub", "nodes": {
		"hub": {"t": "Carter. Make it quick — the captain doesn't like his officers chatting with inmates.", "ch": [
			["I can prove Voss framed me.", "evidence", "has:ledger;has:statement;has:confession", ""],
			["I have some proof. Not all of it.", "partial", "call:partial_evidence", ""],
			["I found contraband. Lou's package.", "package", "has:package", "take:package;rep:guards:15;rep:kitchen:-25;op:reyes:20;flag:reyes_trust;fail:s_package"],
			["Is it true you're the only clean cop here?", "clean", "", ""],
			["Nothing.", "", "", ""]]},
		"clean": {"t": "There are good officers here, Carter. They're just tired, and scared, and they've got mortgages. ...Keep your nose clean. I mean that kindly.", "ch": [["Sure.", "", "", "op:reyes:3"]]},
		"package": {"t": "...This is going in an evidence bag, not the trash. Thank you. You just made enemies in the kitchen, you know that.", "ch": [["I know.", "", "", ""]]},
		"partial": {"t": "Then it's not enough. Half a case gets you killed and gets me fired. Bring me everything — the money, the motive, the witness.", "ch": [["Understood.", "", "", ""]]},
		"evidence": {"t": "...Payments from Harlow Linen. Danny Pike's statement — this was in the WARDEN's safe? And a signed recantation. Carter. Listen to me. I'm not just a guard. The State Inspector General put me in here eight months ago because of Marcus Reed. This is it. This is what we needed.", "ch": [
			["What happens now?", "now", "", ""]]},
		"now": {"t": "I call it in tonight. State Police can't move until the warrant's signed — dawn at the earliest. Voss will know something's wrong the moment I leave. You need to survive one night. Stay in your cell. Stay alive.", "ch": [
			["I'll be here at dawn.", "", "", "take:ledger;take:statement;take:confession;step:m_truth:reyes;start:m_hold;flag:hold_started;call:begin_hold"]]},
	}}

func d_okafor() -> Dictionary:
	return {"start": "hub", "nodes": {
		"hub": {"t": "Carter. Are you hurt, or are you here to waste my afternoon?", "ch": [
			["Can you patch me up?", "heal", "", "call:heal_full"],
			["I read your notes about Marcus Reed.", "reed", "flag:read_okafor", ""],
			["Ray needs his heart medicine.", "ray", "active:m_oldbones;!has:heartmeds", ""],
			["Goodbye, Doctor.", "", "", ""]]},
		"heal": {"t": "Hold still. ...There. Try not to collect any more of those.", "ch": [["Thanks, Doc.", "", "", ""]]},
		"reed": {"t": "...You weren't supposed to see those. Yes. They killed him. I wrote it down and they buried it in the basement. If you're doing something about it — I can't help you. Officially.", "ch": [
			["And unofficially?", "key", "", ""]]},
		"key": {"t": "Unofficially, I lose my spare key every Tuesday. Pharmacy and basement. If someone found it, I wouldn't notice for a while.", "ch": [["I'll keep an eye out.", "", "", "give:medkey;op:okafor:20;journal:Dr. Okafor|She gave me her spare infirmary key. Pharmacy and the basement archive."]]},
		"ray": {"t": "The captain froze cardiac requisitions. The nitro is on my pharmacy shelf and I am not allowed to dispense it. ...The pharmacy door sticks. People walk in by accident.", "ch": [["Understood.", "", "", "flag:okafor_wink"]]},
	}}

func d_doyle() -> Dictionary:
	return {"start": "hub", "nodes": {"hub": {"t": "Mmh? What. I'm not asleep. I'm resting my eyes. What do you want, Carter?", "ch": [
		["Brought you a coffee.", "coffee", "has:coffee", "take:coffee;rep:guards:6;op:doyle:20"],
		["Nothing, officer.", "", "", ""]]},
		"coffee": {"t": "...Well now. That's decent of you. Real decent. I didn't see you here past count tonight, if you know what I mean.", "ch": [["I know what you mean.", "", "", "flag:doyle_blind"]]}}}

func d_crane() -> Dictionary:
	return {"start": "hub", "nodes": {"hub": {"t": "Inmates do not approach the warden. Officer! ...Oh, Carter. I've read your file. Unfortunate business. Move along.", "ch": [["Unfortunate for Danny Pike.", "", "", "heat:5"], ["Yes, sir.", "", "", ""]]}}}

func d_inmate_generic(n: NPC) -> Dictionary:
	var op = GS.opinion(n.id)
	var greet = "What?" if op < -20 else ("Malik. What's good?" if op > 30 else "Yeah?")
	return {"start": "hub", "nodes": {
		"hub": {"t": greet, "ch": [
			["What's the word on the tier?", "rumor", "", "op:%s:1" % n.id],
			["Want to trade?", "", "", "trade"],
			["[Intimidate] Give me your smokes.", "intim", "", ""],
			["Take care.", "", "", ""]]},
		"rumor": {"t": CHATTER[randi() % CHATTER.size()], "ch": [["Huh.", "", "", ""]]},
		"intim": {"t": "Hah. Make me.", "ch": [["[Fight]", "", "", "fight"], ["Forget it.", "", "", "rep:respect:-2"]]},
	}}

func d_guard_generic(n: NPC) -> Dictionary:
	return {"start": "hub", "nodes": {"hub": {"t": ["Keep moving, inmate.", "Problem?", "Hands where I can see them.", "What."][randi() % 4], "ch": [
		["What time's the next count?", "time", "", ""], ["Nothing, officer.", "", "", ""]]},
		"time": {"t": "Afternoon count's half four, morning count six. Lockdown at nine-thirty. Now move.", "ch": [["Yes, officer.", "", "", ""]]}}}

# ---------------------------------------------------------------- DSL
func cond(s: String) -> bool:
	if s == "": return true
	for part in s.split(";"):
		var neg = part.begins_with("!"); var p = part.substr(1) if neg else part
		var a = p.split(":"); var ok = true
		match a[0]:
			"has": ok = GS.has(a[1], int(a[2]) if a.size() > 2 else 1)
			"flag": ok = GS.f(a[1])
			"active": ok = active(a[1])
			"done": ok = done(a[1])
			"step_done": ok = GS.missions.has(a[1]) and a[2] in GS.missions[a[1]].done
			"op>": ok = GS.opinion(a[1]) > float(a[2])
			"op<": ok = GS.opinion(a[1]) < float(a[2])
			"rep>": ok = GS.rep.get(a[1], 0) > int(a[2])
			"phase": ok = GS.phase() == a[1]
			"time": var r = a[1].split("-"); ok = GS.minute() >= float(r[0]) and GS.minute() < float(r[1])
			"call": ok = call(a[1])
		if ok == neg: return false
	return true

func effect(s: String, n: NPC) -> void:
	if s == "": return
	for part in s.split(";"):
		var a = part.split(":")
		match a[0]:
			"flag": GS.flag(a[1], a[2] if a.size() > 2 and a[2] != "false" else (false if a.size() > 2 else true))
			"give": GS.give(a[1], int(a[2]) if a.size() > 2 else 1)
			"take": GS.take(a[1], int(a[2]) if a.size() > 2 else 1)
			"rep": GS.add_rep(a[1], int(a[2]), "")
			"heat": GS.add_heat(float(a[1]))
			"op": GS.add_opinion(a[1], float(a[2]))
			"start": start(a[1])
			"step": step(a[1], a[2])
			"done": complete(a[1])
			"fail": fail(a[1])
			"trade": game.open_trade(n)
			"fight": game.close_dialogue(); n.start_fight(game.player); GS.add_heat(2)
			"journal": var jt = part.substr(8).split("|"); GS.journal_add(jt[0], jt[1] if jt.size() > 1 else "")
			"call": call(a[1])

func partial_evidence() -> bool: return (GS.has("ledger") or GS.has("statement") or GS.has("confession")) and not (GS.has("ledger") and GS.has("statement") and GS.has("confession"))
func fight_bruno() -> void:
	game.close_dialogue(); var b = game.pop.get_npc("bruno")
	if b: b.start_fight(game.player); b.say("Come on then, fish!"); GS.flag("bruno_fight")
func ring_bout() -> void: fight_bruno()
func beat_tomas() -> void:
	game.close_dialogue(); var t = game.pop.get_npc("tomas")
	if t: t.take_hit(30, game.player, "hook")
func heal_full() -> void:
	GS.health = 100; GS.injuries.clear(); GS.notify.emit("Injuries treated.", "good")
func begin_hold() -> void:
	game.close_dialogue(); game.begin_hold_night()

func on_npc_beaten(n: NPC) -> void:
	if n.id == "bruno" and GS.f("bruno_fight") and active("m_toll"):
		step("m_toll", "settle"); GS.add_rep("saints", 15, "Kane respects a man who can fight"); GS.add_rep("respect", 10)
		var k = game.pop.get_npc("kane"); if k: k.say("Hah! The mechanic's got hands.")
	if n.id == "bruno" and active("s_ring") and game.zone_at(n.global_position).get("name", "") == "Gym": step("s_ring", "fight")
	if n.id == "roach" and active("s_debt"): GS.give("cigarettes", 15); step("s_debt", "collect")

# ======================================================================== ENDINGS
const ENDINGS := {
	"drain": ["THE WATER KNOWS THE WAY", "You came up out of the drain into the cold brown roar of the Big Muddy and let it carry you three miles south before you dared to breathe.\n\nBy morning your face was on every screen in the state. By nightfall you were a rumor.\n\nYou're free. You're also a fugitive, and the men who put you in Ashgrove are still wearing badges."],
	"drain_ray": ["TWO MEN IN THE RIVER", "Ray laughed when the water hit him — a young man's laugh out of an old man's chest. Forty-nine years, and the river still remembered him.\n\nYou carried him the last mile. He held on.\n\nThey never found either of you. Somewhere downriver, an old man fishes every morning, and a girl named Nia gets letters with no return address."],
	"laundry": ["CLEAN SHEETS", "Forty minutes under a mountain of wet linen, breathing through a gap the size of a thumb. The truck stopped. Doors. Voices. Then the highway hum.\n\nYou slipped out at a red light in Harlow City wearing a stolen jumpsuit and a laundry tag.\n\nLou never told anyone. Lou never told anyone anything."],
	"uniform": ["BLUE LINE", "\"Night, Hendricks,\" the gate officer said, and buzzed you through without looking up from his phone.\n\nYou walked to the staff lot, past the cars of men who'd spent your whole sentence looking right through you. They looked through you one last time.\n\nThe uniform is folded in a dumpster forty miles away. You kept the badge."],
	"wall": ["BLACKOUT", "The lights died, the searchlights died, and for ninety seconds Ashgrove was blind.\n\nNinety seconds was enough. The wire bit your hands, the drop broke something in your ankle, and the forest swallowed you whole.\n\nWhen the generators kicked back on, there was only a rope swinging in the rain."],
	"truth": ["THE TRUTH", "At 6:04 a.m., eleven State Police cruisers came up the Ashgrove road with their lights on and their sirens off.\n\nCaptain Harlan Voss was arrested in the parking lot. Detective Glenn Voss was arrested at his kitchen table. Warden Crane resigned before lunch.\n\nNinety-three days later, a judge vacated your conviction. Nia played her song at the courthouse steps. You hummed along.\n\nYou walked out the front gate. Nobody had to look the other way."],
	"supermax": ["SUPERMAX", "Three attempts. The state ran out of patience.\n\nThey moved you at 4 a.m. in chains to a concrete box in the desert, twenty-three hours a day alone with the hum of a fluorescent light.\n\nThe truth is still out there, buried in a captain's ledger. Maybe someday someone else will dig it up.\n\n(Load a save to try again.)"],
}
func ending_epilogue(kind: String) -> String:
	var extra = ""
	if kind != "truth" and kind != "supermax":
		if GS.f("tomas_double"): extra += "\n\nTomas fed Voss a lie that sent three guards to the wrong side of the prison. His sister was never deported."
		elif GS.f("tomas_exposed"): extra += "\n\nTomas was transferred north. You never learned what happened to his sister."
		if GS.f("ray_dead"): extra += "\n\nYou think of Ray every time you see moving water."
		if GS.has("ledger") or GS.has("statement") or GS.has("confession"): extra += "\n\nThe evidence in your pocket reached a reporter in Harlow City. The story ran on a Sunday."
	return extra
