class_name Data
extends RefCounted

const ERAS := ["Stone Age", "Bronze Age", "Iron Age", "Industrial Age", "Modern Age", "Future Age"]

const ITEMS := {
	"food": "Food", "wood": "Wood", "stone": "Stone", "fiber": "Fiber", "clay": "Clay",
	"brick": "Brick", "copper": "Copper", "bronze": "Bronze", "iron_ore": "Iron Ore",
	"coal": "Coal", "iron": "Iron", "steel": "Steel", "coin": "Coin", "power": "Power",
	"circuit": "Circuit", "science": "Science",
}

# Harvestable map nodes. tier = minimum tool tier required.
const NODES := {
	"tree": {"name": "Tree", "item": "wood", "base": 2, "hits": 4, "tier": 0, "respawn": 90.0},
	"bush": {"name": "Berry bush", "item": "food", "base": 3, "hits": 2, "tier": 0, "respawn": 70.0},
	"grass": {"name": "Plant fibers", "item": "fiber", "base": 2, "hits": 2, "tier": 0, "respawn": 50.0},
	"rock": {"name": "Rocks", "item": "stone", "base": 2, "hits": 4, "tier": 0, "respawn": 90.0},
	"clay": {"name": "Clay deposit", "item": "clay", "base": 2, "hits": 4, "tier": 0, "respawn": 90.0},
	"copper": {"name": "Copper vein", "item": "copper", "base": 2, "hits": 4, "tier": 1, "respawn": 120.0},
	"iron": {"name": "Iron vein", "item": "iron_ore", "base": 2, "hits": 5, "tier": 2, "respawn": 120.0},
	"coal": {"name": "Coal seam", "item": "coal", "base": 2, "hits": 5, "tier": 2, "respawn": 120.0},
}

const TOOL_NAMES := ["bare hands", "stone tools", "bronze tools", "iron tools", "steel tools"]

