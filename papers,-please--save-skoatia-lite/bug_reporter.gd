extends CanvasLayer

# Базовый адрес воркера — строго БЕЗ /tg-webhook на конце!
@export var worker_url: String = "https://skoatia-reports.bekirousultan7.workers.dev/"
@export var toggle_button: BaseButton     # Кнопка вызова окна репорта в углу экрана
@export var report_popup: Control         # Панель репорта — скроется на 1 кадр для чистого скрина
@export var close_button: BaseButton      # Необязательная кнопка закрытия («X» / «Закрыть»)
@export var comment_input: TextEdit       # Если используешь LineEdit — просто поменяй тип здесь на LineEdit
@export var tg_input: LineEdit            # Отдельное поле под @username игрока в Telegram
@export var send_button: BaseButton
@export var status_label: Label
@export var passport_desk: PassportDesk   # Можно не назначать — найдётся в сцене автоматически
@export var cooldown_sec: float = 12.0    # Защита от двойного клика / спама
@export var auto_close_delay_sec: float = 1.0 # Через сколько секунд закрыть окно после успешной отправки (0 = не закрывать)

var _http: HTTPRequest
var _sending: bool = false
var _capturing_frame: bool = false
var _cooldown_left: float = 0.0
var _button_hidden: bool = false
var _default_send_text: String = ""
var _popup_session_id: int = 0


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.accept_gzip = false
	_http.timeout = 12.0
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)

	# Отключаем захват клавиатурного фокуса у кнопок, чтобы они не «воровали» Space/Enter/хоткеи
	for btn in [toggle_button, close_button, send_button]:
		if btn is BaseButton:
			(btn as BaseButton).focus_mode = Control.FOCUS_NONE

	if toggle_button != null:
		toggle_button.pressed.connect(_on_toggle_button_pressed)
		_button_hidden = not toggle_button.visible

	if close_button != null:
		close_button.pressed.connect(_on_close_button_pressed)

	if send_button != null:
		if "text" in send_button:
			_default_send_text = str(send_button.get("text"))
		send_button.pressed.connect(send_report)

	if report_popup != null:
		report_popup.visible = false
		if not report_popup.visibility_changed.is_connected(_on_popup_visibility_changed):
			report_popup.visibility_changed.connect(_on_popup_visibility_changed)


func _notification(what: int) -> void:
	# Если вкладка или окно игры снова получили фокус (после Alt+Tab / фуллскрина), возвращаем ввод на canvas
	if what == NOTIFICATION_APPLICATION_FOCUS_IN:
		if report_popup == null or not report_popup.visible:
			_refocus_web_canvas()


func _play_click() -> void:
	var sfx := get_node_or_null("ClickSound") as AudioStreamPlayer
	if sfx != null:
		sfx.play()


func _process(delta: float) -> void:
	if _cooldown_left > 0.0:
		_cooldown_left = maxf(_cooldown_left - delta, 0.0)
		if send_button != null and not _sending:
			send_button.disabled = (_cooldown_left > 0.0)
			if _cooldown_left <= 0.0 and status_label == null and "text" in send_button:
				send_button.set("text", _default_send_text)


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return

	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.ctrl_pressed or key_event.alt_pressed or key_event.meta_pressed:
		return

	var is_esc: bool = (key_event.physical_keycode == KEY_ESCAPE) or (key_event.keycode == KEY_ESCAPE)
	if is_esc and report_popup != null and report_popup.visible:
		_close_popup()
		get_viewport().set_input_as_handled()
		return

	# Не перехватываем O, пока игрок реально печатает в видимом текстовом поле
	if _is_typing_in_text_field():
		return

	# physical_keycode ловит O и на английской, и на русской раскладке (Щ)
	var is_o: bool = (key_event.physical_keycode == KEY_O) or (key_event.physical_keycode == KEY_NONE and key_event.keycode == KEY_O)
	if is_o:
		_toggle_report_button_visibility()
		get_viewport().set_input_as_handled()


func _is_typing_in_text_field() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var focus := vp.gui_get_focus_owner()
	if not is_instance_valid(focus) or not focus.is_visible_in_tree():
		return false
	return focus is LineEdit or focus is TextEdit


