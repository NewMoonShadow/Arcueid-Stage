extends RefCounted

# Original UI parts supplied in the project's UI folder.
const TEACHER_BUBBLE := preload("res://assets/ui/classroom/teacher-bubble.png")
const NECO_BUBBLE := preload("res://assets/ui/classroom/neco-bubble.png")
const UI_STYLE := preload("res://scripts/UiStyle.gd")
const MENU := preload("res://scripts/StageMenu.gd")

static func apply(stage) -> void:
	stage.theme = UI_STYLE.THEME
	var board := stage.get_node("SceneInfo") as VBoxContainer
	_place(board, Rect2(0.062, 0.255, 0.31, 0.16))
	board.add_theme_constant_override("separation", 13)
	board.get_node("Eyebrow").text = "A F T E R   S C H O O L      /      放 課 後"
	board.get_node("SceneRule").hide()
	board.get_node("SceneSubtitle").hide()
	stage.get_node("ClassroomHeader").hide()
	stage.get_node("TopBar").hide()
	stage.get_node("ToolRail").hide()

	# Keep the close framing, with the actors flanking the central dialogue column.
	stage.get_node("/root/StageDirector").set_portrait_bounds(Rect2(0.41, 0.09, 0.70, 1.50))
	_place(stage.get_node("%ArcueidBubble"), Rect2(0.315, 0.405, 0.345, 0.235))
	_place(stage.get_node("%NecoPortrait"), Rect2(0.045, 0.625, 0.14, 0.28))
	_place(stage.get_node("%NecoBubble"), Rect2(0.195, 0.665, 0.345, 0.155))
	_bubble(stage.get_node("%ArcueidBubble"), TEACHER_BUBBLE, 78, 65, 65, 35)
	_bubble(stage.get_node("%NecoBubble"), NECO_BUBBLE, 44, 34, 42, 25)
	stage.get_node("ArcueidBubble/Rows/Name").text = "アルクェイド  /  爱尔奎特"
	stage.get_node("NecoBubble/NecoBubbleRows/NecoName").text = "ネコアルク  /  猫姬"
	for line in [stage.get_node("%ArcueidLine"), stage.get_node("%NecoLine")]:
		line.add_theme_font_size_override("font_size", UI_STYLE.BODY_SIZE)
		line.add_theme_color_override("font_color", Color("#f0f7ff"))
		line.add_theme_constant_override("line_spacing", 6)
	stage.get_node("%ArcueidScroll").custom_minimum_size.y = 105
	stage.get_node("%NecoScroll").custom_minimum_size.y = 72
	for scroll in [stage.get_node("%ArcueidScroll"), stage.get_node("%NecoScroll")]:
		_scroll_style(scroll)

	var dock := _shade(stage, Vector2.DOWN, Color("#010a20f5"))
	_place(dock, Rect2(0, 0.76, 1, 0.24))
	dock.z_index = 3
	for item in ["ClassroomSpeakerRow", "ChatDockButton", "DialogueLayer", "NecoPortrait"]:
		stage.get_node(item).z_index = 4
	stage.get_node("%MemoryButton").text = "对话记录"
	stage.get_node("%SettingsButton").text = "系统设置"
	stage.get_node("%ReturnButton").text = "返回标题"
	var status := stage.get_node("%StatusLabel") as Label
	status.reparent(stage, false)
	status.z_index = 4
	status.clip_text = true
	_place(status, Rect2(0.215, 0.958, 0.65, 0.032))
	status.add_theme_color_override("font_color", Color("#b5d7e9"))
	_place(stage.get_node("%ClassroomSpeakerRow"), Rect2(0.044, 0.902, 0.155, 0.052))
	stage.get_node("ClassroomSpeakerRow/Label").hide()
	stage.speaker_option.tooltip_text = "切换对话对象"
	stage.get_node("%CloseChatLogDoneButton").text = "返回课堂"
	stage.speaker_option.custom_minimum_size = Vector2(252, 50)
	_place(stage.chat_dock_button, Rect2(0.215, 0.896, 0.60, 0.058))
	_place(stage.dialogue_layer, Rect2(0.215, 0.896, 0.65, 0.058))
	stage.composer_rest_y = stage.dialogue_layer.position.y
	stage.send_button.text = "发送  ›"
	stage.get_node("%ChatLogButton").hide()
	for button in stage.find_children("*", "Button", true, false):
		var in_overlay: bool = stage.get_node("OverlayLayer").is_ancestor_of(button)
		UI_STYLE.scene_button(button, UI_STYLE.BUTTON_BODY_SIZE if in_overlay or button is OptionButton else UI_STYLE.BUTTON_ACTION_SIZE)
	stage.get_node("%SettingsButton").tooltip_text = "系统设置"
	stage.get_node("%ReturnButton").tooltip_text = "返回标题界面"
	stage.chat_log_panel.get_node("Rows/Top/Headings/Title").text = "对话记录"
	stage.chat_log_panel.get_node("Rows/Top/Headings/Kicker").text = "BACKLOG / CLASSROOM"
	stage.chat_log_panel.get_node("Rows/ChatLogNote").text = "按时间顺序记录你与爱尔奎特、猫姬的课堂对话。"
	stage.speaker_option.get_popup().theme = UI_STYLE.THEME
	UI_STYLE.typography(stage)
	var serif := SystemFont.new()
	serif.font_names = PackedStringArray(["SimSun", "Noto Serif CJK SC", "serif"])
	for node in [stage.get_node("%SceneTitle"), stage.get_node("%ArcueidLine"), stage.get_node("%NecoLine"), stage.input_box, stage.chat_dock_button]:
		node.add_theme_font_override("font", serif)
	stage.get_node("%SceneTitle").add_theme_font_size_override("font_size", 39)
	stage.get_node("%SceneTitle").add_theme_color_override("font_color", Color("#f0fbff"))
	board.get_node("Eyebrow").add_theme_color_override("font_color", Color("#a6def2"))
	var chalk := _shade(board, Vector2.RIGHT, Color("#a9eaffcc"))
	chalk.flip_h = true
	chalk.custom_minimum_size.y = 2
	board.move_child(chalk, 2)
	for line in [stage.get_node("%ArcueidLine"), stage.get_node("%NecoLine")]:
		line.add_theme_color_override("font_shadow_color", Color("#000713ea"))
		line.add_theme_constant_override("shadow_offset_y", 2)
		line.add_theme_constant_override("shadow_offset_x", 1)
		line.add_theme_font_size_override("font_size", 25)
	_style_input.call_deferred(stage)
	stage.chat_dock_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var underline := _shade(stage.chat_dock_button, Vector2.RIGHT, Color("#b6edffcc"))
	underline.flip_h = true
	underline.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	underline.offset_top = -2
	_build_menu(stage, serif)