# jobs = worker slots, cap = housing, ins/outs are per work cycle at full staffing.
const BUILDINGS := {
	"shelter": {"name": "Shelter", "letter": "S", "color": Color("8a6a3b"), "tech": "", "cost": {"wood": 6, "fiber": 3}, "jobs": 0, "cap": 2, "ins": {}, "outs": {}, "desc": "Crude hut. Houses 2 villagers."},
	"farm": {"name": "Farm", "letter": "F", "color": Color("b5a642"), "tech": "agriculture", "cost": {"wood": 5, "fiber": 4}, "jobs": 1, "cap": 0, "ins": {}, "outs": {"food": 2.0}, "desc": "Grows food."},
	"house": {"name": "House", "letter": "H", "color": Color("a0522d"), "tech": "village", "cost": {"wood": 10, "stone": 5}, "jobs": 0, "cap": 5, "ins": {}, "outs": {}, "desc": "Houses 5 villagers."},
	"lumber_camp": {"name": "Lumber camp", "letter": "L", "color": Color("5b3a1a"), "tech": "village", "cost": {"wood": 6, "stone": 4}, "jobs": 2, "cap": 0, "ins": {}, "outs": {"wood": 2.0}, "desc": "Produces wood."},
	"quarry": {"name": "Quarry", "letter": "Q", "color": Color("7d7d7d"), "tech": "village", "cost": {"wood": 8, "stone": 2}, "jobs": 2, "cap": 0, "ins": {}, "outs": {"stone": 2.0}, "desc": "Produces stone."},
	"clay_pit": {"name": "Clay pit", "letter": "C", "color": Color("b5651d"), "tech": "village", "cost": {"wood": 5, "stone": 3}, "jobs": 1, "cap": 0, "ins": {}, "outs": {"clay": 2.0}, "desc": "Produces clay."},
	"kiln": {"name": "Kiln", "letter": "K", "color": Color("c0562b"), "tech": "pottery", "cost": {"stone": 10, "wood": 5}, "jobs": 1, "cap": 0, "ins": {"clay": 2.0, "wood": 1.0}, "outs": {"brick": 1.0}, "desc": "Fires clay into bricks."},
	"library": {"name": "Library", "letter": "B", "color": Color("4b6cb7"), "tech": "writing", "cost": {"wood": 10, "brick": 5}, "jobs": 1, "cap": 0, "ins": {}, "outs": {"science": 1.0}, "desc": "Scholars generate science."},
	"mine_copper": {"name": "Copper mine", "letter": "Cu", "color": Color("c77b30"), "tech": "bronze_working", "cost": {"wood": 8, "stone": 8}, "jobs": 2, "cap": 0, "ins": {}, "outs": {"copper": 2.0}, "desc": "Produces copper."},
	"smelter": {"name": "Smelter", "letter": "Sm", "color": Color("d35400"), "tech": "bronze_working", "cost": {"brick": 8, "stone": 5}, "jobs": 1, "cap": 0, "ins": {"copper": 2.0, "wood": 1.0}, "outs": {"bronze": 1.0}, "desc": "Copper + wood -> bronze."},
	"mine_iron": {"name": "Iron mine", "letter": "Fe", "color": Color("6e4b3a"), "tech": "ironworking", "cost": {"wood": 10, "bronze": 4, "brick": 5}, "jobs": 2, "cap": 0, "ins": {}, "outs": {"iron_ore": 2.0}, "desc": "Produces iron ore."},
	"coal_mine": {"name": "Coal mine", "letter": "Co", "color": Color("2c2c2c"), "tech": "ironworking", "cost": {"wood": 10, "bronze": 4}, "jobs": 2, "cap": 0, "ins": {}, "outs": {"coal": 2.0}, "desc": "Produces coal."},
	"forge": {"name": "Forge", "letter": "Fg", "color": Color("e74c3c"), "tech": "ironworking", "cost": {"brick": 10, "bronze": 4}, "jobs": 1, "cap": 0, "ins": {"iron_ore": 2.0, "coal": 1.0}, "outs": {"iron": 1.0}, "desc": "Iron ore + coal -> iron."},
	"market": {"name": "Market", "letter": "M", "color": Color("d4af37"), "tech": "trade", "cost": {"wood": 15, "brick": 8, "bronze": 2}, "jobs": 1, "cap": 0, "ins": {"food": 2.0}, "outs": {"coin": 2.0}, "desc": "Sells surplus food for coin."},
	"academy": {"name": "Academy", "letter": "A", "color": Color("3f51b5"), "tech": "mathematics", "cost": {"brick": 20, "iron": 5}, "jobs": 2, "cap": 0, "ins": {"coin": 1.0}, "outs": {"science": 3.0}, "desc": "Funded scholars: coin -> science."},
	"factory": {"name": "Factory", "letter": "Fa", "color": Color("607d8b"), "tech": "steam_power", "cost": {"iron": 15, "brick": 15}, "jobs": 3, "cap": 0, "ins": {"iron": 1.0, "coal": 1.0}, "outs": {"steel": 1.0}, "desc": "Iron + coal -> steel."},
	"chem_lab": {"name": "Chemistry lab", "letter": "Ch", "color": Color("26a69a"), "tech": "chemistry", "cost": {"iron": 10, "brick": 10}, "jobs": 2, "cap": 0, "ins": {"coal": 1.0}, "outs": {"science": 5.0}, "desc": "Experiments: coal -> science."},
	"power_plant": {"name": "Power plant", "letter": "P", "color": Color("ffeb3b"), "tech": "electricity", "cost": {"steel": 10, "iron": 10}, "jobs": 2, "cap": 0, "ins": {"coal": 2.0}, "outs": {"power": 5.0}, "desc": "Coal -> electricity."},
	"apartment": {"name": "Apartment block", "letter": "Ap", "color": Color("90a4ae"), "tech": "electricity", "cost": {"steel": 10, "iron": 10, "brick": 10}, "jobs": 0, "cap": 15, "ins": {}, "outs": {}, "desc": "Houses 15 people."},
	"chip_fab": {"name": "Chip fab", "letter": "Cf", "color": Color("00bcd4"), "tech": "electronics", "cost": {"steel": 15, "iron": 10}, "jobs": 2, "cap": 0, "ins": {"power": 3.0, "iron": 1.0}, "outs": {"circuit": 1.0}, "desc": "Builds circuits."},
	"hydroponics": {"name": "Hydroponics", "letter": "Hy", "color": Color("4caf50"), "tech": "electronics", "cost": {"steel": 10, "circuit": 2}, "jobs": 1, "cap": 0, "ins": {"power": 2.0}, "outs": {"food": 8.0}, "desc": "Powered farming."},
	"datacenter": {"name": "Datacenter", "letter": "Dc", "color": Color("5c6bc0"), "tech": "computing", "cost": {"steel": 20, "circuit": 10}, "jobs": 2, "cap": 0, "ins": {"power": 4.0, "circuit": 1.0}, "outs": {"science": 10.0}, "desc": "Computation drives research."},
	"fusion_reactor": {"name": "Fusion reactor", "letter": "Fu", "color": Color("e040fb"), "tech": "fusion", "cost": {"steel": 40, "circuit": 20}, "jobs": 3, "cap": 0, "ins": {"circuit": 1.0}, "outs": {"power": 40.0}, "desc": "Near-limitless power."},
	"ai_core": {"name": "AI core", "letter": "AI", "color": Color("ff4081"), "tech": "artificial_intelligence", "cost": {"steel": 30, "circuit": 30}, "jobs": 1, "cap": 0, "ins": {"power": 10.0}, "outs": {"science": 40.0}, "desc": "Machine-assisted science."},
	"pasture": {"name": "Pasture", "letter": "Pa", "color": Color("8bc34a"), "tech": "animal_husbandry", "cost": {"wood": 8, "fiber": 6}, "jobs": 2, "cap": 0, "ins": {}, "outs": {"food": 3.5}, "desc": "Herds of animals. Steady food."},
	"bank": {"name": "Bank", "letter": "Bk", "color": Color("c9a227"), "tech": "banking", "cost": {"brick": 12, "bronze": 4}, "jobs": 1, "cap": 0, "ins": {"coin": 2.0}, "outs": {"coin": 3.5}, "desc": "Invests coin for a return."},
	"university": {"name": "University", "letter": "U", "color": Color("5e35b1"), "tech": "scholasticism", "cost": {"brick": 20, "iron": 10, "coin": 20}, "jobs": 3, "cap": 0, "ins": {"coin": 2.0}, "outs": {"science": 8.0}, "desc": "Teaching and research at scale."},
	"solar_farm": {"name": "Solar farm", "letter": "So", "color": Color("ffca28"), "tech": "photovoltaics", "cost": {"steel": 15, "circuit": 5}, "jobs": 1, "cap": 0, "ins": {}, "outs": {"power": 12.0}, "desc": "Clean power from sunlight."},
	"robotics_plant": {"name": "Robotics plant", "letter": "Ro", "color": Color("78909c"), "tech": "robotics", "cost": {"steel": 25, "circuit": 15}, "jobs": 2, "cap": 0, "ins": {"power": 6.0, "circuit": 1.0}, "outs": {"steel": 6.0}, "desc": "Automated steel production."},
	"arcology": {"name": "Arcology", "letter": "Ar", "color": Color("4db6ac"), "tech": "arcology", "cost": {"steel": 40, "circuit": 15, "brick": 20}, "jobs": 0, "cap": 40, "ins": {}, "outs": {}, "desc": "A city in a single tower. Houses 40."},
	"orbital_station": {"name": "Orbital station", "letter": "Os", "color": Color("b388ff"), "tech": "orbital_industry", "cost": {"steel": 60, "circuit": 50, "power": 40}, "jobs": 3, "cap": 0, "ins": {"power": 20.0}, "outs": {"science": 60.0, "coin": 20.0}, "desc": "Zero-gravity labs and factories."},
}

