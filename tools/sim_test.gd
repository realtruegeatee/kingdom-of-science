extends SceneTree

# Headless smoke test: godot --headless --path . -s tools/sim_test.gd


func _init() -> void:
	var gs := GameState.new()
	var ok := true
	# every tech should become reachable by walking the tree
	var guard := 0
	while guard < 100:
		guard += 1
		var progressed := false
		for id in Data.TECHS:
			if gs.tech_available(id):
				for k in Data.ITEMS:
					gs.inv[k] = 1000.0
				gs.research(id)
				progressed = true
		if not progressed:
			break
	if gs.techs.size() != Data.TECHS.size():
		print("FAIL: tech tree not fully reachable")
		ok = false
	# build every building, run a simulated hour
	for id in Data.BUILDINGS:
		for i in 2:
			gs.build(id, Vector2i(i, 0))
	gs.pop = 20.0
	gs.policies["free_market"] = true
	for i in 120:
		for k in Data.ITEMS:
			if k != "science":
				gs.inv[k] = maxf(gs.inv[k], 50.0)
		gs.tick(10.0)
	print("day=", gs.day, " pop=", int(gs.pop), " stability=", int(gs.stability()), " sci=", int(gs.inv["science"]))
	if gs.day < 40:
		print("FAIL: days not advancing")
		ok = false
	if not gs.craft("moon_rocket") and gs.can_afford(Data.RECIPES["moon_rocket"]["cost"]):
		ok = false
	print("RESULT: ", "OK" if ok else "FAILED")
	quit(0 if ok else 1)
