class_name GameState
extends RefCounted

signal log_added(msg: String)
signal event_requested(event: Dictionary)
signal victory
signal tech_done

const CYCLE := 3.0
const DAY_LEN := 30.0

var inv := {}
var techs := {}
var crafted := {}
var buildings := []
var pop := 0.0
var tool_tier := 0
var day := 1
var day_t := 8.0
var cycle_t := 0.0
var hunger := 100.0
var health := 100.0
var unrest_days := 0
var tax := 0.1
var policies := {}
var approval := {"farmers": 60.0, "workers": 60.0, "scholars": 60.0, "merchants": 60.0}
var event_cd := 6
var jobs_filled := 0
var jobs_total := 0
var think_cd := 0.0
var paused := false
var won := false


func _init() -> void:
	for k in Data.ITEMS:
		inv[k] = 0.0


func say(msg: String) -> void:
	log_added.emit(msg)


func to_dict() -> Dictionary:
	var bl := []
	for b in buildings:
		bl.append({"id": b["id"], "x": b["tile"].x, "y": b["tile"].y, "off": b.get("off", false)})
	return {"inv": inv, "techs": techs.keys(), "crafted": crafted.keys(), "buildings": bl, "pop": pop,
		"tool_tier": tool_tier, "day": day, "day_t": day_t, "hunger": hunger, "health": health,
		"unrest_days": unrest_days, "tax": tax, "policies": policies, "approval": approval,
		"event_cd": event_cd, "won": won}


func from_dict(d: Dictionary) -> void:
	for k in d.get("inv", {}):
		if inv.has(k):
			inv[k] = float(d["inv"][k])
	techs.clear()
	for t in d.get("techs", []):
		if Data.TECHS.has(t):
			techs[t] = true
	crafted.clear()
	for c in d.get("crafted", []):
		crafted[c] = true
	buildings.clear()
	for b in d.get("buildings", []):
		if Data.BUILDINGS.has(b["id"]):
			buildings.append({"id": b["id"], "tile": Vector2i(int(b["x"]), int(b["y"])), "workers": 0.0, "off": bool(b.get("off", false))})
	pop = float(d.get("pop", 0.0))
	tool_tier = int(d.get("tool_tier", 0))
	day = int(d.get("day", 1))
	day_t = float(d.get("day_t", 8.0))
	hunger = float(d.get("hunger", 100.0))
	health = float(d.get("health", 100.0))
	unrest_days = int(d.get("unrest_days", 0))
	tax = float(d.get("tax", 0.1))
	policies = d.get("policies", {}).duplicate()
	for f in approval:
		approval[f] = float(d.get("approval", {}).get(f, 60.0))
	event_cd = int(d.get("event_cd", 6))
	won = bool(d.get("won", false))


func has_tech(id: String) -> bool:
	return id == "" or techs.has(id)


func era() -> int:
	var e := 0
	for t in techs:
		e = maxi(e, int(Data.TECHS[t]["era"]))
	return e


func civics() -> bool:
	return techs.has("civics")


func add(item: String, n: float) -> void:
	inv[item] = maxf(0.0, float(inv[item]) + n)


func can_afford(cost: Dictionary) -> bool:
	for k in cost:
		if float(inv[k]) < float(cost[k]) - 0.001:
			return false
	return true


func pay(cost: Dictionary) -> void:
	for k in cost:
		inv[k] = float(inv[k]) - float(cost[k])


func count_of(id: String) -> int:
	var n := 0
	for b in buildings:
		if b["id"] == id:
			n += 1
	return n


func building_cost(id: String) -> Dictionary:
	var base: Dictionary = Data.BUILDINGS[id]["cost"]
	var scale := pow(1.12, count_of(id))
	var out := {}
	for k in base:
		out[k] = ceili(float(base[k]) * scale)
	return out


func capacity() -> int:
	var c := 0
	for b in buildings:
		c += int(Data.BUILDINGS[b["id"]]["cap"])
	return c


func tech_available(id: String) -> bool:
	if techs.has(id):
		return false
	for r in Data.TECHS[id]["req"]:
		if not techs.has(r):
			return false
	return true


func tech_cost(id: String) -> Dictionary:
	var c: Dictionary = Data.TECHS[id]["cost"].duplicate()
	c["science"] = Data.TECHS[id]["sci"]
	return c


