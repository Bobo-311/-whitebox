
extends State

# ==========================================
# ⚙️ Boss 決策大腦
# ==========================================
@export_category("🧠 Boss 決策大腦 (終極版)")

@export_group("移動速度")
@export var chase_speed: float = 60.0
@export var retreat_speed: float = 80.0

@export_group("距離閾值 (甜區設定)")
@export var cheese_distance: float = 600.0
@export var retreat_distance: float = 300.0
@export var close_counter_distance: float = 100.0

@export_group("技能冷卻時間 (CD)")
@export var poison_cd_time: float = 5.0
@export var poison_close_cd_time: float = 8.0
@export var minion_cd_time: float = 6.0

# ==========================================
# ⚙️ 特殊技能冷卻設定
# ==========================================
@export_group("王a燈 (牆角大跳) 設定")
@export var jump_strike_cd_time: float = 12.0
@export var jump_strike_trigger_dist: float = 60.0

var jump_strike_cd: float = 0.0

# ==========================================
# ⏳ 內部 CD 計時器
# ==========================================
var poison_cd: float = 2.0
var poison_close_cd: float = 0.0
var minion_cd: float = 0.0


func enter() -> void:
	pass


func state_physics_update(delta: float) -> void:

	# 1. 運轉技能冷卻時間
	if poison_cd > 0:
		poison_cd -= delta

	if poison_close_cd > 0:
		poison_close_cd -= delta

	if minion_cd > 0:
		minion_cd -= delta

	if jump_strike_cd > 0:
		jump_strike_cd -= delta

	# 2. 抓取玩家實體
	if not character.player_node and DataManager and DataManager.player_node:
		character.player_node = DataManager.player_node
		character.can_see_player = true

	# 玩家不存在或已死亡時停止攻擊
	if (
		not character.player_node
		or (
			"is_dead" in character.player_node
			and character.player_node.is_dead
		)
	):
		character.velocity = Vector2.ZERO
		character.play_animation("idle", character.last_facing_vec)
		return

	# 3. 計算真實距離與方向
	var target_pos = character.player_node.global_position
	var dist = character.global_position.distance_to(target_pos)
	var dir = character.global_position.direction_to(target_pos)

	# ==========================================
	# ⚡ 優先級決策樹
	# ==========================================

	# 優先級 0：無路可退的絕境 (牆角大跳突圍)
	if (
		character.is_on_wall()
		and dist < jump_strike_trigger_dist
		and jump_strike_cd <= 0
	):
		jump_strike_cd = jump_strike_cd_time
		state_machine.change_state("JumpStrike")
		return

	# 優先級 1：極度危機 (玩家貼臉)
	if dist < close_counter_distance:
		if poison_close_cd <= 0:
			poison_close_cd = poison_close_cd_time
			state_machine.change_state("SpitPoisonClose")
			return

	# 優先級 2：危險逼近區 (倒退與沿牆側滑)
	if dist < retreat_distance:
		var retreat_dir = dir * -1
		character.last_facing_vec = dir

		if character.is_on_wall():
			var wall_normal = character.get_wall_normal()
			var slide_dir = retreat_dir.slide(wall_normal).normalized()

			character.velocity = slide_dir * retreat_speed

			if character.get_real_velocity().length() < 10.0:
				character.play_animation("idle", dir)
			else:
				character.play_animation("move", dir)

		else:
			character.velocity = retreat_dir * retreat_speed
			character.play_animation("move", dir)

		return

	# 優先級 3：極遠逃課區 (吐追擊小怪)
	if dist > cheese_distance:
		character.last_facing_vec = dir

		if minion_cd <= 0:
			minion_cd = minion_cd_time
			state_machine.change_state("SpitMinion")
			return

		else:
			character.velocity = dir * chase_speed
			character.play_animation("move", dir)
			return

	# 優先級 4：主力交戰區 (吐毒)
	character.velocity = Vector2.ZERO
	character.last_facing_vec = dir

	if poison_cd <= 0:
		poison_cd = poison_cd_time
		state_machine.change_state("SpitPoison")
		return

	# 所有技能 CD 中，原地待機
	character.play_animation("idle", dir)
