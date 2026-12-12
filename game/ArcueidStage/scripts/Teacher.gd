extends "res://scripts/Main.gd"

const TEACHER_SAVE_NAME := "教教我吧 · 爱尔奎特老师"
const CLASSROOM_STYLE := preload("res://scripts/ClassroomStyle.gd")
const UI_STYLE := preload("res://scripts/UiStyle.gd")
const DIALOGUE_DIRECTOR := preload("res://scripts/DialogueDirector.gd")
const NECO_ANIMATOR := preload("res://scripts/NecoAnimator.gd")

var neco_animator: Node
var dialogue_director: Node

var bond: Dictionary = {}
var invitation := Button.new()
var notes_only := CheckButton.new()
var replay := AudioStreamPlayer.new()
var replay_button: Button
var replay_serial := 0
var avatars: Dictionary = {}

var teacher_save_ready := false
var previous_stage_save: Dictionary = {}
var bubble_generation := 0
var bubble_running: Dictionary = {"arcueid": false, "neco_arc": false}
var bubble_audio_key := ""
var bubble_audio_done := false
const TEXT_ONLY_CHARACTER_SECONDS := 0.085
const STREAM_CHARACTER_SECONDS := 0.11
var classroom_revision := 0
var classroom_operation := false
var leaving_classroom := false
var restoring_progress := false
var progress_serial := 0
var progress_in_flight := false
var progress_dirty := false
var progress_timer: Timer
var confirmation: ConfirmationDialog
var confirmation_action: Callable
var checkpoint_records: Dictionary = {}
var class_menu: ColorRect
var menu_tween: Tween
var checkpoint_save_buttons: Array[Button] = []
var checkpoint_action_buttons: Array[Button] = []
var checkpoint_list_generation := 0

func _uses_story_cast() -> bool:
	return false

func _ready() -> void:
	previous_stage_save = {"id": AppState.save_id, "name": AppState.save_name, "identity_mode": AppState.identity_mode, "user_name": AppState.user_name}
	AppState.save_id = ""
	dialogue_director = DIALOGUE_DIRECTOR.new()
	add_child(dialogue_director)
	dialogue_director.segment_started.connect(_on_director_segment_started)
	dialogue_director.segment_finished.connect(_on_director_segment_finished)
	dialogue_director.turn_finished.connect(_on_director_turn_finished)
	super._ready()
	AudioController.controlled_playback = true
	AudioController.audio_prepared.connect(_on_audio_prepared)
	%ReturnButton.pressed.connect(_return_to_main)
	for button in [%ReturnButton]:
		button.add_theme_color_override("font_color", Color("#dceeff"))
		button.add_theme_stylebox_override("normal", _make_button_style(false))
		button.add_theme_stylebox_override("hover", _make_button_style(true))
	%SaveButton.visible = true
	%SaveButton.text = "存档 / 读档"
	%TeacherEntryButton.visible = false
	%MemoryButton.pressed.disconnect(_open_memory)
	%MemoryButton.pressed.connect(_open_chat_log)
	%MemoryButton.text = "01\n记录"
	identity_option.disabled = true
	var bubble_style := _make_row_style()
	bubble_style.content_margin_left = 16.0
	bubble_style.content_margin_right = 16.0
	bubble_style.content_margin_top = 12.0
	bubble_style.content_margin_bottom = 12.0
	%NecoBubble.add_theme_stylebox_override("panel", bubble_style)
	%ArcueidBubble.add_theme_stylebox_override("panel", bubble_style.duplicate())
	%ArcueidLine.text = "好啦，今天由我陪你聊。有什么想说的？"
	%LastLine.visible = false
	chat_dock_button.text = "向爱尔奎特提问　↗"
	input_box.placeholder_text = "向爱尔奎特提问，或继续追问……"
	chat_dock_button.position.x = size.x * 0.21
	dialogue_layer.anchor_left = 0.21
	dialogue_layer.offset_left = 0.0
	composer_rest_y = dialogue_layer.position.y
	speaker_option.clear()
	speaker_option.add_item("自由聊天", 0)
	speaker_option.add_item("对爱尔奎特说", 1)
	speaker_option.add_item("对猫姬说", 2)
	selected_speaker_id = "auto"
	speaker_option.reparent(%ClassroomSpeakerRow)
	speaker_option.select(0)
	_update_speaker_ui()
	StageDirector.current_character_id = "arcueid"
	StageDirector.set_expression("smile", "arcueid")
	CLASSROOM_STYLE.apply(self)
	neco_animator = NECO_ANIMATOR.new()
	add_child(neco_animator)
	neco_animator.bind(%NecoPortrait)
	_setup_classroom_saves()
	%SceneSubtitle.show()
	%SceneSubtitle.add_theme_font_size_override("font_size", 22)
	%SceneSubtitle.add_theme_color_override("font_color", Color("#a6def2"))
	$SceneInfo.add_child(invitation)
	invitation.hide()
	invitation.text = "课后五分钟  ›"
	invitation.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	UI_STYLE.scene_button(invitation, 21)
	invitation.pressed.connect(_invite_after_school)
	add_child(replay)
	replay.bus = &"Voice"
	replay.finished.connect(_stop_replay)
	chat_log_panel.hidden.connect(_stop_replay)
	var top := chat_log_panel.get_node("Rows/Top")
	notes_only.text = "只看共犯笔记"
	top.add_child(notes_only)
	top.move_child(notes_only, 1)
	notes_only.toggled.connect(_filter_notes)
	chat_log_panel.get_node("Rows/ChatLogNote").text = "日语回听由轻量语音现场合成。没有日文台词的记录仅显示文字。"
	avatars.arcueid = _face(preload("res://assets/characters/arcueid/smile.png"), Rect2(360, 12, 830, 830))
	avatars.neco_arc = _face(preload("res://assets/characters/neco_arc/neutral.png"), Rect2(65, 0, 960, 960))
	confirmation.theme = UI_STYLE.THEME
	UI_STYLE.scene_button(confirmation.get_ok_button(), UI_STYLE.BUTTON_BODY_SIZE)
	UI_STYLE.scene_button(confirmation.get_cancel_button(), UI_STYLE.BUTTON_BODY_SIZE)