func research(id: String) -> bool:
	if not tech_available(id) or not can_afford(tech_cost(id)):
		return false
	pay(tech_cost(id))
	var old_era := era()
	techs[id] = true
	tech_done.emit()
	say("Researched %s!" % Data.TECHS[id]["name"])
	if era() > old_era:
		say("A new age dawns: %s." % Data.ERAS[era()])
	if id == "civics":
		say("Civics unlocked: manage factions, taxes and policies in the Govern tab.")
	return true


func recipe_done(id: String) -> bool:
	return crafted.has(id)


func craft(id: String) -> bool:
	var r: Dictionary = Data.RECIPES[id]
	if crafted.has(id) or not has_tech(r["tech"]) or not can_afford(r["cost"]):
		return false
	pay(r["cost"])
	crafted[id] = true
	if r.get("project", false):
		won = true
		victory.emit()
	else:
		tool_tier = maxi(tool_tier, int(r["tier"]))
		say("Crafted %s." % r["name"])
		if id == "moon_rocket":
			add("science", 100.0)
			say("The lander touches down on the Moon. Humanity looks further.")
	return true


func build(id: String, tile: Vector2i) -> bool:
	var cost := building_cost(id)
	if not can_afford(cost):
		return false
	pay(cost)
	buildings.append({"id": id, "tile": tile, "workers": 0.0, "off": false})
	return true


func building_at(tile: Vector2i) -> int:
	for i in buildings.size():
		if absi(buildings[i]["tile"].x - tile.x) <= 1 and buildings[i]["tile"].y == tile.y:
			return i
	return -1


func demolish(i: int) -> void:
	var b: Dictionary = buildings[i]
	var cost: Dictionary = Data.BUILDINGS[b["id"]]["cost"]
	for k in cost:
		add(k, floorf(float(cost[k]) * 0.5))
	say("Demolished %s (50%% of the materials recovered)." % Data.BUILDINGS[b["id"]]["name"])
	buildings.remove_at(i)
	pop = minf(pop, float(capacity()))


func status_of(b: Dictionary) -> String:
	var d: Dictionary = Data.BUILDINGS[b["id"]]
	if b.get("off", false):
		return "Switched off"
	if int(d["jobs"]) == 0:
		return "Housing" if int(d["cap"]) > 0 else "Idle"
	if float(b["workers"]) <= 0.0:
		return "No workers"
	var eff := float(b["workers"]) / float(d["jobs"])
	for k in d["ins"]:
		if float(inv[k]) < float(d["ins"][k]) * eff - 0.001:
			return "Missing " + str(Data.ITEMS[k])
	return "Working %d/%d" % [int(b["workers"]), int(d["jobs"])]


func stability() -> float:
	var s := 0.0
	for f in approval:
		s += approval[f]
	return s / approval.size()


func prod_mod() -> float:
	if unrest_days > 0:
		return 0.5
	if civics():
		var st := stability()
		if st < 45.0:
			return 0.85
		if st >= 75.0:
			return 1.1
	return 1.0


func item_mult(item: String) -> float:
	if item == "food" and policies.get("agri_subsidy", false):
		return 1.3
	if item == "science" and policies.get("research_grants", false):
		return 1.5
	if item == "coin" and policies.get("free_market", false):
		return 1.3
	return 1.0


func set_policy(id: String, on: bool) -> void:
	policies[id] = on


func upkeep_per_day() -> float:
	var u := 0.0
	for p in policies:
		if policies[p]:
			u += float(Data.POLICIES[p]["upkeep"]) + float(Data.POLICIES[p]["per_pop"]) * pop
	return u


func tax_income_per_day() -> float:
	return pop * tax * 2.0 if civics() else 0.0


func tick(delta: float) -> void:
	if paused:
		return
	think_cd = maxf(0.0, think_cd - delta)
	_survival(delta)
	cycle_t += delta
	while cycle_t >= CYCLE:
		cycle_t -= CYCLE
		_cycle()
	day_t += delta
	while day_t >= DAY_LEN:
		day_t -= DAY_LEN
		_day()


func think() -> bool:
	if think_cd > 0.0:
		return false
	think_cd = 1.5
	add("science", 1.0)
	return true


func _survival(delta: float) -> void:
	hunger -= 0.5 * delta
	if hunger < 50.0 and float(inv["food"]) >= 1.0:
		inv["food"] = float(inv["food"]) - 1.0
		hunger = minf(100.0, hunger + 25.0)
	if hunger <= 0.0:
		hunger = 0.0
		health -= 2.0 * delta
	elif hunger > 60.0:
		health = minf(100.0, health + 1.5 * delta)
	if health <= 0.0:
		_petrify()


