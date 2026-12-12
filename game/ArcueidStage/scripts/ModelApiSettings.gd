extends VBoxContainer

const UI := preload("res://scripts/UiStyle.gd")
var provider: OptionButton
var address: LineEdit
var model: LineEdit
var key: LineEdit
var status: Label
var save_button: Button
var test_button: Button
var loaded := false
var busy := false
var generation := 0

var hint_title := Label.new()
var hint := Label.new()
var form := VBoxContainer.new()
var captions: Array[Label] = []

func _ready() -> void:
	add_theme_constant_override("separation", 34)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 46)
	body.custom_minimum_size.y = 425
	add_child(body)
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 34)
	body.add_child(form)
	var divider := ColorRect.new()
	divider.color = Color("#5082b786")
	divider.custom_minimum_size.x = 1
	body.add_child(divider)
	var notes := VBoxContainer.new()
	notes.custom_minimum_size.x = 384
	notes.add_theme_constant_override("separation", 18)
	body.add_child(notes)
	notes.add_child(hint_title)
	hint_title.add_theme_font_size_override.call_deferred("font_size", 25)
	hint_title.add_theme_color_override("font_color", Color("#65efff"))
	var line := TextureRect.new()
	line.texture = preload("res://assets/ui/settings/MENU_PARTS_ZC-12_part8.png")
	line.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	line.custom_minimum_size.y = 16
	notes.add_child(line)
	notes.add_child(hint)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_constant_override("line_spacing", 9)
	hint.add_theme_font_size_override.call_deferred("font_size", 21)
	hint.add_theme_color_override("font_color", Color("#c1d9f3"))
	hint.size_flags_vertical = Control.SIZE_EXPAND_FILL

	provider = OptionButton.new()
	for title in ["自定义 / OpenAI 兼容", "DeepSeek", "OpenAI"]:
		provider.add_item(title)
	_row("服务平台", provider, "选择服务平台", "用于角色对话和日语补译。请选择支持 OpenAI Chat Completions 的服务。\n\n选择预设会填写服务地址，模型和密钥需自行填写。")
	provider.item_selected.connect(_preset)
	address = _field("服务地址", "例如 https://api.deepseek.com", "服务地址  /  Base URL", "复制平台文档中的 Base URL，保留 /v1 等前缀。\n\n请勿添加 /chat/completions，也不要使用聊天网页的网址。")
	model = _field("模型名称", "填写完整的模型 ID", "模型名称  /  Model ID", "请使用平台文档中的模型 ID，注意大小写。网页上的显示名称可能与模型 ID 不同。\n\n切换平台时请同时更换密钥。")
	key = _field("访问密钥", "首次填写，留空保留已存密钥", "访问密钥  /  API Key", "请在平台控制台创建 API Key。不要输入账号密码。\n\n密钥以明文保存在本机 Core 配置中，不写入故事存档。请勿分享配置文件。")
	key.secret = true
	var show_key := CheckButton.new()
	show_key.text = "显示本次输入的密钥"
	show_key.size_flags_horizontal = Control.SIZE_SHRINK_END
	show_key.toggled.connect(func(enabled: bool) -> void: key.secret = not enabled)
	form.add_child(show_key)
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree():
			show_key.button_pressed = false
	)
	var help := _button(notes, "查看配置指南  〉", _toggle_guide)
	help.name = "Help"
	help.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var rule := ColorRect.new()
	rule.custom_minimum_size.y = 1
	rule.color = divider.color
	add_child(rule)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 24)
	add_child(buttons)
	status = Label.new()
	status.text = "正在加载当前配置…"
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_color_override("font_color", Color("#82eeff"))
	status.add_theme_font_size_override.call_deferred("font_size", 22)
	buttons.add_child(status)
	test_button = _button(buttons, "▷  测试连接", _test)
	save_button = _button(buttons, "保存配置", _save)
	var notice := Label.new()
	notice.text = "密钥仅在本机明文保存。测试会向上方地址发送请求，可能产生费用。测试成功后仍需保存。"
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notice.add_theme_font_size_override.call_deferred("font_size", 19)
	notice.add_theme_color_override("font_color", Color("#afc3df"))
	add_child(notice)
	var guide := VBoxContainer.new()
	guide.name = "Guide"
	guide.visible = false
	add_child(guide)
	var instructions := Label.new()
	instructions.name = "GuideNote"
	instructions.text = "1. 在服务商的 API 平台注册账号，开通 API 并检查余额 / 额度。聊天会员与 API 额度可能分别计费。\n2. 在 API Keys 页面创建密钥，复制到上方密钥栏。\n3. 从官方文档复制 Base URL 和模型 ID；选择预设只会填写地址，模型请按平台当前列表填写。\n4. 点击测试连接；成功后点击保存 API 配置。角色语音仍使用原本的本机语音服务。\n\nDeepSeek 示例地址：https://api.deepseek.com；模型 ID 请查下方官方指南。\nOpenAI 示例地址：https://api.openai.com/v1；选支持 Chat Completions、流式输出及 temperature / top_p 的模型。\n第三方平台：选自定义，填写平台的 OpenAI 兼容地址及模型 ID。仅有 Anthropic Messages 或 Responses 接口的平台不能直接使用。\n本机模型：地址可填 http://127.0.0.1:端口/v1；无鉴权服务在密钥栏填 local 占位。\n\n常见问题：401 检查密钥；403 检查权限；404 检查地址和模型 ID；429 检查额度 / 限流；超时检查网络。测试成功只确认接口可用，角色输出与多角色格式仍取决于模型能力。\n如程序启动时为西耶尔单独配置过模型环境变量，它仍使用独立配置。"
	instructions.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	instructions.add_theme_font_size_override.call_deferred("font_size", 21)
	instructions.add_theme_constant_override("line_spacing", 6)
	guide.add_child(instructions)
	_button(guide, "DeepSeek 官方配置指南 ↗", func() -> void: OS.shell_open("https://api-docs.deepseek.com/"))
	_button(guide, "OpenAI 官方 API 文档 ↗", func() -> void: OS.shell_open("https://developers.openai.com/api/reference/chat-completions/overview"))
	_button(guide, "返回配置  ↑", _toggle_guide)
	_set_busy(false)

