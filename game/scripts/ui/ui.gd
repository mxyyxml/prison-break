class_name UI
extends CanvasLayer
## Every screen in DEADLOCK: loading, main/pause menus, saves, settings (incl. key rebinding), HUD, inventory & crafting,
## stash, trading, map, journal, missions, dialogue, documents, cinematics and endings.

const ACCENT := Color(0.88, 0.42, 0.12)
const STEEL := Color(0.62, 0.69, 0.74)
const BG := Color(0.035, 0.04, 0.05, 0.94)
const GOOD := Color(0.45, 0.85, 0.5)
const BAD := Color(0.95, 0.35, 0.3)
var F_TITLE: Font
var F_HEAD: Font
var F_BODY: Font
var F_BODY_B: Font
var game: Node
var theme_: Theme

var root: Control
var hud: Control
var fade_rect: ColorRect
var loading: Control
var menu: Control
var pause_menu: Control
var panel: Control           # currently open full-screen panel
var panel_kind = ""
var dlg: Control
var dialogue_npc: NPC = null
var dlg_tree = {}
var dlg_node = ""
var dlg_text: RichTextLabel
var dlg_name: Label
var dlg_choices: VBoxContainer
var dlg_cam: Camera3D
var typing = 0.0
var bubbles = {}
var notes_box: VBoxContainer
var toast_lbl: Label
var loc_lbl: Label
var loc_sub: Label
var prompt_lbl: Label
var bars = {}
var clock_lbl: Label
var phase_lbl: Label
var obj_lbl: RichTextLabel
var compass: Control
var eye: Control
var heat_bar: ProgressBar
var injuries_lbl: Label
var hit_rect: ColorRect
var progress_box: Control
var progress_bar: ProgressBar
var progress_cb: Callable
var progress_t = 0.0
var progress_dur = 0.0
var cine: Label
var letterbox: Array[ColorRect] = []
var pa_lbl: Label
var settings_return = ""
var rebinding = ""

func _ready() -> void:
	layer = 10; process_mode = Node.PROCESS_MODE_ALWAYS
	F_TITLE = load("res://assets/fonts/oswald-latin-700-normal.woff2"); F_HEAD = load("res://assets/fonts/oswald-latin-500-normal.woff2")
	F_BODY = load("res://assets/fonts/inter-latin-400-normal.woff2"); F_BODY_B = load("res://assets/fonts/inter-latin-600-normal.woff2")
	_build_theme()
	root = Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT); root.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.theme = theme_; add_child(root)
	_build_hud()
	fade_rect = ColorRect.new(); fade_rect.color = Color(0, 0, 0, 0); fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT); fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(fade_rect)
	for i in 2:
		var lb = ColorRect.new(); lb.color = Color(0, 0, 0); lb.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(lb); letterbox.append(lb)
		lb.anchor_right = 1; lb.anchor_top = 0 if i == 0 else 1; lb.anchor_bottom = 0 if i == 0 else 1; lb.offset_bottom = 0; lb.offset_top = 0
	cine = _label("", F_HEAD, 34, Color(0.92, 0.9, 0.85)); cine.set_anchors_preset(Control.PRESET_FULL_RECT); cine.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cine.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; cine.modulate.a = 0; cine.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; root.add_child(cine)
	cine.add_theme_constant_override("line_spacing", 10); cine.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9)); cine.add_theme_constant_override("shadow_offset_y", 3)

# ======================================================================== theme & helpers
func _sb(bg: Color, border := Color(0, 0, 0, 0), bw := 0, radius := 3, pad := 10.0) -> StyleBoxFlat:
	var s = StyleBoxFlat.new(); s.bg_color = bg; s.border_color = border; s.set_border_width_all(bw); s.set_corner_radius_all(radius)
	s.content_margin_left = pad; s.content_margin_right = pad; s.content_margin_top = pad * 0.6; s.content_margin_bottom = pad * 0.6
	return s

func _build_theme() -> void:
	theme_ = Theme.new(); theme_.default_font = F_BODY; theme_.default_font_size = 18
	theme_.set_stylebox("panel", "Panel", _sb(BG, Color(1, 1, 1, 0.06), 1, 4))
	theme_.set_stylebox("panel", "PanelContainer", _sb(BG, Color(1, 1, 1, 0.06), 1, 4, 18))
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		var c = {"normal": Color(1, 1, 1, 0.04), "hover": Color(ACCENT, 0.22), "pressed": Color(ACCENT, 0.4), "focus": Color(ACCENT, 0.18), "disabled": Color(1, 1, 1, 0.02)}[st]
		var b = _sb(c, ACCENT if st in ["hover", "focus"] else Color(1, 1, 1, 0.08), 1, 2, 16)
		if st in ["hover", "focus"]: b.border_width_left = 4
		theme_.set_stylebox(st, "Button", b)
	theme_.set_color("font_color", "Button", Color(0.86, 0.86, 0.84)); theme_.set_color("font_hover_color", "Button", Color(1, 1, 1)); theme_.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.3))
	theme_.set_font("font", "Button", F_HEAD); theme_.set_font_size("font_size", "Button", 20)
	theme_.set_stylebox("background", "ProgressBar", _sb(Color(1, 1, 1, 0.08), Color(0, 0, 0, 0), 0, 1, 0)); theme_.set_stylebox("fill", "ProgressBar", _sb(ACCENT, Color(0, 0, 0, 0), 0, 1, 0))
	theme_.set_stylebox("slider", "HSlider", _sb(Color(1, 1, 1, 0.12), Color(0, 0, 0, 0), 0, 2, 2)); theme_.set_stylebox("grabber_area", "HSlider", _sb(Color(ACCENT, 0.8), Color(0, 0, 0, 0), 0, 2, 2))
	theme_.set_stylebox("grabber_area_highlight", "HSlider", _sb(ACCENT, Color(0, 0, 0, 0), 0, 2, 2))
	theme_.set_stylebox("normal", "OptionButton", _sb(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.1), 1, 2)); theme_.set_stylebox("hover", "OptionButton", _sb(Color(ACCENT, 0.2), ACCENT, 1, 2))
	theme_.set_stylebox("panel", "PopupMenu", _sb(Color(0.06, 0.07, 0.08, 0.98), Color(1, 1, 1, 0.1), 1, 2))
	theme_.set_stylebox("panel", "TabContainer", _sb(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 12))
	theme_.set_stylebox("tab_selected", "TabContainer", _sb(Color(ACCENT, 0.25), ACCENT, 0, 0, 16)); theme_.set_stylebox("tab_unselected", "TabContainer", _sb(Color(1, 1, 1, 0.03), Color(0, 0, 0, 0), 0, 0, 16))
	theme_.set_stylebox("tab_hovered", "TabContainer", _sb(Color(ACCENT, 0.12), Color(0, 0, 0, 0), 0, 0, 16)); theme_.set_font("font", "TabContainer", F_HEAD); theme_.set_font_size("font_size", "TabContainer", 19)
	theme_.set_color("font_color", "Label", Color(0.86, 0.86, 0.84))

func _label(text: String, font: Font = null, size := 18, color := Color(0.86, 0.86, 0.84)) -> Label:
	var l = Label.new(); l.text = text; if font: l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", color); l.mouse_filter = Control.MOUSE_FILTER_IGNORE; return l

func _button(text: String, cb: Callable, w := 0.0) -> Button:
	var b = Button.new(); b.text = text; b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.custom_minimum_size = Vector2(w, 46)
	b.pressed.connect(func(): Sound.ui("ui_click"); cb.call()); b.mouse_entered.connect(func(): Sound.ui("ui_hover"); b.grab_focus())
	return b

func _fullscreen_panel(title: String) -> Control:
	var c = Control.new(); c.set_anchors_preset(Control.PRESET_FULL_RECT)
	var blur = ColorRect.new(); blur.set_anchors_preset(Control.PRESET_FULL_RECT); var sm = ShaderMaterial.new(); sm.shader = _blur_shader(); blur.material = sm; c.add_child(blur)
	var pc = PanelContainer.new(); pc.anchor_left = 0.06; pc.anchor_right = 0.94; pc.anchor_top = 0.07; pc.anchor_bottom = 0.93; c.add_child(pc)
	var v = VBoxContainer.new(); v.add_theme_constant_override("separation", 12); pc.add_child(v)
	var h = HBoxContainer.new(); v.add_child(h)
	var t = _label(title.to_upper(), F_TITLE, 38, Color(0.95, 0.93, 0.9)); h.add_child(t)
	var sp = Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(sp)
	h.add_child(_label("[ESC] CLOSE", F_HEAD, 16, STEEL))
	var line = ColorRect.new(); line.color = ACCENT; line.custom_minimum_size = Vector2(0, 2); v.add_child(line)
	c.set_meta("body", v)
	c.modulate.a = 0; create_tween().tween_property(c, "modulate:a", 1.0, 0.18)
	return c

static var _blur: Shader
func _blur_shader() -> Shader:
	if _blur: return _blur
	_blur = Shader.new()
	_blur.code = "shader_type canvas_item;\nuniform sampler2D st : hint_screen_texture, filter_linear_mipmap;\nvoid fragment(){ vec4 c = textureLod(st, SCREEN_UV, 3.0); c.rgb = mix(c.rgb, vec3(dot(c.rgb, vec3(0.3,0.59,0.11))), 0.5) * 0.35; COLOR = vec4(c.rgb, 1.0); }"
	return _blur

# ======================================================================== loading
const TIPS := ["Guards see less at night and when you crouch. Searchlights see everything.", "Every inmate remembers what you did to them.", "Keep contraband in the loose block in your cell. Guards toss bunks, not walls.",
	"Hunger and exhaustion slow you down. Eat at mealtimes, sleep after lockdown.", "A guard's suspicion builds before they act. Break line of sight.", "There are four ways out of Ashgrove. And a fifth that isn't a way out at all.",
	"Old Ray knows more about this place than the men who run it.", "Fail an escape and they'll patch that route. Three strikes and you're gone for good.", "Trade with cigarettes. Everything has a price inside."]
func show_loading(p: float, text: String) -> void:
	if loading == null:
		loading = Control.new(); loading.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(loading)
		var bg = ColorRect.new(); bg.color = Color(0.02, 0.022, 0.026); bg.set_anchors_preset(Control.PRESET_FULL_RECT); loading.add_child(bg)
		var title = _label("DEADLOCK", F_TITLE, 120, Color(0.95, 0.93, 0.9)); title.position = Vector2(120, 320); loading.add_child(title)
		var sub = _label("THE ESCAPE", F_HEAD, 34, ACCENT); sub.position = Vector2(128, 470); loading.add_child(sub)
		var tip = _label(TIPS[randi() % TIPS.size()], F_BODY, 20, STEEL); tip.name = "Tip"; tip.anchor_top = 1; tip.anchor_bottom = 1; tip.position = Vector2(128, -170); tip.size = Vector2(1300, 40); loading.add_child(tip)
		var pb = ProgressBar.new(); pb.name = "Bar"; pb.show_percentage = false; pb.anchor_top = 1; pb.anchor_bottom = 1; pb.anchor_right = 1; pb.offset_left = 128; pb.offset_right = -128; pb.offset_top = -110; pb.offset_bottom = -104; loading.add_child(pb)
		var st = _label("", F_HEAD, 18, Color(0.75, 0.75, 0.72)); st.name = "Status"; st.anchor_top = 1; st.anchor_bottom = 1; st.position = Vector2(128, -96); loading.add_child(st)
	(loading.get_node("Bar") as ProgressBar).value = p * 100.0
	(loading.get_node("Status") as Label).text = text.to_upper() + "…"
	loading.visible = true

