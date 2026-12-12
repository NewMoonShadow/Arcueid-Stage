extends TabContainer

const UI := preload("res://scripts/UiStyle.gd")
const OPTIONS := preload("res://assets/ui/settings/CONF_PARTS_ZC-2_part2.png")
const CYAN := Color("#53faff")
var voice := preload("res://scripts/VoiceModelSettings.gd").new()
var api := preload("res://scripts/ModelApiSettings.gd").new()
var navigation: Array[Button] = []
var heading: Label
var surface: TextureRect
var marker: TextureRect
var titles: Array[String] = []

func _slice(texture: Texture2D, region: Rect2) -> AtlasTexture:
	var part := AtlasTexture.new()
	part.atlas = texture
	part.region = region
	part.filter_clip = true
	return part

func _image(parent: Control, texture: Texture2D, bounds: Rect2) -> TextureRect:
	var image := TextureRect.new()
	image.texture = texture
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.position = bounds.position
	image.size = bounds.size
	parent.add_child(image)
	return image

func install(panel: PanelContainer, rows: VBoxContainer, story := false) -> void:
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var screen := Control.new()
	panel.add_child(screen)
	rows.reparent(screen, false)
	_image(screen, preload("res://assets/ui/settings/MENU_PARTS_ZC-12_part11.png"), Rect2(0,0,1920,1080))
	_image(screen, preload("res://assets/ui/settings/CONF_PARTS_ZC-2_part4.png"), Rect2(319,0,1601,1080))
	_image(screen, preload("res://assets/ui/settings/MENU_PARTS_ZC-12_part3.png"), Rect2(0,0,320,1080))
	_image(screen, preload("res://assets/ui/settings/MENU_PARTS_ZC-12_part19.png"), Rect2(0,0,1920,104))
	_image(screen, preload("res://assets/ui/settings/MENU_PARTS_ZC-12_part15.png"), Rect2(0,914,1920,166))
	_image(screen, _slice(preload("res://assets/ui/settings/MENU_PARTS_ZC-12_part2.png"), Rect2(502,231,161,86)), Rect2(73,119,174,93))
	_image(screen, preload("res://assets/ui/settings/MENU_PARTS_ZC-12_part7.png"), Rect2(0,112,610,278))
	marker = _image(screen, preload("res://assets/ui/settings/MENU_PARTS_ZC-12_part8.png"), Rect2(47,0,225,57))
	_image(screen, preload("res://assets/ui/settings/CONF_PARTS_ZC-2_part5.png"), Rect2(410,134,1417,73))
	var base := preload("res://assets/ui/settings/CONF_PARTS_ZC-2_part10.png")
	surface = _image(screen, _slice(base, Rect2(248,62,1168,143)), Rect2(417,196,1402,734))
	screen.move_child(rows, -1)
	rows.position = Vector2(446, 143)
	rows.size = Vector2(1344, 755)
	rows.add_theme_constant_override("separation", 35)
	var top := rows.get_node("Top")
	heading = top.get_node("Headings/Title")
	top.get_node("Headings/Kicker").hide()
	var close := top.get_child(1) as Button
	close.reparent(screen, false)
	close.text = "〈  返回"
	close.position = Vector2(52, 904)
	close.size = Vector2(212, 68)
	UI.text_button(close, 26)
	tabs_visible = false
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	use_hidden_tabs_for_min_size = false
	rows.add_child(self)
	if story:
		var page := VBoxContainer.new()
		page.add_theme_constant_override("separation", 34)
		_add_page(screen, "系统设置", "故事偏好　／　当前存档", page, 0)
		for item in ["SettingsDescription", "SettingsGrid", "VoiceEnabled", "SettingsFooter"]:
			rows.get_node(item).reparent(page)
		var grid := page.get_node("SettingsGrid") as GridContainer
		for cell in grid.get_children():
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.add_theme_constant_override("separation", 14)
		grid.size_flags_vertical = Control.SIZE_FILL
		grid.add_theme_constant_override("h_separation", 60)
		grid.add_theme_constant_override("v_separation", 40)
		page.get_node("SettingsDescription").text = "设定你在故事中的身份与称呼。"
		page.get_node("SettingsFooter/CloseSettingsDoneButton").hide()
	_add_page(screen, "声音设置", "语音模型　／　所有存档共用", voice, 1)
	_add_page(screen, "对话接口", "大模型 API　／　所有存档共用", api, -1)
	voice.get_child(0).hide()
	tab_changed.connect(_select)
	_select(0)
	_style.call_deferred(panel)

