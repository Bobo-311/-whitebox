
extends Area2D
# ============================================================
# 《眠境 RE:RECOLOR》
# ShopNPC V3｜正式商店與貨物交付永久進度整合
# Godot 4.5.1
# STEP 10.10
# ============================================================
# 主要職責：
# 1. 管理商人互動範圍及 E 鍵提示。
# 2. 管理商店 UI 生命週期。
# 3. 管理 A014D 貨物取得後的 A014E 交貨流程。
# 4. A014E 完整結束後交由 StoryProgress 永久保存。
# 5. 交貨完成後切換 A015 商人對話。
# 6. 場景切換時中止未完成的交貨提交。
# 7. 不直接操作 JSON、金幣及背包。
# ============================================================
const CARGO_FLAG_ID: String = "got_cargo"
const MERCHANT_TURN_IN_ID: String = "A014E"
const POST_QUEST_TALK_ID: String = "A015"
# ============================================================
# 1. Inspector 設定
# ============================================================
@export var shop_ui_scene: PackedScene
@export var talk_timeline: String = ""
@export_group("貨物任務設定")
@export var quest_condition: String = "got_cargo"
@export var quest_turn_in_timeline: String = "A014E"
@export var after_quest_talk_timeline: String = "A015"
@export_group("除錯設定")
@export var debug_log: bool = true
# ============================================================
# 2. 節點及運行時狀態
# ============================================================
@onready var interact_prompt: Sprite2D = $InteractPrompt
var player_in_range: bool = false
var tween: Tween
var prompt_original_y: float = 0.0
var current_shop_instance: Node = null
var _shop_instance_id: int = 0
var _is_playing_quest_dialogue: bool = false
var _nearby_player: Player = null
var _quest_player: Player = null
var _active_quest_timeline: String = ""
# ============================================================
# 3. 初始化
# ============================================================
func _ready() -> void:
	interact_prompt.hide()
	prompt_original_y = interact_prompt.position.y
	if not SceneTransition.transition_started.is_connected(_on_transition_started):
		SceneTransition.transition_started.connect(_on_transition_started)
	_log("ShopNPC V3 初始化完成")
# ============================================================
# 4. 取得真正的貨物永久旗標
# A014D 是劇情名稱，不代表貨物已經成功取得。
# 舊版 Inspector 若仍填 A014D，會自動轉為 got_cargo。
# ============================================================
func _get_cargo_flag_id() -> String:
	var configured_id: String = quest_condition.strip_edges()
	if configured_id.is_empty() or configured_id == "A014D":
		return CARGO_FLAG_ID
	return configured_id
# ============================================================
# 5. 商店互動更新
# ============================================================
func _process(_delta: float) -> void:
	if not is_instance_valid(DataManager.player_node):
		player_in_range = false
		_nearby_player = null
		_hide_interact_prompt()
		_close_current_shop("目前玩家已不存在")
		return
	if SceneTransition.is_transitioning or get_tree().paused:
		_hide_interact_prompt()
		return
	if _is_playing_quest_dialogue:
		_hide_interact_prompt()
		return
	if not player_in_range:
		_hide_interact_prompt()
		return
	if not is_instance_valid(_nearby_player):
		player_in_range = false
		_hide_interact_prompt()
		return
	if DataManager.player_node != _nearby_player:
		player_in_range = false
		_nearby_player = null
		_hide_interact_prompt()
		_close_current_shop("目前玩家引用已變更")
		return
	var player: Player = _nearby_player
	if player.is_in_dialogue or player.is_shopping or player.is_reading_book or Dialogic.current_timeline != null:
		_hide_interact_prompt()
		return
	if _has_active_shop():
		_hide_interact_prompt()
		return
	if not interact_prompt.visible:
		show_prompt()
	if Input.is_action_just_pressed("interact"):
		_handle_interaction()
# ============================================================
# 6. 商人正式互動入口
# ============================================================
func _handle_interaction() -> void:
	if not _can_interact():
		return
	# 只使用 got_cargo 判定貨物是否真正取得。
	# 不再使用 A014D 作為貨物取得條件。
	var has_cargo: bool = DataManager.is_cutscene_completed(_get_cargo_flag_id())
	var has_turned_in: bool = (
		quest_turn_in_timeline.is_empty()
		or DataManager.is_cutscene_completed(quest_turn_in_timeline)
	)
	# 已取得貨物但尚未交貨，優先播放 A014E。
	if has_cargo and not has_turned_in:
		_start_quest_turn_in()
		return
	# 已交貨或尚未取得貨物，正常開啟商店。
	_open_shop(has_turned_in)