# one-off crafts: tier = tool tier granted, project = special win project
const RECIPES := {
	"stone_tools": {"name": "Stone tools", "tech": "", "cost": {"wood": 3, "stone": 3, "fiber": 2}, "tier": 1, "desc": "Stone axe and pick. Mine copper; +1 yield."},
	"bronze_tools": {"name": "Bronze tools", "tech": "bronze_working", "cost": {"bronze": 4, "wood": 3}, "tier": 2, "desc": "Mine iron and coal; +1 yield."},
	"iron_tools": {"name": "Iron tools", "tech": "ironworking", "cost": {"iron": 5, "wood": 3}, "tier": 3, "desc": "Sturdy tools. +1 yield."},
	"steel_tools": {"name": "Steel tools", "tech": "steam_power", "cost": {"steel": 5, "wood": 3}, "tier": 4, "desc": "Best hand tools. +1 yield."},
	"moon_rocket": {"name": "Lunar Lander", "tech": "space_program", "cost": {"steel": 40, "circuit": 30, "power": 80}, "tier": 0, "desc": "First steps beyond Earth. Science +100."},
	"star_ark": {"name": "Star Ark", "tech": "warp_drive", "cost": {"steel": 150, "circuit": 120, "power": 500, "science": 800, "coin": 200}, "tier": 0, "project": true, "desc": "Carry humanity to another galaxy. Victory!"},
}