func _exit_tree() -> void:
	_stop_replay()
	if teacher_save_ready:
		_cache_teacher_ui()
	bubble_generation += 1
	dialogue_director.cancel()
	AudioController.cancel_pending()
	AudioController.controlled_playback = false
	StageDirector.stop_speaking()
	ApiClient.disconnect_chat()
	AppState.save_id = str(previous_stage_save.get("id", ""))
	AppState.save_name = str(previous_stage_save.get("name", "新的记录"))
	AppState.identity_mode = str(previous_stage_save.get("identity_mode", "self"))
	AppState.user_name = str(previous_stage_save.get("user_name", ""))

func _show_recent() -> void:
	# Classroom history is opened explicitly with the record buttons.
	_hide_recent()

func _hide_recent() -> void:
	if recent_tween and recent_tween.is_running():
		recent_tween.kill()
	recent_panel.visible = false

func _show_subtitles() -> void:
	subtitle_layer.visible = false

func _on_director_segment_started(presentation: Dictionary, stream: AudioStream) -> void:
	var speaker_id := str(presentation.get("speaker_id", "arcueid"))
	var text := str(presentation.get("reply", "")).strip_edges()
	var audio_duration := stream.get_length() if stream != null else 0.0
	var delay := audio_duration / maxf(text.length(), 1.0) if audio_duration > 0.0 else STREAM_CHARACTER_SECONDS
	var acting_duration := maxf(audio_duration, delay * text.length())
	if speaker_id == "neco_arc":
		StageDirector.stop_speaking("arcueid")
		neco_animator.present(presentation, acting_duration)
	else:
		neco_animator.stop_speaking()
		StageDirector.present(presentation, acting_duration)
	status_label.text = "●　%s正在说话……" % _speaker_name(speaker_id)
	bubble_audio_key = "%s:%s" % [presentation.get("request_id", ""), presentation.get("segment_index", -1)]
	bubble_audio_done = false
	if stream != null:
		AudioController.play_prepared(stream, presentation)
	_reveal_bubble(presentation, stream != null, bubble_generation)
	_refresh_story_ui()

func _reveal_bubble(presentation: Dictionary, voiced: bool, generation: int) -> void:
	var speaker_id := str(presentation.get("speaker_id", "arcueid"))
	if speaker_id not in bubble_running:
		dialogue_director.text_finished(presentation)
		return
	bubble_running[speaker_id] = true
	var line: Label = %NecoLine if speaker_id == "neco_arc" else %ArcueidLine
	if not line.text.is_empty():
		line.text += "\n"
	var text := str(presentation.get("reply", "")).strip_edges()
	var shown := 0
	var fallback_shown := 0
	var fallback_started := Time.get_ticks_usec()
	var using_fallback := not voiced
	var budget := 0.0
	var last_tick := Time.get_ticks_usec()
	while shown < text.length():
		if generation != bubble_generation:
			return
		var tick := Time.get_ticks_usec()
		budget = minf(budget + (tick - last_tick) / 1000000.0 * 18.0, 1.0)
		last_tick = tick
		var target := shown
		var timing: Dictionary = AudioController.reveal_timing(presentation) if voiced else {}
		if voiced and not using_fallback and (bubble_audio_done or not AppState.voice_enabled or timing.is_empty()):
			using_fallback = true
			fallback_shown = shown
			fallback_started = tick
		if using_fallback:
			target = fallback_shown + int((tick - fallback_started) / 1000000.0 / TEXT_ONLY_CHARACTER_SECONDS)
		elif float(timing.get("duration", 0.0)) > 0.0:
			target = int(text.length() * clampf(float(timing["elapsed"]) / float(timing["duration"]), 0.0, 1.0))
		else:
			# The final character waits for the stream length or playback completion.
			target = mini(int(float(timing.get("elapsed", 0.0)) / STREAM_CHARACTER_SECONDS), maxi(text.length() - 1, 0))
		if target > shown and budget >= 1.0:
			line.text += text[shown]
			shown += 1
			budget -= 1.0
			var scroll: ScrollContainer = %NecoScroll if speaker_id == "neco_arc" else %ArcueidScroll
			scroll.set_deferred("scroll_vertical", int(scroll.get_v_scroll_bar().max_value))
		await get_tree().process_frame
	if generation != bubble_generation:
		return
	bubble_running[speaker_id] = false
	dialogue_director.text_finished(presentation)
	_refresh_story_ui()