func _toggle_report_button_visibility() -> void:
	_button_hidden = not _button_hidden
	if toggle_button != null:
		toggle_button.visible = not _button_hidden


func _on_toggle_button_pressed() -> void:
	_play_click()
	if report_popup == null:
		return
	if report_popup.visible:
		_close_popup()
	else:
		_open_popup()


func _on_close_button_pressed() -> void:
	_play_click()
	_close_popup()


func _open_popup() -> void:
	_popup_session_id += 1
	if not _sending and _cooldown_left <= 0.0:
		_set_status("")
	if report_popup != null:
		report_popup.visible = true


func _close_popup() -> void:
	_popup_session_id += 1
	_release_all_focus()
	if report_popup != null:
		report_popup.visible = false


func _on_popup_visibility_changed() -> void:
	# Страховка: если панель скрыли снаружи (в обход _close_popup), всё равно сбрасываем фокус
	if report_popup != null and not report_popup.visible and not _capturing_frame:
		_release_all_focus()


func _release_all_focus() -> void:
	var vp := get_viewport()
	if vp != null:
		var focus := vp.gui_get_focus_owner()
		if is_instance_valid(focus):
			focus.release_focus()
	if is_instance_valid(comment_input) and comment_input.has_focus():
		comment_input.release_focus()
	if is_instance_valid(tg_input) and tg_input.has_focus():
		tg_input.release_focus()
	_refocus_web_canvas()

func _refocus_web_canvas() -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("""
		(function () {
			function grab() {
				var c = document.getElementById('canvas');
				if (!c) return;
				var ae = document.activeElement;
				if (ae && ae !== c && typeof ae.blur === 'function') {
					try { ae.blur(); } catch (_) {}
				}
				if (c.tabIndex < 0) c.tabIndex = 0;
				try { window.focus(); } catch (_) {}
				try { c.focus({ preventScroll: true }); } catch (_) { c.focus(); }
			}
			grab();
			setTimeout(grab, 50);
			setTimeout(grab, 200);
		})();
	""")