const TECHS := {
	"agriculture": {"name": "Agriculture", "era": 0, "sci": 3, "cost": {"fiber": 5}, "req": [], "desc": "Unlocks farms."},
	"village": {"name": "Village Life", "era": 1, "sci": 6, "cost": {"wood": 10, "stone": 5}, "req": ["agriculture"], "desc": "Houses, lumber camps, quarries, clay pits. Enter the Bronze Age era."},
	"pottery": {"name": "Pottery", "era": 1, "sci": 8, "cost": {"clay": 6}, "req": ["village"], "desc": "Kilns and bricks."},
	"writing": {"name": "Writing", "era": 1, "sci": 10, "cost": {"clay": 4, "fiber": 5}, "req": ["pottery"], "desc": "Libraries generate science."},
	"bronze_working": {"name": "Bronze Working", "era": 1, "sci": 14, "cost": {"copper": 6, "clay": 4}, "req": ["pottery"], "desc": "Copper mines, smelters, bronze tools."},
	"ironworking": {"name": "Ironworking", "era": 2, "sci": 25, "cost": {"iron_ore": 6, "bronze": 3}, "req": ["bronze_working"], "desc": "Iron/coal mines, forges, iron tools."},
	"trade": {"name": "Trade", "era": 2, "sci": 22, "cost": {"bronze": 3}, "req": ["writing", "bronze_working"], "desc": "Markets turn food into coin."},
	"mathematics": {"name": "Mathematics", "era": 2, "sci": 30, "cost": {"coin": 10}, "req": ["writing", "trade"], "desc": "Academies."},
	"steam_power": {"name": "Steam Power", "era": 3, "sci": 50, "cost": {"iron": 8, "coal": 10}, "req": ["ironworking", "mathematics"], "desc": "Factories produce steel. Steel tools."},
	"chemistry": {"name": "Chemistry", "era": 3, "sci": 60, "cost": {"coal": 10, "stone": 10}, "req": ["mathematics"], "desc": "Chemistry labs."},
	"electricity": {"name": "Electricity", "era": 3, "sci": 80, "cost": {"steel": 5, "copper": 10}, "req": ["steam_power", "chemistry"], "desc": "Power plants, apartment blocks."},
	"electronics": {"name": "Electronics", "era": 4, "sci": 120, "cost": {"power": 20, "steel": 5}, "req": ["electricity"], "desc": "Chip fabs, hydroponics."},
	"computing": {"name": "Computing", "era": 4, "sci": 160, "cost": {"circuit": 5}, "req": ["electronics"], "desc": "Datacenters."},
	"civics": {"name": "Civics", "era": 4, "sci": 140, "cost": {"coin": 50}, "req": ["electricity", "mathematics"], "desc": "Unlocks Government: factions, taxes, policies, elections, events."},
	"fusion": {"name": "Fusion Power", "era": 5, "sci": 300, "cost": {"circuit": 15, "steel": 20}, "req": ["computing"], "desc": "Fusion reactors."},
	"artificial_intelligence": {"name": "Artificial Intelligence", "era": 5, "sci": 400, "cost": {"circuit": 25, "power": 100}, "req": ["computing", "civics"], "desc": "AI cores. Universal income policy."},
	"space_program": {"name": "Space Program", "era": 5, "sci": 600, "cost": {"steel": 50, "circuit": 40, "power": 200}, "req": ["fusion", "artificial_intelligence"], "desc": "Unlocks the Moon Rocket."},
	"animal_husbandry": {"name": "Animal Husbandry", "era": 1, "sci": 8, "cost": {"fiber": 8, "food": 10}, "req": ["agriculture"], "desc": "Pastures raise herds for food."},
	"banking": {"name": "Banking", "era": 2, "sci": 35, "cost": {"coin": 20, "bronze": 3}, "req": ["trade"], "desc": "Banks grow your coin."},
	"scholasticism": {"name": "Scholasticism", "era": 3, "sci": 70, "cost": {"coin": 30, "brick": 10}, "req": ["mathematics", "steam_power"], "desc": "Universities."},
	"photovoltaics": {"name": "Photovoltaics", "era": 4, "sci": 140, "cost": {"circuit": 5, "steel": 5}, "req": ["electronics"], "desc": "Solar farms."},
	"robotics": {"name": "Robotics", "era": 4, "sci": 180, "cost": {"circuit": 8, "steel": 10}, "req": ["computing"], "desc": "Robotics plants automate steel."},
	"arcology": {"name": "Arcology", "era": 5, "sci": 320, "cost": {"steel": 30, "circuit": 10}, "req": ["robotics", "fusion"], "desc": "Giant self-sufficient towers."},
	"orbital_industry": {"name": "Orbital Industry", "era": 5, "sci": 700, "cost": {"steel": 60, "circuit": 40, "power": 100}, "req": ["space_program"], "desc": "Orbital stations. Industry beyond the atmosphere."},
	"warp_drive": {"name": "Warp Drive", "era": 5, "sci": 1000, "cost": {"circuit": 60, "power": 300, "steel": 60}, "req": ["orbital_industry", "arcology"], "desc": "Bend spacetime. Unlocks the Star Ark: intergalactic travel."},
}

