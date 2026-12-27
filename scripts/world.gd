class_name World
extends Node2D

const TS := 32
const W := 96
const H := 72
const WATER := 0
const SAND := 1
const GRASS := 2
const FOREST := 3
const ROCK := 4

const BASE_COLORS := [Color("2d6cae"), Color("e3d39b"), Color("6bb04f"), Color("46893b"), Color("9a978f")]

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
var font: Font = ThemeDB.fallback_font
var popups := []
var particles := []
var time := 0.0
var detail_noise := FastNoiseLite.new()


func setup(state: GameState, seed_value: int = 0) -> void:
	gs = state
	detail_noise.frequency = 0.35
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


func _generate(seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value if seed_value != 0 else randi()
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	detail_noise.seed = rng.randi()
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
	layer.queue_redraw()


func try_gather() -> void:
	if gather_cd > 0.0 or near_node == null:
		return
	var d: Dictionary = Data.NODES[near_node["type"]]
	var p := tile_center(near_node["tile"])
	if gs.tool_tier < int(d["tier"]):
		gather_cd = 1.0
		gs.say("%s needs %s." % [d["name"], Data.TOOL_NAMES[d["tier"]]])
		popups.append({"text": "Need %s" % Data.TOOL_NAMES[d["tier"]], "pos": p, "t": 0.0, "color": Color("ff8a80")})
		return
	gather_cd = 0.4
	var amt := int(d["base"]) + gs.tool_tier
	gs.add(d["item"], amt)
	near_node["shake"] = 1.0
	popups.append({"text": "+%d %s" % [amt, Data.ITEMS[d["item"]]], "pos": p, "t": 0.0, "color": Color("fff59d")})
	var pc: Color = _node_color(near_node["type"])
	for i in 6:
		particles.append({"pos": p + Vector2(randf_range(-6, 6), -4), "vel": Vector2(randf_range(-70, 70), randf_range(-140, -60)), "t": 0.0, "color": pc})
	near_node["hits"] = int(near_node["hits"]) - 1
	if near_node["hits"] <= 0:
		near_node["respawn"] = d["respawn"]


func _node_color(kind: String) -> Color:
	match kind:
		"tree": return Color("2f7a35")
		"bush": return Color("d63031")
		"grass": return Color("a5d66a")
		"rock": return Color("9a9a9a")
		"clay": return Color("b5651d")
		"copper": return Color("e08a3c")
		"iron": return Color("b9644a")
	return Color("333333")


func can_place(tile: Vector2i) -> bool:
	if tile_at(tile) == WATER or occupied.has(tile):
		return false
	return player_pos.distance_to(tile_center(tile)) <= TS * 10.0


func place(id: String, tile: Vector2i) -> bool:
	if not can_place(tile) or not gs.build(id, tile):
		return false
	occupied[tile] = true
	return true


# ---------------- terrain ----------------

func _draw() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	for y in H:
		for x in W:
			var t := tile_at(Vector2i(x, y))
			var c: Color = BASE_COLORS[t]
			var n := detail_noise.get_noise_2d(x * 0.9, y * 0.9) * 0.07
			c = c.lightened(n) if n > 0.0 else c.darkened(-n)
			draw_rect(Rect2(x * TS, y * TS, TS, TS), c)
	for y in H:
		for x in W:
			var t := tile_at(Vector2i(x, y))
			var o := Vector2(x * TS, y * TS)
			match t:
				GRASS, FOREST:
					var dark := Color("2f6b2a") if t == FOREST else Color("4e9040")
					var light := Color("7ec462") if t == GRASS else Color("5ea34a")
					for i in 7:
						var p := o + Vector2(rng.randf() * TS, rng.randf() * TS)
						draw_line(p, p + Vector2(rng.randf_range(-2, 2), -rng.randf_range(3, 6)), dark if i % 2 == 0 else light, 1.5)
					if t == GRASS and rng.randf() < 0.05:
						draw_circle(o + Vector2(rng.randf() * TS, rng.randf() * TS), 1.6, Color(["#ffffff", "#ffd54f", "#f48fb1"][rng.randi() % 3]))
				SAND:
					for i in 6:
						draw_circle(o + Vector2(rng.randf() * TS, rng.randf() * TS), 1.0, Color("c8b77a"))
				ROCK:
					for i in 2:
						var p := o + Vector2(rng.randf() * TS, rng.randf() * TS)
						draw_line(p, p + Vector2(rng.randf_range(-7, 7), rng.randf_range(-3, 3)), Color("77746d"), 1.5)
					draw_circle(o + Vector2(rng.randf() * TS, rng.randf() * TS), 2.0, Color("b0ada5"))
				WATER:
					for i in 2:
						var p := o + Vector2(rng.randf() * TS, rng.randf() * TS)
						draw_line(p, p + Vector2(6, 0), Color(1, 1, 1, 0.16), 1.5)
	# shorelines
	var dirs := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	for y in H:
		for x in W:
			var t := tile_at(Vector2i(x, y))
			var o := Vector2(x * TS, y * TS)
			for i in 4:
				var nt := tile_at(Vector2i(x, y) + dirs[i])
				if t == WATER and nt != WATER:
					_edge(o, i, 3.0, Color(1, 1, 1, 0.55))
					_edge(o, i, 8.0, Color(0.6, 0.85, 1, 0.22))
				elif t != WATER and nt == WATER:
					_edge(o, i, 5.0, Color(0.55, 0.45, 0.25, 0.28))


func _edge(o: Vector2, side: int, w: float, c: Color) -> void:
	var r := Rect2()
	match side:
		0: r = Rect2(o.x, o.y, TS, w)
		2: r = Rect2(o.x, o.y + TS - w, TS, w)
		1: r = Rect2(o.x + TS - w, o.y, w, TS)
		3: r = Rect2(o.x, o.y, w, TS)
	draw_rect(r, c)

# ---------------- entities ----------------

func _shadow(p: Vector2, rx: float, ry: float) -> void:
	layer.draw_set_transform(p, 0.0, Vector2(1.0, ry / rx))
	layer.draw_circle(Vector2.ZERO, rx, Color(0, 0, 0, 0.25))
	layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_entities() -> void:
	var items := []
	var view := 520.0
	for n in nodes:
		if n["respawn"] > 0.0:
			continue
		var p := tile_center(n["tile"])
		if absf(p.x - player_pos.x) < view * 1.8 and absf(p.y - player_pos.y) < view:
			items.append([p.y, 0, n])
	for b in gs.buildings:
		items.append([tile_center(b["tile"]).y, 1, b])
	items.append([player_pos.y + 4.0, 2, null])
	items.sort_custom(func(a, b): return a[0] < b[0])
	for it in items:
		match it[1]:
			0: _draw_node(it[2])
			1: _draw_building(it[2])
			2: _draw_player()
	if near_node != null:
		var nd: Dictionary = Data.NODES[near_node["type"]]
		var p := tile_center(near_node["tile"])
		var pulse := 18.0 + sin(time * 6.0) * 1.5
		layer.draw_arc(p, pulse, 0, TAU, 28, Color(1, 1, 1, 0.9), 2.0)
		var ok: bool = gs.tool_tier >= int(nd["tier"])
		var txt: String = "[E] %s" % nd["name"] if ok else "%s (needs %s)" % [nd["name"], Data.TOOL_NAMES[nd["tier"]]]
		layer.draw_string_outline(font, p + Vector2(-70, -30), txt, HORIZONTAL_ALIGNMENT_CENTER, 140, 13, 4, Color(0, 0, 0, 0.8))
		layer.draw_string(font, p + Vector2(-70, -30), txt, HORIZONTAL_ALIGNMENT_CENTER, 140, 13, Color.WHITE if ok else Color("ff8a80"))
	if placing != "":
		var good := can_place(hover_tile) and gs.can_afford(gs.building_cost(placing))
		var c := Color(0.2, 1, 0.3, 0.45) if good else Color(1, 0.2, 0.2, 0.45)
		layer.draw_rect(Rect2(hover_tile.x * TS, hover_tile.y * TS, TS, TS), c)
		layer.draw_rect(Rect2(hover_tile.x * TS, hover_tile.y * TS, TS, TS), Color(1, 1, 1, 0.8), false, 2.0)
		layer.draw_arc(player_pos, TS * 10.0, 0, TAU, 64, Color(1, 1, 1, 0.18), 2.0)
	for p in particles:
		var a := 1.0 - float(p["t"]) / 0.5
		var c: Color = p["color"]
		layer.draw_rect(Rect2(p["pos"] - Vector2(2, 2), Vector2(4, 4)), Color(c.r, c.g, c.b, a))
	for p in popups:
		var k: float = p["t"] / 1.1
		var pos: Vector2 = p["pos"] + Vector2(-50, -34 - k * 28.0)
		var col: Color = p["color"]
		col.a = 1.0 - k * k
		layer.draw_string_outline(font, pos, p["text"], HORIZONTAL_ALIGNMENT_CENTER, 100, 15, 5, Color(0, 0, 0, col.a))
		layer.draw_string(font, pos, p["text"], HORIZONTAL_ALIGNMENT_CENTER, 100, 15, col)


func _draw_node(n: Dictionary) -> void:
	var p := tile_center(n["tile"])
	var s := float(n["shake"])
	p.x += sin(time * 70.0) * 2.5 * s
	var v := float(n["var"])
	match n["type"]:
		"tree":
			var sc := 0.85 + v * 0.35
			_shadow(p + Vector2(2, 11), 13.0 * sc, 5.0 * sc)
			layer.draw_rect(Rect2(p.x - 3, p.y - 2, 6, 14), Color("6b4423"))
			layer.draw_circle(p + Vector2(0, -6) * sc, 13.0 * sc, Color("1f5e22"))
			layer.draw_circle(p + Vector2(-3, -9) * sc, 10.0 * sc, Color("2f7d32"))
			layer.draw_circle(p + Vector2(-5, -12) * sc, 5.0 * sc, Color("4caf50"))
		"bush":
			_shadow(p + Vector2(0, 8), 11.0, 4.0)
			layer.draw_circle(p + Vector2(-5, 1), 7, Color("2e7d32"))
			layer.draw_circle(p + Vector2(5, 1), 7, Color("2e7d32"))
			layer.draw_circle(p + Vector2(0, -3), 8, Color("3a9d45"))
			for o in [Vector2(-4, -2), Vector2(4, 1), Vector2(0, -6), Vector2(-7, 3)]:
				layer.draw_circle(p + o, 2.2, Color("e53935"))
				layer.draw_circle(p + o + Vector2(-0.6, -0.6), 0.8, Color("ff8a80"))
		"grass":
			for i in 6:
				var bx := p.x - 10 + i * 4
				layer.draw_line(Vector2(bx, p.y + 7), Vector2(bx + sin(time * 2 + i) * 2 + (i - 3) * 1.5, p.y - 8 - (i % 2) * 3), Color("a5d66a") if i % 2 == 0 else Color("7cb342"), 2.0)
			layer.draw_circle(p + Vector2(0, -6), 2.5, Color("fff176"))
		"clay":
			_shadow(p + Vector2(0, 3), 11.0, 7.0)
			layer.draw_set_transform(p, 0.0, Vector2(1.0, 0.65))
			layer.draw_circle(Vector2.ZERO, 11, Color("9c5a1c"))
			layer.draw_circle(Vector2(-2, -2), 8, Color("c27a35"))
			layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_:
			_draw_rock(p, n["type"], v)


func _draw_rock(p: Vector2, kind: String, v: float) -> void:
	_shadow(p + Vector2(0, 9), 12.0, 4.5)
	var base := Color("747474")
	var hi := Color("a3a3a3")
	var fleck := Color.WHITE
	match kind:
		"copper":
			base = Color("5f5a55")
			fleck = Color("e8903f")
		"iron":
			base = Color("4f4a47")
			fleck = Color("c7664a")
		"coal":
			base = Color("2b2b2e")
			hi = Color("55555c")
			fleck = Color("111114")
	var pts := PackedVector2Array([
		p + Vector2(-11, 8), p + Vector2(-12, -2), p + Vector2(-5, -10), p + Vector2(5, -9),
		p + Vector2(12, -1), p + Vector2(10, 8)])
	layer.draw_colored_polygon(pts, base)
	layer.draw_colored_polygon(PackedVector2Array([p + Vector2(-12, -2), p + Vector2(-5, -10), p + Vector2(5, -9), p + Vector2(-1, -2)]), hi)
	if kind != "rock":
		for o in [Vector2(-5, 2), Vector2(4, 3), Vector2(0, -4), Vector2(7, -3)]:
			layer.draw_circle(p + o, 2.4 + v, fleck)
			layer.draw_circle(p + o + Vector2(-0.7, -0.7), 0.9, fleck.lightened(0.5))


func _draw_building(b: Dictionary) -> void:
	var d: Dictionary = Data.BUILDINGS[b["id"]]
	var p := tile_center(b["tile"])
	var c: Color = d["color"]
	_shadow(p + Vector2(0, 14), 19.0, 5.0)
	layer.draw_rect(Rect2(p.x - 14, p.y - 6, 28, 20), c)
	layer.draw_rect(Rect2(p.x - 14, p.y + 8, 28, 6), c.darkened(0.25))
	layer.draw_colored_polygon(PackedVector2Array([p + Vector2(-18, -5), p + Vector2(18, -5), p + Vector2(0, -22)]), c.darkened(0.35))
	layer.draw_colored_polygon(PackedVector2Array([p + Vector2(-18, -5), p + Vector2(0, -22), p + Vector2(0, -5)]), c.darkened(0.2))
	layer.draw_rect(Rect2(p.x - 14, p.y - 6, 28, 20), Color(0, 0, 0, 0.7), false, 1.5)
	layer.draw_rect(Rect2(p.x - 3, p.y + 3, 6, 11), Color(0.15, 0.1, 0.05))
	layer.draw_string_outline(font, p + Vector2(-16, -1), d["letter"], HORIZONTAL_ALIGNMENT_CENTER, 32, 12, 4, Color(0, 0, 0, 0.8))
	layer.draw_string(font, p + Vector2(-16, -1), d["letter"], HORIZONTAL_ALIGNMENT_CENTER, 32, 12, Color.WHITE)
	if int(d["jobs"]) > 0:
		var staffed := float(b["workers"]) > 0.0
		layer.draw_circle(p + Vector2(14, -14), 5, Color(0, 0, 0, 0.6))
		layer.draw_circle(p + Vector2(14, -14), 3.5, Color("66bb6a") if staffed else Color("ef5350"))
		if staffed:
			layer.draw_circle(p + Vector2(14 + sin(time * 3) * 0.1, -24 - fmod(time * 10.0, 8.0)), 1.5, Color(1, 1, 1, 0.4))


func _draw_player() -> void:
	var p := player_pos
	var bob := absf(sin(walk_t)) * 2.5 if moving else sin(time * 2.0) * 0.5
	var leg := sin(walk_t) * 4.0 if moving else 0.0
	_shadow(p + Vector2(0, 11), 9.0, 3.5)
	layer.draw_line(p + Vector2(-3, 6), p + Vector2(-3 + leg, 12), Color("37474f"), 3.0)
	layer.draw_line(p + Vector2(3, 6), p + Vector2(3 - leg, 12), Color("37474f"), 3.0)
	var q := p + Vector2(0, -bob)
	layer.draw_rect(Rect2(q.x - 6, q.y - 5, 12, 12), Color("e8e8e8"))
	layer.draw_rect(Rect2(q.x - 6, q.y + 3, 12, 4), Color("8d6e63"))
	layer.draw_circle(q + Vector2(0, -10), 7, Color("f6cfa0"))
	var hair := Color("b6e08a")
	layer.draw_colored_polygon(PackedVector2Array([
		q + Vector2(-8, -9), q + Vector2(-9, -19), q + Vector2(-4, -15), q + Vector2(-2, -23),
		q + Vector2(2, -16), q + Vector2(6, -22), q + Vector2(8, -13), q + Vector2(8, -9),
		q + Vector2(0, -12)]), hair)
	layer.draw_circle(q + Vector2(2.5 * player_dir, -9), 1.2, Color("222222"))
	layer.draw_circle(q + Vector2(-1.5 * player_dir, -9), 1.2, Color("222222"))