func _petrify() -> void:
	health = 60.0
	hunger = 60.0
	for k in inv:
		if k != "science":
			inv[k] = float(inv[k]) * 0.75
	say("You collapsed from hunger and were nursed back by your people. Lost 25% of your stock.")


func _assign_jobs() -> void:
	var avail := floorf(pop)
	jobs_total = 0
	jobs_filled = 0
	# food producers are staffed first so a starving town can always recover
	for pass_food in [true, false]:
		for b in buildings:
			var is_food := float(Data.BUILDINGS[b["id"]]["outs"].get("food", 0.0)) > 0.0
			if is_food != pass_food:
				continue
			var jobs := 0 if b.get("off", false) else int(Data.BUILDINGS[b["id"]]["jobs"])
			jobs_total += jobs
			var w := minf(float(jobs), avail)
			b["workers"] = w
			avail -= w
			jobs_filled += int(w)


func _cycle() -> void:
	_assign_jobs()
	var mod := prod_mod()
	for b in buildings:
		var d: Dictionary = Data.BUILDINGS[b["id"]]
		if int(d["jobs"]) == 0 or float(b["workers"]) <= 0.0 or b.get("off", false):
			continue
		var eff := float(b["workers"]) / float(d["jobs"])
		var ok := true
		for k in d["ins"]:
			if float(inv[k]) < float(d["ins"][k]) * eff - 0.001:
				ok = false
		if not ok:
			continue
		for k in d["ins"]:
			inv[k] = float(inv[k]) - float(d["ins"][k]) * eff
		for k in d["outs"]:
			inv[k] = float(inv[k]) + float(d["outs"][k]) * eff * mod * item_mult(k)
	# population
	var eat := pop * 0.3
	if float(inv["food"]) >= eat:
		inv["food"] = float(inv["food"]) - eat
		if pop < capacity() and float(inv["food"]) > pop * 3.0 + 2.0:
			pop += 0.25
			if floorf(pop) > floorf(pop - 0.25):
				say("A new villager joins your settlement.")
	else:
		inv["food"] = 0.0
		if pop >= 1.0:
			pop = maxf(0.0, pop - 0.5)
			say("Starvation! Villagers are leaving.")
	pop = minf(pop, float(capacity()))


func _day() -> void:
	day += 1
	if unrest_days > 0:
		unrest_days -= 1
		if unrest_days == 0:
			say("Order is restored.")
	if not civics():
		return
	var tgt := {}
	for f in approval:
		tgt[f] = 60.0
	for p in policies:
		if policies[p]:
			for f in Data.POLICIES[p]["eff"]:
				tgt[f] += float(Data.POLICIES[p]["eff"][f])
	var food_adj := 0.0
	if float(inv["food"]) < 1.0:
		food_adj = -18.0
	elif float(inv["food"]) > pop * 2.0:
		food_adj = 6.0
	for f in approval:
		var t := clampf(float(tgt[f]) - tax * 70.0 + food_adj, 0.0, 100.0)
		approval[f] = lerpf(float(approval[f]), t, 0.25)
	# taxes and upkeep
	add("coin", tax_income_per_day())
	var up := upkeep_per_day()
	if up > 0.0:
		if float(inv["coin"]) >= up:
			inv["coin"] = float(inv["coin"]) - up
		else:
			for p in policies:
				policies[p] = false
			say("Treasury empty: all policies were cancelled!")
	if day % 20 == 0:
		if stability() < 35.0:
			unrest_days = 8
			inv["coin"] = float(inv["coin"]) * 0.8
			say("Election chaos! A coup attempt shakes the nation (production halved, 20% of coin lost).")
		else:
			say("Election day: the government stays. Stability %d%%." % int(stability()))
	event_cd -= 1
	if event_cd <= 0 and not paused:
		event_cd = randi_range(8, 14)
		event_requested.emit(Data.EVENTS[randi() % Data.EVENTS.size()])


func apply_effects(eff: Dictionary) -> void:
	for k in eff:
		var v := float(eff[k])
		if k == "all":
			for f in approval:
				approval[f] = clampf(float(approval[f]) + v, 0.0, 100.0)
		elif approval.has(k):
			approval[k] = clampf(float(approval[k]) + v, 0.0, 100.0)
		elif inv.has(k):
			add(k, v)
