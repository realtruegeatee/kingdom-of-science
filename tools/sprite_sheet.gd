extends SceneTree

# Dumps the generated walk frames as a sheet: godot --headless --path . -s tools/sprite_sheet.gd <out.png>


func _init() -> void:
	var PS := preload("res://scripts/player_sprite.gd")
	var out := Image.create(16 * 4 * 3 + 8, 16 * 7, false, Image.FORMAT_RGBA8)
	out.fill(Color("6fb35a"))
	for look in 7:
		for dir in 3:
			var fr: Array = PS.frames(look, dir)
			for f in 4:
				var img: Image = fr[f].get_image()
				out.blit_rect(img, Rect2i(0, 0, 16, 16), Vector2i((dir * 4 + f) * 16 + dir * 4, look * 16))
	out.resize(out.get_width() * 5, out.get_height() * 5, Image.INTERPOLATE_NEAREST)
	out.save_png(OS.get_cmdline_user_args()[0])
	quit()