func _on_director_segment_finished(presentation: Dictionary) -> void:
	if str(presentation.get("speaker_id", "")) == "neco_arc":
		neco_animator.stop_speaking()
	else:
		StageDirector.stop_speaking(str(presentation.get("speaker_id", "arcueid")))

func _on_director_turn_finished(request_id: String) -> void:
	if request_id != active_reply_request_id:
		return
	typing = false
	active_reply_request_id = ""
	pending_story_audio_request_id = ""
	_load_recent_history()
	status_label.text = _idle_status()
	_refresh_story_ui()
	_flush_progress()

func _speaker_name(speaker_id: String) -> String:
	if speaker_id == "auto":
		return "大家"
	return "猫姬" if speaker_id == "neco_arc" else super._speaker_name(speaker_id)

func _send() -> void:
	if not teacher_save_ready or classroom_operation or leaving_classroom or dialogue_director.is_busy() or not AudioController.is_idle():
		return
	_stop_replay()
	var previous_request := active_reply_request_id
	super._send()
	if active_reply_request_id == previous_request:
		return
	bubble_generation += 1
	bubble_running = {"arcueid": false, "neco_arc": false}
	AudioController.cancel_pending()
	dialogue_director.begin(active_reply_request_id)
	neco_animator.stop_speaking()
	StageDirector.stop_speaking()
	%ArcueidLine.text = ""
	%NecoLine.text = ""
	_flush_progress()

func _on_socket_event(event: Dictionary) -> void:
	var request_id := str(event.get("request_id", ""))
	if not request_id.is_empty() and request_id != active_reply_request_id:
		return
	match str(event.get("type", "")):
		"assistant.segment.completed":
			var presentation := _presentation_from_event(event)
			segment_presentations[int(event.get("segment_index", 0))] = presentation
			var seg_notice := str(event.get("voice_notice", "")).strip_edges()
			if AppState.voice_enabled and not seg_notice.is_empty():
				active_voice_notice = seg_notice
				status_label.text = "●　" + seg_notice
			dialogue_director.offer(presentation, AppState.voice_enabled and bool(event.get("voice_available", true)))
		"tts.ready":
			if AppState.voice_enabled:
				var presentation := _presentation_for_tts(event)
				dialogue_director.downloading(presentation)
				AudioController.enqueue_remote(str(event.get("audio_url", "")), presentation)
		"tts.stream.started":
			if AppState.voice_enabled:
				var presentation := _presentation_for_tts(event)
				if not dialogue_director.entries.has(int(event.get("segment_index", -1))):
					return
				dialogue_director.downloading(presentation)
				AudioController.begin_stream(event, presentation)
		"tts.stream.chunk":
			AudioController.receive_stream_chunk(event)
		"tts.stream.completed":
			AudioController.end_stream(event)
		"tts.failed":
			if AppState.voice_enabled:
				var fail_notice := str(event.get("voice_notice", "")).strip_edges()
				if not fail_notice.is_empty():
					active_voice_notice = fail_notice
					status_label.text = "●　" + fail_notice
				dialogue_director.resolve(_presentation_for_tts(event))
		"turn.completed":
			if not AppState.voice_enabled or not bool(event.get("audio_pending", false)):
				dialogue_director.seal()
		"tts.completed":
			dialogue_director.seal()
		"turn.error":
			AudioController.cancel_pending()
			dialogue_director.mute()
			dialogue_director.seal()
			status_label.text = "●　刚才连接中断了，已保留收到的文字。"
		_:
			super._on_socket_event(event)
	_record_socket_latency(event)
	_refresh_story_ui()

func _on_audio_playback_finished(presentation: Dictionary) -> void:
	_mark_bubble_audio_done(presentation)
	dialogue_director.audio_finished(presentation)
	_refresh_story_ui()

func _on_audio_playback_started(presentation: Dictionary, duration: float) -> void:
	_record_audio_started(presentation, duration)
	_refresh_story_ui()

func _on_audio_playback_failed(presentation: Dictionary) -> void:
	_mark_bubble_audio_done(presentation)
	dialogue_director.audio_finished(presentation)
	dialogue_director.resolve(presentation)
	_refresh_story_ui()

func _mark_bubble_audio_done(presentation: Dictionary) -> void:
	if bubble_audio_key == "%s:%s" % [presentation.get("request_id", ""), presentation.get("segment_index", -1)]:
		bubble_audio_done = true

func _on_audio_prepared(presentation: Dictionary, stream: AudioStream) -> void:
	if AppState.voice_enabled and dialogue_director.accepts(presentation) and dialogue_director.entries.has(int(presentation.get("segment_index", -1))):
		dialogue_director.resolve(presentation, stream)
	else:
		AudioController.discard_stream(presentation)

func _on_voice_toggled(enabled: bool) -> void:
	super._on_voice_toggled(enabled)
	if not enabled:
		_stop_replay()
		dialogue_director.mute()
	_refresh_story_ui()

func _on_connection_changed(online: bool) -> void:
	if leaving_classroom or classroom_operation:
		return
	super._on_connection_changed(online)
	if not online and dialogue_director != null and dialogue_director.is_busy():
		AudioController.cancel_pending()
		dialogue_director.mute()
		dialogue_director.seal()
	_refresh_story_ui()

