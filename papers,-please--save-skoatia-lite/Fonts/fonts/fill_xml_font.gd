@tool
extends EditorScript

const PNG_PATH: String = "res://Fonts/fonts/atarismall_u_regular_8.png"
const XML_PATH: String = "res://Fonts/fonts/atarismall_u_regular_8.fnt"
const SCAN_Y_START: int = 283 # пустой ряд под катаканой (y=277..282)
const BASE_OFFSET: int = 8    # base=8 у AtariSmall U

# Порядок СТРОГО слева направо, как нарисовано в нижнем ряду PNG (31 символ):
const GLYPHS: Array = [
	[268, "Č"], [269, "č"],
	[381, "Ž"], [382, "ž"],
	[352, "Š"], [353, "š"],
	[273, "đ"],
	[1026, "Ђ"], [1106, "ђ"],
	[1033, "Љ"], [1113, "љ"],
	[1034, "Њ"], [1114, "њ"],
	[1035, "Ћ"], [1115, "ћ"],
	[1039, "Џ"], [1119, "џ"],
	[1178, "Қ"], [1179, "қ"],
	[1186, "Ң"], [1187, "ң"],
	[1256, "Ө"], [1257, "ө"],
	[1200, "Ұ"], [1201, "ұ"], # если сначала Ү ү — поменяй местами с нижней строкой
	[1198, "Ү"], [1199, "ү"],
	[1240, "Ә"], [1241, "ә"],
	[1170, "Ғ"], [1171, "ғ"],
]

# 7 алиасов на уже готовые глифы в XML:
const ALIAS_LINES: Array[String] = [
	'  <char width="4" page="0" x="162" y="11" xoffset="0" chnl="0" letter="Đ" height="6" yoffset="2" xadvance="5" id="272"/>',
	'  <char width="1" page="0" x="24" y="2" xoffset="0" chnl="0" letter="ʼ" height="2" yoffset="2" xadvance="2" id="700"/>',
	'  <char width="1" page="0" x="24" y="2" xoffset="0" chnl="0" letter="’" height="2" yoffset="2" xadvance="2" id="8217"/>',
	'  <char width="3" page="0" x="156" y="2" xoffset="0" chnl="0" letter="Ј" height="6" yoffset="2" xadvance="4" id="1032"/>',
	'  <char width="3" page="0" x="1" y="11" xoffset="0" chnl="0" letter="ј" height="7" yoffset="2" xadvance="4" id="1112"/>',
	'  <char width="3" page="0" x="148" y="2" xoffset="0" chnl="0" letter="Һ" height="6" yoffset="2" xadvance="4" id="1210"/>',
	'  <char width="3" page="0" x="274" y="2" xoffset="0" chnl="0" letter="һ" height="6" yoffset="2" xadvance="4" id="1211"/>',
]
const ALIAS_IDS: Array[int] = [272, 700, 8217, 1032, 1112, 1210, 1211]


