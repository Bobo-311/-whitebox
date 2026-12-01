
extends BaseEnemy
class_name BigDango

# ==========================================
# ⚙️ Boss 專屬配置與鎖血設定
# ==========================================
@export_category("💣 Boss 鎖血與召喚設定")
@export var boss_display_name: String = "糰子王"
@export var minion_scene: PackedScene

var hp_thresholds: Array[float] = [0.8, 0.6, 0.4, 0.2]
var current_phase_index: int = 0
var is_invincible: bool = false

@onready var boss_ui: CanvasLayer = get_node_or_null("BossUI_dango")


# ==========================================
# 🚀 開局初始化
# ==========================================
func _ready() -> void:
	super._ready()

	if not boss_ui:
		boss_ui = get_node_or_null("BossUI")

	if not boss_ui:
		for child in get_children():
			if child is CanvasLayer and child.has_method("init_boss"):
				boss_ui = child
				break

	if boss_ui and boss_ui.has_method("init_boss"):
		boss_ui.init_boss(boss_display_name, int(max_hp))

	if knockback_component:
		knockback_component.resistance = 0.0

	call_deferred("_wake_up_boss")


func _physics_process(delta: float) -> void:
	if Dialogic.current_timeline != null or (
		DataManager
		and is_instance_valid(DataManager.player_node)
		and DataManager.player_node.get("is_in_dialogue")
	):
		velocity = Vector2.ZERO
		return

	super._physics_process(delta)


func _wake_up_boss() -> void:
	if DataManager and DataManager.player_node:
		player_node = DataManager.player_node
		can_see_player = true

		if state_machine:
			state_machine.change_state("move")


# ==========================================
# 🛡️ 傷害攔截系統
# ==========================================
func handle_hurt() -> void:
	pass


func take_damage(
	amount: float,
	attacker_pos: Vector2 = Vector2.ZERO,
	dir: Vector2 = Vector2.ZERO,
	is_melee: bool = false,
	extra_knockback: float = 1.0
) -> void:

	if is_invincible or is_dead:
		return

	super.take_damage(
		amount,
		attacker_pos,
		dir,
		is_melee,
		0.0
	)

	if boss_ui and boss_ui.has_method("update_health"):
		boss_ui.update_health(int(current_hp))

	_check_hp_threshold()


# ==========================================
# 🩸 技能階段轉換與血量監控
# ==========================================
func _check_hp_threshold() -> void:
	if current_phase_index >= hp_thresholds.size() or is_dead:
		return

	var hp_ratio = float(current_hp) / float(max_hp)

	if hp_ratio <= hp_thresholds[current_phase_index]:
		current_phase_index += 1

		if state_machine:
			state_machine.change_state("LockHpSpawn")


# ==========================================
# 🎭 單面 Boss 動畫轉接器
# ==========================================
func play_animation(
	anim_name: String,
	dir: Vector2 = Vector2.ZERO
) -> void:

	if not animated_sprite_2d or not animated_sprite_2d.sprite_frames:
		return

	var target_anim = anim_name

	if anim_name == "move":
		var check_x = velocity.x if abs(velocity.x) > 1.0 else dir.x
		target_anim = "move_left" if check_x < 0 else "move_right"

	if animated_sprite_2d.sprite_frames.has_animation(target_anim):
		if (
			animated_sprite_2d.animation != target_anim
			or not animated_sprite_2d.is_playing()
		):
			animated_sprite_2d.play(target_anim)
	else:
		super.play_animation(anim_name, dir)


# ==========================================
# 💀 Boss 死亡入口
# ==========================================
func die() -> void:
	if is_dead:
		return

	is_dead = true

	if boss_ui and boss_ui.has_method("update_health"):
		boss_ui.update_health(0)

	if state_machine:
		state_machine.change_state("Die")

	drop_coin()