func _on_speaker_selected(index: int, _forced: bool = false) -> void:
	if typing or (dialogue_director != null and dialogue_director.is_busy()) or not AudioController.is_idle():
		_update_speaker_ui()
		return
	selected_speaker_id = ["auto", "arcueid", "neco_arc"][clampi(index, 0, 2)]
	_update_speaker_ui()
	status_label.text = "●　正在和%s对话" % _speaker_name(selected_speaker_id)
	_flush_progress()

func _update_speaker_ui() -> void:
	speaker_option.select(["auto", "arcueid", "neco_arc"].find(selected_speaker_id))
	chat_dock_button.text = "说点什么　↗" if selected_speaker_id == "auto" else "和%s说话　↗" % _speaker_name(selected_speaker_id)
	input_box.placeholder_text = "想问、想分享，或随便聊聊……" if selected_speaker_id == "auto" else "对%s说点什么……" % _speaker_name(selected_speaker_id)
	_refresh_story_ui()

func _ensure_save() -> void:
	status_label.text = "●　正在恢复课堂对话记录"
	ApiClient.request_json(HTTPClient.METHOD_GET, "/api/v2/teacher/progress", {}, func(success: bool, progress) -> void:
		if leaving_classroom:
			return
		if success and progress is Dictionary and progress.get("save") is Dictionary:
			_apply_teacher_progress(progress, true)
			_connect_ready()
		else:
			var code := int(progress.get("_http_status", 0)) if progress is Dictionary else 0
			if code == 404:
				status_label.text = "●　Core 版本过旧，请重启后端"
			elif code == 0:
				status_label.text = "●　Core 未连接，正在重试"
			else:
				status_label.text = "●　课堂存档恢复失败（HTTP %d），正在重试" % code
			_retry_ensure_save()
	)

func _retry_ensure_save() -> void:
	if save_retry_pending:
		return
	save_retry_pending = true
	await get_tree().create_timer(3.0).timeout
	save_retry_pending = false
	if not teacher_save_ready and not leaving_classroom:
		_ensure_save()

func _load_story_state(_save_id: String) -> void:
	story_state.clear()
	story_loading = false
	_refresh_story_ui()

func _refresh_story_ui() -> void:
	story_button.visible = false
	story_hint.visible = false
	story_choice_a.visible = false
	story_choice_b.visible = false
	%TeacherEntryButton.visible = false
	%SceneTitle.text = "教教我吧，爱尔奎特老师"
	%SceneSubtitle.text = "共犯笔记　·　" + str(bond.get("stage", "初识"))
	%MemoryTeaser.visible = false
	%LastLine.visible = false
	var busy := _classroom_busy()
	invitation.disabled = busy or classroom_operation or leaving_classroom
	speaker_option.disabled = busy or classroom_operation or leaving_classroom or not teacher_save_ready
	send_button.disabled = speaker_option.disabled
	%ReturnButton.disabled = classroom_operation or leaving_classroom
	%SaveSettingsButton.disabled = speaker_option.disabled
	%NewSaveButton.disabled = classroom_operation or leaving_classroom or not teacher_save_ready
	for button in checkpoint_save_buttons:
		if is_instance_valid(button):
			button.disabled = speaker_option.disabled
	for button in checkpoint_action_buttons:
		if is_instance_valid(button):
			button.disabled = classroom_operation or leaving_classroom or not teacher_save_ready

func _load_memory_teaser(_save_id: String) -> void:
	%MemoryTeaser.text = "角色、设定、路线与结局，都可以直接问。"

func _make_conversation_style(is_user: bool) -> StyleBoxFlat:
	var style := super._make_conversation_style(is_user)
	style.bg_color = Color(0.03, 0.075, 0.14, 0.66)
	style.set_corner_radius_all(0)
	style.set_border_width_all(0)
	style.border_width_left = 2
	style.border_color = Color(0.3, 0.83, 1.0, 0.75) if is_user else Color(0.74, 0.88, 1.0, 0.35)
	return style

func _make_button(caption: String) -> Button:
	var button := super._make_button(caption)
	UI_STYLE.scene_button(button, UI_STYLE.BUTTON_BODY_SIZE)
	return button

func _update_bond(data: Dictionary, feedback: bool) -> void:
	var previous := int(bond.get("count", 0))
	bond = data.get("bond", {})
	invitation.visible = bool(bond.get("after_school", false))
	_refresh_story_ui()
	if feedback and int(bond.get("count", 0)) > previous and not _classroom_busy():
		var detail := str(bond.get("last", ""))
		if bond.get("sequel", false) and not invitation.visible:
			detail += "　·　再聊到以前的点子时，试试一起续写"
		status_label.text = "共犯笔记　/　%s　「%s」" % [detail, bond.get("anchor", "")]
		StageDirector.set_expression("wink" if invitation.visible else "delighted", "arcueid")

func _invite_after_school() -> void:
	if _classroom_busy() or not invitation.visible:
		return
	if not input_box.text.is_empty():
		_open_composer()
		status_label.text = "草稿已保留。想留下时，直接说「课后五分钟」就好。"
		return
	_confirm_classroom("要不要多留五分钟，给今天这堂课各起一个秘密名字？", func() -> void:
		if input_box.text.is_empty() and not _classroom_busy():
			input_box.text = "课后五分钟，我们给今天这堂课各起一个秘密名字吧。你先来！"
			_send()
	, "好，你先来")
	confirmation.cancel_button_text = "今天先不了"