func hide_loading() -> void:
	if loading == null: return
	var tw = create_tween(); tw.tween_property(loading, "modulate:a", 0.0, 0.6); tw.tween_callback(_loading_hidden)

func _loading_hidden() -> void:
	loading.visible = false; loading.modulate.a = 1

# ======================================================================== main menu
func main_menu(show: bool) -> void:
	hud.visible = not show
	if menu: menu.queue_free(); menu = null
	if not show: return
	menu = Control.new(); menu.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(menu)
	var grad = TextureRect.new(); var gt = GradientTexture2D.new(); var gr = Gradient.new(); gr.set_color(0, Color(0, 0, 0, 0.92)); gr.set_color(1, Color(0, 0, 0, 0.0)); gt.gradient = gr; gt.fill_to = Vector2(0.7, 0)
	grad.texture = gt; grad.set_anchors_preset(Control.PRESET_FULL_RECT); grad.stretch_mode = TextureRect.STRETCH_SCALE; menu.add_child(grad)
	var v = VBoxContainer.new(); v.position = Vector2(110, 170); v.custom_minimum_size = Vector2(440, 0); v.add_theme_constant_override("separation", 8); menu.add_child(v)
	v.add_child(_label("DEADLOCK", F_TITLE, 118, Color(0.96, 0.94, 0.9)))
	var s = _label("T H E   E S C A P E", F_HEAD, 28, ACCENT); v.add_child(s)
	var gap = Control.new(); gap.custom_minimum_size = Vector2(0, 50); v.add_child(gap)
	var btns = []
	if GS.has_any_save(): btns.append(_button("CONTINUE", func(): game.load_game(GS.latest_slot()), 420))
	btns.append(_button("NEW GAME", func(): game.new_game(), 420))
	btns.append(_button("MULTIPLAYER", func(): mp_menu(), 420))
	btns.append(_button("LOAD GAME", func(): open_saves(false), 420))
	btns.append(_button("SETTINGS", func(): open_settings("menu"), 420))
	btns.append(_button("CREDITS", func(): credits(), 420))
	btns.append(_button("QUIT TO DESKTOP", func(): get_tree().quit(), 420))
	var i = 0
	for b in btns:
		v.add_child(b); b.modulate.a = 0; b.position.x = -40
		var tw = create_tween(); tw.tween_interval(0.08 * i); tw.tween_property(b, "modulate:a", 1.0, 0.35); i += 1
	btns[0].grab_focus.call_deferred()
	var ver = _label("v1.0.0  ·  Built with Godot Engine & Blender", F_BODY, 14, Color(1, 1, 1, 0.35)); ver.anchor_top = 1; ver.anchor_bottom = 1; ver.position = Vector2(110, -50); menu.add_child(ver)
	var q = _label("\"Nobody inside Ashgrove has ever listened.\"", F_BODY, 18, Color(1, 1, 1, 0.5)); q.anchor_left = 1; q.anchor_right = 1; q.anchor_top = 1; q.anchor_bottom = 1; q.position = Vector2(-560, -60); menu.add_child(q)

func credits() -> void:
	var c = _fullscreen_panel("Credits"); root.add_child(c); _set_panel(c, "credits")
	var t = RichTextLabel.new(); t.bbcode_enabled = true; t.size_flags_vertical = Control.SIZE_EXPAND_FILL; t.add_theme_font_size_override("normal_font_size", 20)
	t.text = "[center][font_size=44]DEADLOCK: THE ESCAPE[/font_size]\n\nGame design, writing, code, 3D modelling, rigging, animation, texturing and sound design\ncreated for this project.\n\n[color=#e06a1e]Tools[/color]\nGodot Engine 4.3 (MIT)\nBlender 4.2 — characters, rigs, animation, environment kit, baked PBR materials\nPython / NumPy — synthesized sound effects, ambience and score\n\n[color=#e06a1e]Typefaces[/color]\nOswald & Inter — SIL Open Font License\n\nAshgrove, its people and its crimes are fictional.\n\nThanks for playing.[/center]"
	c.get_meta("body").add_child(t)

# ======================================================================== pause
func pause(show: bool) -> void:
	if pause_menu: pause_menu.queue_free(); pause_menu = null
	if show:
		GS.mode = "paused"; get_tree().paused = not Net.is_mp(); Input.mouse_mode = Input.MOUSE_MODE_VISIBLE; Sound.muffle(true); Sound.ui("ui_open")
		pause_menu = _fullscreen_panel("Paused"); root.add_child(pause_menu)
		var body: VBoxContainer = pause_menu.get_meta("body")
		var h = HBoxContainer.new(); h.add_theme_constant_override("separation", 40); h.size_flags_vertical = Control.SIZE_EXPAND_FILL; body.add_child(h)
		var v = VBoxContainer.new(); v.custom_minimum_size = Vector2(380, 0); v.add_theme_constant_override("separation", 6); h.add_child(v)
		var entries = [["RESUME", func(): pause(false)], ["INVENTORY", func(): pause(false); open_panel("inventory")], ["MAP", func(): pause(false); open_panel("map")], ["JOURNAL", func(): pause(false); open_panel("journal")],
				["MISSIONS", func(): pause(false); open_panel("missions")], ["SAVE GAME", func(): open_saves(true)], ["LOAD GAME", func(): open_saves(false)], ["SETTINGS", func(): open_settings("pause")],
				["MAIN MENU", func(): pause(false); game.save_game("auto"); game.show_menu()], ["QUIT TO DESKTOP", func(): game.save_game("auto"); get_tree().quit()]]
		if Net.is_mp():   # co-op: the host saves for everyone; leaving ends your session (the host leaving ends it for all)
			entries = entries.filter(func(e): return not e[0] in ["LOAD GAME", "SAVE GAME", "MAIN MENU"])
			if Net.is_server(): entries.insert(5, ["SAVE CO-OP GAME", func(): game.save_game("mp_1")])
			entries.insert(entries.size() - 1, ["LEAVE SESSION" if Net.is_client() else "END SESSION", func(): pause(false); game.mp_leave("You left the session.")])
		for e in entries:
			v.add_child(_button(e[0], e[1], 380))
		v.get_child(0).grab_focus.call_deferred()
		var info = VBoxContainer.new(); info.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(info)
		info.add_child(_label("DAY %d  ·  %s  ·  %s" % [GS.day(), GS.weekday().to_upper(), GS.clock()], F_HEAD, 26, ACCENT))
		info.add_child(_label(game.zone_name, F_HEAD, 22))
		var tr = GS.tracked
		info.add_child(_label("Current objective: " + (game.story.mission_title(tr) if tr != "" else "—"), F_BODY, 18, STEEL))
		info.add_child(_rep_bars())
	else:
		if GS.mode == "paused": GS.mode = "play"; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_tree().paused = false; Sound.muffle(false)

func _rep_bars() -> Control:
	var g = GridContainer.new(); g.columns = 2; g.add_theme_constant_override("h_separation", 16)
	for k in GS.REP_LABELS:
		g.add_child(_label(GS.REP_LABELS[k], F_HEAD, 18))
		var pb = ProgressBar.new(); pb.min_value = -100; pb.max_value = 100; pb.value = GS.rep.get(k, 0); pb.custom_minimum_size = Vector2(260, 12); pb.show_percentage = false
		pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER; g.add_child(pb)
	g.add_child(_label("Guard heat", F_HEAD, 18)); var hb = ProgressBar.new(); hb.value = GS.heat; hb.custom_minimum_size = Vector2(260, 12); hb.show_percentage = false; hb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_theme_stylebox_override("fill", _sb(BAD, Color(0, 0, 0, 0), 0, 1, 0)); g.add_child(hb)
	g.add_child(_label("Strikes", F_HEAD, 18)); g.add_child(_label("%d / 3" % GS.strikes, F_BODY_B, 18, BAD if GS.strikes > 0 else STEEL))
	return g

# ======================================================================== saves
func open_saves(saving: bool) -> void:
	var c = _fullscreen_panel("Save Game" if saving else "Load Game"); root.add_child(c); _set_panel(c, "saves", true)
	var body: VBoxContainer = c.get_meta("body")
	for s in GS.saves_list():
		var d: Dictionary = s.d
		var row = HBoxContainer.new(); row.add_theme_constant_override("separation", 16); body.add_child(row)
		var name = {"auto": "AUTOSAVE", "checkpoint": "CHECKPOINT", "1": "SLOT 1", "2": "SLOT 2", "3": "SLOT 3"}[s.slot]
		var info = "— empty —" if d.is_empty() else "Day %d · %s · %s     saved %s" % [int(d.time / 1440.0) + 1, "%02d:%02d" % [int(fmod(d.time, 1440.0) / 60), int(fmod(d.time, 60.0))], d.get("location", ""), d.get("saved_at", "")]
		var b: Button
		if saving:
			b = _button(name, func(): game.save_game(s.slot); close_panel(), 260); b.disabled = s.slot in ["auto", "checkpoint"]
		else:
			b = _button(name, func(): close_panel(); pause(false); game.load_game(s.slot), 260); b.disabled = d.is_empty()
		row.add_child(b); row.add_child(_label(info, F_BODY, 18, STEEL))
	if menu == null and pause_menu: pause_menu.visible = false

