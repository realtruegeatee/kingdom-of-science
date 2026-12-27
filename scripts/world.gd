class_name World
extends Node2D

const TS := 32
const S := 2
const W := 96
const H := 72
const WATER := 0
const SAND := 1
const GRASS := 2
const FOREST := 3
const ROCK := 4

const OUTLINE := Color("2e2432")
const WATER_COL := Color("4c97d6")
const WATER_DEEP := Color("3f84c4")
const WATER_HI := Color("86c6ee")
const FOAM := Color("d4eef8")

const HOUSE_BLUE := ["shelter", "house", "library", "academy"]
const HOUSE_RED := ["lumber_camp", "quarry", "clay_pit", "kiln", "smelter", "market", "mine_copper"]
const EMBLEMS := {
	"lumber_camp": [9, 10], "quarry": [7, 9], "clay_pit": [8, 10], "kiln": [10, 10], "smelter": [9, 8],
	"mine_copper": [7, 9], "mine_iron": [7, 9], "coal_mine": [7, 9], "forge": [9, 8], "market": [10, 7],
	"library": [9, 7], "academy": [11, 7], "factory": [9, 9], "chem_lab": [11, 10], "power_plant": [9, 9],
	"apartment": [10, 7], "chip_fab": [9, 9], "hydroponics": [8, 9], "datacenter": [9, 9],
	"fusion_reactor": [9, 8], "ai_core": [11, 7],
}

var gs: GameState
var terrain := PackedInt32Array()
var nodes := []
var occupied := {}
var player_pos := Vector2.ZERO
var player_dir := 1.0
var walk_t := 0.0
var moving := false
var gather_cd := 0.0
var placing := ""
var hover_tile := Vector2i.ZERO
var layer: Node2D
var near_node = null
var font: Font = preload("res://assets/fonts/ui.ttf")
var popups := []
var particles := []
var villagers := []
var time := 0.0
var town: Texture2D = load("res://assets/town.png")
var dungeon: Texture2D = load("res://assets/dungeon.png")


func setup(state: GameState, seed_value: int = 0) -> void:
	gs = state
	_generate(seed_value)
	layer = Node2D.new()
	add_child(layer)
	layer.draw.connect(_draw_entities)
	queue_redraw()


func tile_at(t: Vector2i) -> int:
	if t.x < 0 or t.y < 0 or t.x >= W or t.y >= H:
		return WATER
	return terrain[t.y * W + t.x]


func world_to_tile(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TS), floori(p.y / TS))


func tile_center(t: Vector2i) -> Vector2:
	return Vector2(t.x * TS + TS / 2.0, t.y * TS + TS / 2.0)


func footprint(tile: Vector2i) -> Array:
	return [tile + Vector2i(-1, 0), tile, tile + Vector2i(1, 0)]