func _face(source: Texture2D, region: Rect2) -> AtlasTexture:
	var face := AtlasTexture.new()
	face.atlas = source
	face.region = region
	return face

func _filter_notes(enabled: bool) -> void:
	_stop_replay()
	for card in chat_log_list.get_children():
		card.visible = not enabled or card.get_meta("in_notebook", false)
	if not enabled:
		%ChatLogStatus.text = "%d 条对话记录" % chat_log_list.get_child_count()
	elif bond.get("count", 0) == 0:
		%ChatLogStatus.text = "还没有共同经历。试着分享一件小事，或一起补完一个点子。"
	else:
		%ChatLogStatus.text = "共犯笔记　·　%s" % bond.get("stage", "初识")
	_scroll_to_bottom(chat_log_scroll)

func _open_chat_log() -> void:
	notes_only.set_pressed_no_signal(false)
	super._open_chat_log()

func _add_conversation_entry(target_list: VBoxContainer, message: Dictionary) -> void:
	if target_list != chat_log_list:
		super._add_conversation_entry(target_list, message)
		return
	var user := str(message.get("role")) == "user"
	var actor := "player" if user else str(message.get("speaker_id", "arcueid"))
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_conversation_style(user))
	card.set_meta("in_notebook", bool(message.get("in_notebook", false)))
	card.visible = not notes_only.button_pressed or card.get_meta("in_notebook")
	target_list.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	card.add_child(row)
	var tint := Color("#a6efff") if user else (Color("#ffcf99") if actor == "neco_arc" else Color("#ffc5dc"))
	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(62, 62)
	badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(tint, 0.15)
	bg.set_corner_radius_all(14)
	badge.add_theme_stylebox_override("panel", bg)
	row.add_child(badge)
	if avatars.has(actor):
		var face := TextureRect.new()
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.texture = avatars[actor]
		badge.add_child(face)
	else:
		var initial := Label.new()
		initial.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		initial.text = AppState.user_name.left(1) if not AppState.user_name.is_empty() else "我"
		initial.add_theme_color_override("font_color", tint)
		badge.add_child(initial)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	var speaker := Label.new()
	speaker.text = (AppState.user_name if not AppState.user_name.is_empty() else "你") if user else _speaker_name(actor)
	if message.has("milestone"):
		speaker.text += "　 /　共犯笔记 · " + str(message.milestone)
	speaker.add_theme_color_override("font_color", tint)
	speaker.add_theme_font_size_override("font_size", 20)
	column.add_child(speaker)
	var body := Label.new()
	body.text = str(message.get("display_text", ""))
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 24)
	body.add_theme_color_override("font_color", Color("#edf4ff"))
	column.add_child(body)
	if not user and AppState.voice_enabled and message.has("replay_url"):
		var play := _make_button("回听")
		play.custom_minimum_size.x = 128
		play.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		play.pressed.connect(_listen.bind(play, str(message.replay_url)))
		row.add_child(play)

func _stop_replay() -> void:
	replay_serial += 1
	replay.stop()
	replay.stream = null
	if is_instance_valid(replay_button):
		%ChatLogStatus.text = "共犯笔记　·　%s" % bond.get("stage", "初识") if notes_only.button_pressed else "%d 条对话记录" % chat_log_list.get_child_count()
		replay_button.text = "回听"
	replay_button = null

func _listen(button: Button, path: String) -> void:
	if _classroom_busy() or classroom_operation or leaving_classroom:
		%ChatLogStatus.text = "请等当前对白结束再回听"
		return
	var same := replay_button == button
	_stop_replay()
	if same:
		return
	replay_button = button
	button.text = "合成中"
	var serial := replay_serial
	ApiClient.fetch_audio(path, func(ok: bool, bytes: PackedByteArray) -> void:
		if serial != replay_serial:
			return
		if not is_instance_valid(button) or not chat_log_panel.visible or _classroom_busy() or not AppState.voice_enabled:
			_stop_replay()
			return
		var sound := AudioStreamWAV.load_from_buffer(bytes) if ok else null
		if sound == null:
			_stop_replay()
			%ChatLogStatus.text = "语音暂不可用，请稍后重试"
			return
		replay.stream = sound
		replay.play()
		button.text = "停止"
		%ChatLogStatus.text = "现场合成 · 再次点击可停止"
	)

func _add_empty_message(target_list: VBoxContainer, message: String) -> void:
	super._add_empty_message(target_list, message)
	var label := target_list.get_child(target_list.get_child_count() - 1) as Label
	label.add_theme_font_size_override("font_size", UI_STYLE.BODY_SIZE)

func _return_to_main() -> void:
	if classroom_operation or leaving_classroom:
		return
	_confirm_classroom("返回标题界面？已完成的对话会自动保留，草稿也会保存。" +
		("\n当前回答将停止；下次进入时从上一轮完整对话继续。" if _classroom_busy() else ""), _leave_for_title, "返回标题")

func _classroom_busy() -> bool:
	return typing or (dialogue_director != null and dialogue_director.is_busy()) or not AudioController.is_idle()

