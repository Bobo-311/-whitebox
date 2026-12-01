
extends Area2D
# ============================================================
# 《眠境 RE:RECOLOR》
# Interactable V2.0
# Godot 4.5.1
# ============================================================
# 主要職責：
# 1. 玩家進入範圍顯示互動提示。
# 2. 玩家按 E 啟動 Dialogic 劇情。
# 3. 播放期間鎖定玩家。
# 4. 支援一次性互動。
# 5. 支援獨立永久完成旗標。
# 6. 支援互動完成後淡出隱藏。
# 7. 支援 Dialogic flash:item 及 hide:item。
# 8. 劇情未完成時允許重新互動。
# ============================================================
# 1. Inspector 企劃設定
# ============================================================
@export_group("劇情設定")
@export var timeline_name: String = ""
@export var completion_flag_id: String = ""
@export var is_one_time: bool = true
@export var hide_after_interact: bool = false
# ============================================================
# 2. 節點引用
# ============================================================
@onready var prompt: CanvasItem = get_node_or_null("InteractPrompt") as CanvasItem
# ============================================================
# 3. 內部狀態
# ============================================================
var is_player_near: bool = false
var has_been_interacted: bool = false
var _is_reading_now: bool = false
# ============================================================
# 4. 永久完成 ID
# 優先使用 completion_flag_id。
# 未設定時使用 timeline_name。
# ============================================================
func _get_completion_id() -> String:
	var id: String = completion_flag_id.strip_edges()
	if id.is_empty():
		id = timeline_name.strip_edges()
	return id
# ============================================================
# 5. 永久完成狀態查詢
# ============================================================
func _is_completion_saved() -> bool:
	var completed_id: String = _get_completion_id()
	if completed_id.is_empty():
		return false
	if not DataManager.has_method("is_cutscene_completed"):
		return false
	return DataManager.is_cutscene_completed(completed_id)
# ============================================================
# 6. 初始化
# ============================================================
func _ready() -> void:
	if prompt:
		prompt.visible = false
	if timeline_name.strip_edges().is_empty():
		push_warning("【Interactable】Timeline Name 尚未設定：" + str(get_path()))
		return
	# 檢查永久完成旗標。
	if is_one_time and _is_completion_saved():
		has_been_interacted = true
		if hide_after_interact:
			monitoring = false
			monitorable = false
			visible = false
			process_mode = Node.PROCESS_MODE_DISABLED
		print("【Interactable】已永久完成：", _get_completion_id())
		return
	# 自動連接互動範圍訊號。
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)
	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)
# ============================================================
# 7. 安全取得玩家
# ============================================================
func _get_player() -> Node2D:
	if is_instance_valid(DataManager.player_node):
		return DataManager.player_node as Node2D
	if get_tree() and get_tree().current_scene:
		var found_player: Node2D = get_tree().current_scene.find_child("player", true, false) as Node2D
		if is_instance_valid(found_player):
			DataManager.player_node = found_player
			return found_player
	return null
# ============================================================
# 8. 玩家進入互動範圍
# ============================================================
func _on_body_entered(body: Node2D) -> void:
	if body != _get_player():
		return
	is_player_near = true
	if is_one_time and has_been_interacted:
		return
	if prompt:
		prompt.visible = true
# ============================================================
# 9. 玩家離開互動範圍
# ============================================================
func _on_body_exited(body: Node2D) -> void:
	if body != _get_player():
		return
	is_player_near = false
	if prompt:
		prompt.visible = false
