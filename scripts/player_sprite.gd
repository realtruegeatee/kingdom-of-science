extends RefCounted
# Builds 4-direction, 4-frame walking sprites at runtime from pixel maps.
# Palette matches the original wanderer sprite (a=hair/outline, c=fringe, d/f=skin, e=eyes, g/h=shirt, b=boots).

const BASE_PAL := {
	"a": "3f2631", "b": "763b36", "c": "bd6c4a", "d": "f7c282",
	"e": "262b44", "f": "e19a65", "g": "c0cbdc", "h": "8b9bb4",
}

const HEAD_DOWN := [
	"................",
	"....aaaaaaaa....",
	"...aaaaaaaaaa...",
	"..aaabccccbaaa..",
	"..aabccccccbaa..",
	"..aaccdcccdcaa..",
	"..aacdddddddaa..",
	"..aaddedddedaa..",
	"..aafdefffefaa..",
	"..aaaffdddfaaa..",
]
const BODY_DOWN := [
	".aaaghcccchgaaa.",
	"aaaggggggggggaaa",
	"aaddhgggggghddaa",
	"aaddaccccccaddaa",
]
const HEAD_UP := [
	"................",
	"....aaaaaaaa....",
	"...aaaaaaaaaa...",
	"..aaaaabbaaaaa..",
	"..aaaabbbbaaaa..",
	"..aaaaaaaaaaaa..",
	"..aaaaaaaaaaaa..",
	"..aaaaaaaaaaaa..",
	"..aaaabbbbaaaa..",
	"..aaaaafddaaaa..",
]
const BODY_UP := [
	".aaaghhhhhhgaaa.",
	"aaaggggggggggaaa",
	"aaddhgggggghddaa",
	"aaddaccccccaddaa",
]
const HEAD_SIDE := [
	"................",
	"....aaaaaaaa....",
	"...aaaaaaaaaa...",
	"..aaaabcccbaaa..",
	"..aaaaaccccbaa..",
	"..aaaaaccdcdaa..",
	"..aaaaaddddddaa.",
	"..aaaaaddeddda..",
	"..aaaaafddddfa..",
	"...aaaaafffdaa..",
]
const BODY_SIDE := [
	"....aaghhgaaa...",
	"....agggggggaa..",
	"....aggghggdda..",
	"....aaccccccaa..",
]

static var cache := {}


static func _legs(rows: Array, down_up: bool, frame: int) -> void:
	var r14: PackedStringArray = "aaaaaaaaaaaaaaaa".split("")
	var r15: PackedStringArray = ".aaaaaaaaaaaaaa.".split("")
	if not down_up:
		r14 = "...aaaaaaaaaa...".split("")
		r15 = "....aaaaaaaa....".split("")
	var specs: Array
	if down_up:
		specs = [[5, frame == 3], [9, frame == 1]]
	else:
		if frame == 0 or frame == 2:
			specs = [[6, false], [8, false]]
		else:
			specs = [[4, frame == 3], [9, frame == 1]]
	for s in specs:
		var x: int = s[0]
		var lifted: bool = s[1]
		if lifted:
			r14[x] = "c"
			r14[x + 1] = "c"
			r15[x] = "a"
			r15[x + 1] = "a"
		else:
			r14[x] = "b"
			r14[x + 1] = "b"
			r15[x] = "c"
			r15[x + 1] = "c"
	rows.append("".join(r14))
	rows.append("".join(r15))


static func _swing(rows: Array, left_dy: int, right_dy: int) -> void:
	for side in 2:
		var dy := left_dy if side == 0 else right_dy
		if dy == 0:
			continue
		var cols := [2, 3] if side == 0 else [12, 13]
		for c in cols:
			var r12: PackedStringArray = (rows[12] as String).split("")
			var r13: PackedStringArray = (rows[13] as String).split("")
			var r11: PackedStringArray = (rows[11] as String).split("")
			var r14: PackedStringArray = (rows[14] as String).split("")
			if dy > 0:
				r12[c] = "g"
				r14[c] = "d"
			else:
				r11[c] = "d"
				r13[c] = "a"
			rows[11] = "".join(r11)
			rows[12] = "".join(r12)
			rows[13] = "".join(r13)
			rows[14] = "".join(r14)


static func _frame_rows(dir: int, frame: int) -> Array:
	var rows: Array = []
	match dir:
		0:
			rows.append_array(HEAD_DOWN)
			rows.append_array(BODY_DOWN)
		1:
			rows.append_array(HEAD_UP)
			rows.append_array(BODY_UP)
		_:
			rows.append_array(HEAD_SIDE)
			rows.append_array(BODY_SIDE)
	_legs(rows, dir != 2, frame)
	if dir != 2:
		if frame == 1:
			_swing(rows, 1, -1)
		elif frame == 3:
			_swing(rows, -1, 1)
	return rows


static func _image(rows: Array, pal: Dictionary) -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var ch: String = rows[y][x]
			if ch != ".":
				img.set_pixel(x, y, pal[ch])
	return ImageTexture.create_from_image(img)


# dir: 0 down, 1 up, 2 right (flip for left). Returns Array of 4 textures.
static func frames(look: int, dir: int) -> Array:
	var key := look * 10 + dir
	if cache.has(key):
		return cache[key]
	var pal := {}
	for k in BASE_PAL:
		pal[k] = Color(BASE_PAL[k])
	if look > 0:
		var hair: String = ["", "2a2a35", "c9a24a", "7a3a1a", "d8d0c0", "5a3a28", "8a4b2a"][look]
		var shirt: String = ["", "c8553d", "4a7fc1", "d9b44a", "8a5fb0", "4f9d5a", "e08a3c"][look]
		pal["a"] = Color(hair).darkened(0.1)
		pal["b"] = Color(BASE_PAL["b"])
		pal["g"] = Color(shirt).lightened(0.25)
		pal["h"] = Color(shirt)
	var out := []
	for f in 4:
		out.append(_image(_frame_rows(dir, f), pal))
	cache[key] = out
	return out
