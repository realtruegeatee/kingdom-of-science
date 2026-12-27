extends Node

const PANEL_W := 350
const SAVE_PATH := "user://save.json"

static var skip_title := false
static var load_save := false

var gs: GameState
var world: World
var camera: Camera2D
var night: CanvasModulate
var ui: Control
var top_label: Label
var chips := {}
var chip_row: HFlowContainer
var log_label: Label
var tabs: TabContainer
var build_box: VBoxContainer
var craft_box: VBoxContainer
var research_box: VBoxContainer
var gov_box: VBoxContainer
var build_btns := {}
var craft_btns := {}
var tech_btns := {}
var policy_checks := {}
var faction_bars := {}
var gov_info: Label
var tax_label: Label
var tax_slider: HSlider
var dialog: PanelContainer
var dialog_box: VBoxContainer
var logs: Array = []
var signature := ""
var ui_t := 0.0
var autosave_t := 60.0
var weather: Control
var title_layer: Control
var pause_panel: PanelContainer
var objective_label: Label
var tip_label: Label


func _ready() -> void:
	randomize()
	gs = GameState.new()
	world = World.new()
	add_child(world)
	var save := _read_save() if load_save else {}
	load_save = false
	if save.is_empty():
		world.setup(gs)
	else:
		gs.from_dict(save["gs"])
		world.setup(gs, int(save["world"]["seed"]))
		world.from_dict(save["world"])
	camera = Camera2D.new()
	camera.zoom = Vector2(1.5, 1.5)
	camera.offset = Vector2(PANEL_W / 2.0 / 1.5, 0)
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = World.W * World.TS
	camera.limit_bottom = World.H * World.TS
	add_child(camera)
	night = CanvasModulate.new()
	add_child(night)
	_build_ui()
	gs.log_added.connect(_on_log)
	gs.event_requested.connect(_show_event)
	gs.victory.connect(_show_victory)
	gs.tech_done.connect(func(): Audio.sfx("research"))
	if save.is_empty():
		_on_log("You wake with nothing. Gather, craft, and build a civilization from the ground up.")
		_on_log("WASD move (Shift sprint) | E gather | R think | Esc menu")
	else:
		_on_log("Game loaded. Welcome back.")
	if not skip_title and not ("--demo" in OS.get_cmdline_user_args() or "--selftest" in OS.get_cmdline_user_args()):
		_show_title()
	if "--selftest" in OS.get_cmdline_user_args():
		_selftest()
	if "--demo" in OS.get_cmdline_user_args():
		_demo()
	if "--rain" in OS.get_cmdline_user_args():
		weather.raining = true
		weather.wetness = 1.0
		weather.timer = 9999.0
	if "--pause" in OS.get_cmdline_user_args():
		_toggle_pause(true)


func _selftest() -> void:
	skip_title = true
	_demo()
	world.nodes[0]["hits"] = 2
	_save_game()
	var d := _read_save()
	var w2 := World.new()
	add_child(w2)
	var g2 := GameState.new()
	g2.from_dict(d["gs"])
	w2.setup(g2, int(d["world"]["seed"]))
	w2.from_dict(d["world"])
	var ok: bool = w2.nodes.size() == world.nodes.size() and int(w2.nodes[0]["hits"]) == 2 \
		and w2.occupied.size() == world.occupied.size() and w2.player_pos.distance_to(world.player_pos) < 0.01 \
		and w2.world_seed == world.world_seed
	for i in world.nodes.size():
		if world.nodes[i]["type"] != w2.nodes[i]["type"] or world.nodes[i]["tile"] != w2.nodes[i]["tile"]:
			ok = false
	_toggle_pause(true)
	ok = ok and gs.paused and pause_panel.visible
	_toggle_pause(false)
	ok = ok and not gs.paused
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	print("SELFTEST: ", "OK" if ok else "FAILED nodes=%d/%d occ=%d/%d" % [w2.nodes.size(), world.nodes.size(), w2.occupied.size(), world.occupied.size()])
	get_tree().quit()