func _setup_classroom_saves() -> void:
	confirmation = ConfirmationDialog.new()
	confirmation.title = "课堂"
	confirmation.min_size = Vector2i(620, 180)
	confirmation.cancel_button_text = "取消"
	add_child(confirmation)
	confirmation.confirmed.connect(func() -> void:
		if confirmation_action.is_valid():
			confirmation_action.call()
	)
	progress_timer = Timer.new()
	progress_timer.one_shot = true
	progress_timer.wait_time = 0.7
	add_child(progress_timer)
	progress_timer.timeout.connect(_flush_progress)
	input_box.text_changed.connect(func(_text: String) -> void:
		if teacher_save_ready and not restoring_progress and not classroom_operation:
			progress_timer.start()
	)
	save_panel.get_node("Rows/Top/Headings/Title").text = "课堂存档"
	save_panel.get_node("Rows/Top/Headings/Kicker").text = "CLASSROOM / SAVE & LOAD"
	var note: Label = save_panel.get_node("Rows/SaveNote")
	note.text = "完整对话自动保存。手动存档保留历史、对话对象和草稿；读档前自动备份当前进度。"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	%SaveNameInput.placeholder_text = "存档名称（可留空）；填写后点击存档位的保存"
	%SaveNameInput.max_length = 80
	input_box.max_length = 2000
	%NewSaveButton.text = "开始新课堂"
	%SaveDoneButton.text = "返回课堂"
	%SaveStatus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	%SaveStatus.text = "已完成的对话会自动保存。"

func _toggle_class_menu() -> void:
	if overlay_dim.visible or confirmation.visible or leaving_classroom: return
	if class_menu.visible:
		class_menu.hide()
		return
	input_box.release_focus()
	class_menu.show()
	%MemoryButton.grab_focus()
	var rows := class_menu.get_node("Options") as Control
	if menu_tween: menu_tween.kill()
	class_menu.modulate.a = 0
	rows.position.x = size.x - 528
	menu_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	menu_tween.tween_property(rows, "position:x", size.x - 562, 0.23)
	menu_tween.tween_property(class_menu, "modulate:a", 1.0, 0.18)

func _input(event: InputEvent) -> void:
	super._input(event)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if overlay_dim.visible or confirmation.visible or input_box.has_focus() and input_box.get_global_rect().has_point(event.position): return
		_toggle_class_menu()
		get_viewport().set_input_as_handled()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if confirmation.visible:
			return
		if class_menu.visible:
			class_menu.hide()
		elif overlay_dim.visible or composer_open:
			super._unhandled_key_input(event)
		else:
			_toggle_class_menu()
		get_viewport().set_input_as_handled()

func _confirm_classroom(message: String, action: Callable, accept: String) -> void:
	confirmation.cancel_button_text = "取消"
	confirmation.dialog_text = message
	confirmation.ok_button_text = accept
	confirmation_action = action
	confirmation.popup_centered()

func _teacher_ui() -> Dictionary:
	return {"revision": classroom_revision, "selected_speaker_id": selected_speaker_id, "draft": input_box.text}

func _cache_teacher_ui() -> void:
	if not teacher_save_ready:
		return
	AppState.classroom_recovery = _teacher_ui().merged({"save_id": AppState.save_id, "core_url": AppState.core_url})
	AppState.save_preferences()

func _flush_progress() -> void:
	if not teacher_save_ready or restoring_progress or classroom_operation or leaving_classroom:
		return
	_cache_teacher_ui()
	if progress_in_flight:
		progress_dirty = true
		return
	progress_serial += 1
	var serial := progress_serial
	var payload := _teacher_ui()
	progress_in_flight = true
	progress_dirty = false
	ApiClient.request_json(HTTPClient.METHOD_PATCH, "/api/v2/teacher/progress", payload, func(success: bool, _data) -> void:
		progress_in_flight = false
		if serial != progress_serial or leaving_classroom:
			if progress_dirty and not leaving_classroom:
				_flush_progress()
			return
		if success and payload == _teacher_ui():
			AppState.classroom_recovery.clear()
			AppState.save_preferences()
			%SaveStatus.text = "课堂进度已自动保存。"
		elif not success:
			%SaveStatus.text = "草稿已保存在本机，连接恢复后会再次保存。"
		if progress_dirty:
			_flush_progress()
	)

func _apply_teacher_progress(progress: Dictionary, recover_local: bool = false) -> void:
	restoring_progress = true
	progress_serial += 1
	if progress_timer != null:
		progress_timer.stop()
	classroom_revision = int(progress.get("revision", 0))
	teacher_save_ready = true
	var ui: Dictionary = progress.get("ui_state", {})
	var local := AppState.classroom_recovery
	if recover_local and str(local.get("save_id", "")) == str(progress["save"].get("id", "")) and int(local.get("revision", -1)) == classroom_revision and str(local.get("core_url", "")) == AppState.core_url:
		ui = local
	elif not recover_local:
		AppState.classroom_recovery.clear()
		AppState.save_preferences()
	selected_speaker_id = str(ui.get("selected_speaker_id", "auto"))
	if selected_speaker_id not in ["auto", "arcueid", "neco_arc"]:
		selected_speaker_id = "auto"
	_select_save(progress["save"], false)
	input_box.text = str(ui.get("draft", ""))
	_update_bond(progress, false)
	recent_messages = progress.get("recent_messages", [])
	_render_recent_history()
	var lines: Dictionary = progress.get("last_lines", {})
	%ArcueidLine.text = str(lines.get("arcueid", "好啦，今天由我陪你聊。有什么想说的？"))
	%NecoLine.text = str(lines.get("neco_arc", "喵？这堂课可别让我无聊哦。"))
	StageDirector.set_expression("smile", "arcueid")
	if neco_animator != null:
		neco_animator.reset()
	_update_speaker_ui()
	restoring_progress = false
	_flush_progress()

