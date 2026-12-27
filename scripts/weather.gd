extends Control
# Screen-space rain. Starts and stops at random; `wetness` (0..1) lets the game dim the world.

var wetness := 0.0
var raining := false
var timer := 60.0
var drops: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	timer -= delta
	if timer <= 0.0:
		raining = not raining and randf() < 0.6
		timer = randf_range(25.0, 50.0) if raining else randf_range(60.0, 140.0)
	wetness = move_toward(wetness, 1.0 if raining else 0.0, delta * 0.4)
	var size_v := get_viewport_rect().size
	var want := int(wetness * 220.0)
	while drops.size() < want:
		drops.append(Vector2(randf() * size_v.x, randf() * size_v.y))
	while drops.size() > want:
		drops.pop_back()
	for i in drops.size():
		var p: Vector2 = drops[i] + Vector2(-120.0, 760.0) * delta
		if p.y > size_v.y or p.x < 0.0:
			p = Vector2(randf() * (size_v.x + 150.0), -10.0)
		drops[i] = p
	queue_redraw()


func _draw() -> void:
	if wetness <= 0.01:
		return
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color(0.08, 0.12, 0.2, 0.18 * wetness))
	for p in drops:
		draw_line(p, p + Vector2(-3, 9), Color(0.75, 0.85, 1.0, 0.45 * wetness), 1.0)