func send_report() -> void:
	if _sending or _cooldown_left > 0.0:
		return
	if worker_url.is_empty():
		_set_status("Не указан URL воркера")
		return

	_play_click()
	_sending = true
	if send_button != null:
		send_button.disabled = true
	_set_status("Снимаю кадр...")

	# Сохраняем текущего владельца фокуса для диагностики, затем полностью его сбрасываем
	var vp := get_viewport()
	var last_focus: Control = vp.gui_get_focus_owner() if vp != null else null
	var last_focus_name: String = str(last_focus.get_path()) if is_instance_valid(last_focus) else "none"
	_release_all_focus()

	# 1. Прячем панель и кнопку репорта на 1 кадр, чтобы на скрине была чистая игра
	var session_before_await := _popup_session_id
	_capturing_frame = true

	var was_popup_visible := false
	if report_popup != null and report_popup.visible:
		was_popup_visible = true
		report_popup.visible = false

	var was_toggle_visible := false
	if toggle_button != null and toggle_button.visible:
		was_toggle_visible = true
		toggle_button.visible = false

	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		_capturing_frame = false
		_sending = false
		return

	var img: Image = null
	if get_viewport() != null and get_viewport().get_texture() != null:
		img = get_viewport().get_texture().get_image()

	# Возвращаем окно только если игрок не успел закрыть его во время ожидания кадра
	if was_popup_visible and report_popup != null and _popup_session_id == session_before_await:
		report_popup.visible = true
	if was_toggle_visible and toggle_button != null:
		toggle_button.visible = not _button_hidden
	_capturing_frame = false

	var screenshot_b64 := ""
	if img != null and not img.is_empty():
		if img.get_width() > 960:
			var scale_f := 960.0 / float(img.get_width())
			var new_h := maxi(1, int(round(img.get_height() * scale_f)))
			img.resize(960, new_h, Image.INTERPOLATE_NEAREST)
		var png_bytes: PackedByteArray = img.save_png_to_buffer()
		screenshot_b64 = Marshalls.raw_to_base64(png_bytes)

	# 2. Текущая сцена + пассажир (если мы сейчас в игровой будке)
	var scene_path := "unknown"
	var scene_file := "unknown"
	var cur_scene := get_tree().current_scene
	if cur_scene != null:
		scene_path = cur_scene.scene_file_path if not cur_scene.scene_file_path.is_empty() else str(cur_scene.name)
		scene_file = scene_path.get_file()

	var booth_person := _find_booth_person()
	var appearance: Dictionary = {}
	var summary_code := "scene:%s" % scene_file
	var mirrored := false
	var cur_state := -1

	if is_instance_valid(booth_person):
		var raw_app: Variant = booth_person.get("current_appearance")
		if raw_app is Dictionary:
			appearance = _stringify_colors(raw_app)
			# Храним seed строкой, чтобы JSON не округлял 64-битное число
			if appearance.has("seed"):
				appearance["seed"] = str(appearance["seed"])
		var raw_mirrored: Variant = booth_person.get("is_mirrored")
		if raw_mirrored != null:
			mirrored = bool(raw_mirrored)
		var raw_state: Variant = booth_person.get("state")
		if raw_state != null:
			cur_state = int(raw_state)

		if booth_person.has_method("get_bug_report_code"):
			summary_code += " | " + str(booth_person.call("get_bug_report_code"))
		elif not appearance.is_empty():
			var p: Dictionary = appearance.get("parts", {}) if appearance.get("parts", null) is Dictionary else {}
			var c: Dictionary = appearance.get("colors", {}) if appearance.get("colors", null) is Dictionary else {}
			summary_code += " | g:%s | H:%s B:%s E:%s M:%s | h:%scm (doc:%scm) | flip:%d | pal:%s/%s | seed:%s" % [
				str(appearance.get("gender", "?")),
				str(p.get("head", "?")),
				str(p.get("body", "?")),
				str(p.get("eyes", "?")),
				str(p.get("mouth", "?")),
				str(appearance.get("real_height_cm", "?")),
				str(appearance.get("doc_height_cm", "?")),
				1 if mirrored else 0,
				str(c.get("palette_tag", "?")),
				str(c.get("cloth_palette_tag", "?")),
				str(appearance.get("seed", "?")),
			]
	else:
		summary_code += " | no_passenger"

	# 2.5. Состояние паспорта на столе (для отлова пропавших/застрявших документов)
	var desk := _find_passport_desk()
	var passport_info := _collect_passport_info(desk)
	if bool(passport_info.get("has_doc", false)):
		summary_code += " | pass:%s(open:%d,out:%d,in:%d)" % [
			str(passport_info.get("country_id", "?")),
			1 if bool(passport_info.get("is_open", false)) else 0,
			1 if bool(passport_info.get("has_outer_tex", false)) else 0,
			1 if bool(passport_info.get("has_inner_tex", false)) else 0,
		]
	elif bool(passport_info.get("has_desk", false)):
		summary_code += " | pass:none"

	# 3. Комментарий и @username игрока
	var player_comment := ""
	if comment_input != null:
		player_comment = comment_input.text.strip_edges().left(500)

	var tg_contact := ""
	if tg_input != null:
		var raw_tg := tg_input.text.strip_edges()
		for prefix in ["https://t.me/", "http://t.me/", "t.me/"]:
			if raw_tg.to_lower().begins_with(prefix):
				raw_tg = raw_tg.substr(prefix.length())
		raw_tg = raw_tg.split("?")[0].split("/")[0].lstrip("@").strip_edges().left(64)
		if raw_tg != "":
			tg_contact = "@" + raw_tg

	var lines: PackedStringArray = [summary_code]
	if tg_contact != "":
		lines.append("TG игрока: " + tg_contact)
	if player_comment != "":
		lines.append("Проблема: " + player_comment)
	var summary := "\n".join(lines).left(950)

	var vp_size: Vector2i = get_viewport().size if get_viewport() != null else Vector2i.ZERO
	var payload := {
		"summary": summary,
		"screenshot_b64": screenshot_b64,
		"details": {
			"scene": scene_path,
			"summary": summary_code,
			"telegram": tg_contact,
			"comment": player_comment,
			"mirrored": mirrored,
			"booth_state": cur_state,
			"platform": OS.get_name(),
			"viewport": [vp_size.x, vp_size.y],
			"focus_owner": last_focus_name,
			"appearance": appearance,
			"passport": passport_info,
		}
	}

	var headers := PackedStringArray(["Content-Type: text/plain;charset=utf-8"])
	var err := _http.request(worker_url, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		_finish_send("Ошибка запуска запроса (%d)" % err, false)
	else:
		_set_status("Отправляю...")


func _find_booth_person() -> Node:
	var by_group := get_tree().get_first_node_in_group("booth_person")
	if is_instance_valid(by_group):
		return by_group
	var cur_scene := get_tree().current_scene
	if cur_scene != null:
		return cur_scene.find_child("BoothPerson", true, false)
	return null


func _find_passport_desk() -> PassportDesk:
	if is_instance_valid(passport_desk):
		return passport_desk
	var by_group := get_tree().get_first_node_in_group("passport_desk")
	if by_group is PassportDesk and is_instance_valid(by_group):
		return by_group as PassportDesk
	var cur_scene := get_tree().current_scene
	if cur_scene != null:
		var by_name := cur_scene.find_child("PassportDesk", true, false)
		if by_name is PassportDesk and is_instance_valid(by_name):
			return by_name as PassportDesk
		return _find_passport_desk_recursive(cur_scene)
	return null


func _find_passport_desk_recursive(node: Node) -> PassportDesk:
	if node is PassportDesk:
		return node as PassportDesk
	for child in node.get_children():
		var found := _find_passport_desk_recursive(child)
		if found != null:
			return found
	return null


func _collect_passport_info(desk: PassportDesk) -> Dictionary:
	var info: Dictionary = {"has_desk": is_instance_valid(desk)}
	if not is_instance_valid(desk):
		return info

	var doc: PassportDoc = desk.current_doc
	var p_data: Dictionary = desk.current_data
	info["has_doc"] = is_instance_valid(doc)
	info["country_id"] = str(p_data.get("country_id", ""))
	info["passport_seed"] = str(p_data.get("seed", "")) if p_data.has("seed") else ""
	info["discrepancies"] = _stringify_colors(p_data.get("discrepancies", []))
	info["awaiting_return"] = desk.is_awaiting_return()

	if is_instance_valid(doc):
		info["is_open"] = doc.is_open
		info["visible"] = doc.visible
		info["position"] = [doc.position.x, doc.position.y]
		info["modulate_a"] = doc.modulate.a
		info["has_outer_tex"] = is_instance_valid(doc.outer_view) and doc.outer_view.texture != null
		info["has_inner_tex"] = is_instance_valid(doc.bg) and doc.bg.texture != null
		info["outer_path"] = str(doc.layout.get("outer", ""))
		info["inner_path"] = str(doc.layout.get("inner", ""))

	return info


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and response_code >= 200 and response_code < 300:
		if comment_input != null:
			comment_input.text = ""
		if tg_input != null:
			tg_input.text = ""
		_finish_send("Репорт отправлен, спасибо!", true)
		if auto_close_delay_sec > 0.0 and report_popup != null and report_popup.visible:
			_auto_close_after_send(_popup_session_id)
	else:
		_finish_send("Не дошёл (res:%d, code:%d)" % [result, response_code], false)


func _auto_close_after_send(session_id: int) -> void:
	await get_tree().create_timer(auto_close_delay_sec).timeout
	if not is_inside_tree():
		return
	if session_id != _popup_session_id or _sending:
		return
	if report_popup != null and report_popup.visible:
		_close_popup()


func _finish_send(msg: String, success: bool) -> void:
	_sending = false
	_set_status(msg)
	if success:
		_cooldown_left = cooldown_sec
	elif send_button != null:
		send_button.disabled = false
	_release_all_focus()


func _set_status(text: String) -> void:
	if status_label != null:
		status_label.visible = not text.is_empty()
		status_label.text = text
	elif send_button != null and "text" in send_button:
		send_button.set("text", text if not text.is_empty() else _default_send_text)


func _stringify_colors(val: Variant) -> Variant:
	if val is Color:
		return "#" + (val as Color).to_html(false)
	if val is Dictionary:
		var out: Dictionary = {}
		for k in val.keys():
			out[str(k)] = _stringify_colors(val[k])
		return out
	if val is Array:
		var arr: Array = []
		for item in val:
			arr.append(_stringify_colors(item))
		return arr
	return val