# ============================================================
# 7. 互動條件驗證
# ============================================================
func _can_interact() -> bool:
	if not player_in_range:
		return false
	if SceneTransition.is_transitioning or get_tree().paused:
		return false
	if _is_playing_quest_dialogue or _has_active_shop():
		return false
	if not is_instance_valid(_nearby_player):
		return false
	if DataManager.player_node != _nearby_player:
		return false
	var player: Player = _nearby_player
	if player.is_in_dialogue or player.is_shopping or player.is_reading_book:
		return false
	if Dialogic.current_timeline != null:
		return false
	return true
# ============================================================
# 8. 商店實例檢查
# ============================================================
func _has_active_shop() -> bool:
	if not is_instance_valid(current_shop_instance):
		current_shop_instance = null
		_shop_instance_id = 0
		return false
	return true
# ============================================================
# 9. 開啟商店
# ============================================================
func _open_shop(has_turned_in: bool) -> void:
	if not _can_interact():
		return
	if shop_ui_scene == null:
		push_warning("【商店NPC】尚未設定 Shop UI Scene")
		return
	var instance: Node = shop_ui_scene.instantiate()
	if not is_instance_valid(instance):
		push_warning("【商店NPC】無法建立商店介面")
		return
	# 已完成 A014E，後續商人 Talk 使用 A015。
	if "talk_timeline" in instance:
		if has_turned_in and not after_quest_talk_timeline.is_empty():
			instance.set("talk_timeline", after_quest_talk_timeline)
		else:
			instance.set("talk_timeline", talk_timeline)
	current_shop_instance = instance
	_shop_instance_id = instance.get_instance_id()
	instance.tree_exited.connect(
		_on_shop_tree_exited.bind(_shop_instance_id),
		CONNECT_ONE_SHOT
	)
	_hide_interact_prompt()
	get_tree().root.add_child(instance)
	_log("商店介面已建立")
	_log("目前存檔：Slot %02d" % SaveManager.current_slot_id)
# ============================================================
# 10. 商店銷毀完成
# ============================================================
func _on_shop_tree_exited(instance_id: int) -> void:
	if instance_id != _shop_instance_id:
		return
	current_shop_instance = null
	_shop_instance_id = 0
	_log("舊商店介面引用已清除")
# ============================================================
# 11. 關閉目前商店
# ============================================================
func _close_current_shop(reason: String) -> void:
	if not _has_active_shop():
		return
	var instance: Node = current_shop_instance
	if instance.is_queued_for_deletion():
		return
	_log("關閉商店原因：" + reason)
	if instance.has_method("_close_shop"):
		instance.call("_close_shop", false)
	else:
		if is_instance_valid(_nearby_player):
			_nearby_player.is_shopping = false
		instance.queue_free()
# ============================================================
# 12. 啟動 A014E 交貨劇情
# 只有 got_cargo 已經永久取得且 A014E 尚未完成時允許啟動。
# 不在劇情開始時提前標記 A014E。
# ============================================================
func _start_quest_turn_in() -> void:
	if _is_playing_quest_dialogue:
		return
	if quest_turn_in_timeline.strip_edges().is_empty():
		return
	if Dialogic.current_timeline != null:
		return
	if not is_instance_valid(_nearby_player):
		return
	if not DataManager.is_cutscene_completed(_get_cargo_flag_id()):
		_log("尚未取得貨物，禁止開始交貨")
		return
	if DataManager.is_cutscene_completed(quest_turn_in_timeline):
		_log("A014E 已完成，不重複播放")
		return
	_hide_interact_prompt()
	_is_playing_quest_dialogue = true
	_quest_player = _nearby_player
	_active_quest_timeline = quest_turn_in_timeline.strip_edges()
	var player: Player = _quest_player
	player.is_in_dialogue = true
	player.velocity = Vector2.ZERO
	if is_instance_valid(player.state_machine):
		player.state_machine.process_mode = Node.PROCESS_MODE_DISABLED
	if is_instance_valid(player.animated_sprite_2d):
		player.animated_sprite_2d.play("idle_down")
	if not Dialogic.timeline_ended.is_connected(_on_quest_dialogue_ended):
		Dialogic.timeline_ended.connect(
			_on_quest_dialogue_ended,
			CONNECT_ONE_SHOT
		)
	_log("開始交貨劇情：" + _active_quest_timeline)
	Dialogic.start(_active_quest_timeline)
	Dialogic.timeline_started.emit()