func _demo() -> void:
	for id in ["agriculture", "village", "pottery", "writing", "bronze_working"]:
		gs.techs[id] = true
	for k in Data.ITEMS:
		gs.inv[k] = 40.0
	gs.pop = 4.0
	var c := Vector2i(World.W / 2, World.H / 2)
	var ids := ["shelter", "farm", "house", "lumber_camp", "quarry", "kiln", "library", "smelter"]
	for i in ids.size():
		world.place(ids[i], c + Vector2i(-5 + (i % 4) * 4, -4 + (i / 4) * 3))
	world.player_pos = world.tile_center(c + Vector2i(0, 3))


func _process(delta: float) -> void:
	var dir := Vector2(
		Input.get_axis("ui_left", "ui_right"),
		Input.get_axis("ui_up", "ui_down"))
	if Input.is_physical_key_pressed(KEY_A): dir.x -= 1
	if Input.is_physical_key_pressed(KEY_D): dir.x += 1
	if Input.is_physical_key_pressed(KEY_W): dir.y -= 1
	if Input.is_physical_key_pressed(KEY_S): dir.y += 1
	if not gs.paused:
		world.update(delta, dir.limit_length(1.0), Input.is_key_pressed(KEY_SHIFT))
		if Input.is_physical_key_pressed(KEY_E) or Input.is_key_pressed(KEY_SPACE):
			world.try_gather()
		if Input.is_physical_key_pressed(KEY_R):
			gs.think()
		gs.tick(delta)
	camera.position = world.player_pos.round()
	var phase := gs.day_t / GameState.DAY_LEN
	var lit := clampf(sin(phase * PI) * 1.6, 0.0, 1.0)
	var b := lerpf(0.55, 1.0, lit)
	var wet: float = 1.0 - 0.22 * weather.wetness
	night.color = Color(b * 0.92 * wet, b * 0.95 * wet, minf(1.0, b + 0.08) * (1.0 - 0.1 * weather.wetness))
	world.night = 1.0 - lit
	autosave_t -= delta
	if autosave_t <= 0.0:
		autosave_t = 60.0
		if title_layer == null:
			_save_game()
	ui_t -= delta
	tip_label.position = get_viewport().get_mouse_position() + Vector2(18, 18)
	if ui_t <= 0.0:
		ui_t = 0.2
		_update_objective()
		var hbi := gs.building_at(world.hover_tile) if world.placing == "" and not gs.paused else -1
		if hbi >= 0:
			var hb: Dictionary = gs.buildings[hbi]
			tip_label.text = "%s - %s\n[T] %s   [X] Demolish" % [Data.BUILDINGS[hb["id"]]["name"], gs.status_of(hb), "Switch on" if hb.get("off", false) else "Switch off"]
		else:
			tip_label.text = ""
		_refresh_ui()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_M:
		_on_log("Sound off." if Audio.toggle_mute() else "Sound on.")
	if title_layer != null:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if pause_panel.visible:
			_toggle_pause(false)
		elif not dialog.visible:
			if world.placing != "":
				_set_placing("")
			else:
				_toggle_pause(true)
		return
	if gs.paused:
		return
	if event is InputEventKey and event.pressed and not event.echo and world.placing == "" \
			and (event.keycode == KEY_T or event.keycode == KEY_X):
		var bi := gs.building_at(world.hover_tile)
		if bi >= 0:
			if event.keycode == KEY_T:
				gs.buildings[bi]["off"] = not gs.buildings[bi].get("off", false)
				_on_log("%s switched %s." % [Data.BUILDINGS[gs.buildings[bi]["id"]]["name"], "off" if gs.buildings[bi]["off"] else "on"])
			else:
				for t in world.footprint(gs.buildings[bi]["tile"]):
					world.occupied.erase(t)
				gs.demolish(bi)
			signature = ""
		return
	if world.placing != "" and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if world.place(world.placing, world.hover_tile):
				signature = ""
				if not event.shift_pressed:
					_set_placing("")
			else:
				_on_log("Can't build there (or not enough resources).")
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_set_placing("")


func _set_placing(id: String) -> void:
	world.placing = id


func _on_log(msg: String) -> void:
	logs.append(msg)
	while logs.size() > 6:
		logs.pop_front()
	if log_label:
		log_label.text = "\n".join(logs)


# ---------------- UI ----------------