func _toggle_guide() -> void:
	var guide := get_node("Guide") as VBoxContainer
	guide.visible = not guide.visible
	var help := hint.get_parent().get_node("Help") as Button
	help.text = "收起配置指南  〈" if guide.visible else "查看配置指南  〉"
	if guide.visible:
		var scroll := get_parent() as ScrollContainer
		await get_tree().process_frame
		scroll.scroll_vertical = int(guide.position.y - 100)
	else:
		(get_parent() as ScrollContainer).scroll_vertical = 0
		help.grab_focus()

func _row(title: String, field: Control, topic: String, description: String) -> void:
	var row := HBoxContainer.new()
	form.add_child(row)
	var caption := Label.new()
	caption.text = title
	caption.custom_minimum_size.x = 186
	caption.add_theme_font_size_override.call_deferred("font_size", 25)
	captions.append(caption)
	row.add_child(caption)
	field.custom_minimum_size.y = 60
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	var explain := func() -> void:
		hint_title.text = topic
		hint.text = description
		for item in captions:
			item.add_theme_color_override("font_color", Color("#6cf7ff") if item == caption else Color("#ebf3ff"))
	field.focus_entered.connect(explain)
	field.mouse_entered.connect(explain)
	if captions.size() == 1:
		explain.call()

func _field(title: String, placeholder: String, topic: String, description: String) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = placeholder
	_row(title, field, topic, description)
	return field

func _button(parent: Node, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	parent.add_child(button)
	UI.text_button(button, UI.BUTTON_BODY_SIZE)
	button.pressed.connect(action)
	return button

func refresh() -> void:
	if busy:
		return
	generation += 1
	var ticket := generation
	loaded = false
	_set_busy(true)
	status.text = "正在加载当前配置…"
	ApiClient.request_json(HTTPClient.METHOD_GET, "/api/v2/settings/model", {}, func(ok: bool, data) -> void:
		if not is_instance_valid(self) or ticket != generation:
			return
		loaded = ok and data is Dictionary
		if loaded:
			address.text = str(data.get("base_url", ""))
			model.text = str(data.get("model", ""))
			key.text = ""
			provider.select(1 if str(data.get("provider")) == "deepseek" else 0)
			status.text = "已配置密钥；留空可保留。" if data.get("has_api_key", false) else "尚未配置密钥，请先填写。"
			if data.get("ciel_override", false):
				status.text += " 西耶尔使用启动时的独立配置。"
		else:
			status.text = "无法读取配置，请检查 Core 连接后重新打开设置。"
		_set_busy(false)
	)

func _preset(index: int) -> void:
	if index == 1:
		address.text = "https://api.deepseek.com"
	elif index == 2:
		address.text = "https://api.openai.com/v1"
	status.text = "请按服务商当前文档填写模型 ID，并确认密钥属于这个服务商。"

func _payload() -> Dictionary:
	return {"provider": "deepseek" if provider.selected == 1 else "openai-compatible", "base_url": address.text.strip_edges(), "model": model.text.strip_edges(), "api_key": key.text.strip_edges()}

func _set_busy(value: bool) -> void:
	busy = value
	for button in [save_button, test_button]:
		button.disabled = value or not loaded
	provider.disabled = value
	for field in [address, model, key]:
		field.editable = not value

func _save() -> void:
	_submit(HTTPClient.METHOD_PUT, "/api/v2/settings/model", true)

func _test() -> void:
	_submit(HTTPClient.METHOD_POST, "/api/v2/settings/model/test", false)

func _submit(method: int, path: String, saving: bool) -> void:
	var body := _payload()
	if str(body.base_url).is_empty() or str(body.model).is_empty():
		status.text = "请先填写服务地址和模型 ID。"
		return
	_set_busy(true)
	status.text = "正在保存…" if saving else "正在测试连接…"
	ApiClient.request_json(method, path, body, func(ok: bool, data) -> void:
		if not is_instance_valid(self):
			return
		_set_busy(false)
		if not ok or not (data is Dictionary):
			status.text = str(data.get("detail", "请求失败，请检查 Core 连接。")) if data is Dictionary else "请求失败，请检查 Core 连接。"
		elif saving:
			key.text = ""
			status.text = "API 配置已保存，后续请求生效。"
		else:
			status.text = str(data.get("message", "测试未返回结果。"))
	)