# ======================================================================== settings
func open_settings(from: String) -> void:
	settings_return = from
	var c = _fullscreen_panel("Settings"); root.add_child(c); _set_panel(c, "settings", true)
	if pause_menu: pause_menu.visible = false
	var tabs = TabContainer.new(); tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL; c.get_meta("body").add_child(tabs)
	var S = Settings
	var page = func(name: String) -> VBoxContainer:
		var sc = ScrollContainer.new(); sc.name = name; tabs.add_child(sc)
		var v = VBoxContainer.new(); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; v.add_theme_constant_override("separation", 10); sc.add_child(v); return v
	var row = func(v: VBoxContainer, label: String, ctl: Control) -> void:
		var h = HBoxContainer.new(); var l = _label(label, F_BODY, 19); l.custom_minimum_size = Vector2(380, 0); h.add_child(l); ctl.custom_minimum_size.x = 380; h.add_child(ctl); v.add_child(h)
	var opt = func(v, label: String, key: String, items: Array, values: Array = []) -> void:
		var ob = OptionButton.new()
		for it in items: ob.add_item(str(it))
		var vals: Array = values if values.size() else items
		ob.selected = maxi(0, vals.find(S.v[key]))
		ob.item_selected.connect(func(i): Sound.ui("ui_click"); S.set_value(key, vals[i]))
		row.call(v, label, ob)
	var chk = func(v, label: String, key: String) -> void:
		var cb = CheckButton.new(); cb.button_pressed = bool(S.v[key]); cb.toggled.connect(func(on): Sound.ui("ui_click"); S.set_value(key, on)); row.call(v, label, cb)
	var sld = func(v, label: String, key: String, lo: float, hi: float, step: float) -> void:
		var hs = HSlider.new(); hs.min_value = lo; hs.max_value = hi; hs.step = step; hs.value = float(S.v[key]); hs.value_changed.connect(func(x): S.set_value(key, x)); row.call(v, label, hs)
	var d: VBoxContainer = page.call("Display")
	opt.call(d, "Window mode", "window_mode", ["Fullscreen", "Exclusive Fullscreen", "Borderless", "Windowed"])
	opt.call(d, "Resolution (windowed)", "resolution", Settings.RESOLUTIONS.map(func(r): return "%d × %d" % [r.x, r.y]), range(Settings.RESOLUTIONS.size()))
	chk.call(d, "V-Sync", "vsync")
	opt.call(d, "Frame rate limit", "max_fps", ["Unlimited", "30", "60", "120", "144"], [0, 30, 60, 120, 144])
	opt.call(d, "Render scale (FSR 2 below 100%)", "scale", ["50%", "67%", "75%", "85%", "100%"], [0.5, 0.67, 0.75, 0.85, 1.0])
	opt.call(d, "MSAA", "msaa", ["Off", "2×", "4×"], [0, 1, 2])
	chk.call(d, "TAA (temporal anti-aliasing)", "taa")
	var g: VBoxContainer = page.call("Graphics")
	var pre = HBoxContainer.new(); pre.add_child(_label("Quality preset", F_BODY, 19)); pre.get_child(0).custom_minimum_size = Vector2(380, 0)
	for p in ["Low", "Medium", "High", "Ultra"]:
		pre.add_child(_button(p.to_upper(), func(): S.apply_preset(p); close_panel(); open_settings(settings_return), 120))
	g.add_child(pre)
	opt.call(g, "Shadow quality", "shadows", ["Off", "Low", "Medium", "High", "Ultra"], [0, 1, 2, 3, 4])
	chk.call(g, "Global illumination (SDFGI)", "sdfgi"); chk.call(g, "Ambient occlusion (SSAO)", "ssao"); chk.call(g, "Indirect light (SSIL)", "ssil")
	chk.call(g, "Screen-space reflections", "ssr"); chk.call(g, "Volumetric fog & light shafts", "volumetric"); chk.call(g, "Bloom", "glow")
	sld.call(g, "Draw distance", "draw", 180, 650, 10); sld.call(g, "Field of view", "fov", 55, 100, 1); sld.call(g, "Brightness", "brightness", 0.6, 1.5, 0.05)
	var a: VBoxContainer = page.call("Audio")
	for k in [["Master", "master"], ["Music", "music"], ["Sound effects", "sfx"], ["Ambience", "ambience"], ["Voices", "voice"]]: sld.call(a, k[0], k[1], 0, 1, 0.01)
	var ct: VBoxContainer = page.call("Controls")
	sld.call(ct, "Mouse sensitivity", "sens", 0.2, 3.0, 0.05); sld.call(ct, "Controller sensitivity", "pad_sens", 0.2, 3.0, 0.05); chk.call(ct, "Invert Y axis", "invert_y")
	ct.add_child(_label("KEY BINDINGS  (click, then press a key or mouse button)", F_HEAD, 20, ACCENT))
	for act in Settings.ACTIONS:
		var b = Button.new(); b.text = Settings.bind_label(act); b.name = act
		b.pressed.connect(func(): rebinding = act; b.text = "…press a key…"; Sound.ui("ui_click"))
		row.call(ct, Settings.ACTIONS[act][0], b)
	ct.add_child(_button("RESET TO DEFAULTS", func(): S.reset_binds(); close_panel(); open_settings(settings_return), 380))
	ct.add_child(_label("Controller: left stick move · right stick look · A jump · B crouch · X interact · Y inventory · RB attack · LB block · LT sprint · R3 dodge · Start pause · Back map", F_BODY, 16, STEEL))
	var gp: VBoxContainer = page.call("Gameplay")
	chk.call(gp, "Subtitles", "subtitles"); chk.call(gp, "Hints", "hints"); chk.call(gp, "Camera shake", "shake")
	opt.call(gp, "Time speed (1 real second = N game minutes)", "time_scale", ["Slow (0.5)", "Normal (1)", "Fast (2)"], [0.5, 1.0, 2.0])

func _input(e: InputEvent) -> void:
	if rebinding != "" and (e is InputEventKey or e is InputEventMouseButton) and e.is_pressed():
		get_viewport().set_input_as_handled()
		if not (e is InputEventKey and e.keycode == KEY_ESCAPE and rebinding != "pause"): Settings.rebind(rebinding, e)
		var act = rebinding; rebinding = ""
		if panel:
			var b = panel.find_child(act, true, false) as Button
			if b: b.text = Settings.bind_label(act)
		return
	if GS.mode == "dialogue" and dlg and dlg.visible:
		for i in 4:
			if e.is_action_pressed("choice_%d" % (i + 1)):
				var btns = dlg_choices.get_children()
				if i < btns.size(): btns[i].emit_signal("pressed")
		if (e.is_action_pressed("interact") or e.is_action_pressed("ui_accept")) and typing < 1.0: typing = 1.0; get_viewport().set_input_as_handled()

# ======================================================================== panels
func _set_panel(c: Control, kind: String, stacked := false) -> void:
	if panel and not stacked: panel.queue_free()
	if stacked and panel: panel.set_meta("under", true)
	if stacked: c.set_meta("prev", panel)
	panel = c; panel_kind = kind
	Sound.ui("ui_open")

func close_panel() -> void:
	if panel == null:
		if GS.mode in ["inventory", "map", "journal", "missions", "trade", "document", "panel"]: GS.mode = "play"; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	var prev = panel.get_meta("prev") if panel.has_meta("prev") else null
	panel.queue_free(); panel = prev if prev != null and is_instance_valid(prev) else null; panel_kind = "" if panel == null else panel_kind
	Sound.ui("ui_close"); rebinding = ""
	if pause_menu: pause_menu.visible = true; return
	if menu: return
	if panel == null and GS.mode in ["inventory", "map", "journal", "missions", "trade", "document", "panel", "stash"]:
		if Net.is_client() and GS.mode in ["trade", "panel"]: Net.send_action("close_panel")
		GS.mode = "play"; Input.mouse_mode = Input.MOUSE_MODE_CAPTURED; get_tree().paused = false
		if dialogue_npc: game.close_dialogue()

func open_panel(kind: String) -> void:
	GS.mode = kind if kind != "stash" else "panel"; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	match kind:
		"inventory", "stash": _inventory(kind == "stash")
		"map": _map()
		"journal": _journal()
		"missions": _missions()

func _item_card(s: Dictionary, on_click: Callable, selected := false) -> Button:
	var it: Dictionary = GS.ITEMS[s.id]
	var b = Button.new(); b.custom_minimum_size = Vector2(150, 96); b.clip_text = true
	var col = {"currency": Color(0.8, 0.7, 0.3), "food": Color(0.5, 0.75, 0.4), "medical": Color(0.85, 0.35, 0.35), "tool": STEEL, "weapon": BAD, "key": Color(0.9, 0.8, 0.3), "evidence": Color(0.6, 0.6, 1.0), "disguise": Color(0.35, 0.5, 0.9), "trade": Color(0.9, 0.6, 0.3), "quest": ACCENT, "material": Color(0.6, 0.6, 0.55)}.get(it.cat, STEEL)
	var sb = _sb(Color(col, 0.12 if not selected else 0.3), col if selected else Color(col, 0.35), 1, 3, 8); b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", _sb(Color(col, 0.28), col, 2, 3, 8))
	b.text = "%s%s\n%s" % [it.name, ("  ×%d" % s.n) if s.n > 1 else "", ("● CONTRABAND" if it.get("contraband", false) else it.cat.to_upper()) + ("  [EQUIPPED]" if GS.equipped == s.id or GS.wearing == s.id else "")]
	b.add_theme_font_override("font", F_BODY_B); b.add_theme_font_size_override("font_size", 15); b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.pressed.connect(func(): Sound.ui("ui_click"); on_click.call())
	return b

var _inv_sel = ""
func _inventory(stash_mode: bool) -> void:
	var c = _fullscreen_panel("Stash" if stash_mode else "Inventory"); root.add_child(c); _set_panel(c, "stash" if stash_mode else "inventory")
	var body: VBoxContainer = c.get_meta("body")
	var h = HBoxContainer.new(); h.size_flags_vertical = Control.SIZE_EXPAND_FILL; h.add_theme_constant_override("separation", 24); body.add_child(h)
	var left = VBoxContainer.new(); left.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(left)
	left.add_child(_label("CARRIED  —  %d cigarettes" % GS.count("cigarettes"), F_HEAD, 20, ACCENT))
	var grid = GridContainer.new(); grid.columns = 5; grid.add_theme_constant_override("h_separation", 8); grid.add_theme_constant_override("v_separation", 8)
	var sc = ScrollContainer.new(); sc.size_flags_vertical = Control.SIZE_EXPAND_FILL; sc.add_child(grid); left.add_child(sc)
	for s in GS.inv:
		grid.add_child(_item_card(s, func(): _inv_sel = s.id; close_panel(); open_panel("stash" if stash_mode else "inventory"), _inv_sel == s.id))
	var right = VBoxContainer.new(); right.custom_minimum_size = Vector2(520, 0); right.add_theme_constant_override("separation", 10); h.add_child(right)
	if stash_mode:
		right.add_child(_label("HIDDEN IN THE WALL", F_HEAD, 20, ACCENT))
		var g2 = GridContainer.new(); g2.columns = 3; right.add_child(g2)
		for s in GS.stash:
			g2.add_child(_item_card(s, func():
				if Net.is_client(): Net.send_action("stash_take", s.id); close_panel(); return
				GS.give(s.id, s.n, true); GS.stash.erase(s); close_panel(); open_panel("stash")))
		if _inv_sel != "" and GS.has(_inv_sel):
			right.add_child(_button("HIDE " + GS.ITEMS[_inv_sel].name.to_upper(), func():
				if Net.is_client(): Net.send_action("stash_put", _inv_sel); _inv_sel = ""; close_panel(); return
				var n = GS.count(_inv_sel); GS.take(_inv_sel, n); var found = false
				for s in GS.stash:
					if s.id == _inv_sel: s.n += n; found = true
				if not found: GS.stash.append({"id": _inv_sel, "n": n})
				_inv_sel = ""; close_panel(); open_panel("stash"), 500))
		right.add_child(_label("Guards search bunks and bodies. They don't search the wall.", F_BODY, 16, STEEL))
	else:
		if _inv_sel != "" and GS.has(_inv_sel):
			var it: Dictionary = GS.ITEMS[_inv_sel]
			right.add_child(_label(it.name.to_upper(), F_TITLE, 30))
			var d = _label(it.desc, F_BODY, 18); d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; d.custom_minimum_size = Vector2(500, 0); right.add_child(d)
			right.add_child(_label("Trade value: %d cigarettes%s" % [it.value, "   ·   CONTRABAND — confiscated if searched" if it.get("contraband", false) else ""], F_BODY, 16, BAD if it.get("contraband", false) else STEEL))
			if it.has("use"): right.add_child(_button("USE", func(): game.use_item(_inv_sel); close_panel(); open_panel("inventory"), 500))
			if it.cat == "weapon": right.add_child(_button("UNEQUIP" if GS.equipped == _inv_sel else "EQUIP", func(): game.use_item(_inv_sel); close_panel(); open_panel("inventory"), 500))
			if _inv_sel == "uniform": right.add_child(_button("TAKE OFF" if GS.wearing == "uniform" else "PUT ON", func(): game.use_item("uniform"); close_panel(); open_panel("inventory"), 500))
			if not it.cat in ["evidence", "quest"]: right.add_child(_button("DROP", func(): game.drop_item(_inv_sel); _inv_sel = ""; close_panel(); open_panel("inventory"), 500))
		right.add_child(_label("CRAFTING", F_HEAD, 22, ACCENT))
		for r in GS.RECIPES:
			var need = ", ".join(r.need.keys().map(func(k): return "%s %d/%d" % [GS.ITEMS[k].name, GS.count(k), r.need[k]]))
			var b = _button("%s  ←  %s" % [GS.ITEMS[r.out].name, need], _craft.bind(r), 500)
			b.disabled = not GS.can_craft(r); b.add_theme_font_size_override("font_size", 16); right.add_child(b)
		right.add_child(_vitals_text())