func _make_theme() -> Theme:
	var th := Theme.new()
	
	th.default_font = preload("res://assets/fonts/ui.ttf")
	th.default_font_size = 17
	var accent := Color("7bd88f")
	th.set_stylebox("normal", "Button", _box(Color("4a3c58"), 3, Color("2e2432")))
	th.set_stylebox("hover", "Button", _box(Color("5d4c70"), 3, accent))
	th.set_stylebox("pressed", "Button", _box(Color("2f5a3c"), 3, accent))
	th.set_stylebox("disabled", "Button", _box(Color("30283a"), 3, Color("2e2432")))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", Color("f4ecde"))
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_disabled_color", "Button", Color("8a7d99"))
	th.set_stylebox("panel", "TabContainer", _box(Color(0, 0, 0, 0), 0, Color(0, 0, 0, 0)))
	th.set_stylebox("tab_selected", "TabContainer", _box(Color("3f7a4f"), 3, Color("2e2432")))
	th.set_stylebox("tab_unselected", "TabContainer", _box(Color("3a2f45"), 3, Color("2e2432")))
	th.set_stylebox("tab_hovered", "TabContainer", _box(Color("4a3c58"), 3, Color("2e2432")))
	th.set_stylebox("tab_disabled", "TabContainer", _box(Color("2a2233"), 3, Color("2e2432")))
	th.set_color("font_selected_color", "TabContainer", Color.WHITE)
	th.set_color("font_unselected_color", "TabContainer", Color("b9c3d4"))
	th.set_color("font_disabled_color", "TabContainer", Color("566074"))
	th.set_stylebox("background", "ProgressBar", _box(Color("2a2233"), 2, Color("2e2432")))
	th.set_stylebox("fill", "ProgressBar", _box(accent, 2, accent))
	return th


func _box(bg: Color, radius: int, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(2 if border.a > 0.0 else 0)
	sb.border_color = border
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _panel(parent: Node) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _box(Color("3a2f45"), 4, Color("2e2432"))
	sb.shadow_color = Color(0, 0, 0, 0.25)
	sb.shadow_size = 0
	sb.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", sb)
	parent.add_child(p)
	return p


func _build_ui() -> void:
	var vig_layer := CanvasLayer.new()
	vig_layer.layer = 1
	add_child(vig_layer)
	var vig := ColorRect.new()
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nvoid fragment(){ vec2 uv = UV - 0.5; float v = smoothstep(0.35, 0.85, length(uv * vec2(1.1, 1.3))); COLOR = vec4(0.0, 0.02, 0.05, v * 0.55); }"
	var mat := ShaderMaterial.new()
	mat.shader = sh
	vig.material = mat
	vig_layer.add_child(vig)

	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.theme = _make_theme()
	layer.add_child(ui)

	var top := _panel(ui)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 8
	top.offset_top = 8
	top.offset_right = -PANEL_W - 16
	var tv := VBoxContainer.new()
	top.add_child(tv)
	top_label = Label.new()
	top_label.add_theme_color_override("font_color", Color("f4ecde"))
	tv.add_child(top_label)
	chip_row = HFlowContainer.new()
	chip_row.add_theme_constant_override("h_separation", 12)
	tv.add_child(chip_row)
	var chip_colors := {
		"food": "e53935", "wood": "8d6e63", "stone": "9e9e9e", "fiber": "9ccc65", "clay": "c27a35",
		"brick": "d35400", "copper": "e8903f", "bronze": "b08d57", "iron_ore": "8d5a4a",
		"coal": "424242", "iron": "b0bec5", "steel": "78909c", "coin": "ffd54f", "power": "fff176",
		"circuit": "26c6da", "science": "7bd88f"}
	for k in Data.ITEMS:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 4)
		var sw := ColorRect.new()
		sw.color = Color(chip_colors[k])
		sw.custom_minimum_size = Vector2(12, 12)
		sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(sw)
		var l := Label.new()
		h.add_child(l)
		chip_row.add_child(h)
		chips[k] = {"box": h, "label": l}

	var logp := _panel(ui)
	logp.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	logp.offset_left = 8
	logp.offset_bottom = -8
	logp.offset_right = 640
	logp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	logp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_label = Label.new()
	log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_label.custom_minimum_size = Vector2(610, 0)
	log_label.add_theme_font_size_override("font_size", 14)
	logp.add_child(log_label)

	var side := _panel(ui)
	side.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	side.offset_left = -PANEL_W - 8
	side.offset_right = -8
	side.offset_top = 8
	side.offset_bottom = -8
	tabs = TabContainer.new()
	side.add_child(tabs)
	build_box = _tab("Build")
	craft_box = _tab("Craft")
	research_box = _tab("Research")
	gov_box = _tab("Govern")
	_build_gov_tab()

	dialog = _panel(ui)
	dialog.visible = false
	dialog_box = VBoxContainer.new()
	dialog_box.add_theme_constant_override("separation", 8)
	dialog_box.custom_minimum_size = Vector2(460, 0)
	dialog.add_child(dialog_box)

	weather = load("res://scripts/weather.gd").new()
	ui.add_child(weather)
	ui.move_child(weather, 0)

	objective_label = Label.new()
	objective_label.position = Vector2(14, 120)
	objective_label.add_theme_font_size_override("font_size", 16)
	objective_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	objective_label.add_theme_constant_override("outline_size", 6)
	ui.add_child(objective_label)
	tip_label = Label.new()
	tip_label.add_theme_font_size_override("font_size", 15)
	tip_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	tip_label.add_theme_constant_override("outline_size", 6)
	tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(tip_label)

	pause_panel = _panel(ui)
	pause_panel.visible = false
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	pv.custom_minimum_size = Vector2(320, 0)
	pause_panel.add_child(pv)
	var pt := Label.new()
	pt.text = "Paused"
	pt.add_theme_font_size_override("font_size", 24)
	pv.add_child(pt)
	_add_button(pv, "Resume", func(): _toggle_pause(false))
	_add_button(pv, "Save game", func():
		_save_game()
		_on_log("Game saved."))
	_add_slider(pv, "Music", Audio.music_vol, func(v): Audio.set_music_vol(v))
	_add_slider(pv, "Effects", Audio.sfx_vol, func(v): Audio.set_sfx_vol(v))
	_add_button(pv, "Main menu", func():
		_save_game()
		_toggle_pause(false)
		skip_title = false
		get_tree().reload_current_scene())
	_add_button(pv, "Quit", func():
		_save_game()
		get_tree().quit())