const FACTIONS := {"farmers": "Farmers", "workers": "Workers", "scholars": "Scholars", "merchants": "Merchants"}

# eff: faction approval targets. upkeep: coin per day (+ per_pop coin).
const POLICIES := {
	"agri_subsidy": {"name": "Agricultural subsidies", "tech": "civics", "eff": {"farmers": 15, "merchants": -5}, "upkeep": 3.0, "per_pop": 0.0, "desc": "+30% food output."},
	"labor_rights": {"name": "Labor rights", "tech": "civics", "eff": {"workers": 15, "merchants": -8}, "upkeep": 2.0, "per_pop": 0.0, "desc": "Workers are happier."},
	"research_grants": {"name": "Research grants", "tech": "civics", "eff": {"scholars": 15, "workers": -3}, "upkeep": 5.0, "per_pop": 0.0, "desc": "+50% science output."},
	"free_market": {"name": "Free market", "tech": "civics", "eff": {"merchants": 15, "workers": -6, "farmers": -3}, "upkeep": 0.0, "per_pop": 0.0, "desc": "+30% coin output."},
	"universal_income": {"name": "Universal basic income", "tech": "artificial_intelligence", "eff": {"farmers": 10, "workers": 10, "scholars": 10, "merchants": 4}, "upkeep": 0.0, "per_pop": 0.4, "desc": "Everyone is happier. Costs coin per citizen."},
}

