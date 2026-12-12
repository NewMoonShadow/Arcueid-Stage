extends Control

@onready var moon: TextureRect = $Moon
@onready var halo: ColorRect = $MoonHalo
@onready var stars: Control = $Starfield
@onready var logo: Control = $Logo
@onready var menu: Control = $Menu

var elapsed := 0.0
var intro_finished := false
var menu_positions: Dictionary = {}
var changing_scene := false
const BUTTON_FEEDBACK := preload("res://scripts/ButtonFeedback.gd")
const UI_STYLE := preload("res://scripts/UiStyle.gd")
var menu_disabled: Dictionary = {}
var intro_tween: Tween
var intro_started := false
var exit_tween: Tween


func _ready() -> void:
    theme = UI_STYLE.THEME
    moon.pivot_offset = moon.size * 0.5
    halo.pivot_offset = halo.size * 0.5
    logo.modulate.a = 0.0
    logo.position.y -= 15.0
    moon.modulate.a = 0.0
    stars.modulate.a = 0.0
    for child in menu.get_children():
        if child is Button:
            var button := child as Button
            button.pivot_offset = button.size * 0.5
            menu_positions[button] = button.position
            button.modulate.a = 0.0
            button.position.y += 17.0
            UI_STYLE.text_button(button)
            BUTTON_FEEDBACK.install(button).enabled = false
            menu_disabled[button] = button.disabled
            button.disabled = true
    $Menu/SettingsButton.pressed.connect(_open_settings)
    $Menu/TeacherButton.pressed.connect(_open_scene.bind("res://scenes/Teacher.tscn"))
    $Menu/ParkButton.pressed.connect(_open_scene.bind("res://scenes/Park.tscn"))
    $Menu/ParkSequenceButton.pressed.connect(_open_park.bind(false))
    $Menu/ParkContinueButton.pressed.connect(_open_park.bind(true))
    menu_disabled[$Menu/ParkContinueButton] = not FileAccess.file_exists("user://park_dialogue_progress.json")
    $Menu/FreeParkButton.pressed.connect(_open_park.bind(false, true))
    $Menu/FreeContinueButton.pressed.connect(_open_park.bind(true, true))
    menu_disabled[$Menu/FreeContinueButton] = not FileAccess.file_exists("user://park_free_progress.json")
    SceneTransition.transition_failed.connect(_on_transition_failed)
    if SceneTransition.busy:
        _play_intro()
    await $BGM.start_when_visible()
    if is_inside_tree() and not changing_scene and not intro_started:
        _play_intro()


func _open_scene(path: String) -> void:
    if changing_scene or SceneTransition.busy:
        return
    changing_scene = true
    var chapter := {"kind": "LESSON", "number": "1", "title": "教教我吧，爱尔奎特老师"} if path.ends_with("Teacher.tscn") else {"kind": "DAY", "number": "1", "title": "公园前的阻拦"}
    if path.ends_with("ParkSequence.tscn"):
        chapter = {"kind": "DAY", "number": "9", "title": "空之弓Ⅰ · 自由演绎" if AppState.park_entry_mode.begins_with("free_") else "空之弓Ⅰ · 公园演出"}
    SceneTransition.change_to(path, chapter)

func _open_park(resume: bool, free_route := false) -> void:
    if changing_scene or SceneTransition.busy:
        return
    AppState.park_entry_mode = ("free_continue" if resume else "free_start") if free_route else ("continue" if resume else "start")
    _open_scene("res://scenes/ParkSequence.tscn")


func _on_transition_failed(path: String, error: int) -> void:
    changing_scene = false
    if path.ends_with("ParkSequence.tscn"):
        AppState.park_entry_mode = "start"
    push_error("无法打开场景 %s：%s" % [path, error_string(error)])


func _process(delta: float) -> void:
    elapsed += delta
    if changing_scene:
        return
    moon.scale = Vector2.ONE * (1.0 + sin(elapsed * 0.54) * 0.006)
    halo.scale = Vector2.ONE * (1.0 + sin(elapsed * 0.46) * 0.025)
    halo.modulate.a = 0.86 + sin(elapsed * 0.57) * 0.10


