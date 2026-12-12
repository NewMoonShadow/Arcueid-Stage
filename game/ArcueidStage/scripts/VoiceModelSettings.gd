extends VBoxContainer

const UI := preload("res://scripts/UiStyle.gd")

var engine_option: OptionButton
var speaker_note: Label
var status: Label
var test_button: Button
var save_button: Button
var preview_player: AudioStreamPlayer
var preview_request: HTTPRequest

var engine_ids: Array[String] = ["gpt_sovits", "sbv2_light"]
var engine_meta: Dictionary = {}
var loaded := false
var busy := false
var generation := 0

func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_note("语音模型 · 所有存档共用", UI.BODY_SIZE)
	_note("可随时切换完整版（原 WSL 链路）或轻量离线版（Windows 原生 ONNX），原有语音方案保持不动。")
	engine_option = OptionButton.new()
	engine_option.add_item("完整版语音（GPT-SoVITS v2Pro · 需 WSL，支持三角色）")
	engine_option.add_item("轻量离线语音（Style-Bert-VITS2 ONNX · Windows 原生）")
	add_child(engine_option)
	engine_option.item_selected.connect(_on_engine_selected)
	speaker_note = _note("正在读取各角色可用状态…")
	var buttons := HBoxContainer.new()
	add_child(buttons)
	test_button = _button(buttons, "测试爱尔奎特发音", _test)
	save_button = _button(buttons, "保存语音模型", _save)
	status = _note("正在加载当前语音模型配置…")
	_note("保存后立即对后续对话生效并重启保留。若某角色尚未配置轻量模型，发言时会自动提示原因并以文字继续。")
	preview_player = AudioStreamPlayer.new()
	add_child(preview_player)
	_set_busy(false)

func _note(text: String, font_size: int = UI.CAPTION_SIZE) -> Label:
	var label := Label.new()
	label.name = "VoiceModelNote"
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	add_child(label)
	return label

func _button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	parent.add_child(button)
	UI.text_button(button, UI.BUTTON_BODY_SIZE)
	button.pressed.connect(action)
	return button

func _selected_engine_id() -> String:
	var idx := engine_option.selected
	if idx >= 0 and idx < engine_ids.size():
		return engine_ids[idx]
	return "gpt_sovits"

func _select_engine_id(engine_id: String) -> void:
	var idx := engine_ids.find(engine_id)
	engine_option.select(idx if idx >= 0 else 0)
	_refresh_speaker_note()

func _refresh_speaker_note() -> void:
	var engine_id := _selected_engine_id()
	var info: Dictionary = engine_meta.get(engine_id, {})
	if info.is_empty():
		if engine_id == "sbv2_light":
			speaker_note.text = "轻量离线模式：纯 Windows 原生 ONNX 离线推理，无需 WSL 或显卡。"
		else:
			speaker_note.text = "完整版模式：沿用原有 WSL + GPT-SoVITS v2Pro 链路，支持爱尔奎特、猫姬、西耶尔全部角色。"
		return
	var speakers: Dictionary = info.get("speakers", {})
	var ready_names: Array[String] = []
	var missing_names: Array[String] = []
	for key in ["arcueid", "neco_arc", "ciel"]:
		var item: Dictionary = speakers.get(key, {})
		var label := str(item.get("label", key))
		if bool(item.get("available", false)):
			ready_names.append(label)
		else:
			missing_names.append(label)
	if missing_names.is_empty():
		if engine_id == "sbv2_light":
			speaker_note.text = "已就绪角色：%s（Windows 原生 ONNX，无需 WSL）。" % "、".join(ready_names)
		else:
			speaker_note.text = "支持角色：%s（沿用原有 WSL 链路）。" % "、".join(ready_names)
	else:
		var ready_text := "、".join(ready_names) if not ready_names.is_empty() else "无"
		speaker_note.text = "已就绪角色：%s｜暂未配置角色：%s（未配置角色将在对话中提示原因并仅显示文字）。" % [ready_text, "、".join(missing_names)]

func _on_engine_selected(_index: int) -> void:
	_refresh_speaker_note()
	status.text = "已选择新语音模型，请点击「保存语音模型」使其生效，或先点击「测试爱尔奎特发音」试听。"