func _vitals_text() -> Control:
	var l = _label("Health %d · Stamina %d · Hunger %d · Energy %d\nInjuries: %s" % [GS.health, GS.stamina, GS.hunger, GS.energy, ", ".join(GS.injuries.keys().filter(func(k): return k != "painkillers")) if GS.injuries.size() else "none"], F_BODY, 16, STEEL)
	return l

# ---------------------------------------------------------------- trade
var trade_npc: NPC
var offer_mine = {}
var offer_theirs = {}
var npc_goods = {}
func trade_open(n: NPC) -> void:
	trade_npc = n; offer_mine = {}; offer_theirs = {}; _mult_override = -1.0
	goods_for(n)
	_trade_ui()

var _mult_override := -1.0
func trade_mult(n: NPC) -> float: return 1.25 - clampf(GS.opinion(n.id), -50, 50) / 200.0

## The NPC's stock (generated once, kept on the server in multiplayer).
func goods_for(n: NPC) -> Dictionary:
	if not npc_goods.has(n.id):
		var g = {"cigarettes": randi_range(5, 25), "coffee": randi_range(0, 2), "snack": randi_range(0, 3)}
		if n.id == "lou": g.merge({"lockpick": 1, "sedative": 1, "painkillers": 2, "tape": 2, "wire": 2, "paperclip": 3, "battery": 2, "flashlight": 1, "coffee": 4, "maintkey": 1}, true)
		elif n.id == "kane": g.merge({"shiv": 1, "phone": 1}, true)
		elif n.id == "tomas": g.merge({"sugar": 1, "spoon": 1}, true)
		elif randf() < 0.5: g[["tape", "wire", "paperclip", "battery", "bandage", "book", "lighter", "scrap"][randi() % 8]] = 1
		npc_goods[n.id] = g
	return npc_goods[n.id]

## Server-side trade validation for a remote player (runs in that player's context).
func server_trade(n: NPC, mine: Dictionary, theirs: Dictionary) -> bool:
	var goods := goods_for(n)
	for k in mine:
		if not (k is String and GS.ITEMS.has(k)) or not (mine[k] is int) or mine[k] <= 0 or GS.count(k) < mine[k] or GS.ITEMS[k].cat in ["evidence", "quest"]: return false
	for k in theirs:
		if not (k is String and GS.ITEMS.has(k)) or not (theirs[k] is int) or theirs[k] <= 0 or goods.get(k, 0) < theirs[k]: return false
	var want := int(ceil(_trade_value(theirs) * trade_mult(n)))
	if want <= 0 or _trade_value(mine) < want: return false
	for k in mine: GS.take(k, mine[k]); goods[k] = goods.get(k, 0) + mine[k]
	for k in theirs: GS.give(k, theirs[k], true); goods[k] -= theirs[k]
	GS.add_opinion(n.id, 3)
	return true

func _unoffer(offer: Dictionary, k: String) -> void:
	offer[k] -= 1
	if offer[k] <= 0: offer.erase(k)
	close_panel(); _trade_ui()

func _craft(r: Dictionary) -> void:
	if Net.is_client(): Net.send_action("craft", str(GS.RECIPES.find(r)))
	elif GS.craft(r): Sound.ui("ui_confirm")
	close_panel(); open_panel("inventory")

func _trade_value(d: Dictionary) -> int:
	var v = 0
	for k in d: v += GS.ITEMS[k].value * d[k]
	return v

func _trade_ui() -> void:
	var c = _fullscreen_panel("Trade — " + trade_npc.display_name); root.add_child(c); _set_panel(c, "trade")
	var body: VBoxContainer = c.get_meta("body")
	var h = HBoxContainer.new(); h.size_flags_vertical = Control.SIZE_EXPAND_FILL; h.add_theme_constant_override("separation", 30); body.add_child(h)
	var goods: Dictionary = npc_goods[trade_npc.id]
	var col = func(title: String, src: Dictionary, offer: Dictionary, mine: bool) -> void:
		var v = VBoxContainer.new(); v.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(v)
		v.add_child(_label(title, F_HEAD, 22, ACCENT))
		var g = GridContainer.new(); g.columns = 3; v.add_child(g)
		for k in src:
			var avail: int = src[k] - offer.get(k, 0)
			if avail <= 0: continue
			g.add_child(_item_card({"id": k, "n": avail}, func(): offer[k] = offer.get(k, 0) + 1; close_panel(); _trade_ui()))
		v.add_child(_label("OFFERED", F_HEAD, 18, STEEL))
		var g2 = GridContainer.new(); g2.columns = 3; v.add_child(g2)
		for k in offer:
			g2.add_child(_item_card({"id": k, "n": offer[k]}, _unoffer.bind(offer, k)))
	var mine = {}
	for s in GS.inv:
		if not GS.ITEMS[s.id].cat in ["evidence", "quest"]: mine[s.id] = s.n
	col.call("YOUR ITEMS", mine, offer_mine, true)
	col.call(trade_npc.display_name.to_upper(), goods, offer_theirs, false)
	var mult = _mult_override if _mult_override > 0 else trade_mult(trade_npc)
	var give = _trade_value(offer_mine); var want = int(ceil(_trade_value(offer_theirs) * mult))
	var bar = HBoxContainer.new(); body.add_child(bar)
	var fair = give >= want and want > 0
	bar.add_child(_label("You offer %d  ·  They ask %d%s" % [give, want, "   (they like you: better prices)" if mult < 1.1 else ""], F_HEAD, 22, GOOD if fair else STEEL))
	var sp = Control.new(); sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL; bar.add_child(sp)
	var ok = _button("MAKE THE DEAL", func():
		if Net.is_client():
			Net.send_trade(game.pop.npcs.find(trade_npc), offer_mine.duplicate(), offer_theirs.duplicate()); offer_mine = {}; offer_theirs = {}; close_panel(); return
		for k in offer_mine: GS.take(k, offer_mine[k]); goods[k] = goods.get(k, 0) + offer_mine[k]
		for k in offer_theirs: GS.give(k, offer_theirs[k], true); goods[k] -= offer_theirs[k]
		GS.add_opinion(trade_npc.id, 3); Sound.ui("ui_confirm"); offer_mine = {}; offer_theirs = {}; close_panel(); _trade_ui(), 280)
	ok.disabled = not fair; bar.add_child(ok)

# ---------------------------------------------------------------- map
var map_under = false
func _map() -> void:
	var c = _fullscreen_panel("Map — Ashgrove"); root.add_child(c); _set_panel(c, "map")
	var body: VBoxContainer = c.get_meta("body")
	var tb = HBoxContainer.new(); body.add_child(tb)
	tb.add_child(_button("SURFACE" if map_under else "▶ SURFACE", func(): map_under = false; close_panel(); open_panel("map"), 180))
	tb.add_child(_button("▶ UNDERGROUND" if map_under else "UNDERGROUND", func(): map_under = true; close_panel(); open_panel("map"), 220))
	tb.add_child(_label("   Day %d · %s   ·   orange: you   ·   diamond: objective" % [GS.day(), GS.clock()], F_BODY, 16, STEEL))
	var m = MapView.new(); m.ui = self; m.game = game; m.under = map_under; m.size_flags_vertical = Control.SIZE_EXPAND_FILL; m.clip_contents = true; body.add_child(m)