const EVENTS := [
	{"title": "Farmers' Protest", "text": "Farmers march on the capital demanding better prices.", "choices": [
		{"label": "Subsidize them (-15 coin, farmers +10)", "eff": {"coin": -15, "farmers": 10}},
		{"label": "Ignore them (farmers -12)", "eff": {"farmers": -12}}]},
	{"title": "Scholars' Manifesto", "text": "The academy asks for funding for a bold experiment.", "choices": [
		{"label": "Fund it (-20 coin, +30 science, scholars +8)", "eff": {"coin": -20, "science": 30, "scholars": 8}},
		{"label": "Dismiss it (scholars -10)", "eff": {"scholars": -10}}]},
	{"title": "Merchant Guild Petition", "text": "The guild wants a tax holiday for traders.", "choices": [
		{"label": "Grant it (merchants +12, workers -5)", "eff": {"merchants": 12, "workers": -5}},
		{"label": "Refuse (merchants -10)", "eff": {"merchants": -10}}]},
	{"title": "Factory Strike", "text": "Workers down tools over conditions.", "choices": [
		{"label": "Negotiate (-25 coin, workers +10)", "eff": {"coin": -25, "workers": 10}},
		{"label": "Crack down (workers -18, merchants +4)", "eff": {"workers": -18, "merchants": 4}}]},
	{"title": "Harvest Festival", "text": "The people want to celebrate. Music, food, and a day off.", "choices": [
		{"label": "Hold it (-10 food, everyone +5)", "eff": {"food": -10, "all": 5}},
		{"label": "Skip it", "eff": {}}]},
	{"title": "Foreign Delegation", "text": "A neighbouring settlement offers a trade pact.", "choices": [
		{"label": "Sign it (+40 coin, farmers -4)", "eff": {"coin": 40, "farmers": -4}},
		{"label": "Decline", "eff": {}}]},
	{"title": "Plague Scare", "text": "A sickness spreads through the crowded streets.", "choices": [
		{"label": "Quarantine and care (-20 food, workers +4)", "eff": {"food": -20, "workers": 4}},
		{"label": "Carry on (everyone -6)", "eff": {"all": -6}}]},
	{"title": "Inventor's Prototype", "text": "A tinkerer offers a working prototype of a new machine.", "choices": [
		{"label": "Buy it (-30 coin, +40 science)", "eff": {"coin": -30, "science": 40}},
		{"label": "Politely decline", "eff": {}}]},
	{"title": "Bandits on the Road", "text": "Raiders threaten your caravans.", "choices": [
		{"label": "Hire guards (-20 coin, merchants +6)", "eff": {"coin": -20, "merchants": 6}},
		{"label": "Pay the toll (-15 coin)", "eff": {"coin": -15}}]},
	{"title": "Bumper Harvest", "text": "The fields overflow this year.", "choices": [
		{"label": "Store it (+30 food)", "eff": {"food": 30}},
		{"label": "Sell it (+25 coin, farmers +5)", "eff": {"coin": 25, "farmers": 5}}]},
	{"title": "Meteor Shower", "text": "Fragments rain from the sky and glow with strange metals.", "choices": [
		{"label": "Collect them (+15 iron, +10 copper)", "eff": {"iron": 15, "copper": 10}},
		{"label": "Admire from afar (everyone +3)", "eff": {"all": 3}}]},
]