func _load_recent_history(_save_id: String = "") -> void:
	if AppState.save_id.is_empty():
		return
	var revision := classroom_revision
	ApiClient.request_json(HTTPClient.METHOD_GET, "/api/v2/teacher/progress", {}, func(success: bool, data) -> void:
		if not success or not (data is Dictionary) or revision != classroom_revision or leaving_classroom:
			return
		_update_bond(data, true)
		recent_messages = data.get("recent_messages", [])
		_render_recent_history()
	)

func _open_saves() -> void:
	_show_panel(save_panel)
	_load_saves()

func _load_saves() -> void:
	checkpoint_list_generation += 1
	var generation := checkpoint_list_generation
	for child in save_list.get_children():
		child.queue_free()
	checkpoint_save_buttons.clear()
	checkpoint_action_buttons.clear()
	ApiClient.request_json(HTTPClient.METHOD_GET, "/api/v2/teacher/checkpoints", {}, func(success: bool, records) -> void:
		if leaving_classroom or generation != checkpoint_list_generation:
			return
		if not success or not (records is Array):
			_add_empty_message(save_list, "存档读取失败。关闭后重新打开可重试，已有存档不会被改动。")
			return
		checkpoint_records.clear()
		for record in records:
			checkpoint_records[int(record.get("slot", -1))] = record
		_add_empty_message(save_list, "自动保存 · 当前课堂\n每轮完整对话都会保留，下次从标题进入课堂时自动继续。")
		if checkpoint_records.has(0):
			_add_checkpoint_row(0, checkpoint_records[0])
		for slot in range(1, 7):
			_add_checkpoint_row(slot, checkpoint_records.get(slot, {}))
		_refresh_story_ui()
	)

func _add_checkpoint_row(slot: int, record: Dictionary) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", STAGE_MENU.strip(Color("#061832b0") if not record.is_empty() else Color("#091c355e"), Color("#74eaff") if not record.is_empty() else Color("#456386")))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 26)
	var number := Label.new()
	number.text = "AUTO" if slot == 0 else "%02d" % slot
	number.custom_minimum_size.x = 110
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	number.add_theme_font_size_override("font_size", 26 if slot == 0 else 34)
	number.add_theme_color_override("font_color", Color("#8aefff") if not record.is_empty() else Color("#90a9c5"))
	columns.add_child(number)
	card.add_child(columns)
	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(details)
	var title := Label.new()
	title.text = "自动备份" if slot == 0 else str(record.get("name", "空存档位"))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", UI_STYLE.BODY_SIZE)
	details.add_child(title)
	var description := Label.new()
	description.add_theme_font_size_override("font_size", 19)
	description.add_theme_color_override("font_color", Color("#a8c5d9"))
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if record.is_empty():
		description.text = "保存当前课堂的完整对话和草稿。"
	else:
		var stamp := str(record.get("updated_at", "")).split(".")[0]
		var unix := Time.get_unix_time_from_datetime_string(stamp)
		var local_time := Time.get_datetime_string_from_unix_time(unix + int(Time.get_time_zone_from_system()["bias"]) * 60, true)
		description.text = "%s · %d 轮 · 对话对象：%s\n%s" % [local_time, int(record.get("completed_turns", 0)), _speaker_name(str(record.get("selected_speaker_id", "arcueid"))), str(record.get("preview", ""))]
	details.add_child(description)
	var actions := HBoxContainer.new()
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.add_theme_constant_override("separation", 24)
	columns.add_child(actions)
	if slot > 0:
		var save := _make_button("保存" if record.is_empty() else "覆盖保存")
		save.pressed.connect(_ask_save_checkpoint.bind(slot, not record.is_empty()))
		actions.add_child(save)
		checkpoint_save_buttons.append(save)
	if not record.is_empty():
		var load_button := _make_button("读取")
		load_button.pressed.connect(_ask_load_checkpoint.bind(slot))
		actions.add_child(load_button)
		checkpoint_action_buttons.append(load_button)
		if slot > 0:
			var remove := _make_button("删除")
			remove.tooltip_text = "删除存档 %02d" % slot
			remove.pressed.connect(_ask_delete_checkpoint.bind(slot))
			actions.add_child(remove)
			checkpoint_action_buttons.append(remove)
	save_list.add_child(card)

func _ask_save_checkpoint(slot: int, occupied: bool) -> void:
	if _classroom_busy() or classroom_operation or not teacher_save_ready:
		%SaveStatus.text = "请等两位说完，再保存完整对话。"
		return
	if occupied:
		_confirm_classroom("覆盖存档 %02d？该存档原有内容将被当前课堂替换。" % slot, _write_checkpoint.bind(slot), "覆盖保存")
	else:
		_write_checkpoint(slot)