# ---------------------------------------------------------------- journal
func _journal() -> void:
	var c = _fullscreen_panel("Journal"); root.add_child(c); _set_panel(c, "journal")
	var tabs = TabContainer.new(); tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL; c.get_meta("body").add_child(tabs)
	var mk = func(name: String) -> RichTextLabel:
		var r = RichTextLabel.new(); r.name = name; r.bbcode_enabled = true; r.add_theme_font_size_override("normal_font_size", 19); r.add_theme_font_override("bold_font", F_HEAD); tabs.add_child(r); return r
	var st: RichTextLabel = mk.call("Story")
	for j in GS.journal.filter(func(j): return j.kind == "story"): st.append_text("[b][font_size=26][color=#e06a1e]%s[/color][/font_size][/b]   [color=#8fa3b0]Day %d · %s[/color]\n%s\n\n" % [j.title, j.day, j.time, j.text])
	if GS.journal.is_empty(): st.append_text("[i]Nothing written yet.[/i]")
	var nt: RichTextLabel = mk.call("Documents")
	nt.append_text("[color=#8fa3b0]Collected %d / %d[/color]\n\n" % [GS.notes_read.size(), game.story.NOTES.size()])
	for id in GS.notes_read:
		var n: Array = game.story.NOTES[id]; nt.append_text("[b][font_size=24]%s[/font_size][/b]\n%s\n\n" % [n[0], n[1]])
	var pp: RichTextLabel = mk.call("People")
	pp.append_text("[b][font_size=26]Malik Carter[/font_size][/b]\n34. Mechanic, ex–Golden Gloves, father of Nia (9). Convicted of killing his best friend and business partner Danny Pike with his own registered pistol. Sentence: 25 to life. He didn't do it.\n\n")
	for n in game.pop.npcs:
		if not n.def.get("named", false) or not (GS.memory.has(n.id) or GS.rel.has(n.id) or n.id in ["tomas", "voss", "kane"]): continue
		var op = GS.opinion(n.id)
		pp.append_text("[b][font_size=24]%s[/font_size][/b]   [color=%s]%s (%d)[/color]\n%s\n\n" % [n.display_name, "#73d97f" if op > 20 else ("#f25a4d" if op < -20 else "#8fa3b0"), "Friendly" if op > 20 else ("Hostile" if op < -20 else "Neutral"), op, BIOS.get(n.id, "")])
	var es: RichTextLabel = mk.call("Escape Plans")
	if not game.story.active("m_ways") and not game.story.done("m_ways"): es.append_text("[i]Talk to Old Ray in the library first.[/i]")
	else:
		for r in game.story.ROUTES:
			var R: Dictionary = game.story.ROUTES[r]
			es.append_text("[b][font_size=26][color=#e06a1e]%s[/color][/font_size][/b]  [color=#8fa3b0](from %s)[/color]\n" % [R.title, R.who])
			for s in R.steps: es.append_text("   %s %s\n" % ["[color=#73d97f]■[/color]" if _route_step(r, s[0]) else "[color=#555]□[/color]", s[1]])
			es.append_text("\n")
		es.append_text("[b][font_size=26][color=#e06a1e]The Truth[/color][/font_size][/b]\n   %s Voss's ledger\n   %s Danny's statement (warden's safe)\n   %s Curtis's confession\n   □ Someone honest to give it to\n" % ["[color=#73d97f]■[/color]" if GS.has("ledger") else "□", "[color=#73d97f]■[/color]" if GS.has("statement") else "□", "[color=#73d97f]■[/color]" if GS.has("confession") else "□"])
	var sx: RichTextLabel = mk.call("Stats")
	sx.append_text("Days survived: %d\nFights won: %d   ·   Fights lost: %d\nEscape attempts: %d   ·   Strikes: %d / 3\nItems found: %d\nDocuments found: %d\nAreas discovered: %d\nDistance walked: %.1f km\n\nRespect %d · Guard trust %d · Iron Saints %d · Kitchen Crew %d · Lifers %d\nGuard heat %d" % [GS.day(), GS.stats.fights_won, GS.stats.fights_lost, GS.stats.escape_attempts, GS.strikes, GS.stats.items_found, GS.notes_read.size(), GS.discovered.size(), GS.stats.distance * 0.75 / 1000.0, GS.rep.respect, GS.rep.guards, GS.rep.saints, GS.rep.kitchen, GS.rep.lifers, GS.heat])

func _route_step(r: String, s: String) -> bool:
	match s:
		"screwdriver", "flashlight", "cutters", "rope", "fuse", "uniform", "keycard": return GS.has(s)
		"tunnels": return "Utility Tunnels" in GS.discovered
		"river": return GS.f("ending_drain")
		"trust": return GS.rep.kitchen >= 30
		"dock": return GS.f("dock_job")
		"power": return GS.f("blackout_caused")
	return false

const BIOS := {
	"tomas": "Your cellmate. 22, nervous, talks too much. In for a joyride that ended with a cop in hospital. His sister's immigration papers are 'complicated'.",
	"ray": "A lifer since 1977. Runs the library. Worked the county pipe crews in the seventies. Knew Danny's father.",
	"lou": "Kitchen boss and the yard's quartermaster. If it exists, Lou can get it — for a price.",
	"kane": "Leader of the Iron Saints. Runs the weight pit. Suspiciously comfortable around Captain Voss.",
	"bruno": "Kane's enforcer. Big, slow, loyal.",
	"curtis": "The witness whose testimony convicted you. Now an inmate in Block B. Shakes constantly.",
	"amos": "Preaches in the chapel during free time. Hears everyone's confessions, keeps most of them.",
	"roach": "Small-time hustler in Block B. Always owes someone.",
	"voss": "Captain of the guard. Brother of Det. Glenn Voss, who built the case against you.",
	"briggs": "Voss's muscle. Moves like a truck.",
	"reyes": "A guard who seems to actually follow the rules.",
	"doyle": "Night-shift guard. Sleeps more than he should.",
	"okafor": "The prison doctor. Overworked and quietly furious.",
	"crane": "The warden. Rarely seen outside his office.",
}

# ---------------------------------------------------------------- missions
var _mis_sel = ""
func _missions() -> void:
	var c = _fullscreen_panel("Missions"); root.add_child(c); _set_panel(c, "missions")
	var h = HBoxContainer.new(); h.size_flags_vertical = Control.SIZE_EXPAND_FILL; h.add_theme_constant_override("separation", 24); c.get_meta("body").add_child(h)
	var left = VBoxContainer.new(); left.custom_minimum_size = Vector2(480, 0); h.add_child(left)
	var S = game.story
	for group in [["MAIN STORY", "main"], ["SIDE JOBS", "side"]]:
		left.add_child(_label(group[0], F_HEAD, 20, ACCENT))
		for id in GS.missions:
			if S.MISSIONS[id].kind != group[1]: continue
			var stt: String = GS.missions[id].state
			var b = _button(("◆ " if GS.tracked == id else "") + S.MISSIONS[id].title + ("   ✓" if stt == "done" else ("   ✗" if stt == "failed" else "")), func(): _mis_sel = id; close_panel(); open_panel("missions"), 460)
			if stt != "active": b.modulate = Color(1, 1, 1, 0.5)
			left.add_child(b)
	var right = VBoxContainer.new(); right.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(right)
	var sel = _mis_sel if GS.missions.has(_mis_sel) else GS.tracked
	if sel != "" and GS.missions.has(sel):
		var M: Dictionary = S.MISSIONS[sel]
		right.add_child(_label(M.title.to_upper(), F_TITLE, 40))
		var d = _label(M.desc, F_BODY, 20); d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; right.add_child(d)
		for o in M.obj: right.add_child(_label(("  ■  " if o[0] in GS.missions[sel].done else "  □  ") + o[1], F_BODY, 19, GOOD if o[0] in GS.missions[sel].done else Color(0.9, 0.9, 0.88)))
		if GS.missions[sel].state == "active" and GS.tracked != sel: right.add_child(_button("TRACK THIS MISSION", func(): GS.tracked = sel; close_panel(); open_panel("missions"), 320))

# ======================================================================== dialogue
func dialogue_open(n: NPC, tree: Dictionary) -> void:
	dialogue_npc = n; dlg_tree = tree
	if dlg == null:
		dlg = Control.new(); dlg.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(dlg)
		var pc = PanelContainer.new(); pc.anchor_left = 0.18; pc.anchor_right = 0.82; pc.anchor_top = 1; pc.anchor_bottom = 1; pc.offset_top = -330; pc.offset_bottom = -110; dlg.add_child(pc)
		pc.add_theme_stylebox_override("panel", _sb(Color(0.02, 0.025, 0.03, 0.88), Color(ACCENT, 0.5), 0, 4, 22))
		var v = VBoxContainer.new(); pc.add_child(v)
		dlg_name = _label("", F_TITLE, 28, ACCENT); v.add_child(dlg_name)
		dlg_text = RichTextLabel.new(); dlg_text.bbcode_enabled = true; dlg_text.fit_content = true; dlg_text.add_theme_font_size_override("normal_font_size", 22); dlg_text.custom_minimum_size = Vector2(0, 80); v.add_child(dlg_text)
		dlg_choices = VBoxContainer.new(); v.add_child(dlg_choices)
		dlg_cam = Camera3D.new(); dlg_cam.fov = 40; game.add_child(dlg_cam)
	dlg.visible = true
	for lb in letterbox: create_tween().tween_property(lb, "offset_bottom" if lb == letterbox[0] else "offset_top", 90.0 if lb == letterbox[0] else -90.0, 0.35)
	# over-the-shoulder framing of the speaker
	var pp: Vector3 = game.player.global_position; var np: Vector3 = n.global_position
	var dirv = (np - pp); dirv.y = 0; dirv = dirv.normalized()
	var side = Vector3(-dirv.z, 0, dirv.x)
	dlg_cam.global_position = pp + Vector3(0, 1.7, 0) - dirv * 0.9 + side * 0.55
	dlg_cam.look_at(np + Vector3(0, 1.62 * n.model.scale.y, 0)); dlg_cam.current = true
	game.player.model.rotation.y = atan2(-dirv.x, -dirv.z)
	n._face_toward(pp, 10.0)
	_show_node(tree.start)

func _show_node(id: String) -> void:
	if id == "" or not dlg_tree.nodes.has(id): game.close_dialogue(); return
	dlg_node = id
	var node: Dictionary = dlg_tree.nodes[id]
	dlg_name.text = dialogue_npc.display_name.to_upper()
	dlg_text.text = node.t; dlg_text.visible_ratio = 0.0; typing = 0.0
	dialogue_npc.model.say(node.t); dialogue_npc.model.expression = "frown" if dialogue_npc.role == "guard" or GS.opinion(dialogue_npc.id) < -20 else ""
	Sound.play("talk", dialogue_npc.global_position + Vector3(0, 1.6, 0), -6.0, dialogue_npc.def.get("pitch", 1.0), 3.0, "Voice")
	for c in dlg_choices.get_children(): c.queue_free()
	var i = 1
	for ch in node.ch:
		if not game.story.cond(ch[2]): continue
		var b = _button("%d.  %s" % [i, ch[0]], func():
			game.story.effect(ch[3], dialogue_npc)
			if GS.mode == "dialogue" and dlg.visible: _show_node(ch[1]), 0)
		b.add_theme_font_override("font", F_BODY_B); b.add_theme_font_size_override("font_size", 18)
		dlg_choices.add_child(b); i += 1
	if dlg_choices.get_child_count() == 0: dlg_choices.add_child(_button("1.  [Leave]", func(): game.close_dialogue(), 0))

func dialogue_close() -> void:
	if dlg: dlg.visible = false
	for lb in letterbox: create_tween().tween_property(lb, "offset_bottom" if lb == letterbox[0] else "offset_top", 0.0, 0.3)
	if dlg_cam: dlg_cam.current = false; game.player.cam.current = true
	dialogue_npc = null

# ======================================================================== documents, toasts, cinematics, endings
func document(title: String, text: String) -> void:
	GS.mode = "document"; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var c = Control.new(); c.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(c); _set_panel(c, "document")
	var dim = ColorRect.new(); dim.color = Color(0, 0, 0, 0.75); dim.set_anchors_preset(Control.PRESET_FULL_RECT); c.add_child(dim)
	var pc = PanelContainer.new(); pc.anchor_left = 0.3; pc.anchor_right = 0.7; pc.anchor_top = 0.1; pc.anchor_bottom = 0.9; c.add_child(pc)
	pc.add_theme_stylebox_override("panel", _sb(Color(0.86, 0.82, 0.72), Color(0.4, 0.35, 0.25), 1, 2, 40))
	var v = VBoxContainer.new(); pc.add_child(v)
	v.add_child(_label(title, F_HEAD, 30, Color(0.15, 0.12, 0.1)))
	var t = RichTextLabel.new(); t.text = text; t.size_flags_vertical = Control.SIZE_EXPAND_FILL; t.add_theme_color_override("default_color", Color(0.18, 0.15, 0.12)); t.add_theme_font_size_override("normal_font_size", 20); v.add_child(t)
	v.add_child(_label("[ESC] Put it back", F_BODY, 16, Color(0.35, 0.3, 0.25)))
	Sound.ui("zip")

