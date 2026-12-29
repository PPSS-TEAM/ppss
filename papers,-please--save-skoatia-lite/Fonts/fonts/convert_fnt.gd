@tool
extends EditorScript

const FONTS_DIR: String = "res://Fonts/fonts"


func _run() -> void:
	var dir := DirAccess.open(FONTS_DIR)
	if dir == null:
		push_error("Не найдена папка: " + FONTS_DIR)
		return

	var converted: int = 0
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.to_lower().ends_with(".fnt") and not fname.ends_with("_txt.fnt"):
			if _convert_xml_bmfont(FONTS_DIR.path_join(fname)):
				converted += 1
		fname = dir.get_next()
	dir.list_dir_end()

	print("Готово. Конвертировано файлов: %d" % converted)


func _convert_xml_bmfont(fnt_path: String) -> bool:
	var rf := FileAccess.open(fnt_path, FileAccess.READ)
	if rf == null:
		push_error("Не удалось открыть: " + fnt_path)
		return false
	var head: String = rf.get_as_text().strip_edges()
	rf.close()

	if head.begins_with("info "):
		print("[ПРОПУСК] Уже текстовый BMFont: " + fnt_path.get_file())
		return false
	if not head.begins_with("<"):
		push_warning("[ПРОПУСК] Непонятный формат (возможно, бинарный): " + fnt_path.get_file())
		return false

	var parser := XMLParser.new()
	if parser.open(fnt_path) != OK:
		push_error("Ошибка XMLParser: " + fnt_path)
		return false

	var face: String = fnt_path.get_file().get_basename()
	var font_size: int = 8
	var line_h: int = 8
	var base: int = -1
	var scale_w: int = 256
	var scale_h: int = 256
	var page_lines := PackedStringArray()
	var char_lines := PackedStringArray()
	var kern_lines := PackedStringArray()
	var cyrillic_count: int = 0

	while parser.read() == OK:
		if parser.get_node_type() != XMLParser.NODE_ELEMENT:
			continue
		var tag: String = parser.get_node_name()
		match tag:
			"info":
				var f_attr: String = parser.get_named_attribute_value_safe("face")
				if f_attr != "":
					face = f_attr
				font_size = _attr_int(parser, "size", 8)
			"common":
				line_h = _attr_int(parser, "lineHeight", font_size)
				base = _attr_int(parser, "base", -1)
			"page":
				var pid: int = _attr_int(parser, "id", page_lines.size())
				var png_name: String = parser.get_named_attribute_value_safe("file")
				if png_name == "":
					png_name = fnt_path.get_file().get_basename() + ".png"
				var png_path: String = fnt_path.get_base_dir().path_join(png_name)
				if not FileAccess.file_exists(png_path):
					var fallback_name: String = fnt_path.get_file().get_basename() + ".png"
					var fallback_path: String = fnt_path.get_base_dir().path_join(fallback_name)
					if FileAccess.file_exists(fallback_path):
						print("[!] %s не найден, подставляю %s" % [png_name, fallback_name])
						png_name = fallback_name
						png_path = fallback_path
					else:
						push_warning("PNG не найден рядом с " + fnt_path.get_file() + ": " + png_name)
				if page_lines.is_empty() and FileAccess.file_exists(png_path):
					var sz: Vector2i = _read_png_size(png_path)
					if sz.x > 0 and sz.y > 0:
						scale_w = sz.x
						scale_h = sz.y
				page_lines.append('page id=%d file="%s"' % [pid, png_name])
			"char":
				var cid: int = _attr_int(parser, "id", 0)
				if cid >= 0x0400 and cid <= 0x04FF:
					cyrillic_count += 1
				char_lines.append(
					"char id=%d x=%d y=%d width=%d height=%d xoffset=%d yoffset=%d xadvance=%d page=%d chnl=15" % [
						cid,
						_attr_int(parser, "x", 0),
						_attr_int(parser, "y", 0),
						_attr_int(parser, "width", 0),
						_attr_int(parser, "height", 0),
						_attr_int(parser, "xoffset", 0),
						_attr_int(parser, "yoffset", 0),
						_attr_int(parser, "xadvance", 0),
						_attr_int(parser, "page", 0),
					]
				)
			"kerning":
				kern_lines.append(
					"kerning first=%d second=%d amount=%d" % [
						_attr_int(parser, "first", 0),
						_attr_int(parser, "second", 0),
						_attr_int(parser, "amount", 0),
					]
				)

	if base < 0:
		base = line_h

	var out := PackedStringArray()
	out.append(
		'info face="%s" size=%d bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=1,1 outline=0' % [
			face, font_size
		]
	)
	out.append(
		"common lineHeight=%d base=%d scaleW=%d scaleH=%d pages=%d packed=0" % [
			line_h, base, scale_w, scale_h, maxi(1, page_lines.size())
		]
	)
	out.append_array(page_lines)
	out.append("chars count=%d" % char_lines.size())
	out.append_array(char_lines)
	out.append("kernings count=%d" % kern_lines.size())
	out.append_array(kern_lines)

	var out_path: String = fnt_path.get_basename() + "_txt.fnt"
	var wf := FileAccess.open(out_path, FileAccess.WRITE)
	if wf == null:
		push_error("Не удалось записать: " + out_path)
		return false
	wf.store_string("\n".join(out) + "\n")
	wf.close()

	print("[OK] %s (глифов: %d, кириллицы: %d, атлас: %dx%d)" % [
		out_path.get_file(), char_lines.size(), cyrillic_count, scale_w, scale_h
	])
	return true


func _attr_int(parser: XMLParser, attr: String, fallback: int = 0) -> int:
	var val: String = parser.get_named_attribute_value_safe(attr)
	return int(val) if val != "" else fallback


func _read_png_size(path: String) -> Vector2i:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 24:
		return Vector2i.ZERO
	var sig: PackedByteArray = f.get_buffer(8)
	if sig != PackedByteArray([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]):
		return Vector2i.ZERO
	f.seek(16)
	var w0: int = f.get_8()
	var w1: int = f.get_8()
	var w2: int = f.get_8()
	var w3: int = f.get_8()
	var h0: int = f.get_8()
	var h1: int = f.get_8()
	var h2: int = f.get_8()
	var h3: int = f.get_8()
	return Vector2i(
		(w0 << 24) | (w1 << 16) | (w2 << 8) | w3,
		(h0 << 24) | (h1 << 16) | (h2 << 8) | h3
	)