# ============================================================
# 13. A014E 劇情結束及永久提交
# 只有 Dialogic timeline_ended 觸發後才提交交貨紀錄。
# 場景切換期間由 StoryProgress 阻止寫入。
# ============================================================
func _on_quest_dialogue_ended() -> void:
	if not _is_playing_quest_dialogue:
		return
	var completed_timeline: String = _active_quest_timeline
	_active_quest_timeline = ""
	_is_playing_quest_dialogue = false
	var turn_in_saved: bool = false
	if completed_timeline == MERCHANT_TURN_IN_ID:
		turn_in_saved = StoryProgress.commit_merchant_turn_in(
			self,
			completed_timeline
		)
	else:
		push_warning("【商店NPC】交貨劇情 ID 不正確：" + completed_timeline)
	# 劇情結束後解除玩家控制鎖。
	var player: Player = _quest_player
	_quest_player = null
	if is_instance_valid(player) and DataManager.player_node == player:
		player.is_in_dialogue = false
		if is_instance_valid(player.state_machine):
			player.state_machine.process_mode = Node.PROCESS_MODE_INHERIT
	if turn_in_saved:
		_log("A014E 已完成，永久交貨紀錄保存成功")
		_log("後續商人對話將使用 A015")
	else:
		_log("A014E 尚未成功保存，保留重新交貨能力")
	if _can_interact():
		show_prompt()
# ============================================================
# 14. 顯示 E 鍵提示及浮動動畫
# ============================================================
func show_prompt() -> void:
	if not is_instance_valid(interact_prompt):
		return
	if interact_prompt.visible:
		return
	interact_prompt.show()
	if tween and tween.is_valid():
		tween.kill()
	interact_prompt.position.y = prompt_original_y
	tween = create_tween().set_loops()
	tween.tween_property(interact_prompt, "position:y", prompt_original_y - 15.0, 0.5).set_trans(Tween.TRANS_SINE)
	tween.tween_property(interact_prompt, "position:y", prompt_original_y, 0.5).set_trans(Tween.TRANS_SINE)
# ============================================================
# 15. 隱藏互動提示
# ============================================================
func _hide_interact_prompt() -> void:
	if not is_instance_valid(interact_prompt):
		return
	interact_prompt.hide()
	if tween and tween.is_valid():
		tween.kill()
	tween = null
	interact_prompt.position.y = prompt_original_y
# ============================================================
# 16. 保留原版 hide_prompt() 接口
# ============================================================
func hide_prompt() -> void:
	_hide_interact_prompt()
	_close_current_shop("玩家離開商人互動範圍")
# ============================================================
# 17. 玩家進入互動範圍
# ============================================================
func _on_body_entered(body: Node2D) -> void:
	if debug_log:
		print("【商店NPC】有物體進入範圍：", body.name)
	if not body is Player:
		return
	if body != DataManager.player_node:
		return
	_nearby_player = body as Player
	player_in_range = true
	if _can_interact():
		show_prompt()
# ============================================================
# 18. 玩家離開互動範圍
# ============================================================
func _on_body_exited(body: Node2D) -> void:
	if not body is Player:
		return
	if body != _nearby_player:
		return
	player_in_range = false
	hide_prompt()
	_nearby_player = null
# ============================================================
# 19. 場景轉換保護
# ============================================================
func _on_transition_started(_scene_path: String) -> void:
	_hide_interact_prompt()
	_close_current_shop("場景開始切換")
# ============================================================
# 20. 離開場景樹時清理
# 不保存未完成的交貨劇情。
# ============================================================
func _exit_tree() -> void:
	if SceneTransition.transition_started.is_connected(_on_transition_started):
		SceneTransition.transition_started.disconnect(_on_transition_started)
	if Dialogic.timeline_ended.is_connected(_on_quest_dialogue_ended):
		Dialogic.timeline_ended.disconnect(_on_quest_dialogue_ended)
	if tween and tween.is_valid():
		tween.kill()
	_close_current_shop("商人 NPC 已離開場景")
	current_shop_instance = null
	_shop_instance_id = 0
	player_in_range = false
	_nearby_player = null
	_quest_player = null
	_active_quest_timeline = ""
	_is_playing_quest_dialogue = false
# ============================================================
# 21. 除錯輸出
# ============================================================
func _log(message: String) -> void:
	if debug_log:
		print("【商店NPC】" + message)
