
extends Node
class_name BossWorldTracker
# ============================================================
# 《眠境 RE:RECOLOR》
# BossWorldTracker V1.2
# Godot 4.5.1
# 負責 Boss 永久擊敗狀態
# ============================================================

@export_group("Boss 設定")
@export var boss_path: NodePath = NodePath("../Big_Colorless_Dango")
@export var boss_world_id: String = "am009b_dango_king"

@export_group("除錯設定")
@export var debug_log: bool = true

var _boss: Node2D = null
var _defeat_recorded: bool = false

# ============================================================
# 初始化
# ============================================================
func _ready() -> void:
	set_process(false)
	await get_tree().process_frame
	_initialize_tracker()

func _initialize_tracker() -> void:
	_boss = get_node_or_null(boss_path) as Node2D
	if not is_instance_valid(_boss):
		push_error("【BossWorldTracker】找不到 Boss：" + str(boss_path))
		return
	if not WorldProgress.has_active_session():
		_log("目前沒有正式存檔工作階段，略過永久狀態檢查")
		return
	if WorldProgress.is_boss_defeated(boss_world_id):
		_hide_defeated_boss()
		return
	if not _boss.tree_exiting.is_connected(_on_boss_tree_exiting):
		_boss.tree_exiting.connect(_on_boss_tree_exiting)
	set_process(true)
	_log("Boss 監控啟動：" + boss_world_id)

# ============================================================
# Boss 死亡監控
# ============================================================
func _process(_delta: float) -> void:
	if not is_instance_valid(_boss):
		set_process(false)
		return
	if _is_boss_dead():
		_record_boss_defeat()

func _is_boss_dead() -> bool:
	if not is_instance_valid(_boss):
		return false
	var dead: bool = false
	if "is_dead" in _boss:
		dead = bool(_boss.get("is_dead"))
	if "current_hp" in _boss:
		dead = dead or float(_boss.get("current_hp")) <= 0.0
	if "hp" in _boss:
		dead = dead or float(_boss.get("hp")) <= 0.0
	return dead

func _on_boss_tree_exiting() -> void:
	if _is_boss_dead():
		_record_boss_defeat()

# ============================================================
# 登記永久擊敗
# ============================================================
func _record_boss_defeat() -> void:
	if _defeat_recorded:
		return
	if not WorldProgress.has_active_session():
		return
	if not WorldProgress.mark_boss_defeated(boss_world_id):
		return
	_defeat_recorded = true
	set_process(false)
	_log("Boss 永久擊敗紀錄已登記：" + boss_world_id)
	_log("等待正式畫架保存世界資料")

# ============================================================
# 已擊敗 Boss：永久隱藏
# ============================================================
func _hide_defeated_boss() -> void:
	if not is_instance_valid(_boss):
		return
	_disable_boss_branch(_boss)
	_boss.visible = false
	_boss.modulate.a = 0.0
	set_process(false)
	_defeat_recorded = true
	_log("已還原永久擊敗狀態：" + boss_world_id)
	_log("Boss 已隱藏，碰撞及 AI 全部關閉")

# ============================================================
# 遞迴關閉 Boss 所有子節點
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
# 除錯輸出
# ============================================================
func _log(message: String) -> void:
	if debug_log:
		print("【BossWorldTracker】" + message)