func _play_intro() -> void:
    intro_started = true
    intro_tween = create_tween().set_parallel(true)
    var tween := intro_tween
    tween.tween_property(stars, "modulate:a", 1.0, 1.5).set_trans(Tween.TRANS_SINE)
    tween.tween_property(moon, "modulate:a", 1.0, 1.25).set_delay(0.12).set_trans(Tween.TRANS_SINE)
    tween.tween_property(logo, "modulate:a", 1.0, 0.85).set_delay(0.58).set_trans(Tween.TRANS_SINE)
    tween.tween_property(logo, "position:y", logo.position.y + 15.0, 0.85).set_delay(0.58).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
    var index := 0
    for child in menu.get_children():
        if child is Button:
            var button := child as Button
            var target: Vector2 = menu_positions[button]
            var delay := 1.08 + index * 0.11
            tween.tween_property(button, "modulate:a", 1.0, 0.48).set_delay(delay).set_trans(Tween.TRANS_SINE)
            tween.tween_property(button, "position:y", target.y, 0.48).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
            index += 1
    tween.finished.connect(func() -> void:
        intro_finished = true
        for button in menu_positions:
            button.disabled = bool(menu_disabled[button])
            button.get_node("ButtonFeedback").enabled = true
            button.get_node("ButtonFeedback")._hover(true)
    )


func _prepare_scene_exit() -> void:
    if intro_tween:
        intro_tween.kill()
    exit_tween = create_tween().set_parallel(true)
    var tween := exit_tween
    tween.tween_property(menu, "modulate:a", 0.0, 0.22).set_trans(Tween.TRANS_SINE)
    tween.tween_property(menu, "position:y", menu.position.y + 10.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
    tween.tween_property(logo, "modulate:a", 0.0, 0.32).set_trans(Tween.TRANS_SINE)
    tween.tween_property(moon, "scale", Vector2.ONE * 1.055, 0.4).set_trans(Tween.TRANS_SINE)
    tween.tween_property(halo, "scale", Vector2.ONE * 1.07, 0.4).set_trans(Tween.TRANS_SINE)


func _cancel_scene_exit() -> void:
    if exit_tween:
        exit_tween.kill()
    menu.modulate.a = 1.0
    menu.position.y -= 10.0
    logo.modulate.a = 1.0
    changing_scene = false


var settings_layer: ColorRect
const SETTINGS_TABS := preload("res://scripts/SettingsTabs.gd")
var settings_tabs: SETTINGS_TABS

func _open_settings() -> void:
    if changing_scene:
        return
    if not settings_layer:
        settings_layer = ColorRect.new()
        settings_layer.color = Color("#010a2088")
        add_child(settings_layer)
        settings_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
        var panel := PanelContainer.new()
        settings_layer.add_child(panel)
        var rows := VBoxContainer.new()
        rows.add_theme_constant_override("separation", 15)
        panel.add_child(rows)
        var top := HBoxContainer.new()
        top.name = "Top"
        rows.add_child(top)
        var headings := VBoxContainer.new()
        headings.name = "Headings"
        headings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        top.add_child(headings)
        for caption in ["Title", "Kicker"]:
            var label := Label.new()
            label.name = caption
            headings.add_child(label)
        var close := Button.new()
        close.text = "返回"
        top.add_child(close)
        UI_STYLE.text_button(close)
        close.pressed.connect(_close_settings)
        settings_tabs = SETTINGS_TABS.new()
        settings_tabs.install(panel, rows)
    menu.hide()
    logo.hide()
    settings_layer.show()
    settings_tabs.voice.refresh()
    settings_tabs.api.refresh()
    settings_tabs.navigation[settings_tabs.current_tab].grab_focus()

func _close_settings() -> void:
    settings_layer.hide()
    menu.show()
    logo.show()
    $Menu/SettingsButton.grab_focus()

func _unhandled_input(event: InputEvent) -> void:
    if settings_layer and settings_layer.visible and event.is_action_pressed("ui_cancel"):
        _close_settings()
        get_viewport().set_input_as_handled()