func _run() -> void:
	var png_abs: String = ProjectSettings.globalize_path(PNG_PATH)
	var img: Image = Image.load_from_file(png_abs)
	if img == null or img.is_empty():
		push_error("Не удалось загрузить PNG: %s" % png_abs)
		return

	var w: int = img.get_width()
	var h: int = img.get_height()
	if h <= SCAN_Y_START:
		push_error("Высота PNG (%d) слишком маленькая. Проверь, сохранён ли файл." % h)
		return

	var found: Array[Dictionary] = []
	var in_glyph: bool = false
	var x_start: int = 0

	for x: int in range(w):
		var has_px: bool = false
		for y: int in range(SCAN_Y_START, h):
			if _is_ink(img.get_pixel(x, y)):
				has_px = true
				break
		if has_px and not in_glyph:
			in_glyph = true
			x_start = x
		elif not has_px and in_glyph:
			found.append(_measure_box(img, x_start, x - 1, SCAN_Y_START, h - 1))
			in_glyph = false

	if in_glyph:
		found.append(_measure_box(img, x_start, w - 1, SCAN_Y_START, h - 1))

	if found.size() != GLYPHS.size():
		push_error("Найдено глифов: %d, ожидалось: %d. XML не изменён." % [found.size(), GLYPHS.size()])
		for i: int in range(found.size()):
			print("[%2d] x=%d y=%d w=%d h=%d" % [i, found[i]["x"], found[i]["y"], found[i]["w"], found[i]["h"]])
		return

	# Эталонная базовая линия по рабочей заглавной Š (index 4: y=284, height=9 -> baseline_y=293)
	var baseline_y: int = int(found[4]["y"]) + int(found[4]["h"])
	print("PNG %dx%d | baseline_y (по Š) = %d" % [w, h, baseline_y])

	var skip_ids: Dictionary = {}
	for aid: int in ALIAS_IDS:
		skip_ids[aid] = true

	var new_lines: Array[String] = []
	for i: int in range(found.size()):
		var g: Dictionary = found[i]
		var id: int = int(GLYPHS[i][0])
		var ch: String = str(GLYPHS[i][1])
		var yoffset: int = BASE_OFFSET + int(g["y"]) - baseline_y
		var xadvance: int = int(g["w"]) + 1
		var line: String = '  <char width="%d" page="0" x="%d" y="%d" xoffset="0" chnl="0" letter="%s" height="%d" yoffset="%d" xadvance="%d" id="%d"/>' % [
			g["w"], g["x"], g["y"], ch, g["h"], yoffset, xadvance, id
		]
		new_lines.append(line)
		skip_ids[id] = true
		print("%2d  %s  ->  %s" % [i, ch, line.strip_edges()])

	if not FileAccess.file_exists(XML_PATH):
		push_error("Не найден XML: %s" % XML_PATH)
		return

	var orig_text: String = FileAccess.get_file_as_string(XML_PATH)
	var bf: FileAccess = FileAccess.open(XML_PATH + ".bak", FileAccess.WRITE)
	if bf != null:
		bf.store_string(orig_text)
		bf.close()

	var rx_id := RegEx.new()
	rx_id.compile('id="(\\d+)"')

	var out: Array[String] = []
	var kept_chars: Array[String] = []
	var in_chars: bool = false

	for raw_line: String in orig_text.replace("\r\n", "\n").split("\n"):
		var trimmed: String = raw_line.strip_edges()
		if trimmed.is_empty():
			continue
		if trimmed.begins_with("<chars "):
			in_chars = true
			continue
		if trimmed.begins_with("</chars>"):
			in_chars = false
			var total: int = kept_chars.size() + new_lines.size() + ALIAS_LINES.size()
			out.append(' <chars count="%d">' % total)
			out.append_array(kept_chars)
			out.append_array(new_lines)
			out.append_array(ALIAS_LINES)
			out.append(" </chars>")
			continue
		if in_chars and trimmed.begins_with("<char "):
			var m: RegExMatch = rx_id.search(trimmed)
			if m != null and skip_ids.has(int(m.get_string(1))):
				continue
			kept_chars.append("  " + trimmed)
			continue
		out.append(raw_line)

	var wf: FileAccess = FileAccess.open(XML_PATH, FileAccess.WRITE)
	if wf == null:
		push_error("Не удалось записать XML: %s" % XML_PATH)
		return
	wf.store_string("\n".join(out) + "\n")
	wf.close()

	print("Готово! XML обновлён (%d символов всего). Бэкап: %s.bak" % [
		kept_chars.size() + new_lines.size() + ALIAS_LINES.size(), XML_PATH
	])
	EditorInterface.get_resource_filesystem().scan()


func _is_ink(c: Color) -> bool:
	return c.a > 0.1 and (c.r > 0.2 or c.g > 0.2 or c.b > 0.2)


func _measure_box(img: Image, x0: int, x1: int, y0: int, y1: int) -> Dictionary:
	var min_y: int = y1
	var max_y: int = y0
	for x: int in range(x0, x1 + 1):
		for y: int in range(y0, y1 + 1):
			if _is_ink(img.get_pixel(x, y)):
				if y < min_y:
					min_y = y
				if y > max_y:
					max_y = y
	return {
		"x": x0,
		"y": min_y,
		"w": x1 - x0 + 1,
		"h": max_y - min_y + 1,
	}
