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

var gs: GameState
var terrain := PackedInt32Array()
var nodes := []
var occupied := {}
var player_pos := Vector2.ZERO
var gather_cd := 0.0
var placing := ""
var hover_tile := Vector2i.ZERO
var layer: Node2D
var near_node = null
var font: Font = ThemeDB.fallback_font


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
	# guarantee nearby ores and clay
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
	nodes.append({"type": kind, "tile": tile, "hits": Data.NODES[kind]["hits"], "respawn": 0.0, "var": rng.randf()})


func update(delta: float, dir: Vector2, sprint: bool) -> void:
	gather_cd = maxf(0.0, gather_cd - delta)
	for n in nodes:
		if n["respawn"] > 0.0:
			n["respawn"] = float(n["respawn"]) - delta
			if n["respawn"] <= 0.0:
				n["hits"] = Data.NODES[n["type"]]["hits"]
	if dir != Vector2.ZERO:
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
	layer.queue_redraw()


func try_gather() -> void:
	if gather_cd > 0.0 or near_node == null:
		return
	var d: Dictionary = Data.NODES[near_node["type"]]
	if gs.tool_tier < int(d["tier"]):
		gather_cd = 1.0
		gs.say("%s needs %s." % [d["name"], Data.TOOL_NAMES[d["tier"]]])
		return
	gather_cd = 0.4
	var amt := int(d["base"]) + gs.tool_tier
	gs.add(d["item"], amt)
	near_node["hits"] = int(near_node["hits"]) - 1
	if near_node["hits"] <= 0:
		near_node["respawn"] = d["respawn"]


func can_place(tile: Vector2i) -> bool:
	if tile_at(tile) == WATER or occupied.has(tile):
		return false
	return player_pos.distance_to(tile_center(tile)) <= TS * 10.0


func place(id: String, tile: Vector2i) -> bool:
	if not can_place(tile) or not gs.build(id, tile):
		return false
	occupied[tile] = true
	return true


func _draw() -> void:
	var colors := [Color("2f6fb5"), Color("d9c88a"), Color("5fa04a"), Color("3d7a35"), Color("8a8a84")]
	for y in H:
		for x in W:
			var t: int = terrain[y * W + x]
			var c: Color = colors[t]
			var shade := ((x * 7 + y * 13) % 5) * 0.012
			draw_rect(Rect2(x * TS, y * TS, TS, TS), c.darkened(shade))


func _draw_entities() -> void:
	for n in nodes:
		if n["respawn"] > 0.0:
			continue
		var p := tile_center(n["tile"])
		match n["type"]:
			"tree":
				layer.draw_rect(Rect2(p.x - 3, p.y - 2, 6, 14), Color("5b3a1a"))
				layer.draw_circle(p + Vector2(0, -6), 12, Color("1f5e22"))
			"bush":
				layer.draw_circle(p, 9, Color("2e8b3d"))
				layer.draw_circle(p + Vector2(-3, -2), 2, Color("d63031"))
				layer.draw_circle(p + Vector2(4, 2), 2, Color("d63031"))
			"grass":
				for i in 4:
					layer.draw_line(p + Vector2(i * 4 - 6, 6), p + Vector2(i * 4 - 8, -6), Color("9bd36a"), 2)
			"rock":
				layer.draw_circle(p, 9, Color("6d6d6d"))
				layer.draw_circle(p + Vector2(-3, -3), 4, Color("9a9a9a"))
			"clay":
				layer.draw_circle(p, 10, Color("b5651d"))
			"copper":
				layer.draw_circle(p, 10, Color("555555"))
				layer.draw_circle(p + Vector2(-3, 0), 4, Color("e08a3c"))
				layer.draw_circle(p + Vector2(4, -3), 3, Color("e08a3c"))
			"iron":
				layer.draw_circle(p, 10, Color("444444"))
				layer.draw_circle(p + Vector2(-3, 0), 4, Color("a4543a"))
				layer.draw_circle(p + Vector2(4, 3), 3, Color("a4543a"))
			"coal":
				layer.draw_circle(p, 10, Color("1a1a1a"))
				layer.draw_circle(p + Vector2(-3, -2), 3, Color("444444"))
	for b in gs.buildings:
		var d: Dictionary = Data.BUILDINGS[b["id"]]
		var p := tile_center(b["tile"])
		layer.draw_rect(Rect2(p.x - 14, p.y - 14, 28, 28), d["color"])
		layer.draw_rect(Rect2(p.x - 14, p.y - 14, 28, 28), Color.BLACK, false, 2.0)
		layer.draw_string(font, p + Vector2(-12, 5), d["letter"], HORIZONTAL_ALIGNMENT_CENTER, 24, 14, Color.WHITE)
		if int(d["jobs"]) > 0 and float(b["workers"]) <= 0.0:
			layer.draw_circle(p + Vector2(12, -12), 5, Color("e74c3c"))
	if near_node != null:
		var nd: Dictionary = Data.NODES[near_node["type"]]
		var p := tile_center(near_node["tile"])
		layer.draw_arc(p, 18, 0, TAU, 24, Color.WHITE, 2.0)
		var ok: bool = gs.tool_tier >= int(nd["tier"])
		var txt: String = "[E] %s" % nd["name"] if ok else "%s (needs %s)" % [nd["name"], Data.TOOL_NAMES[nd["tier"]]]
		layer.draw_string(font, p + Vector2(-60, -24), txt, HORIZONTAL_ALIGNMENT_CENTER, 120, 13, Color.WHITE if ok else Color("ff8a80"))
	if placing != "":
		var good := can_place(hover_tile) and gs.can_afford(gs.building_cost(placing))
		var c := Color(0.2, 1, 0.3, 0.5) if good else Color(1, 0.2, 0.2, 0.5)
		layer.draw_rect(Rect2(hover_tile.x * TS, hover_tile.y * TS, TS, TS), c)
	layer.draw_circle(player_pos + Vector2(0, 2), 9, Color("2c3e50"))
	layer.draw_circle(player_pos + Vector2(0, -8), 7, Color("f1c27d"))
	layer.draw_rect(Rect2(player_pos.x - 7, player_pos.y - 15, 14, 4), Color("e8e8e8"))