# ============================================================
# 10. 玩家互動輸入
# ============================================================
func _input(event: InputEvent) -> void:
	# 明確指定 bool，避免 Godot 無法推斷型別。
	var is_e_pressed: bool = (
		event.is_action_pressed("interact")
		or (
			event is InputEventKey
			and event.pressed
			and not event.is_echo()
			and event.keycode == KEY_E
		)
	)
	if not is_e_pressed:
		return
	if not is_near_player() or _is_reading_now:
		return
	var player: Variant = _get_player()
	# 防止空劇本及劇情重複啟動。
	if timeline_name.strip_edges().is_empty():
		return
	if Dialogic.current_timeline != null:
		return
	if player and player.is_in_dialogue:
		return
	get_viewport().set_input_as_handled()
	has_been_interacted = true
	_is_reading_now = true
	if prompt:
		prompt.visible = false
	# 保留原本的 A014D 劇本觸發紀錄。
	# 此紀錄與 got_cargo 永久事件旗標分開管理。
	if is_one_time and DataManager.has_method("mark_cutscene_completed"):
		DataManager.mark_cutscene_completed(timeline_name.strip_edges())
	# 鎖定玩家。
	if player:
		player.is_in_dialogue = true
		if "velocity" in player:
			player.velocity = Vector2.ZERO
		if player.state_machine:
			player.state_machine.process_mode = Node.PROCESS_MODE_DISABLED
		if player.animated_sprite_2d:
			player.animated_sprite_2d.play("idle_down")
	# 連接 Dialogic 結束及劇情暗號。
	if not Dialogic.timeline_ended.is_connected(_on_timeline_ended):
		Dialogic.timeline_ended.connect(_on_timeline_ended)
	if not Dialogic.signal_event.is_connected(_on_dialogic_signal):
		Dialogic.signal_event.connect(_on_dialogic_signal)
	# 啟動劇情及 HUD 通知。
	Dialogic.start(timeline_name.strip_edges())
	Dialogic.timeline_started.emit()
# ============================================================
# 11. Dialogic 劇情暗號
# ============================================================
func _on_dialogic_signal(arg: String) -> void:
	if not _is_reading_now:
		return
	# 物件閃光。
	if arg.begins_with("flash"):
		var tween: Tween = create_tween()
		tween.tween_property(self, "modulate", Color(4.5, 4.5, 5.0, 1.0), 0.12).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		tween.tween_property(self, "modulate", Color.WHITE, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# 劇情要求隱藏物件。
	elif arg == "hide:item":
		visible = false
# ============================================================
# 12. Dialogic 劇情結束
# ============================================================
func _on_timeline_ended() -> void:
	if not _is_reading_now:
		return
	_is_reading_now = false
	# 解除訊號連接。
	if Dialogic.timeline_ended.is_connected(_on_timeline_ended):
		Dialogic.timeline_ended.disconnect(_on_timeline_ended)
	if Dialogic.signal_event.is_connected(_on_dialogic_signal):
		Dialogic.signal_event.disconnect(_on_dialogic_signal)
	# 解鎖玩家。
	var player: Variant = _get_player()
	if is_instance_valid(player):
		player.is_in_dialogue = false
		if player.state_machine:
			player.state_machine.process_mode = Node.PROCESS_MODE_INHERIT
	# 確認獨立永久完成旗標。
	var is_permanently_completed: bool = _is_completion_saved()
	# 一次性物件未正式完成時，允許重新互動。
	if is_one_time and not is_permanently_completed:
		has_been_interacted = false
		if is_player_near and prompt:
			prompt.visible = true
		print("【Interactable】劇情尚未正式完成，允許重新互動：", _get_completion_id())
		return
	# 完成後才執行淡出。
	if hide_after_interact:
		_hide_after_interaction()
	elif is_player_near and not is_one_time and prompt:
		prompt.visible = true
# ============================================================
# 13. 互動完成後淡出
# ============================================================
func _hide_after_interaction() -> void:
	monitoring = false
	monitorable = false
	var tween: Tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.3)
	tween.tween_callback(_finish_hiding)
# ============================================================
# 14. 完成隱藏
# ============================================================
func _finish_hiding() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
# ============================================================
# 15. 互動範圍判斷
# ============================================================
func is_near_player() -> bool:
	if is_one_time and has_been_interacted:
		return false
	return is_player_near