func _generate(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value if seed_value != 0 else randi()
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.05
	noise.fractal_octaves = 3
	terrain.resize(W * H)
	var center := Vector2i(W / 2, H / 2)
	for y in H:
		for x in W:
			var dx := (x - center.x) / float(W / 2)
			var dy := (y - center.y) / float(H / 2)
			var d := sqrt(dx * dx + dy * dy)
			var v := noise.get_noise_2d(x, y) - pow(d, 3.0) * 0.9 + 0.1
			var t := ROCK
			if v < -0.2:
				t = WATER
			elif v < -0.1:
				t = SAND
			elif v < 0.12:
				t = GRASS
			elif v < 0.27:
				t = FOREST
			if Vector2(x - center.x, y - center.y).length() < 6.0:
				t = GRASS
			terrain[y * W + x] = t
	player_pos = tile_center(center)
	var land := []
	for y in H:
		for x in W:
			var t: int = terrain[y * W + x]
			var tile := Vector2i(x, y)
			if t == WATER or Vector2(tile - center).length() < 3.0:
				continue
			land.append(tile)
			var r := rng.randf()
			var kind := ""
			match t:
				GRASS:
					kind = "bush" if r < 0.04 else ("grass" if r < 0.08 else ("tree" if r < 0.10 else ""))
				FOREST:
					kind = "tree" if r < 0.2 else ("bush" if r < 0.22 else "")
				SAND:
					kind = "clay" if r < 0.04 else ""
				ROCK:
					kind = "rock" if r < 0.06 else ("copper" if r < 0.075 else ("iron" if r < 0.087 else ("coal" if r < 0.102 else "")))
			if kind != "":
				_add_node(kind, tile, rng)
	for kind in ["rock", "clay", "copper", "iron", "coal", "tree"]:
		var placed := 0
		var tries := 0
		while placed < 3 and tries < 2000:
			tries += 1
			var tile: Vector2i = land[rng.randi() % land.size()]
			var dist := Vector2(tile - center).length()
			if dist < 8.0 or dist > 22.0 or occupied.has(tile):
				continue
			_add_node(kind, tile, rng)
			placed += 1


func _add_node(kind: String, tile: Vector2i, rng: RandomNumberGenerator) -> void:
	if occupied.has(tile):
		return
	occupied[tile] = true
	nodes.append({"type": kind, "tile": tile, "hits": Data.NODES[kind]["hits"], "respawn": 0.0, "var": rng.randf(), "shake": 0.0})


func update(delta: float, dir: Vector2, sprint: bool) -> void:
	time += delta
	gather_cd = maxf(0.0, gather_cd - delta)
	for n in nodes:
		if n["shake"] > 0.0:
			n["shake"] = maxf(0.0, float(n["shake"]) - delta * 4.0)
		if n["respawn"] > 0.0:
			n["respawn"] = float(n["respawn"]) - delta
			if n["respawn"] <= 0.0:
				n["hits"] = Data.NODES[n["type"]]["hits"]
	moving = dir != Vector2.ZERO
	if moving:
		walk_t += delta * (14.0 if sprint else 9.0)
		if absf(dir.x) > 0.1:
			player_dir = signf(dir.x)
		var step := dir.normalized() * (170.0 * (1.6 if sprint else 1.0)) * delta
		var nx := player_pos + Vector2(step.x, 0)
		if tile_at(world_to_tile(nx)) != WATER:
			player_pos = nx
		var ny := player_pos + Vector2(0, step.y)
		if tile_at(world_to_tile(ny)) != WATER:
			player_pos = ny
	near_node = null
	var best := 52.0
	for n in nodes:
		if n["respawn"] > 0.0:
			continue
		var dist := player_pos.distance_to(tile_center(n["tile"]))
		if dist < best:
			best = dist
			near_node = n
	hover_tile = world_to_tile(get_global_mouse_position())
	for p in popups:
		p["t"] = float(p["t"]) + delta
	popups = popups.filter(func(p): return p["t"] < 1.1)
	for p in particles:
		p["t"] = float(p["t"]) + delta
		p["pos"] = p["pos"] + p["vel"] * delta
		p["vel"] = p["vel"] + Vector2(0, 260) * delta
	particles = particles.filter(func(p): return p["t"] < 0.5)
	_update_villagers(delta)
	layer.queue_redraw()


func _update_villagers(delta: float) -> void:
	var want := clampi(int(gs.pop) - 1, 0, 10)
	while villagers.size() < want:
		var home := _village_center()
		villagers.append({"pos": home + Vector2(randf_range(-40, 40), randf_range(0, 40)), "target": home, "wait": randf() * 2.0,
			"skin": [[2, 7], [3, 7], [4, 7], [4, 8], [3, 8], [1, 8]][villagers.size() % 6], "dir": 1.0, "t": randf() * 6.0})
	while villagers.size() > want:
		villagers.pop_back()
	var home := _village_center()
	for v in villagers:
		v["t"] = float(v["t"]) + delta * 8.0
		if v["wait"] > 0.0:
			v["wait"] = float(v["wait"]) - delta
			continue
		var to: Vector2 = v["target"] - v["pos"]
		if to.length() < 3.0:
			v["wait"] = randf_range(1.0, 4.0)
			var cand: Vector2 = home + Vector2(randf_range(-170, 170), randf_range(-60, 140))
			if tile_at(world_to_tile(cand)) != WATER:
				v["target"] = cand
		else:
			v["dir"] = signf(to.x) if absf(to.x) > 1.0 else v["dir"]
			var nxt: Vector2 = v["pos"] + to.normalized() * 34.0 * delta
			if tile_at(world_to_tile(nxt)) == WATER:
				v["target"] = v["pos"]
			else:
				v["pos"] = nxt


func _village_center() -> Vector2:
	if gs.buildings.is_empty():
		return tile_center(Vector2i(W / 2, H / 2)) + Vector2(0, 40)
	var s := Vector2.ZERO
	for b in gs.buildings:
		s += tile_center(b["tile"])
	return s / gs.buildings.size() + Vector2(0, 40)


func try_gather() -> void:
	if gather_cd > 0.0 or near_node == null:
		return
	var d: Dictionary = Data.NODES[near_node["type"]]
	var p := tile_center(near_node["tile"])
	if gs.tool_tier < int(d["tier"]):
		gather_cd = 1.0
		Audio.sfx("fail")
		gs.say("%s needs %s." % [d["name"], Data.TOOL_NAMES[d["tier"]]])
		popups.append({"text": "Need %s" % Data.TOOL_NAMES[d["tier"]], "pos": p, "t": 0.0, "color": Color("ff8a80")})
		return
	gather_cd = 0.4
	var amt := int(d["base"]) + gs.tool_tier
	gs.add(d["item"], amt)
	near_node["shake"] = 1.0
	Audio.sfx("hit" if near_node["type"] in ["tree", "rock", "copper", "iron"] else "pop")
	popups.append({"text": "+%d %s" % [amt, Data.ITEMS[d["item"]]], "pos": p, "t": 0.0, "color": Color("fff3b0")})
	var pc: Color = _node_color(near_node["type"])
	for i in 6:
		particles.append({"pos": p + Vector2(randf_range(-6, 6), -4), "vel": Vector2(randf_range(-70, 70), randf_range(-140, -60)), "t": 0.0, "color": pc})
	near_node["hits"] = int(near_node["hits"]) - 1
	if near_node["hits"] <= 0:
		near_node["respawn"] = d["respawn"]


func _node_color(kind: String) -> Color:
	match kind:
		"tree": return Color("3b8a47")
		"bush": return Color("d9433a")
		"grass": return Color("8fcf5c")
		"rock": return Color("9a98a8")
		"clay": return Color("b5651d")
		"copper": return Color("e08a3c")
		"iron": return Color("b9644a")
	return Color("333333")


func can_place(tile: Vector2i) -> bool:
	for t in footprint(tile):
		if tile_at(t) == WATER or occupied.has(t):
			return false
	return player_pos.distance_to(tile_center(tile)) <= TS * 10.0


func place(id: String, tile: Vector2i) -> bool:
	if not can_place(tile) or not gs.build(id, tile):
		return false
	for t in footprint(tile):
		occupied[t] = true
	Audio.sfx("build")
	return true


# ---------------- sprites ----------------

func _spr(ci: CanvasItem, tex: Texture2D, col: int, row: int, pos: Vector2, cols := 1, rows := 1, mod := Color.WHITE, flip := false, sway := 0.0) -> void:
	var src := Rect2(col * 16, row * 16, cols * 16, rows * 16)
	var size := src.size * S
	var tl := Vector2(roundf(pos.x), roundf(pos.y))
	if sway != 0.0:
		var org := tl + Vector2(size.x * 0.5, size.y)
		ci.draw_set_transform_matrix(Transform2D(Vector2(1, 0), Vector2(sway, 1), org))
		ci.draw_texture_rect_region(tex, Rect2(Vector2(-size.x * 0.5, -size.y), size), src, mod)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif flip:
		ci.draw_set_transform(tl + Vector2(size.x, 0), 0.0, Vector2(-1, 1))
		ci.draw_texture_rect_region(tex, Rect2(Vector2.ZERO, size), src, mod)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		ci.draw_texture_rect_region(tex, Rect2(tl, size), src, mod)


# ---------------- terrain ----------------

func _is_soft(t: int) -> bool:
	return t == GRASS or t == FOREST


func _draw() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for y in H:
		for x in W:
			var t := tile_at(Vector2i(x, y))
			var o := Vector2(x * TS, y * TS)
			match t:
				WATER:
					draw_rect(Rect2(o, Vector2(TS, TS)), WATER_COL)
					if rng.randf() < 0.3:
						draw_rect(Rect2(o + Vector2(rng.randi_range(2, 20), rng.randi_range(4, 26)).floor() * 1.0, Vector2(8, 2)), WATER_HI)
				GRASS, FOREST:
					var r := rng.randf()
					var col := 0 if r < 0.05 else (2 if r < 0.10 else 1)
					var mod := Color.WHITE
					_spr(self, town, col, 0, o, 1, 1, mod)
				_:
					var c := 1
					var r := 2
					if _is_soft(tile_at(Vector2i(x - 1, y))):
						c = 0
					elif _is_soft(tile_at(Vector2i(x + 1, y))):
						c = 2
					if _is_soft(tile_at(Vector2i(x, y - 1))):
						r = 1
					elif _is_soft(tile_at(Vector2i(x, y + 1))):
						r = 3
					var mod := Color(0.62, 0.6, 0.7) if t == ROCK else Color.WHITE
					_spr(self, town, c, r, o, 1, 1, mod)
					if t == ROCK and rng.randf() < 0.35:
						var p := o + Vector2(rng.randi_range(4, 22), rng.randi_range(6, 24))
						draw_rect(Rect2(p, Vector2(6, 4)), Color("4d4a5c"))
						draw_rect(Rect2(p + Vector2(0, 0), Vector2(4, 2)), Color("8f8ca0"))
	var dirs := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	for y in H:
		for x in W:
			var t := tile_at(Vector2i(x, y))
			var o := Vector2(x * TS, y * TS)
			for i in 4:
				var nt := tile_at(Vector2i(x, y) + dirs[i])
				if t == WATER and nt != WATER:
					_edge(o, i, 6.0, Color(WATER_DEEP.r, WATER_DEEP.g, WATER_DEEP.b, 0.7))
				elif t != WATER and nt == WATER:
					_edge(o, i, 4.0, OUTLINE)


func _edge(o: Vector2, side: int, w: float, c: Color) -> void:
	var r := Rect2()
	match side:
		0: r = Rect2(o.x, o.y, TS, w)
		2: r = Rect2(o.x, o.y + TS - w, TS, w)
		1: r = Rect2(o.x + TS - w, o.y, w, TS)
		3: r = Rect2(o.x, o.y, w, TS)
	draw_rect(r, c)


# ---------------- entities ----------------

func _shadow(p: Vector2, rx: float, ry: float, a := 0.22) -> void:
	layer.draw_set_transform(p, 0.0, Vector2(1.0, ry / rx))
	layer.draw_circle(Vector2.ZERO, rx, Color(0.1, 0.08, 0.2, a))
	layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_entities() -> void:
	var items := []
	var view := 560.0
	for n in nodes:
		if n["respawn"] > 0.0:
			continue
		var p := tile_center(n["tile"])
		if absf(p.x - player_pos.x) < view * 1.8 and absf(p.y - player_pos.y) < view:
			items.append([p.y, 0, n])
	for b in gs.buildings:
		items.append([tile_center(b["tile"]).y + 12.0, 1, b])
	for v in villagers:
		items.append([v["pos"].y + 4.0, 3, v])
	items.append([player_pos.y + 4.0, 2, null])
	items.sort_custom(func(a, b): return a[0] < b[0])
	for it in items:
		match it[1]:
			0: _draw_node(it[2])
			1: _draw_building(it[2])
			2: _draw_player()
			3: _draw_villager(it[2])
	if near_node != null:
		var nd: Dictionary = Data.NODES[near_node["type"]]
		var p := tile_center(near_node["tile"])
		var ok: bool = gs.tool_tier >= int(nd["tier"])
		var txt: String = "[E] %s" % nd["name"] if ok else "%s (needs %s)" % [nd["name"], Data.TOOL_NAMES[nd["tier"]]]
		var bob := roundf(sin(time * 6.0) * 2.0)
		var top := p + Vector2(0, -48 + bob)
		layer.draw_colored_polygon(PackedVector2Array([top + Vector2(-6, -6), top + Vector2(6, -6), top + Vector2(0, 2)]), Color.WHITE if ok else Color("ff8a80"))
		layer.draw_string_outline(font, top + Vector2(-80, -12), txt, HORIZONTAL_ALIGNMENT_CENTER, 160, 13, 5, OUTLINE)
		layer.draw_string(font, top + Vector2(-80, -12), txt, HORIZONTAL_ALIGNMENT_CENTER, 160, 13, Color.WHITE if ok else Color("ff8a80"))
	if placing != "":
		var good := can_place(hover_tile) and gs.can_afford(gs.building_cost(placing))
		var c := Color(0.3, 1, 0.4, 0.4) if good else Color(1, 0.3, 0.3, 0.4)
		for t in footprint(hover_tile):
			layer.draw_rect(Rect2(t.x * TS, t.y * TS, TS, TS), c)
		layer.draw_rect(Rect2((hover_tile.x - 1) * TS, hover_tile.y * TS, TS * 3, TS), Color(1, 1, 1, 0.9), false, 2.0)
		layer.draw_arc(player_pos, TS * 10.0, 0, TAU, 64, Color(1, 1, 1, 0.18), 2.0)
	for p in particles:
		var a := 1.0 - float(p["t"]) / 0.5
		var c: Color = p["color"]
		layer.draw_rect(Rect2(p["pos"].floor() - Vector2(2, 2), Vector2(4, 4)), Color(c.r, c.g, c.b, a))
	for p in popups:
		var k: float = p["t"] / 1.1
		var pos: Vector2 = p["pos"] + Vector2(-50, -50 - k * 28.0)
		var col: Color = p["color"]
		col.a = 1.0 - k * k
		var oc := OUTLINE
		oc.a = col.a
		layer.draw_string_outline(font, pos, p["text"], HORIZONTAL_ALIGNMENT_CENTER, 100, 15, 6, oc)
		layer.draw_string(font, pos, p["text"], HORIZONTAL_ALIGNMENT_CENTER, 100, 15, col)


func _draw_node(n: Dictionary) -> void:
	var p := tile_center(n["tile"])
	var s := float(n["shake"])
	p.x += roundf(sin(time * 70.0) * 2.0 * s) * 1.0
	var v := float(n["var"])
	var sw := sin(time * 1.6 + p.x * 0.05) * 0.035 + sin(time * 3.1 + p.y * 0.07) * 0.012
	match n["type"]:
		"tree":
			_shadow(p + Vector2(0, 12), 13.0, 4.5)
			var base := p + Vector2(-16, 14)
			if v < 0.5:
				_spr(layer, town, 4, 0, base + Vector2(0, -64), 1, 2, Color.WHITE, false, sw)
			elif v < 0.75:
				_spr(layer, town, 3, 0, base + Vector2(0, -64), 1, 2, Color.WHITE, false, sw)
			elif v < 0.9:
				_spr(layer, town, 4, 2, base + Vector2(0, -32), 1, 1, Color.WHITE, false, sw)
			else:
				_spr(layer, town, 3, 2, base + Vector2(0, -32), 1, 1, Color.WHITE, false, sw)
		"bush":
			_shadow(p + Vector2(0, 11), 11.0, 4.0)
			_spr(layer, town, 5, 0, p + Vector2(-16, -14), 1, 1, Color.WHITE, false, sw * 0.7)
			for o in [Vector2(-8, -4), Vector2(2, -8), Vector2(6, 0)]:
				layer.draw_rect(Rect2(p + o, Vector2(4, 4)), Color("e0453c"))
				layer.draw_rect(Rect2(p + o, Vector2(2, 2)), Color("ff9a8a"))
		"grass":
			_spr(layer, town, 5, 1, p + Vector2(-16, -12))
			if v > 0.5:
				_spr(layer, town, 5, 1, p + Vector2(-2, -4), 1, 1, Color(0.9, 1, 0.85))
		"clay":
			layer.draw_set_transform(Vector2(roundf(p.x), roundf(p.y + 4)), 0.0, Vector2(1.0, 0.6))
			layer.draw_circle(Vector2.ZERO, 15, OUTLINE)
			layer.draw_circle(Vector2.ZERO, 12, Color("b8643c"))
			layer.draw_circle(Vector2(-3, -3), 7, Color("d98a56"))
			layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_:
			_draw_rock(p, n["type"], v)


func _draw_rock(p: Vector2, kind: String, v: float) -> void:
	_shadow(p + Vector2(0, 11), 13.0, 4.5)
	var base := Color("8d8a9e")
	var hi := Color("b9b6c8")
	var lo := Color("6b687d")
	var fleck := Color.WHITE
	match kind:
		"copper":
			fleck = Color("f0a050")
		"iron":
			fleck = Color("d9795a")
		"coal":
			base = Color("3c3a47")
			hi = Color("5c5a6b")
			lo = Color("2a2833")
			fleck = Color("15141b")
	var q := Vector2(roundf(p.x), roundf(p.y))
	var pts := PackedVector2Array([q + Vector2(-14, 12), q + Vector2(-16, 0), q + Vector2(-8, -12), q + Vector2(6, -14), q + Vector2(16, -2), q + Vector2(14, 12)])
	layer.draw_colored_polygon(pts, OUTLINE)
	var inner := PackedVector2Array([q + Vector2(-12, 10), q + Vector2(-13, 0), q + Vector2(-6, -10), q + Vector2(5, -11), q + Vector2(13, -2), q + Vector2(12, 10)])
	layer.draw_colored_polygon(inner, base)
	layer.draw_colored_polygon(PackedVector2Array([q + Vector2(-13, 0), q + Vector2(-6, -10), q + Vector2(5, -11), q + Vector2(0, -2)]), hi)
	layer.draw_rect(Rect2(q + Vector2(-12, 6), Vector2(24, 4)), lo)
	if kind != "rock":
		for o in [Vector2(-7, 0), Vector2(4, 2), Vector2(-1, -6), Vector2(8, -3)]:
			layer.draw_rect(Rect2(q + o, Vector2(4, 4)), fleck)
			layer.draw_rect(Rect2(q + o, Vector2(2, 2)), fleck.lightened(0.45))


func _draw_building(b: Dictionary) -> void:
	var id: String = b["id"]
	var d: Dictionary = Data.BUILDINGS[id]
	var p := tile_center(b["tile"])
	var bottom := p + Vector2(0, TS / 2.0)
	if id == "farm":
		_draw_farm(p)
		return
	_shadow(bottom + Vector2(0, -2), 44.0, 8.0, 0.2)
	var top_left := bottom + Vector2(-48, -96)
	if id in HOUSE_BLUE or id in HOUSE_RED:
		var red := id in HOUSE_RED
		var c0 := 4 if red else 0
		for i in 3:
			_spr(layer, town, c0 + i, 4, top_left + Vector2(i * 32, 0), 1, 2)
		_spr(layer, town, c0, 7, top_left + Vector2(0, 64))
		_spr(layer, town, c0 + 1, 7, top_left + Vector2(32, 64))
		_spr(layer, town, c0, 7, top_left + Vector2(64, 64))
		if id != "shelter" and id != "house":
			_emblem(id, bottom + Vector2(0, -78))
	else:
		_stone_block(id, d, bottom)
	if int(d["jobs"]) > 0:
		var staffed := float(b["workers"]) > 0.0
		var dot := bottom + Vector2(40, -88)
		layer.draw_circle(dot, 6, OUTLINE)
		layer.draw_circle(dot, 4, Color("6fd46f") if staffed else Color("e8564f"))
		if staffed and id in ["kiln", "smelter", "forge", "power_plant", "factory"]:
			for i in 3:
				var k := fmod(time * 0.8 + i * 0.33, 1.0)
				var sp := bottom + Vector2(-24 + sin(k * 6.0) * 4.0, -96 - k * 36.0)
				layer.draw_circle(sp, 3.0 + k * 4.0, Color(0.85, 0.85, 0.9, 0.5 * (1.0 - k)))


func _stone_block(id: String, d: Dictionary, bottom: Vector2) -> void:
	var tl := bottom + Vector2(-48, -96)
	for r in 3:
		for c in 3:
			_spr(layer, town, c, 8 + r, tl + Vector2(c * 32, r * 32), 1, 1)
	var col: Color = d["color"]
	layer.draw_rect(Rect2(tl + Vector2(8, 8), Vector2(80, 10)), OUTLINE)
	layer.draw_rect(Rect2(tl + Vector2(10, 10), Vector2(76, 6)), col)
	_emblem(id, bottom + Vector2(0, -48))


func _emblem(id: String, center: Vector2) -> void:
	var e = EMBLEMS.get(id, [10, 7])
	_spr(layer, town, e[0], e[1], center + Vector2(-16, -16))


func _draw_farm(p: Vector2) -> void:
	var o := p + Vector2(-48, -16)
	for i in 3:
		_spr(layer, town, 1, 2, o + Vector2(i * 32, 0), 1, 1, Color(0.78, 0.6, 0.5))
		_spr(layer, town, 5, 1, o + Vector2(i * 32, -4))
		_spr(layer, town, 5, 1, o + Vector2(i * 32 + 8, 8), 1, 1, Color(0.85, 1, 0.8))
	layer.draw_rect(Rect2(o + Vector2(0, 30), Vector2(96, 3)), OUTLINE)


const LOOKS := [
	{"hair": "6b3f24", "skin": "f2c9a0", "top": "4f9d5a", "pants": "5b4a7a", "boots": "3b2a22"},
	{"hair": "2a2a35", "skin": "d9a577", "top": "c8553d", "pants": "4a5568", "boots": "3b2a22"},
	{"hair": "d9a441", "skin": "f2c9a0", "top": "4a7fc1", "pants": "6b4f3a", "boots": "2e2432"},
	{"hair": "a0502a", "skin": "c58b5e", "top": "d9b44a", "pants": "5b4a7a", "boots": "3b2a22"},
	{"hair": "e8e0d0", "skin": "e8b88e", "top": "8a5fb0", "pants": "4a5568", "boots": "2e2432"},
	{"hair": "3b2a22", "skin": "8d5a3c", "top": "e08a3c", "pants": "6b4f3a", "boots": "2e2432"},
]


func _px(ox: float, oy: float, x: float, y: float, w: float, h: float, c: Color) -> void:
	layer.draw_rect(Rect2(ox + x * 2.0, oy + y * 2.0, w * 2.0, h * 2.0), c)


# Hand-drawn 12x16 pixel character with a 4-frame walk cycle.
func _walker(look: Dictionary, p: Vector2, dir: float, phase: float, walking: bool) -> void:
	var k := int(fposmod(phase, TAU) / (PI / 2.0)) if walking else -1
	var bob := 1 if (k == 1 or k == 3) else 0
	if not walking and sin(time * 2.4) > 0.6:
		bob = 1
	var lift := [0, 0]
	var arm := [0, 0]
	match k:
		0:
			lift = [0, 2]
			arm = [1, -1]
		1, 3:
			lift = [1, 1]
		2:
			lift = [2, 0]
			arm = [-1, 1]
	var hair := Color(look["hair"])
	var skin := Color(look["skin"])
	var top := Color(look["top"])
	var pants := Color(look["pants"])
	var boots := Color(look["boots"])
	var ox := roundf(p.x) - 12.0
	var oy := roundf(p.y) + 12.0 - 32.0
	for side in 2:
		var x0 := 3 + side * 3
		var bottom: int = 15 - int(lift[side])
		_px(ox, oy, x0, 11, 3, bottom - 10, OUTLINE)
		_px(ox, oy, x0 + 1, 11, 2, bottom - 11, pants)
		_px(ox, oy, x0, bottom - 2, 3, 3, OUTLINE)
		_px(ox, oy, x0 + 1, bottom - 2, 2, 2, boots)
	var by := oy - bob * 2.0
	for side in 2:
		var ax := 1 if side == 0 else 10
		var ay: int = 8 + int(arm[side])
		_px(ox, by, ax - 1 + (1 if side == 1 else 0), ay - 1, 2, 4, OUTLINE)
		_px(ox, by, ax, ay, 1, 1, top)
		_px(ox, by, ax, ay + 1, 1, 1, skin)
	_px(ox, by, 2, 7, 8, 5, OUTLINE)
	_px(ox, by, 3, 7, 6, 4, top)
	_px(ox, by, 3, 10, 6, 1, Color("3b2a22"))
	_px(ox, by, 5, 10, 2, 1, Color("d9b44a"))
	_px(ox, by, 2, 0, 8, 8, OUTLINE)
	_px(ox, by, 3, 1, 6, 6, skin)
	_px(ox, by, 3, 1, 6, 2, hair)
	_px(ox, by, 3, 3, 1, 2, hair)
	_px(ox, by, 8, 3, 1, 2, hair)
	var e := 1 if dir >= 0.0 else 0
	_px(ox, by, 4 + e, 4, 1, 1, OUTLINE)
	_px(ox, by, 6 + e, 4, 1, 1, OUTLINE)

func _draw_player() -> void:
	var p := player_pos
	_shadow(p + Vector2(0, 14), 10.0 - (absf(sin(walk_t)) * 1.5 if moving else 0.0), 3.5, 0.3)
	if moving and absf(sin(walk_t)) < 0.08 and randf() < 0.5:
		particles.append({"pos": p + Vector2(randf_range(-5, 5), 14), "vel": Vector2(randf_range(-20, 20), randf_range(-30, -10)), "t": 0.0, "color": Color(0.8, 0.72, 0.55, 0.7)})
	_walker(LOOKS[0], p, player_dir, walk_t, moving)


func _draw_villager(v: Dictionary) -> void:
	var p: Vector2 = v["pos"]
	_shadow(p + Vector2(0, 14), 10.0, 3.5, 0.3)
	_walker(LOOKS[1 + (int(v["skin"][0]) + int(v["skin"][1])) % 5], p, v["dir"], float(v["t"]), v["wait"] <= 0.0)
