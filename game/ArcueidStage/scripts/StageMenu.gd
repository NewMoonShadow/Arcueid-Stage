extends RefCounted

const BAND := preload("res://assets/ui/settings/CONF_PARTS_ZC-2_part5.png")
const SKY := preload("res://assets/ui/settings/MENU_PARTS_ZC-12_part11.png")
const MOON := preload("res://assets/ui/settings/MENU_PARTS_ZC-12_part3.png")
const EDGE := preload("res://assets/ui/settings/MENU_PARTS_ZC-12_part15.png")
const GLINT := preload("res://assets/ui/settings/MENU_PARTS_ZC-12_part7.png")
const ICE := Color("#89efff")

static func art(parent: Control, texture: Texture2D, bounds: Rect2) -> TextureRect:
	var image := TextureRect.new()
	image.texture = texture
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.position = bounds.position
	image.size = bounds.size
	parent.add_child(image)
	return image

static func backdrop(panel: Control, caption: String, inset: Vector2) -> void:
	var sky := StyleBoxFlat.new()
	sky.bg_color = Color("#03132b")
	sky.content_margin_left = inset.x
	sky.content_margin_top = inset.y
	sky.content_margin_right = 106
	sky.content_margin_bottom = 92
	panel.add_theme_stylebox_override("panel", sky)
	var layer := Control.new()
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(layer)
	panel.move_child(layer, 0)
	art(layer, SKY, Rect2(-inset, Vector2(1920,1080)))
	art(layer, MOON, Rect2(-inset, Vector2(320,1080)))
	art(layer, EDGE, Rect2(Vector2(0,914) - inset, Vector2(1920,166))).modulate.a = 0.65
	art(layer, GLINT, Rect2(Vector2(0,115) - inset, Vector2(590,269)))
	art(layer, BAND, Rect2(Vector2(362,75) - inset, Vector2(1460,108))).modulate.a = 0.8
	var nameplate := Label.new()
	nameplate.text = caption
	nameplate.position = Vector2(0,137) - inset
	nameplate.size = Vector2(316,72)
	nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nameplate.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nameplate.add_theme_font_size_override("font_size", 39)
	nameplate.add_theme_color_override("font_color", ICE)
	nameplate.add_theme_color_override("font_outline_color", Color("#008aaa55"))
	nameplate.add_theme_constant_override("outline_size", 6)
	layer.add_child(nameplate)

static func archive(panel: PanelContainer, caption: String) -> void:
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop(panel, caption, Vector2(396, 90))
	var rows := panel.get_node("Rows") as VBoxContainer
	rows.add_theme_constant_override("separation", 20)
	var top := rows.get_node("Top") as HBoxContainer
	top.custom_minimum_size.y = 76
	var title := top.get_node("Headings/Title") as Label
	title.add_theme_font_size_override("font_size", 32)
	var kicker := top.get_node("Headings/Kicker") as Label
	kicker.add_theme_font_size_override("font_size", 17)
	kicker.add_theme_color_override("font_color", ICE)
	var close := top.get_node("Close" + panel.name.trim_suffix("Panel") + "Button") as Button
	close.text = "〈  返回"
	close.custom_minimum_size.x = 138
	var section := panel.name.trim_suffix("Panel")
	var note := rows.get_node(section + "Note") as Label
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 20)
	note.add_theme_color_override("font_color", Color("#c3d9ee"))
	var scroll := rows.get_node(section + "Scroll") as ScrollContainer
	scroll.follow_focus = true
	scroll.get_child(0).add_theme_constant_override("separation", 6)
	var footer := rows.get_node(section + "Footer") as HBoxContainer
	footer.get_child(0).add_theme_font_size_override("font_size", 20)
	footer.get_child(0).add_theme_color_override("font_color", ICE)

static func strip(tint: Color, accent: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = tint
	style.border_color = accent
	style.border_width_left = 3
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 15
	style.content_margin_bottom = 15
	return style

static func field(edit: LineEdit) -> void:
	for state in ["normal", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("#051634da")
		box.border_width_bottom = 2
		box.border_color = ICE if state == "focus" else Color("#5283ac")
		box.content_margin_left = 20
		box.content_margin_right = 20
		edit.add_theme_stylebox_override(state, box)
	edit.custom_minimum_size.y = 52
	edit.add_theme_font_size_override("font_size", 23)

static func rail(button: Button) -> void:
	button.material = null
	button.flat = false
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box := StyleBoxTexture.new()
		box.texture = BAND
		box.modulate_color.a = 0.52 if state == "normal" else (0.25 if state == "disabled" else 1.0)
		box.content_margin_left = 18
		box.content_margin_right = 18
		button.add_theme_stylebox_override(state, box)
	button.add_theme_color_override("font_hover_color", ICE)
	button.add_theme_color_override("font_focus_color", ICE)