# Apply after Main's deferred archive and input styling.
static func _style_input(stage) -> void:
	if not is_instance_valid(stage): return
	UI_STYLE.text_button(stage.send_button)
	stage.input_box.add_theme_color_override("font_placeholder_color", Color("#cbdeedda"))
	stage.input_box.add_theme_color_override("caret_color", Color("#a6faff"))
	MENU.field(stage.input_box)
	for state in ["normal", "focus"]:
		var field := stage.input_box.get_theme_stylebox(state).duplicate() as StyleBoxFlat
		field.bg_color = Color("#03112477") if state == "focus" else Color("#030f214d")
		field.border_color = Color("#97f4ff") if state == "focus" else Color("#98c8de99")
		stage.input_box.add_theme_stylebox_override(state, field)

static func _shade(parent: Node, direction: Vector2, color: Color) -> TextureRect:
	var rect := TextureRect.new()
	parent.add_child(rect)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var ramp := GradientTexture2D.new()
	ramp.gradient = Gradient.new()
	ramp.gradient.colors = PackedColorArray([Color(color, 0), color])
	ramp.fill_to = direction
	ramp.width = 512
	ramp.height = 256
	rect.texture = ramp
	return rect

static func _build_menu(stage, serif: Font) -> void:
	var trigger := Button.new()
	stage.add_child(trigger)
	trigger.text = "设  置"
	trigger.name = "ClassroomMenuButton"
	trigger.z_index = 4
	trigger.focus_mode = Control.FOCUS_NONE
	trigger.tooltip_text = "右键 / Esc  打开课堂设置"
	UI_STYLE.text_button(trigger)
	_place(trigger, Rect2(0.886, 0.896, 0.085, 0.058))
	trigger.pressed.connect(stage._toggle_class_menu)
	var layer := ColorRect.new()
	stage.class_menu = layer
	layer.name = "ClassroomMenu"
	stage.add_child(layer)
	layer.z_index = 10
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.color = Color("#01061580")
	layer.hide()
	layer.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			layer.hide())
	var dusk := _shade(layer, Vector2.RIGHT, Color("#010e25ff"))
	_place(dusk, Rect2(0.32, 0, 0.68, 1))
	var rows := VBoxContainer.new()
	layer.add_child(rows)
	rows.name = "Options"
	rows.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	rows.offset_left = -562
	rows.offset_right = -86
	rows.offset_top = -154
	rows.offset_bottom = 424
	rows.add_theme_constant_override("separation", 18)
	var title := Label.new()
	rows.add_child(title)
	title.text = "课堂设置"
	title.add_theme_font_override("font", serif)
	title.add_theme_font_size_override("font_size", 42)
	var caption := Label.new()
	rows.add_child(caption)
	caption.text = "S Y S T E M    M E N U"
	caption.add_theme_font_size_override("font_size", 16)
	caption.add_theme_color_override("font_color", Color("#88dbfb"))
	var close := Button.new()
	close.text = "返回课堂"
	rows.add_child(close)
	var items: Array[Button] = [stage.get_node("%MemoryButton"), stage.get_node("%SaveButton"), stage.get_node("%SettingsButton"), stage.get_node("%ReturnButton"), close]
	for i in items.size():
		if i in [0, 3]:
			var rule := _shade(rows, Vector2.RIGHT, Color("#92e7ffad"))
			rule.flip_h = true
			rule.custom_minimum_size.y = 1
		var item := items[i]
		if item != close: item.reparent(rows, false)
		rows.move_child(item, -1)
		item.alignment = HORIZONTAL_ALIGNMENT_LEFT
		item.focus_mode = Control.FOCUS_ALL
		UI_STYLE.text_button(item, 26)
		item.add_theme_font_override("font", serif)
		item.custom_minimum_size = Vector2(0, 58)
		item.pressed.connect(layer.hide)
		item.mouse_entered.connect(item.grab_focus)
		var star := MENU.art(item, MENU.GLINT, Rect2(-138, -76, 482, 220))
		star.show_behind_parent = true
		star.hide()
		item.focus_entered.connect(star.show)
		item.focus_exited.connect(star.hide)
	for i in items.size():
		items[i].focus_previous = items[i].get_path_to(items[i - 1])
		items[i].focus_next = items[i].get_path_to(items[(i + 1) % items.size()])
		items[i].focus_neighbor_top = items[i].get_path_to(items[i - 1])
		items[i].focus_neighbor_bottom = items[i].get_path_to(items[(i + 1) % items.size()])

static func _place(control: Control, bounds: Rect2) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	control.anchor_left = bounds.position.x
	control.anchor_top = bounds.position.y
	control.anchor_right = bounds.end.x
	control.anchor_bottom = bounds.end.y
	control.offset_left = 0
	control.offset_top = 0
	control.offset_right = 0
	control.offset_bottom = 0

static func _bubble(panel: PanelContainer, texture: Texture2D, left: float, top: float, right: float, bottom: float) -> void:
	var style := StyleBoxTexture.new()
	style.texture = texture
	style.modulate_color = Color(0.78, 0.90, 1.0, 0.92)
	style.content_margin_left = left
	style.content_margin_top = top
	style.content_margin_right = right
	style.content_margin_bottom = bottom
	panel.add_theme_stylebox_override("panel", style)

static func _scroll_style(scroll: ScrollContainer) -> void:
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 5
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.35, 0.77, 0.91, 0.5)
		style.content_margin_left = 2
		style.content_margin_right = 2
		bar.add_theme_stylebox_override(state, style)