func toast(t: String) -> void:
	if toast_lbl == null: return
	toast_lbl.text = t; toast_lbl.modulate.a = 0
	var tw = create_tween(); tw.tween_property(toast_lbl, "modulate:a", 1.0, 0.4); tw.tween_interval(3.5 + t.length() * 0.02); tw.tween_property(toast_lbl, "modulate:a", 0.0, 0.8)

func notify(t: String, kind := "info") -> void:
	if notes_box == null: return
	var col = {"good": GOOD, "bad": BAD, "item": Color(0.95, 0.85, 0.55), "journal": STEEL, "discover": ACCENT, "save": STEEL}.get(kind, Color(0.9, 0.9, 0.88))
	var pc = PanelContainer.new(); pc.add_theme_stylebox_override("panel", _sb(Color(0.02, 0.025, 0.03, 0.82), col, 0, 2, 12))
	(pc.get_theme_stylebox("panel") as StyleBoxFlat).border_width_left = 3
	var l = _label(t, F_BODY_B, 17, col); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size = Vector2(380, 0); pc.add_child(l)
	notes_box.add_child(pc); notes_box.move_child(pc, 0)
	if kind in ["item", "good"]: Sound.ui("notify")
	pc.modulate.a = 0; var tw = create_tween(); tw.tween_property(pc, "modulate:a", 1.0, 0.25); tw.tween_interval(4.5); tw.tween_property(pc, "modulate:a", 0.0, 0.6); tw.tween_callback(pc.queue_free)
	while notes_box.get_child_count() > 6:   # remove now: queue_free alone keeps the count up and this loop would never end
		var old_note := notes_box.get_child(notes_box.get_child_count() - 1); notes_box.remove_child(old_note); old_note.queue_free()

func mission_banner(head: String, title: String) -> void:
	var c = VBoxContainer.new(); c.anchor_left = 0.5; c.anchor_right = 0.5; c.position = Vector2(-400, 140); c.custom_minimum_size = Vector2(800, 0); root.add_child(c)
	var a = _label(head, F_HEAD, 20, ACCENT); a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; c.add_child(a)
	var b = _label(title.to_upper(), F_TITLE, 48, Color(0.96, 0.94, 0.9)); b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; c.add_child(b)
	b.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8)); b.add_theme_constant_override("shadow_offset_y", 3)
	c.modulate.a = 0; var tw = create_tween(); tw.tween_property(c, "modulate:a", 1.0, 0.4); tw.tween_interval(3.0); tw.tween_property(c, "modulate:a", 0.0, 0.8); tw.tween_callback(c.queue_free)

func location(name: String, sub: String) -> void:
	if loc_lbl == null: return
	loc_lbl.text = name.to_upper(); loc_sub.text = sub
	loc_sub.add_theme_color_override("font_color", BAD if sub.begins_with("RESTRICTED") else ACCENT)
	var tw = create_tween(); tw.tween_property(loc_lbl.get_parent(), "modulate:a", 1.0, 0.4); tw.tween_interval(2.5); tw.tween_property(loc_lbl.get_parent(), "modulate:a", 0.0, 1.0)

func pa(text: String) -> void:
	if pa_lbl == null: return
	pa_lbl.text = "PA:  \"" + text + "\""
	var tw = create_tween(); tw.tween_property(pa_lbl, "modulate:a", 1.0, 0.3); tw.tween_interval(5.0); tw.tween_property(pa_lbl, "modulate:a", 0.0, 0.6)

func fade(to_black: bool, t: float) -> void:
	var tw = create_tween(); tw.tween_property(fade_rect, "color:a", 1.0 if to_black else 0.0, t)
	await tw.finished

func fade_skip(cb: Callable) -> void:
	var was = GS.mode; GS.mode = "cutscene"
	await fade(true, 0.4); cb.call(); await get_tree().create_timer(0.3).timeout; await fade(false, 0.5)
	if GS.mode == "cutscene": GS.mode = was if was != "cutscene" else "play"

func cinematic_text(t: String, dur: float) -> void:
	cine.text = t
	for lb in letterbox: create_tween().tween_property(lb, "offset_bottom" if lb == letterbox[0] else "offset_top", 120.0 if lb == letterbox[0] else -120.0, 0.6)
	var tw = create_tween(); tw.tween_property(cine, "modulate:a", 1.0, 0.8); tw.tween_interval(maxf(0.5, dur - 1.6)); tw.tween_property(cine, "modulate:a", 0.0, 0.8)
	await tw.finished
	for lb in letterbox: create_tween().tween_property(lb, "offset_bottom" if lb == letterbox[0] else "offset_top", 0.0, 0.4)

func progress(text: String, dur: float, cb: Callable) -> void:
	progress_box.visible = true; (progress_box.get_child(0) as Label).text = text.to_upper(); progress_t = 0.0; progress_dur = dur; progress_cb = cb
	game.player.state = "frozen"; game.player.model.play("work"); Sound.play("scrape", game.player.global_position, -10.0)

func hit_flash() -> void:
	hit_rect.color.a = 0.35; create_tween().tween_property(hit_rect, "color:a", 0.0, 0.5)

func bubble(n: NPC, text: String, dur: float) -> void:
	if not Settings.v.subtitles: return
	var l: Label = bubbles.get(n)
	if l == null or not is_instance_valid(l):
		l = _label("", F_BODY_B, 17, Color(0.95, 0.95, 0.92)); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.custom_minimum_size = Vector2(340, 0); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95)); l.add_theme_constant_override("shadow_offset_y", 2); l.add_theme_constant_override("shadow_outline_size", 4)
		hud.add_child(l); bubbles[n] = l
	l.text = text; l.set_meta("until", Time.get_ticks_msec() + dur * 1000.0)

func ending(title: String, text: String, kind: String) -> void:
	hud.visible = false
	var c = Control.new(); c.set_anchors_preset(Control.PRESET_FULL_RECT); root.add_child(c)
	var bg = ColorRect.new(); bg.color = Color(0.015, 0.015, 0.02); bg.set_anchors_preset(Control.PRESET_FULL_RECT); c.add_child(bg)
	var v = VBoxContainer.new(); v.anchor_left = 0.2; v.anchor_right = 0.8; v.anchor_top = 0.12; v.anchor_bottom = 0.92; v.add_theme_constant_override("separation", 18); c.add_child(v)
	v.add_child(_label("ENDING", F_HEAD, 22, ACCENT))
	var t = _label(title, F_TITLE, 64, Color(0.96, 0.94, 0.9)); v.add_child(t)
	var body = RichTextLabel.new(); body.text = text; body.size_flags_vertical = Control.SIZE_EXPAND_FILL; body.add_theme_font_size_override("normal_font_size", 22); body.visible_ratio = 0; v.add_child(body)
	create_tween().tween_property(body, "visible_ratio", 1.0, text.length() * 0.025)
	v.add_child(_label("Days inside: %d   ·   Fights won: %d   ·   Escape attempts: %d   ·   Documents found: %d / %d" % [GS.day(), GS.stats.fights_won, GS.stats.escape_attempts, GS.notes_read.size(), game.story.NOTES.size()], F_BODY, 17, STEEL))
	var h = HBoxContainer.new(); v.add_child(h)
	h.add_child(_button("MAIN MENU", func(): c.queue_free(); fade_rect.color.a = 0; game.show_menu(), 260))
	h.add_child(_button("QUIT TO DESKTOP", func(): get_tree().quit(), 260))
	fade_rect.color.a = 0

# ======================================================================== HUD
func _build_hud() -> void:
	hud = Control.new(); hud.set_anchors_preset(Control.PRESET_FULL_RECT); hud.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(hud)
	hit_rect = ColorRect.new(); hit_rect.color = Color(0.6, 0.02, 0.02, 0); hit_rect.set_anchors_preset(Control.PRESET_FULL_RECT); hit_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE; hud.add_child(hit_rect)
	# vitals
	var vb = VBoxContainer.new(); vb.anchor_top = 1; vb.anchor_bottom = 1; vb.position = Vector2(40, -190); vb.add_theme_constant_override("separation", 6); hud.add_child(vb)
	for k in [["health", "HEALTH", Color(0.85, 0.25, 0.22)], ["stamina", "STAMINA", Color(0.9, 0.75, 0.3)], ["hunger", "HUNGER", Color(0.5, 0.75, 0.4)], ["energy", "ENERGY", Color(0.4, 0.6, 0.9)]]:
		var h = HBoxContainer.new(); var l = _label(k[1], F_HEAD, 15, Color(1, 1, 1, 0.75)); l.custom_minimum_size = Vector2(78, 0); h.add_child(l)
		var pb = ProgressBar.new(); pb.show_percentage = false; pb.custom_minimum_size = Vector2(250 if k[0] == "health" else 200, 9 if k[0] == "health" else 6); pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pb.add_theme_stylebox_override("fill", _sb(k[2], Color(0, 0, 0, 0), 0, 1, 0)); pb.add_theme_stylebox_override("background", _sb(Color(0, 0, 0, 0.55), Color(1, 1, 1, 0.1), 1, 1, 0))
		h.add_child(pb); vb.add_child(h); bars[k[0]] = pb
	injuries_lbl = _label("", F_BODY_B, 15, BAD); vb.add_child(injuries_lbl)
	# clock
	var cv = VBoxContainer.new(); cv.anchor_left = 1; cv.anchor_right = 1; cv.position = Vector2(-300, 34); cv.custom_minimum_size = Vector2(260, 0); hud.add_child(cv)
	clock_lbl = _label("", F_TITLE, 40); clock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; cv.add_child(clock_lbl)
	phase_lbl = _label("", F_HEAD, 17, ACCENT); phase_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; cv.add_child(phase_lbl)
	heat_bar = ProgressBar.new(); heat_bar.show_percentage = false; heat_bar.custom_minimum_size = Vector2(260, 4); heat_bar.add_theme_stylebox_override("fill", _sb(BAD, Color(0, 0, 0, 0), 0, 1, 0)); cv.add_child(heat_bar)
	for c in cv.get_children():
		if c is Label: c.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	# objective
	obj_lbl = RichTextLabel.new(); obj_lbl.bbcode_enabled = true; obj_lbl.position = Vector2(40, 34); obj_lbl.size = Vector2(620, 140); obj_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	obj_lbl.add_theme_font_size_override("normal_font_size", 18); obj_lbl.add_theme_constant_override("shadow_offset_y", 2); obj_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9)); hud.add_child(obj_lbl)
	# compass
	compass = Compass.new(); compass.ui = self; compass.anchor_left = 0.5; compass.anchor_right = 0.5; compass.position = Vector2(-300, 24); compass.size = Vector2(600, 40); hud.add_child(compass)
	# prompt
	prompt_lbl = _label("", F_HEAD, 22); prompt_lbl.anchor_left = 0.5; prompt_lbl.anchor_right = 0.5; prompt_lbl.anchor_top = 1; prompt_lbl.anchor_bottom = 1
	prompt_lbl.position = Vector2(-400, -150); prompt_lbl.size = Vector2(800, 40); prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9)); prompt_lbl.add_theme_constant_override("shadow_offset_y", 2); hud.add_child(prompt_lbl)
	# notifications
	notes_box = VBoxContainer.new(); notes_box.anchor_left = 1; notes_box.anchor_right = 1; notes_box.position = Vector2(-440, 160); notes_box.add_theme_constant_override("separation", 6); hud.add_child(notes_box)
	toast_lbl = _label("", F_HEAD, 30, Color(0.95, 0.93, 0.9)); toast_lbl.anchor_left = 0.5; toast_lbl.anchor_right = 0.5; toast_lbl.anchor_top = 0.5; toast_lbl.anchor_bottom = 0.5
	toast_lbl.position = Vector2(-600, -220); toast_lbl.size = Vector2(1200, 120); toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; toast_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; toast_lbl.modulate.a = 0
	toast_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95)); toast_lbl.add_theme_constant_override("shadow_offset_y", 3); hud.add_child(toast_lbl)
	var lc = VBoxContainer.new(); lc.anchor_left = 0.5; lc.anchor_right = 0.5; lc.position = Vector2(-400, 90); lc.custom_minimum_size = Vector2(800, 0); lc.modulate.a = 0; hud.add_child(lc)
	loc_lbl = _label("", F_TITLE, 30); loc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; lc.add_child(loc_lbl)
	loc_sub = _label("", F_HEAD, 16, ACCENT); loc_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; lc.add_child(loc_sub)
	pa_lbl = _label("", F_BODY_B, 18, Color(0.95, 0.85, 0.5)); pa_lbl.anchor_left = 0.5; pa_lbl.anchor_right = 0.5; pa_lbl.anchor_top = 1; pa_lbl.anchor_bottom = 1; pa_lbl.position = Vector2(-500, -95)
	pa_lbl.size = Vector2(1000, 30); pa_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; pa_lbl.modulate.a = 0; pa_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9)); hud.add_child(pa_lbl)
	eye = Eye.new(); eye.anchor_left = 0.5; eye.anchor_right = 0.5; eye.position = Vector2(-30, 70); eye.size = Vector2(60, 30); eye.ui = self; hud.add_child(eye)
	progress_box = VBoxContainer.new(); progress_box.anchor_left = 0.5; progress_box.anchor_right = 0.5; progress_box.anchor_top = 0.5; progress_box.anchor_bottom = 0.5; progress_box.position = Vector2(-200, 80); progress_box.custom_minimum_size = Vector2(400, 0); progress_box.visible = false; hud.add_child(progress_box)
	var pl = _label("", F_HEAD, 20); pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; progress_box.add_child(pl)
	progress_bar = ProgressBar.new(); progress_bar.show_percentage = false; progress_bar.custom_minimum_size = Vector2(400, 8); progress_box.add_child(progress_bar)
	hud.visible = false

