
extends Node
class_name BossWorldTracker
# ============================================================
# 《眠境 RE:RECOLOR》
# BossWorldTracker V1.3｜Boss 擊敗即時保存監控
# Godot 4.5.1
# ============================================================
# 主要職責：
# 1. 尋找目前場景中的正式 Boss。
# 2. 等待正式存檔工作階段初始化。
# 3. 監控 Boss 死亡。
# 4. 呼叫 CheckpointManager 統一保存 Boss 擊敗紀錄。
# 5. 重新進入地圖時還原永久擊敗狀態。
# 6. 防止重複寫入及跨存檔槽污染。
# 7. 不直接操作 JSON。
# 8. 不保存玩家金幣、背包、快捷欄及貼紙。
# 9. 不修改 StoryProgress 及 A014C。
# 10. 只輸出存檔相關除錯訊息。
# ============================================================
@export_group("Boss 設定")
@export var boss_path: NodePath = NodePath("../../Big_Colorless_Dango")
@export var boss_node_name: StringName = &"Big_Colorless_Dango"
@export var boss_world_id: String = "am009b_dango_king"
@export_group("除錯設定")
@export var debug_log: bool = true
var _boss: Node2D = null
var _session_ready: bool = false
var _boss_dead_detected: bool = false
var _defeat_save_attempted: bool = false
var _defeat_recorded: bool = false
var _save_in_progress: bool = false
var _waiting_session_logged: bool = false
# ============================================================
# 1. 初始化
# ============================================================
func _ready() -> void:
	set_process(false)
	_log("Boss 擊敗保存監控腳本已執行")
	await get_tree().process_frame
	_boss = _resolve_boss()
	if not is_instance_valid(_boss):
		push_error("【BossWorldTracker】找不到 Boss 節點：" + str(boss_node_name))
		return
	_log("已找到 Boss 節點：" + str(_boss.get_path()))
	if not _boss.tree_exiting.is_connected(_on_boss_tree_exiting):
		_boss.tree_exiting.connect(_on_boss_tree_exiting)
	set_process(true)
	_try_activate_session()
	if not _defeat_recorded and _is_boss_dead():
		_boss_dead_detected = true
# ============================================================
# 2. 尋找 Boss
# 優先使用 Inspector 路徑，失敗時搜尋目前場景。
# ============================================================
func _resolve_boss() -> Node2D:
	var candidate: Node = get_node_or_null(boss_path)
	if candidate is Node2D and candidate.name == String(boss_node_name):
		return candidate as Node2D
	var scene_root: Node = get_tree().current_scene
	if is_instance_valid(scene_root):
		var found: Node = scene_root.find_child(
			String(boss_node_name),
			true,
			false
		)
		if found is Node2D:
			_log("已透過場景搜尋找到 Boss")
			return found as Node2D
	return null
# ============================================================
# 3. 正式存檔工作階段確認
# ============================================================
func _try_activate_session() -> void:
	if _session_ready:
		return
	if not WorldProgress.has_active_session():
		if not _waiting_session_logged:
			_log("等待正式存檔工作階段")
			_waiting_session_logged = true
		return
	_session_ready = true
	var slot_id: int = WorldProgress.get_loaded_slot_id()
	if WorldProgress.is_boss_defeated(boss_world_id):
		_hide_defeated_boss()
		return
	_log("Slot %02d Boss 擊敗即時保存監控已啟動" % slot_id)
# ============================================================
# 4. Boss 死亡監控
# ============================================================
func _process(_delta: float) -> void:
	if not _session_ready:
		_try_activate_session()
		if not _session_ready or _defeat_recorded:
			return
	if _defeat_recorded or _defeat_save_attempted:
		return
	if not _boss_dead_detected:
		if not is_instance_valid(_boss):
			set_process(false)
			return
		_boss_dead_detected = _is_boss_dead()
	if _boss_dead_detected:
		_record_boss_defeat()
func _is_boss_dead() -> bool:
	if not is_instance_valid(_boss):
		return false
	if "is_dead" in _boss:
		if bool(_boss.get("is_dead")):
			return true
	if "current_hp" in _boss:
		if float(_boss.get("current_hp")) <= 0.0:
			return true
	if "hp" in _boss:
		if float(_boss.get("hp")) <= 0.0:
			return true
	return false
func _on_boss_tree_exiting() -> void:
	if _is_boss_dead():
		_boss_dead_detected = true
		_log("已偵測 Boss 死亡，準備保存永久紀錄")
		call_deferred("_record_boss_defeat")
# ============================================================
# 5. Boss 擊敗即時保存
# 統一交由 CheckpointManager V9 處理。
# 不直接修改 JSON。
# 不提前修改 WorldProgress。
# ============================================================
func _record_boss_defeat() -> void:
	if _defeat_save_attempted or _defeat_recorded or _save_in_progress:
		return
	if not WorldProgress.has_active_session():
		if not _waiting_session_logged:
			_log("Boss 死亡已偵測，等待正式存檔工作階段")
			_waiting_session_logged = true
		return
	var slot_id: int = WorldProgress.get_loaded_slot_id()
	if slot_id <= 0 or SaveManager.current_slot_id != slot_id:
		_defeat_save_attempted = true
		push_error("【BossWorldTracker】正式存檔槽編號不一致")
		set_process(false)
		return
	_save_in_progress = true
	_defeat_save_attempted = true
	_log("正在保存 Slot %02d Boss 擊敗紀錄：%s" % [slot_id, boss_world_id])
	var success: bool = CheckpointManager.save_boss_defeat(boss_world_id)
	_save_in_progress = false
	if not success:
		_log("Boss 擊敗即時保存失敗，請檢查 CheckpointManager 錯誤訊息")
		set_process(false)
		return
	_defeat_recorded = true
	set_process(false)
	_log("Slot %02d Boss 擊敗紀錄即時保存成功：%s" % [slot_id, boss_world_id])
	_log("本次只保存 Boss 永久狀態")
	_log("玩家金幣及背包仍等待正式畫架保存")
# ============================================================
# 6. 已永久擊敗 Boss：重新進場時隱藏
# ============================================================
func _hide_defeated_boss() -> void:
	if not is_instance_valid(_boss):
		return
	_disable_boss_branch(_boss)
	_boss.visible = false
	_boss.modulate.a = 0.0
	_defeat_recorded = true
	set_process(false)
	_log("已還原 Boss 永久擊敗狀態：" + boss_world_id)
	_log("Boss 已隱藏，碰撞及 AI 已關閉")
# ============================================================
# 7. 遞迴關閉 Boss 所有子節點
# ============================================================
func _disable_boss_branch(node: Node) -> void:
	if not is_instance_valid(node):
		return
	node.process_mode = Node.PROCESS_MODE_DISABLED
	node.set_process(false)
	node.set_physics_process(false)
	if node is CollisionObject2D:
		var collision_object := node as CollisionObject2D
		collision_object.collision_layer = 0
		collision_object.collision_mask = 0
	if node is Area2D:
		var area := node as Area2D
		area.monitoring = false
		area.monitorable = false
	if node is CollisionShape2D:
		(node as CollisionShape2D).disabled = true
	if node is CollisionPolygon2D:
		(node as CollisionPolygon2D).disabled = true
	for child in node.get_children():
		_disable_boss_branch(child)
# ============================================================
# 8. 存檔專用輸出
# ============================================================
func _log(message: String) -> void:
	if debug_log:
		print("【BossWorldTracker】" + message)
