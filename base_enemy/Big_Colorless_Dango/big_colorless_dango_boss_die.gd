
extends State
const BOSS_CARGO_BOX_GROUP: String = "boss_cargo_box"
@export_category("死亡煙火秀：場景裝填")
@export var explosion_scene: PackedScene
@export var poison_puddle_scene: PackedScene
@export var minion_scene: PackedScene
@export var drop_box_scene: PackedScene
@export_category("死亡煙火秀：數值設定")
@export var minion_count: int = 5
@export var swell_time: float = 1.2
@export_group("小怪炸裂：拋物線物理設定")
@export var minion_scatter_radius: float = 250.0
@export var minion_arc_height: float = 200.0
@export var minion_flight_time: float = 0.8
func enter():
	character.velocity = Vector2.ZERO
	if "is_invincible" in character:
		character.is_invincible = true
	var body_col = character.get_node_or_null("CollisionShape2D")
	if body_col:
		body_col.set_deferred("disabled", true)
	_play_death_telegraph()
func _play_death_telegraph():
	var sprite = character.animated_sprite_2d
	if not sprite:
		return
	var camera = character.get_tree().get_first_node_in_group("camera")
	if camera and camera.has_method("apply_shake"):
		camera.apply_shake(15.0)
	character.play_animation("bomb")
	var tween = create_tween()
	tween.tween_property(sprite, "scale", Vector2(1.5, 1.5), swell_time).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	var mat = sprite.material as ShaderMaterial
	if mat:
		tween.parallel().tween_property(mat, "shader_parameter/state_color", Color(1.0, 0.1, 0.1, 1.0), swell_time)
	tween.finished.connect(_detonate)
func _detonate():
	var parent = character.get_parent()
	var spawn_pos = character.global_position
	if explosion_scene:
		var explosion = explosion_scene.instantiate()
		parent.add_child(explosion)
		explosion.global_position = spawn_pos
	if poison_puddle_scene:
		var puddle = poison_puddle_scene.instantiate()
		parent.add_child(puddle)
		puddle.global_position = spawn_pos
	if drop_box_scene:
		var already_picked: bool = DataManager.has_method("is_cutscene_completed") and DataManager.is_cutscene_completed("got_cargo")
		if not already_picked:
			var box_instance: Node = drop_box_scene.instantiate()
			var box: Node2D = box_instance as Node2D
			if is_instance_valid(box):
				box.add_to_group(BOSS_CARGO_BOX_GROUP)
				if box is Area2D:
					box.monitoring = false
				parent.add_child(box)
				box.global_position = spawn_pos
				box.scale = Vector2(0.3, 0.3)
				var box_tween = box.create_tween()
				box_tween.tween_property(box, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				box_tween.parallel().tween_property(box, "global_position:y", spawn_pos.y - 90.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
				box_tween.tween_property(box, "global_position:y", spawn_pos.y, 0.35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
				box_tween.tween_callback(func():
					if is_instance_valid(box) and box is Area2D:
						box.monitoring = true
				)
			else:
				box_instance.queue_free()
				push_error("【BossDeath】貨物箱場景根節點必須是 Node2D")
		else:
			pass
	else:
		push_error("【BossDeath】尚未指定 drop_box_scene")
	if minion_scene:
		for i in range(minion_count):
			var minion = minion_scene.instantiate()
			parent.add_child(minion)
			minion.visible = true
			minion.modulate = Color.WHITE
			if "is_illuminated_by_cat" in minion:
				minion.is_illuminated_by_cat = true
			minion.global_position = spawn_pos
			var angle = deg_to_rad(i * (360.0 / minion_count))
			var throw_dir = Vector2.RIGHT.rotated(angle)
			var target_pos = spawn_pos + (throw_dir * minion_scatter_radius)
			minion.set_physics_process(false)
			if "state_machine" in minion and minion.state_machine:
				minion.state_machine.set_physics_process(false)
			var m_col = minion.get_node_or_null("CollisionShape2D")
			if m_col:
				m_col.set_deferred("disabled", true)
			if "last_facing_vec" in minion:
				minion.last_facing_vec = throw_dir
				minion.play_animation("move", throw_dir)
			var move_tween = minion.create_tween()
			move_tween.tween_property(minion, "global_position", target_pos, minion_flight_time).set_trans(Tween.TRANS_LINEAR)
			var m_sprite = minion.get_node_or_null("AnimatedSprite2D")
			if m_sprite:
				var arc_tween = m_sprite.create_tween()
				arc_tween.tween_property(m_sprite, "position:y", -minion_arc_height, minion_flight_time / 2.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
				arc_tween.tween_property(m_sprite, "position:y", 0.0, minion_flight_time / 2.0).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			move_tween.finished.connect(func():
				if is_instance_valid(minion):
					if m_col:
						m_col.set_deferred("disabled", false)
					minion.set_physics_process(true)
					if "state_machine" in minion and minion.state_machine:
						minion.state_machine.set_physics_process(true)
			)
	var death_sprite = character.animated_sprite_2d
	if death_sprite and death_sprite.is_playing():
		var mat = death_sprite.material as ShaderMaterial
		if mat:
			mat.set_shader_parameter("state_color", Color.WHITE)
		await death_sprite.animation_finished
	character.queue_free()