func _process(dt: float) -> void:
	if dlg and dlg.visible and dlg_text:
		typing = minf(1.0, typing + dt * 40.0 / maxf(20.0, dlg_text.text.length()))
		dlg_text.visible_ratio = typing
	if progress_box and progress_box.visible:
		progress_t += dt; progress_bar.value = progress_t / progress_dur * 100.0
		if progress_t >= progress_dur:
			progress_box.visible = false; game.player.state = "normal"; Sound.ui("ui_confirm")
			if progress_cb.is_valid(): progress_cb.call()
	if not hud.visible or game == null or game.player == null: return
	var p: Player = game.player
	bars.health.value = GS.health; bars.stamina.value = GS.stamina; bars.hunger.value = GS.hunger; bars.energy.value = GS.energy
	var inj = []
	for k in GS.injuries:
		inj.append({"ribs": "Bruised ribs", "sprain": "Sprained ankle", "bleeding": "BLEEDING", "painkillers": "Painkillers"}.get(k, k))
	if GS.hunger < 15: inj.append("Starving")
	if GS.energy < 15: inj.append("Exhausted")
	injuries_lbl.text = "  ·  ".join(inj)
	clock_lbl.text = GS.clock()
	phase_lbl.text = "DAY %d · %s · %s%s" % [GS.day(), GS.weekday().substr(0, 3).to_upper(), GS.phase_name().to_upper(), "  ·  BLACKOUT" if GS.blackout() else ""]
	heat_bar.value = GS.heat
	var tr = GS.tracked
	if tr != "" and GS.missions.has(tr):
		var M: Dictionary = game.story.MISSIONS[tr]; var txt = "[font_size=15][color=#e06a1e]%s[/color][/font_size]\n[font_size=22][b]%s[/b][/font_size]\n" % ["MAIN" if M.kind == "main" else "SIDE", M.title]
		for o in M.obj:
			if not o[0] in GS.missions[tr].done: txt += "[color=#d8d8d4]▸ %s[/color]\n" % o[1]; break
		obj_lbl.text = txt
	else: obj_lbl.text = ""
	var f = p.focus
	prompt_lbl.text = ("[%s]  %s" % [Settings.bind_label("interact"), game.prompt_for(f)]) if f != null and GS.mode == "play" else ""
	if p.state == "climb": prompt_lbl.text = "[W/S] Climb   [%s] Let go" % Settings.bind_label("crouch")
	# speech bubbles above heads
	var cam = get_viewport().get_camera_3d()
	for n in bubbles.keys():
		var l: Label = bubbles[n]
		if not is_instance_valid(n) or not is_instance_valid(l) or Time.get_ticks_msec() > float(l.get_meta("until")):
			if is_instance_valid(l): l.queue_free()
			bubbles.erase(n); continue
		var wp: Vector3 = n.global_position + Vector3(0, 2.15, 0)
		var vis = cam and not cam.is_position_behind(wp) and wp.distance_to(cam.global_position) < 18
		l.visible = vis
		if vis: l.position = cam.unproject_position(wp) - Vector2(170, 30)
	eye.queue_redraw(); compass.queue_redraw()

# ======================================================================== small custom widgets

# ======================================================================== multiplayer: menus, lobby, server-driven UI
var mp_panel: Control
var mp_status_lbl: Label
var mp_list: VBoxContainer
var mp_ready := false

func mp_menu() -> void:
	var c = _fullscreen_panel("Multiplayer — Co-op"); root.add_child(c); _set_panel(c, "mp"); mp_panel = c
	var body: VBoxContainer = c.get_meta("body")
	var h = HBoxContainer.new(); h.add_theme_constant_override("separation", 40); h.size_flags_vertical = Control.SIZE_EXPAND_FILL; body.add_child(h)
	var v = VBoxContainer.new(); v.custom_minimum_size = Vector2(460, 0); v.add_theme_constant_override("separation", 8); h.add_child(v)
	v.add_child(_label("YOUR NAME", F_HEAD, 18, ACCENT))
	var name_e = LineEdit.new(); name_e.text = Settings.v.get("mp_name", Net.my_name); name_e.max_length = 16; name_e.name = "mp_name"; v.add_child(name_e)
	v.add_child(_label("CHARACTER", F_HEAD, 18, ACCENT))
	var ch = OptionButton.new(); ch.name = "mp_char"
	for i in Net.CHARACTERS.size():
		ch.add_item(Net.CHAR_NAMES[Net.CHARACTERS[i]]); if Net.CHARACTERS[i] == Net.my_char: ch.select(i)
	v.add_child(ch)
	v.add_child(_label("HOST ADDRESS (to join)  ·  port %d" % Net.PORT, F_HEAD, 18, ACCENT))
	var addr = LineEdit.new(); addr.text = Settings.v.get("mp_address", "127.0.0.1"); addr.placeholder_text = "e.g. 192.168.1.20 or 192.168.1.20:24680"; v.add_child(addr)
	var prof = func(): Net.my_name = Net.clean_name(name_e.text); Net.my_char = Net.CHARACTERS[ch.selected]; Settings.v["mp_name"] = Net.my_name; Settings.save_cfg()
	v.add_child(_button("HOST GAME", func():
		prof.call()
		if Net.host(): mp_lobby(), 460))
	v.add_child(_button("JOIN GAME", func():
		prof.call(); Settings.v["mp_address"] = addr.text; Settings.save_cfg()
		var a: String = addr.text.strip_edges(); var port := Net.PORT
		if a.contains(":"): port = int(a.get_slice(":", 1)); a = a.get_slice(":", 0)
		if a == "": mp_status_lbl.text = "Enter the host's address."; return
		if Net.join(a, port): mp_lobby(), 460))
	v.add_child(_button("BACK", func(): Net.leave(); close_panel(), 460))
	mp_status_lbl = _label(Net.last_error, F_BODY, 17, STEEL); mp_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; mp_status_lbl.custom_minimum_size = Vector2(460, 0); v.add_child(mp_status_lbl)
	var info = _label("Co-op for up to 4 players over LAN or the internet (forward UDP port %d on the host).\nThe host runs the prison: guards, inmates, items and missions are shared; each player has their own inventory, health and record.\nIf the host leaves, the session ends (no host migration)." % Net.PORT, F_BODY, 17, STEEL)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; info.size_flags_horizontal = Control.SIZE_EXPAND_FILL; h.add_child(info)
	if not Net.status.is_connected(_mp_status): Net.status.connect(_mp_status); Net.lobby_changed.connect(_mp_refresh)

func _mp_status(t: String) -> void:
	if mp_status_lbl and is_instance_valid(mp_status_lbl): mp_status_lbl.text = t

func mp_lobby() -> void:
	var c = _fullscreen_panel("Lobby"); root.add_child(c); _set_panel(c, "lobby"); mp_panel = c
	var body: VBoxContainer = c.get_meta("body")
	mp_status_lbl = _label("Connecting...", F_HEAD, 20, ACCENT); body.add_child(mp_status_lbl)
	mp_list = VBoxContainer.new(); mp_list.add_theme_constant_override("separation", 6); mp_list.size_flags_vertical = Control.SIZE_EXPAND_FILL; body.add_child(mp_list)
	var bar = HBoxContainer.new(); bar.add_theme_constant_override("separation", 16); body.add_child(bar)
	mp_ready = false
	if Net.is_server():
		var st = _button("START (NEW GAME)", func():
			if not Net.all_ready(): mp_status_lbl.text = "Waiting for everyone to be ready."; return
			close_panel(); Net.start_game(""), 300); st.name = "start"; bar.add_child(st)
		if GS.read_save("mp_1").size() > 0: bar.add_child(_button("RESUME CO-OP SAVE", func():
			if not Net.all_ready(): mp_status_lbl.text = "Waiting for everyone to be ready."; return
			close_panel(); Net.start_game("mp_1"), 300))
		mp_status_lbl.text = "Hosting on port %d — share your IP address with friends." % Net.PORT
	else:
		bar.add_child(_button("READY", func():
			mp_ready = not mp_ready; Net.set_profile(Net.my_name, Net.my_char, mp_ready), 240))
	bar.add_child(_button("LEAVE", func(): Net.leave(); close_panel(), 200))
	_mp_refresh()