func _write_checkpoint(slot: int) -> void:
	if _classroom_busy():
		return
	classroom_operation = true
	_cache_teacher_ui()
	var payload := _teacher_ui().merged({"name": %SaveNameInput.text.strip_edges()})
	_refresh_story_ui()
	ApiClient.request_json(HTTPClient.METHOD_PUT, "/api/v2/teacher/checkpoints/%d" % slot, payload, func(success: bool, data) -> void:
		classroom_operation = false
		%SaveStatus.text = "已保存到存档 %02d。" % slot if success else _checkpoint_error(data)
		if success:
			%SaveNameInput.clear()
			_load_saves()
		_refresh_story_ui()
	)

func _ask_load_checkpoint(slot: int) -> void:
	_confirm_classroom("读取%s？当前进度会先保存到「自动备份」，可随时恢复。" % ("自动备份" if slot == 0 else "存档 %02d" % slot) +
		("\n当前回答将停止，未完成的这一轮不会进入存档。" if _classroom_busy() else ""), _restore_checkpoint.bind(slot), "读取存档")

func _create_save() -> void:
	if not teacher_save_ready or classroom_operation:
		return
	_confirm_classroom("开始一堂新的课堂？当前进度会先保存到「自动备份」，手动存档会保留。", _restore_checkpoint.bind(-1), "开始新课堂")

func _restore_checkpoint(slot: int) -> void:
	classroom_operation = true
	progress_serial += 1
	progress_timer.stop()
	_cache_teacher_ui()
	_refresh_story_ui()
	ApiClient.request_json(HTTPClient.METHOD_POST, "/api/v2/teacher/stop", {}, func(stopped: bool, error) -> void:
		if not stopped:
			classroom_operation = false
			%SaveStatus.text = _checkpoint_error(error)
			_refresh_story_ui()
			return
		_cancel_classroom_playback()
		var path := "/api/v2/teacher/new" if slot < 0 else "/api/v2/teacher/checkpoints/%d/load" % slot
		ApiClient.request_json(HTTPClient.METHOD_POST, path, _teacher_ui(), func(success: bool, data) -> void:
			classroom_operation = false
			if success and data is Dictionary:
				_apply_teacher_progress(data)
				_close_overlays(true)
				_connect_ready()
				status_label.text = "●　新课堂已准备好" if slot < 0 else "●　存档已恢复，可以继续追问"
			else:
				%SaveStatus.text = _checkpoint_error(data)
				ApiClient.connect_chat()
			_load_saves()
			_refresh_story_ui()
		)
	)

func _ask_delete_checkpoint(slot: int) -> void:
	_confirm_classroom("删除存档 %02d？当前课堂进度和其他存档会保留。" % slot, _delete_checkpoint.bind(slot), "删除存档")

func _delete_checkpoint(slot: int) -> void:
	classroom_operation = true
	_refresh_story_ui()
	ApiClient.request_json(HTTPClient.METHOD_DELETE, "/api/v2/teacher/checkpoints/%d" % slot, {}, func(success: bool, data) -> void:
		classroom_operation = false
		%SaveStatus.text = "存档已删除。" if success else _checkpoint_error(data)
		_load_saves()
		_refresh_story_ui()
	)

func _checkpoint_error(data) -> String:
	var detail := str(data.get("detail", "连接失败，请重试；已有存档未改变。")) if data is Dictionary else "连接失败，请重试。"
	return "操作未完成：%s" % detail

func _cancel_classroom_playback() -> void:
	_stop_replay()
	bubble_generation += 1
	bubble_running = {"arcueid": false, "neco_arc": false}
	active_reply_request_id = ""
	typing = false
	pending_story_audio_request_id = ""
	segment_presentations.clear()
	dialogue_director.cancel()
	AudioController.cancel_pending()
	StageDirector.stop_speaking()
	neco_animator.stop_speaking()
	ApiClient.disconnect_chat()

func _leave_for_title() -> void:
	leaving_classroom = true
	progress_timer.stop()
	progress_serial += 1
	_cache_teacher_ui()
	_refresh_story_ui()
	var payload := _teacher_ui()
	var was_online := AppState.core_online
	_cancel_classroom_playback()
	if not teacher_save_ready or not was_online:
		SceneTransition.change_to("res://scenes/Title.tscn")
		return
	ApiClient.request_json(HTTPClient.METHOD_POST, "/api/v2/teacher/stop", {}, func(stopped: bool, _error) -> void:
		if not stopped:
			SceneTransition.change_to("res://scenes/Title.tscn")
			return
		ApiClient.request_json(HTTPClient.METHOD_PATCH, "/api/v2/teacher/progress", payload, func(success: bool, _data) -> void:
			if success:
				AppState.classroom_recovery.clear()
				AppState.save_preferences()
			SceneTransition.change_to("res://scenes/Title.tscn")
		)
	)

func _save_settings() -> void:
	if not teacher_save_ready or _classroom_busy() or classroom_operation:
		%SettingsStatus.text = "请等本轮回答结束后再保存设置。"
		return
	ApiClient.request_json(HTTPClient.METHOD_PATCH, "/api/v2/saves/%s" % AppState.save_id.uri_encode(), {"user_name": user_name_input.text.strip_edges()}, func(success: bool, save) -> void:
		if success and save is Dictionary:
			current_save = save.duplicate(true)
			AppState.user_name = str(save.get("user_name", ""))
			%SettingsStatus.text = "课堂设置已保存。"
		else:
			%SettingsStatus.text = "保存失败，请稍后重试。"
	)