func _add_button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _add_slider(parent: Control, text: String, value: float, cb: Callable) -> void:
	var l := Label.new()
	l.text = text
	parent.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.value_changed.connect(cb)
	parent.add_child(s)


func _toggle_pause(on: bool) -> void:
	pause_panel.visible = on
	gs.paused = on
	if on:
		pause_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


func _read_save() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	if d is Dictionary and d.has("gs") and d.has("world"):
		return d
	return {}


func _save_game() -> void:
	if title_layer != null:
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"gs": gs.to_dict(), "world": world.to_dict()}))


func _show_title() -> void:
	gs.paused = true
	title_layer = ColorRect.new()
	title_layer.color = Color(0.04, 0.06, 0.1, 0.82)
	title_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.add_child(title_layer)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_layer.add_child(c)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.custom_minimum_size = Vector2(320, 0)
	c.add_child(v)
	var t := Label.new()
	t.text = "Kingdom of Science"
	t.add_theme_font_size_override("font_size", 52)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var s := Label.new()
	s.text = "Rebuild civilization from nothing. Reach the stars."
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.modulate = Color(1, 1, 1, 0.7)
	v.add_child(s)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 20)
	v.add_child(sp)
	if FileAccess.file_exists(SAVE_PATH):
		_add_button(v, "Continue", func():
			if not _read_save().is_empty():
				load_save = true
				skip_title = true
				get_tree().reload_current_scene())
	_add_button(v, "New game", func():
		skip_title = true
		if FileAccess.file_exists(SAVE_PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
		get_tree().reload_current_scene())
	_add_button(v, "Quit", func(): get_tree().quit())


const OBJECTIVES := [
	["Gather wood and stone (E near trees and rocks)", "wood_stone"],
	["Craft a stone axe", "tool1"],
	["Build a Shelter", "shelter"],
	["Research Agriculture", "agriculture"],
	["Build a Farm", "farm"],
	["Research Village Life", "village"],
	["Reach the Bronze Age", "bronze_working"],
	["Research Scholasticism", "scholasticism"],
	["Research Photovoltaics", "photovoltaics"],
	["Research Warp Drive", "warp_drive"],
	["Build the Star Ark", "won"],
]


func _objective_done(key: String) -> bool:
	match key:
		"wood_stone": return gs.tool_tier >= 1 or gs.inv["stone"] >= 3.0 and gs.inv["wood"] >= 3.0
		"tool1": return gs.tool_tier >= 1
		"won": return gs.won
		"shelter", "farm":
			for b in gs.buildings:
				if b["id"] == key:
					return true
			return false
		_: return gs.techs.has(key)


func _update_objective() -> void:
	for o in OBJECTIVES:
		if not _objective_done(o[1]):
			objective_label.text = "Goal: " + o[0]
			return
	objective_label.text = ""

func _tab(title: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = title
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(sc)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(box)
	return box


func _btn(parent: Node, cb: Callable) -> Button:
	var b := Button.new()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.custom_minimum_size = Vector2(PANEL_W - 40, 0)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _clear(box: Node) -> void:
	for c in box.get_children():
		c.queue_free()


func _cost_text(cost: Dictionary) -> String:
	var parts := []
	for k in cost:
		parts.append("%s %d" % [Data.ITEMS[k], int(cost[k])])
	return ", ".join(parts)


func _rebuild_lists() -> void:
	_clear(build_box)
	_clear(craft_box)
	_clear(research_box)
	build_btns.clear()
	craft_btns.clear()
	tech_btns.clear()
	for id in Data.BUILDINGS:
		if gs.has_tech(Data.BUILDINGS[id]["tech"]):
			build_btns[id] = _btn(build_box, _on_build.bind(id))
			build_btns[id].tooltip_text = Data.BUILDINGS[id]["desc"]
	for id in Data.RECIPES:
		if gs.has_tech(Data.RECIPES[id]["tech"]) and not gs.recipe_done(id):
			craft_btns[id] = _btn(craft_box, _on_craft.bind(id))
	for id in Data.TECHS:
		if gs.tech_available(id):
			tech_btns[id] = _btn(research_box, _on_research.bind(id))
			tech_btns[id].tooltip_text = Data.TECHS[id]["desc"]
	var done := Label.new()
	done.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	done.custom_minimum_size = Vector2(PANEL_W - 40, 0)
	var names := []
	for t in gs.techs:
		names.append(Data.TECHS[t]["name"])
	done.text = "Known: " + (", ".join(names) if names.size() > 0 else "nothing yet")
	research_box.add_child(done)
	if tech_btns.is_empty():
		var l := Label.new()
		l.text = "No further research available." if gs.techs.size() > 0 else ""
		research_box.add_child(l)


func _on_build(id: String) -> void:
	world.placing = id
	_on_log("Placing %s: left-click a tile (Shift = keep placing, right-click/Esc = cancel)." % Data.BUILDINGS[id]["name"])


func _on_craft(id: String) -> void:
	if gs.craft(id):
		signature = ""


func _on_research(id: String) -> void:
	if gs.research(id):
		signature = ""


func _build_gov_tab() -> void:
	gov_info = Label.new()
	gov_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gov_info.custom_minimum_size = Vector2(PANEL_W - 40, 0)
	gov_box.add_child(gov_info)
	for f in Data.FACTIONS:
		var l := Label.new()
		l.text = Data.FACTIONS[f] + " approval"
		gov_box.add_child(l)
		var bar := ProgressBar.new()
		bar.max_value = 100
		bar.custom_minimum_size = Vector2(PANEL_W - 40, 18)
		gov_box.add_child(bar)
		faction_bars[f] = bar
	tax_label = Label.new()
	gov_box.add_child(tax_label)
	tax_slider = HSlider.new()
	tax_slider.min_value = 0
	tax_slider.max_value = 40
	tax_slider.step = 1
	tax_slider.value = gs.tax * 100.0
	tax_slider.value_changed.connect(func(v: float) -> void: gs.tax = v / 100.0)
	gov_box.add_child(tax_slider)
	for id in Data.POLICIES:
		var c := CheckButton.new()
		c.text = "%s: %s" % [Data.POLICIES[id]["name"], Data.POLICIES[id]["desc"]]
		c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		c.custom_minimum_size = Vector2(PANEL_W - 40, 0)
		c.toggled.connect(func(on: bool) -> void: gs.set_policy(id, on))
		gov_box.add_child(c)
		policy_checks[id] = c


func _refresh_ui() -> void:
	var sig := str(gs.techs.keys()) + str(gs.crafted.keys())
	if sig != signature:
		signature = sig
		_rebuild_lists()
		tabs.set_tab_disabled(3, not gs.civics())
	for k in Data.ITEMS:
		var amt := int(gs.inv[k])
		chips[k]["box"].visible = amt >= 1 or k == "food"
		chips[k]["label"].text = "%s %d" % [Data.ITEMS[k], amt]
	Audio.set_era(gs.era())
	top_label.text = "%s   Day %d   Pop %d/%d   Jobs %d/%d   HP %d   Hunger %d   Tools: %s" % [
		Data.ERAS[gs.era()], gs.day, int(gs.pop), gs.capacity(), gs.jobs_filled, gs.jobs_total,
		int(gs.health), int(gs.hunger), Data.TOOL_NAMES[gs.tool_tier]]
	for id in build_btns:
		var cost := gs.building_cost(id)
		var d: Dictionary = Data.BUILDINGS[id]
		var extra := ""
		if int(d["jobs"]) > 0:
			extra = "  [jobs %d]" % d["jobs"]
		build_btns[id].text = "%s (x%d)%s\n%s" % [d["name"], gs.count_of(id), extra, _cost_text(cost)]
		build_btns[id].disabled = not gs.can_afford(cost)
	for id in craft_btns:
		var r: Dictionary = Data.RECIPES[id]
		craft_btns[id].text = "%s\n%s\n%s" % [r["name"], r["desc"], _cost_text(r["cost"])]
		craft_btns[id].disabled = not gs.can_afford(r["cost"])
	for id in tech_btns:
		var t: Dictionary = Data.TECHS[id]
		tech_btns[id].text = "%s (%s)\n%s\n%s" % [t["name"], Data.ERAS[t["era"]], t["desc"], _cost_text(gs.tech_cost(id))]
		tech_btns[id].disabled = not gs.can_afford(gs.tech_cost(id))
	if gs.civics():
		for f in faction_bars:
			faction_bars[f].value = gs.approval[f]
		gov_info.text = "Stability %d%%  |  Tax income %.0f/day  |  Upkeep %.1f/day  |  Next election: day %d%s" % [
			int(gs.stability()), gs.tax_income_per_day(), gs.upkeep_per_day(), (gs.day / 20 + 1) * 20,
			"  |  UNREST" if gs.unrest_days > 0 else ""]
		tax_label.text = "Tax rate: %d%% (higher tax = more coin, less approval)" % int(gs.tax * 100.0)
		for id in policy_checks:
			var c: CheckButton = policy_checks[id]
			c.visible = gs.has_tech(Data.POLICIES[id]["tech"])
			c.set_pressed_no_signal(gs.policies.get(id, false))


# ---------------- dialogs ----------------

func _open_dialog(title: String, text: String, choices: Array) -> void:
	gs.paused = true
	_clear(dialog_box)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 22)
	dialog_box.add_child(t)
	var body := Label.new()
	body.text = text
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(440, 0)
	dialog_box.add_child(body)
	for c in choices:
		var b := Button.new()
		b.text = c["label"]
		b.pressed.connect(_close_dialog.bind(c["eff"]))
		dialog_box.add_child(b)
	dialog.visible = true
	dialog.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)


func _close_dialog(eff: Dictionary) -> void:
	gs.apply_effects(eff)
	dialog.visible = false
	gs.paused = false


func _show_event(ev: Dictionary) -> void:
	Audio.sfx("event")
	_open_dialog(ev["title"], ev["text"], ev["choices"])


func _show_victory() -> void:
	Audio.sfx("victory")
	_open_dialog("Get excited! The stars await.",
		"The Star Ark's warp drive ignites. From bare hands to intergalactic travel, you rebuilt civilization and carried it beyond the galaxy. Well done.\n\nSurvived %d days." % gs.day,
		[{"label": "Keep playing", "eff": {}}])
