extends Node
## Dev harness: drives the real game and captures screenshots (used for visual QA under Xvfb).
var g: GameMain
var out := "/tmp/claude-0/shots/"
func run(game: GameMain) -> void:
	g = game; DirAccess.make_dir_recursive_absolute(out)
	await _wait(20); _shot("00_menu")
	g.new_game(true)
	await _wait(40); _shot("01_start_hud")
	Input.action_press("move_forward"); await _wait(50); Input.action_release("move_forward"); _shot("02_walked")
	g.player.yaw = PI; await _wait(10); _shot("03_turn")
	var t = g.pop.get_npc("tomas"); t.global_position = g.player.global_position + Vector3(0, 0, -1.6); t.path = []
	await _wait(5); g.start_dialogue(t); await _wait(40); _shot("04_dialogue")
	g.close_dialogue(); await _wait(5)
	GS.give("screwdriver"); GS.give("cigarettes", 12); GS.give("painkillers")
	g.ui.open_panel("inventory"); await _wait(8); _shot("05_inventory"); g.ui.close_panel()
	g.ui.open_panel("map"); await _wait(8); _shot("06_map"); g.ui.close_panel()
	g.ui.open_panel("journal"); await _wait(8); _shot("07_journal"); g.ui.close_panel()
	g.ui.pause(true); await _wait(8); _shot("08_pause"); g.ui.open_settings("pause"); await _wait(8); _shot("09_settings"); g.ui.close_panel(); g.ui.pause(false)
	g.player.global_position = Vector3(20, 0.1, -20); GS.time = 13 * 60; await _wait(40); _shot("10_yard_day")
	g.player.global_position = Vector3(76, 0.1, -40); GS.time = 12 * 60; await _wait(40); _shot("11_cafeteria")
	g.player.global_position = Vector3(-47.1, -4.9, 0); await _wait(40); _shot("12_tunnel")
	g.player.global_position = Vector3(10, 0.1, 30); GS.time = 23 * 60; GS.weather = {"rain": 1.0, "storm": 1.0, "fog": 0.3}; await _wait(50); _shot("13_night_storm")
	get_tree().quit()
func _wait(n: int) -> void:
	for i in n: await get_tree().process_frame
func _shot(name: String) -> void:
	get_viewport().get_texture().get_image().save_png(out + name + ".png"); print("SHOT ", name)

## Long headless simulation: exercises AI schedules, fights, arrests, sleep, save/load.
func sim(game: GameMain) -> void:
	g = game
	g.new_game(true)
	Settings.v.time_scale = 12.0
	var t0 := Time.get_ticks_msec()
	for step in 40:
		await _wait(30)
		if step == 5:
			var b = g.pop.get_npc("bruno"); b.global_position = g.player.global_position + Vector3(0, 0, -1.2); b.start_fight(g.player)
		if step == 8: g.player._attack("jab")
		if step == 12: g.save_game("1")
		if step == 14: g.load_game("1")
		if step == 18:
			GS.time = floorf(GS.time / 1440.0) * 1440.0 + 22 * 60; g.player.global_position = Vector3(0, 0.1, 0)
		if step == 22:
			var gd: NPC = null
			for n in g.pop.npcs:
				if n.role == "guard" and not n.def.get("tower", false): gd = n; break
			gd.global_position = g.player.global_position + Vector3(1, 0, 0); gd.alert(g.player, "test")
		if step == 30: g._sleep()
		var modes := {}
		for n in g.pop.npcs: modes[n.mode] = modes.get(n.mode, 0) + 1
		print("SIM step=%d day=%d %s phase=%s mode=%s npc_modes=%s hp=%.0f" % [step, GS.day(), GS.clock(), GS.phase(), GS.mode, str(modes), GS.health])
	print("SIM_DONE in %d ms" % (Time.get_ticks_msec() - t0))
	get_tree().quit()