func _add_page(screen: Control, caption: String, title: String, content: Control, sprite: int) -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	var index := navigation.size()
	var button := Button.new()
	button.position = Vector2(35, 310 + index * 106)
	button.size = Vector2(250, 84)
	button.flat = true
	button.tooltip_text = caption
	screen.add_child(button)
	UI.text_button(button, 28)
	navigation.append(button)
	titles.append(title)
	if sprite >= 0:
		var art := _image(button, OPTIONS, Rect2(44,0,162,84))
		var update := func() -> void:
			var col := 2 if current_tab == index else (1 if button.is_hovered() or button.has_focus() else 0)
			art.texture = _slice(OPTIONS, Rect2(23 + col * 199, 6 + sprite * 86, 162, 84))
		button.mouse_entered.connect(update)
		button.mouse_exited.connect(update)
		button.focus_entered.connect(update)
		button.focus_exited.connect(update)
		tab_changed.connect(update.unbind(1))
		update.call()
	else:
		var label := Label.new()
		label.name = "Caption"
		label.text = caption
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 28)
		button.add_child(label)
		label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var highlight := func() -> void:
			var lit := current_tab == index or button.is_hovered() or button.has_focus()
			label.add_theme_color_override("font_color", CYAN if lit else Color.WHITE)
			label.add_theme_color_override("font_outline_color", Color("#00899888") if lit else Color.TRANSPARENT)
			label.add_theme_constant_override("outline_size", 5)
		button.mouse_entered.connect(highlight)
		button.mouse_exited.connect(highlight)
		button.focus_entered.connect(highlight)
		button.focus_exited.connect(highlight)
		tab_changed.connect(highlight.unbind(1))
		highlight.call()
	button.pressed.connect(func() -> void: current_tab = index)

func _select(index: int) -> void:
	heading.text = titles[index]
	marker.position.y = navigation[index].position.y + 52
	surface.size.y = 734 if index == navigation.size() - 1 else 588

func _style(panel: PanelContainer) -> void:
	var sky := StyleBoxFlat.new()
	sky.bg_color = Color("#031532")
	panel.add_theme_stylebox_override("panel", sky)
	for button in navigation:
		button.material = null
		button.scale = Vector2.ONE
	heading.add_theme_font_size_override("font_size", 26)
	voice.add_theme_constant_override("separation", 36)
	for label in find_children("*", "Label", true, false):
		if api.is_ancestor_of(label):
			continue
		label.add_theme_font_size_override("font_size", 24)
		label.add_theme_color_override("font_color", Color("#e0efff"))
	for bar in find_children("*", "HBoxContainer", true, false):
		if not api.is_ancestor_of(bar):
			bar.add_theme_constant_override("separation", 56)
	for field in find_children("*", "Control", true, false):
		if field is Button and not field is OptionButton and not field is CheckButton:
			field.add_theme_font_size_override("font_size", 23)
			if field.get_parent() is HBoxContainer:
				field.material = null
				field.flat = false
				if api.is_ancestor_of(field):
					field.custom_minimum_size = Vector2(206, 62)
				for state in ["normal", "hover", "pressed", "focus", "disabled"]:
					var face := StyleBoxTexture.new()
					face.texture = preload("res://assets/ui/settings/CONF_PARTS_ZC-2_part5.png")
					face.content_margin_left = 30
					face.content_margin_right = 30
					face.content_margin_top = 7
					face.content_margin_bottom = 7
					face.modulate_color.a = 0.4 if state == "disabled" else (0.8 if state == "normal" else 1.0)
					field.add_theme_stylebox_override(state, face)
		if field is LineEdit or field is OptionButton:
			field.add_theme_font_size_override("font_size", 23)
			field.custom_minimum_size.y = 60 if api.is_ancestor_of(field) else 48
			for state in ["normal", "hover", "pressed", "focus"]:
				var box := StyleBoxFlat.new()
				box.bg_color = Color("#16407666")
				box.content_margin_left = 18
				box.content_margin_right = 18
				box.border_color = Color("#537fa4") if state == "normal" else CYAN
				box.border_width_bottom = 1
				field.add_theme_stylebox_override(state, box)