func _mp_refresh() -> void:
	if mp_list == null or not is_instance_valid(mp_list): return
	for k in mp_list.get_children(): k.queue_free()
	for id in Net.peers:
		var e: Dictionary = Net.peers[id]
		var host_tag := "  (HOST)" if id == 1 else ""
		var you := "  — you" if Net.is_mp() and id == Net.my_id() else ""
		mp_list.add_child(_label("%s%s%s   ·   %s   ·   %s" % [e.name, host_tag, you, Net.CHAR_NAMES.get(e.char, e.char), "READY" if (e.ready or id == 1) else "not ready"], F_HEAD, 22, GOOD if (e.ready or id == 1) else STEEL))

## Server-driven UI calls (see Net.UI_CALLS / RemoteUI).
func net_ui(method: String, a: Array) -> void:
	match method:
		"notify": notify(a[0], a[1])
		"toast": toast(a[0])
		"location": location(a[0], a[1])
		"pa": pa(a[0])
		"mission_banner": mission_banner(a[0], a[1])
		"document": document(a[0], a[1])
		"cinematic_text": cinematic_text(a[0], a[1])
		"hit_flash": hit_flash()
		"fade": fade(a[0], a[1])
		"progress_show": progress_box.visible = true; (progress_box.get_child(0) as Label).text = String(a[0]).to_upper(); progress_t = 0.0; progress_dur = a[1]; progress_cb = Callable()
		"open_panel": open_panel(a[0])
		"close_panel": if panel: close_panel()
		"ending": game.mp_local_ending(a[0], a[1], a[2])
		"bubble_npc": if a[0] >= 0 and a[0] < game.pop.npcs.size(): bubble(game.pop.npcs[a[0]], a[1], a[2])
		"dialogue_view": dialogue_view(a[0], a[1], a[2], a[3])
		"dialogue_end": _remote_dialogue_end()
		"trade_view": trade_view(a[0], a[1], a[2], a[3])

## Dialogue whose tree lives on the server: show text, send the chosen index back.
func dialogue_view(npc_idx: int, who: String, text: String, labels: Array) -> void:
	if npc_idx < 0 or npc_idx >= game.pop.npcs.size(): return
	var n: NPC = game.pop.npcs[npc_idx]
	if dialogue_npc != n or dlg == null or not dlg.visible:
		dialogue_open(n, {"start": "", "nodes": {}})
	GS.mode = "dialogue"; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	dlg_name.text = who.to_upper(); dlg_text.text = text; dlg_text.visible_ratio = 0.0; typing = 0.0
	n.model.say(text)
	Sound.play("talk", n.global_position + Vector3(0, 1.6, 0), -6.0, n.def.get("pitch", 1.0), 3.0, "Voice")
	for c in dlg_choices.get_children(): c.queue_free()
	for i in labels.size():
		var b = _button("%d.  %s" % [i + 1, labels[i]], func(): Net.send_choice(i), 0)
		b.add_theme_font_override("font", F_BODY_B); b.add_theme_font_size_override("font_size", 18); dlg_choices.add_child(b)
	if labels.is_empty(): dlg_choices.add_child(_button("1.  [Leave]", func(): Net.send_action("close_dialogue"), 0))

func _remote_dialogue_end() -> void:
	if dialogue_npc: dialogue_close()
	if GS.mode == "dialogue": GS.mode = "play"
	if panel == null: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func trade_view(npc_idx: int, who: String, goods: Dictionary, mult: float) -> void:
	if npc_idx < 0 or npc_idx >= game.pop.npcs.size(): return
	_remote_dialogue_end()
	trade_npc = game.pop.npcs[npc_idx]; npc_goods[trade_npc.id] = goods; offer_mine = {}; offer_theirs = {}; _mult_override = mult
	GS.mode = "trade"; Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_trade_ui()


class Compass extends Control:
	var ui
	func _draw() -> void:
		var g = ui.game
		if g == null or g.player == null: return
		var yaw: float = g.player.yaw
		draw_rect(Rect2(0, 14, size.x, 2), Color(1, 1, 1, 0.25))
		for i in 24:
			var a = i * TAU / 24.0
			var d = wrapf(a - (-yaw), -PI, PI)  # heading
			if absf(d) > 1.2: continue
			var x = size.x / 2 + d / 1.2 * size.x / 2
			var lab = ["N", "", "", "NE", "", "", "E", "", "", "SE", "", "", "S", "", "", "SW", "", "", "W", "", "", "NW", "", ""][i]
			draw_line(Vector2(x, 8), Vector2(x, 20 if lab != "" else 16), Color(1, 1, 1, 0.6 if lab != "" else 0.3), 2)
			if lab != "": draw_string(ui.F_HEAD, Vector2(x - 8, 38), lab, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.8))
		var m = g.story.marker(GS.tracked) if GS.tracked != "" and GS.missions.has(GS.tracked) else null
		if m != null:
			var to: Vector3 = m - g.player.global_position
			var ang = atan2(to.x, -to.z)
			var d = wrapf(ang - (-yaw), -PI, PI)
			d = clampf(d, -1.2, 1.2)
			var x = size.x / 2 + d / 1.2 * size.x / 2
			draw_colored_polygon(PackedVector2Array([Vector2(x, 4), Vector2(x + 7, 14), Vector2(x, 24), Vector2(x - 7, 14)]), ui.ACCENT)
			draw_string(ui.F_BODY_B, Vector2(x - 20, -2), "%dm" % int(to.length()), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, ui.ACCENT)

class Eye extends Control:
	var ui
	func _draw() -> void:
		var g = ui.game
		if g == null or g.pop == null: return
		var s = 0.0; var chase = false
		for n in g.pop.npcs:
			if n.role == "guard": s = maxf(s, n.suspicion); chase = chase or n.mode == "chase"
		if s < 0.05 and not chase: return
		var col: Color = ui.BAD if chase or s >= 1.0 else Color(1.0, 0.8, 0.3)
		var c = size / 2
		draw_arc(c, 13, PI, TAU, 24, Color(col, 0.9), 3); draw_arc(c, 13, 0, PI, 24, Color(col, 0.9), 3)
		draw_circle(c, 5 + 3 * s, Color(col, 0.4 + 0.6 * minf(s, 1.0)))
		if chase: draw_string(ui.F_HEAD, Vector2(-30, 52), "PURSUIT", HORIZONTAL_ALIGNMENT_CENTER, 120, 15, col)

class MapView extends Control:
	var ui
	var game
	var under = false
	var zoom = 2.2
	var pan = Vector2.ZERO
	var drag = false
	var user_zoom = false
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton:
			if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]: user_zoom = true
			if e.button_index == MOUSE_BUTTON_WHEEL_UP: zoom = minf(8, zoom * 1.15); queue_redraw()
			elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom = maxf(0.8, zoom / 1.15); queue_redraw()
			elif e.button_index == MOUSE_BUTTON_LEFT: drag = e.pressed
		elif e is InputEventMouseMotion and drag: pan += e.relative; queue_redraw()
	func w2m(p: Vector3) -> Vector2: return size / 2 + pan + Vector2(p.x, p.z) * zoom
	func _draw() -> void:
		if not user_zoom: zoom = minf(size.x / 250.0, size.y / 205.0)  # keep fitting until the player zooms
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.06, 0.055))
		var W: PrisonWorld = game.world
		var a = w2m(Vector3(-PrisonWorld.FENCE_X, 0, -PrisonWorld.FENCE_Z)); var b = w2m(Vector3(PrisonWorld.FENCE_X, 0, PrisonWorld.FENCE_Z))
		draw_rect(Rect2(a, b - a), Color(0.6, 0.6, 0.55, 0.4), false, 1)
		a = w2m(Vector3(-PrisonWorld.WALL_X, 0, -PrisonWorld.WALL_Z)); b = w2m(Vector3(PrisonWorld.WALL_X, 0, PrisonWorld.WALL_Z))
		draw_rect(Rect2(a, b - a), Color(0.12, 0.12, 0.11)); draw_rect(Rect2(a, b - a), Color(0.75, 0.73, 0.68), false, 3)
		var t: Dictionary = W.named.track
		var pts = PackedVector2Array()
		for i in 41:
			var an = i * TAU / 40.0; pts.append(w2m(t.c + Vector3(cos(an) * t.rx, 0, sin(an) * t.rz)))
		draw_polyline(pts, Color(0.55, 0.35, 0.25), 2.5 * zoom * 0.5)
		for f in W.b.footprints:
			var r: Rect2 = f.r; var p0 = w2m(Vector3(r.position.x, 0, r.position.y)); var p1 = w2m(Vector3(r.end.x, 0, r.end.y))
			draw_rect(Rect2(p0, p1 - p0), Color(0.25, 0.27, 0.28, 0.25 if under else 0.95)); draw_rect(Rect2(p0, p1 - p0), Color(0.6, 0.62, 0.6, 0.6), false, 1)
			if f.name != "" and not under: draw_string(ui.F_HEAD, (p0 + p1) / 2 - Vector2(f.name.length() * 4.0, -6), f.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.9, 0.9, 0.85))
		for z in W.b.zones:
			if z.get("underground", false) == under and under and z.name in GS.discovered:
				var p0 = w2m(Vector3(z.x0, 0, z.z0)); var p1 = w2m(Vector3(z.x1, 0, z.z1))
				draw_rect(Rect2(p0, p1 - p0), Color(0.55, 0.4, 0.25, 0.8)); draw_string(ui.F_BODY, p0 + Vector2(4, 14), z.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.9, 0.7))
		if under and GS.discovered.size() and not ("Utility Tunnels" in GS.discovered): draw_string(ui.F_HEAD, size / 2 - Vector2(160, 0), "NOTHING CHARTED YET", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(1, 1, 1, 0.4))
		for tw in W.towers: draw_circle(w2m(tw.p), 4, Color(0.9, 0.3, 0.2))
		var m = game.story.marker(GS.tracked) if GS.tracked != "" and GS.missions.has(GS.tracked) else null
		if m != null:
			var mp = w2m(m); draw_colored_polygon(PackedVector2Array([mp + Vector2(0, -9), mp + Vector2(9, 0), mp + Vector2(0, 9), mp + Vector2(-9, 0)]), ui.ACCENT)
		var pp = w2m(game.player.global_position); var yaw: float = game.player.facing_yaw
		var fw = Vector2(-sin(yaw), -cos(yaw)); var sd = Vector2(fw.y, -fw.x)
		draw_colored_polygon(PackedVector2Array([pp + fw * 12, pp - fw * 7 + sd * 7, pp - fw * 7 - sd * 7]), Color(1, 0.55, 0.15))
		draw_string(ui.F_BODY, Vector2(12, size.y - 12), "Mouse wheel: zoom · drag: pan", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.4))
