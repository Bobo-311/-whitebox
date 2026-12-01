
extends Node
# ============================================================
# 《眠境 RE:RECOLOR》
# BossLootRestore V1.0
# STEP 10.9.4｜Boss 死亡後貨物箱恢復
# Godot 4.5.1
# 掛載位置：AM009B / BossLootRestore
# ============================================================
# 主要職責：
# 1. 等待地圖及永久存檔資料初始化。
# 2. 查詢 WorldProgress 的 Boss 擊敗狀態。
# 3. 查詢 DataManager 的 got_cargo 取得狀態。
# 4. Boss 已死亡但貨物未領取時，重新生成 medium_box。
# 5. 貨物已領取時，不生成貨物箱。
# 6. 沿用原本 Boss 死亡時的生成位置及彈跳動畫。
# ============================================================
# 不負責：
# - Boss 擊殺登記。
# - Boss 死亡動畫。
# - BossWorldTracker 狀態管理。
# - StoryProgress 劇情保存。
# - CheckpointManager 正式存檔。
# - medium_box 內部互動。
# ============================================================
# 1. 正式資源
# ============================================================
@export_group("貨物箱資源")
@export var cargo_box_scene: PackedScene = preload("res://單獨物件場景/medium_box.tscn")
# ============================================================
# 2. Boss 身分設定
# ============================================================
@export_group("Boss 設定")
@export var boss_path: NodePath = NodePath("../Big_Colorless_Dango")
@export var boss_world_id: String = "am009b_dango_king"
# ============================================================
# 3. 貨物取得設定
# ============================================================
@export_group("貨物設定")
@export var cargo_flag_id: String = "got_cargo"
# ============================================================
# 4. 動畫設定
# ============================================================
@export_group("貨物生成動畫")
@export var spawn_start_scale: float = 0.3
@export var spawn_jump_height: float = 90.0
@export var spawn_rise_duration: float = 0.3
@export var spawn_fall_duration: float = 0.35
# ============================================================
# 5. 除錯設定
# ============================================================
@export_group("除錯設定")
@export var debug_log: bool = true
var _restore_started: bool = false
# ============================================================
# 6. 初始化
# 等待其他場景節點完成 _ready。
# ============================================================
func _ready() -> void:
	call_deferred("_restore_cargo_box")
# ============================================================
# 7. 貨物箱恢復主流程
# ============================================================
func _restore_cargo_box() -> void:
	if _restore_started:
		return
	_restore_started = true
	# 等待一個 process frame，確保正式存檔狀態已還原。
	await get_tree().process_frame
	# A. 確認正式存檔工作階段。
	if not WorldProgress.has_active_session():
		_log("沒有有效的正式存檔工作階段，略過貨物箱恢復")
		return
	# B. 確認 Boss 是否已永久擊敗。
	if not WorldProgress.is_boss_defeated(boss_world_id):
		_log("Boss 尚未永久擊敗，不需要恢復貨物箱")
		return
	# C. 確認貨物是否已永久取得。
	if not DataManager.has_method("is_cutscene_completed"):
		push_error("【BossLootRestore】DataManager 缺少 is_cutscene_completed")
		return
	if DataManager.is_cutscene_completed(cargo_flag_id):
		_log("貨物已永久取得，不再生成貨物箱")
		return
	# D. 取得原本 Boss 節點。
	var boss: Node2D = get_node_or_null(boss_path) as Node2D
	if not is_instance_valid(boss):
		push_error("【BossLootRestore】找不到 Boss：" + str(boss_path))
		return
	# E. 取得原本 Boss 所屬的父節點。
	var spawn_parent: Node = boss.get_parent()
	if not is_instance_valid(spawn_parent):
		push_error("【BossLootRestore】找不到 Boss 的父節點")
		return
	# F. 防止同一張地圖重複生成貨物箱。
	if spawn_parent.has_node("medium_box"):
		_log("場景中已存在 medium_box，不重複生成")
		return
	# G. 正式生成貨物箱。
	_spawn_cargo_box(spawn_parent, boss.global_position)
# ============================================================
# 8. 生成貨物箱
# 完全沿用 Boss 死亡時的生成位置。
# ============================================================
func _spawn_cargo_box(spawn_parent: Node, spawn_position: Vector2) -> void:
	if not is_instance_valid(cargo_box_scene):
		push_error("【BossLootRestore】Cargo Box Scene 尚未載入")
		return
	# 確認場景根節點必須是 Area2D。
	var instance: Node = cargo_box_scene.instantiate()
	if not instance is Area2D:
		instance.free()
		push_error("【BossLootRestore】medium_box 根節點必須是 Area2D")
		return
	var cargo_box: Area2D = instance as Area2D
	cargo_box.name = "medium_box"
	# 生成動畫期間暫時關閉互動感應。
	cargo_box.monitoring = false
	# 加入與原本 Boss 掉落物相同的父節點。
	spawn_parent.add_child(cargo_box)
	# 設定原本 Boss 的死亡位置。
	cargo_box.global_position = spawn_position
	# 播放貨物箱生成動畫。
	_play_spawn_animation(cargo_box, spawn_position)
	_log("已重新生成 medium_box")
	_log("生成位置：" + str(spawn_position))
# ============================================================
# 9. 貨物箱生成動畫
# 沿用原本 Boss 死亡腳本的彈跳效果。
# ============================================================
func _play_spawn_animation(cargo_box: Area2D, spawn_position: Vector2) -> void:
	cargo_box.scale = Vector2.ONE * spawn_start_scale
	var tween: Tween = cargo_box.create_tween()
	# 第一階段：放大並向上彈起。
	tween.tween_property(cargo_box, "scale", Vector2.ONE, spawn_rise_duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(cargo_box, "global_position:y", spawn_position.y - spawn_jump_height, spawn_rise_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# 第二階段：彈跳落地。
	tween.tween_property(cargo_box, "global_position:y", spawn_position.y, spawn_fall_duration).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	# 第三階段：動畫結束，開啟互動感應。
	tween.tween_callback(func():
		if is_instance_valid(cargo_box):
			cargo_box.monitoring = true
			_log("medium_box 已完成生成動畫，開放互動")
	)
# ============================================================
# 10. 除錯輸出
# ============================================================
func _log(message: String) -> void:
	if debug_log:
		print("【BossLootRestore】" + message)