func refresh() -> void:
	if busy:
		return
	generation += 1
	var ticket := generation
	loaded = false
	_set_busy(true)
	status.text = "正在加载当前语音模型配置…"
	ApiClient.request_json(HTTPClient.METHOD_GET, "/api/v2/settings/voice", {}, func(ok: bool, data) -> void:
		if not is_instance_valid(self) or ticket != generation:
			return
		loaded = ok and data is Dictionary
		if loaded:
			engine_meta.clear()
			for entry in data.get("engines", []):
				if entry is Dictionary and entry.has("id"):
					engine_meta[str(entry["id"])] = entry
			var current := str(data.get("voice_engine", "gpt_sovits"))
			_select_engine_id(current)
			var running := bool(data.get("sbv2_light_running", false))
			if current == "sbv2_light":
				status.text = "当前使用：轻量离线语音（Style-Bert-VITS2 ONNX%s）。" % (" · 服务运行中" if running else " · 首次发言或保存时自动启动")
			else:
				status.text = "当前使用：完整版语音（GPT-SoVITS v2Pro · 原链路）。"
		else:
			status.text = "无法读取语音模型配置，请检查 Core 连接后重试。"
			_refresh_speaker_note()
		_set_busy(false)
	)

func _save() -> void:
	if busy:
		return
	generation += 1
	var ticket := generation
	var chosen := _selected_engine_id()
	_set_busy(true)
	status.text = "正在切换并启动轻量离线语音服务…" if chosen == "sbv2_light" else "正在切回完整版语音（GPT-SoVITS v2Pro）…"
	ApiClient.request_json(HTTPClient.METHOD_PUT, "/api/v2/settings/voice", {"voice_engine": chosen}, func(ok: bool, data) -> void:
		if not is_instance_valid(self) or ticket != generation:
			return
		if ok and data is Dictionary and bool(data.get("ok", false)):
			for entry in data.get("engines", []):
				if entry is Dictionary and entry.has("id"):
					engine_meta[str(entry["id"])] = entry
			_select_engine_id(str(data.get("voice_engine", chosen)))
			status.text = str(data.get("message", "语音模型已切换并保存。"))
		else:
			var detail := str(data.get("detail", "")) if data is Dictionary else ""
			status.text = "切换失败：%s" % (detail if not detail.is_empty() else "请检查后端日志。")
		_set_busy(false)
	)

func _test() -> void:
	if busy:
		return
	generation += 1
	var ticket := generation
	var chosen := _selected_engine_id()
	_set_busy(true)
	status.text = "正在使用所选模型合成爱尔奎特试听句…"
	ApiClient.request_json(HTTPClient.METHOD_POST, "/api/v2/settings/voice/test", {"voice_engine": chosen}, func(ok: bool, data) -> void:
		if not is_instance_valid(self) or ticket != generation:
			return
		if ok and data is Dictionary and bool(data.get("ok", false)):
			status.text = str(data.get("message", "试听合成成功，正在播放。"))
			var audio_url := str(data.get("audio_url", ""))
			if not audio_url.is_empty():
				_play_preview(audio_url, ticket)
		else:
			var msg := str(data.get("message", data.get("detail", ""))) if data is Dictionary else ""
			status.text = msg if not msg.is_empty() else "试听合成失败，请检查语音服务状态。"
		_set_busy(false)
	)

func _play_preview(audio_path: String, ticket: int) -> void:
	if is_instance_valid(preview_request):
		preview_request.cancel_request()
		preview_request.queue_free()
	preview_request = HTTPRequest.new()
	preview_request.timeout = 20.0
	add_child(preview_request)
	var req := preview_request
	req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, bytes: PackedByteArray) -> void:
		req.queue_free()
		if not is_instance_valid(self) or ticket != generation:
			return
		if result != HTTPRequest.RESULT_SUCCESS or code != 200 or bytes.is_empty():
			return
		var stream := AudioStreamWAV.load_from_buffer(bytes)
		if stream != null:
			preview_player.stop()
			preview_player.stream = stream
			preview_player.play()
	)
	var url := audio_path if audio_path.begins_with("http") else AppState.core_url + audio_path
	if req.request(url) != OK:
		req.queue_free()

func _set_busy(value: bool) -> void:
	busy = value
	engine_option.disabled = value
	for button in [test_button, save_button]:
		button.disabled = value
