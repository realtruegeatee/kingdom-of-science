extends SceneTree

# Progression bot: godot --headless --path . -s tools/bot_test.gd
# Plays greedily (manual gathering approximated) and reports how long the final goal takes.

const HOUSING := ["shelter", "house", "apartment", "arcology"]
const PLAN := [["farm", 3], ["lumber_camp", 1], ["quarry", 1], ["clay_pit", 1], ["kiln", 1], ["library", 2], ["mine_copper", 1], ["smelter", 1],
	["mine_iron", 1], ["coal_mine", 2], ["forge", 1], ["market", 1], ["academy", 1], ["factory", 1], ["power_plant", 2], ["chip_fab", 1],
	["chip_fab", 3], ["chem_lab", 1], ["solar_farm", 1], ["pasture", 1], ["bank", 1], ["university", 1],
	["fusion_reactor", 1]]


func _init() -> void:
	var gs := GameState.new()
	var t := 0.0
	var spent := {}
	var last_log := -1
	while t < 14400.0 and not gs.won:
		t += GameState.CYCLE
		gs.inv["wood"] += 2.0
		gs.inv["stone"] += 1.5
		gs.inv["fiber"] += 1.5
		if t < 3000.0:
			gs.inv["food"] += 0.8
		if gs.tool_tier >= 1:
			gs.inv["clay"] += 0.5
			gs.inv["copper"] += 0.4
		if gs.tool_tier >= 2 and t < 5000.0:
			gs.inv["iron_ore"] += 0.4
			gs.inv["coal"] += 0.4
		if t < 6000.0:
			gs.inv["science"] += 0.5
		gs.tick(GameState.CYCLE)
		gs.paused = false
		# craft
		for r in Data.RECIPES:
			gs.craft(r)
		# research cheapest available
		var best := ""
		var best_s := 1e9
		for id in Data.TECHS:
			if gs.tech_available(id) and gs.can_afford(gs.tech_cost(id)) and Data.TECHS[id]["sci"] < best_s:
				best = id
				best_s = Data.TECHS[id]["sci"]
		if best != "":
			gs.research(best)
		var reserve := {}
		for id in Data.TECHS:
			if gs.tech_available(id):
				for k in gs.tech_cost(id):
					reserve[k] = maxf(float(reserve.get(k, 0.0)), float(gs.tech_cost(id)[k]))
		if gs.count_of("farm") < int(ceil(gs.pop * 0.3 / 2.0 * 1.4)) + 3 and gs.inv["food"] < gs.pop * 3.0 + 10.0:
			gs.build("farm", Vector2i(gs.buildings.size(), 0))
		# housing first when full
		if gs.pop >= gs.capacity() - 1.0:
			for h in HOUSING:
				if gs.has_tech(Data.BUILDINGS[h]["tech"]) and gs.build(h, Vector2i(gs.buildings.size(), 0)):
					break
		# build by priority; raise targets once everything is met
		var built := false
		for shortage in [["coal", "coal_mine"], ["iron_ore", "mine_iron"], ["iron", "forge"], ["wood", "lumber_camp"], ["circuit", "chip_fab"], ["copper", "mine_copper"]]:
			var sid: String = shortage[1]
			if float(gs.inv[shortage[0]]) < 40.0 and gs.has_tech(Data.BUILDINGS[sid]["tech"]) and gs.count_of(sid) < 5 \
					and gs.can_afford(gs.building_cost(sid)) and gs.count_of(sid) > 0 and gs.cycle_t < 0.5:
				gs.build(sid, Vector2i(gs.buildings.size(), 0))
				built = true
				break
		for mult in [1, 2, 3, 4]:
			for entry in PLAN:
				var id: String = entry[0]
				if not gs.has_tech(Data.BUILDINGS[id]["tech"]):
					continue
				if gs.count_of(id) < int(entry[1]) * mult:
					if gs.can_afford(gs.building_cost(id)) and _spare(gs, gs.building_cost(id), reserve):
						gs.build(id, Vector2i(gs.buildings.size(), 0))
						built = true
					break
			if built:
				break
		var d := int(t / 900.0)
		if d != last_log:
			last_log = d
			print("t=%dmin day=%d era=%d techs=%d/%d pop=%d/%d bld=%d sci=%d steel=%d circuit=%d power=%d coin=%d food=%d" % [
				int(t / 60.0), gs.day, gs.era(), gs.techs.size(), Data.TECHS.size(), int(gs.pop), gs.capacity(),
				gs.buildings.size(), int(gs.inv["science"]), int(gs.inv["steel"]), int(gs.inv["circuit"]),
				int(gs.inv["power"]), int(gs.inv["coin"]), int(gs.inv["food"])])
	for id in Data.TECHS:
		if gs.tech_available(id):
			print("AVAIL ", id, " cost=", gs.tech_cost(id))
	print("JOBS ", gs.jobs_filled, "/", gs.jobs_total, " unrest=", gs.unrest_days, " stab=", gs.stability(), " mod=", gs.prod_mod())
	var counts := {}
	for b in gs.buildings:
		counts[b["id"]] = int(counts.get(b["id"], 0)) + 1
	print("COUNTS ", counts)
	var staffed := {}
	for b in gs.buildings:
		staffed[b["id"]] = float(staffed.get(b["id"], 0.0)) + float(b["workers"])
	print("STAFF ", staffed)
	print("INV ", gs.inv)
	print("CRAFTED ", gs.crafted.keys(), " tier=", gs.tool_tier)
	print("RESULT: ", "WON at %d min (day %d)" % [int(t / 60.0), gs.day] if gs.won else "NOT WON after %d min" % int(t / 60.0))
	quit(0)


func _spare(gs: GameState, cost: Dictionary, reserve: Dictionary) -> bool:
	for k in cost:
		if k != "science" and reserve.has(k) and float(gs.inv[k]) - float(cost[k]) < float(reserve[k]):
			return false
	return true
