
extends CanvasLayer

# ============================================================
# 《眠境 RE:RECOLOR》
# DevTestTools V2
# Godot 4.5.1
#
# 開發專用地圖快速傳送工具
#
# 功能：
# 1. 自動搜尋 AM002～AM009B 地圖
# 2. 顯示可傳送的地圖清單
# 3. 使用 SceneTransition V3 執行轉場
# 4. 保留目前正式存檔工作階段
# 5. 不修改正式畫架及死亡重生資料
# 6. AM002 使用正式畫架出生點
# 7. 其他地圖使用獨立 DevTestSpawnPoint
#
# 快捷鍵：Ctrl + Shift + F10
# ============================================================


# ============================================================
# 1. 基本設定
# ============================================================

const MAP_DIRECTORY := "res://Maps"
const MAP_PATTERN := "^AM00[2-9][A-Z]?$"

# 一般開發地圖使用的專用定位點。
const DEFAULT_DEV_SPAWN := "DevTestSpawnPoint"

# 特定地圖的出生點覆寫。
const MAP_SPAWN_OVERRIDES: Dictionary = {
	"AM002": "CheckpointSpawn_AM002_01",
	"AM009B": "DevTestSpawnPoint"
}

var _map_regex := RegEx.new()
var _map_entries: Array[Dictionary] = []

var _root_control: Control
var _panel: PanelContainer
var _map_list: VBoxContainer
var _status_label: Label


# ============================================================
# 2. 初始化
# ============================================================

func _ready() -> void:

	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 90

	if not OS.is_debug_build():
		set_process_input(false)
		return

	var compile_error := _map_regex.compile(MAP_PATTERN)

	if compile_error != OK:
		push_error("【DevTestTools】地圖搜尋規則初始化失敗")
		return

	_scan_maps()
	_build_interface()
	_rebuild_map_buttons()
	_update_status()

	if not SceneTransition.transition_finished.is_connected(
		_on_transition_finished
	):
		SceneTransition.transition_finished.connect(
			_on_transition_finished
		)

	if not SceneTransition.transition_failed.is_connected(
		_on_transition_failed
	):
		SceneTransition.transition_failed.connect(
			_on_transition_failed
		)

	set_process_input(true)

	print("【DevTestTools】V2 初始化完成")
	print("【DevTestTools】搜尋到地圖數量：", _map_entries.size())


# ============================================================
# 3. 自動搜尋地圖
# ============================================================

func _scan_maps() -> void:

	_map_entries.clear()

	_collect_maps_in_directory(MAP_DIRECTORY)

	_map_entries.sort_custom(
		func(a, b):
			return str(a["name"]).to_upper() < str(b["name"]).to_upper()
	)


func _collect_maps_in_directory(directory_path: String) -> void:

	var directory := DirAccess.open(directory_path)

	if directory == null:
		push_warning("【DevTestTools】無法開啟資料夾：" + directory_path)
		return

	directory.list_dir_begin()

	while true:

		var file_name := directory.get_next()

		if file_name.is_empty():
			break

		if file_name == "." or file_name == "..":
			continue

		var full_path := directory_path + "/" + file_name

		if directory.current_is_dir():
			_collect_maps_in_directory(full_path)
			continue

		if file_name.get_extension().to_lower() != "tscn":
			continue

		var map_name := file_name.get_basename()

		if _map_regex.search(map_name.to_upper()) == null:
			continue

		if not ResourceLoader.exists(full_path, "PackedScene"):
			continue

		_map_entries.append({
			"name": map_name,
			"path": full_path
		})

	directory.list_dir_end()


# ============================================================
# 4. 建立開發工具介面
# ============================================================

func _build_interface() -> void:

	_root_control = Control.new()

	_root_control.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT
	)

	_root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE

	add_child(_root_control)

	_panel = PanelContainer.new()

	_panel.name = "DevTestPanel"
	_panel.position = Vector2(24, 72)
	_panel.custom_minimum_size = Vector2(310, 390)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	_root_control.add_child(_panel)

	var body := VBoxContainer.new()

	body.add_theme_constant_override("separation", 8)

	_panel.add_child(body)

	# 標題列。
	var header := HBoxContainer.new()

	body.add_child(header)

	var title := Label.new()

	title.text = "DEV TEST TOOLS"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	header.add_child(title)

	var refresh_button := Button.new()

	refresh_button.text = "重新掃描"
	refresh_button.pressed.connect(_refresh_maps)

	header.add_child(refresh_button)

	var close_button := Button.new()

	close_button.text = "關閉"
	close_button.pressed.connect(_close_panel)

	header.add_child(close_button)

	# 工作階段狀態。
	_status_label = Label.new()

	_status_label.custom_minimum_size = Vector2(280, 48)

	body.add_child(_status_label)

	# 出生點說明。
	var hint := Label.new()

	hint.text = "AM002 使用正式畫架點，其餘使用 DevTestSpawnPoint。"

	body.add_child(hint)

	# 地圖清單。
	var scroll := ScrollContainer.new()

	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(280, 260)

	body.add_child(scroll)

	_map_list = VBoxContainer.new()

	_map_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	scroll.add_child(_map_list)

	_panel.visible = false


# ============================================================
# 5. 更新地圖按鈕
# ============================================================

func _rebuild_map_buttons() -> void:

	for child in _map_list.get_children():
		_map_list.remove_child(child)
		child.queue_free()

	if _map_entries.is_empty():

		var empty_label := Label.new()

		empty_label.text = "找不到 AM002～AM009B 地圖。"

		_map_list.add_child(empty_label)

		return

	for map_data in _map_entries:

		var map_button := Button.new()

		map_button.text = str(map_data["name"])

		map_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		map_button.pressed.connect(
			_request_map.bind(map_data)
		)

		_map_list.add_child(map_button)


func _refresh_maps() -> void:

	_scan_maps()
	_rebuild_map_buttons()
	_update_status()

	print("【DevTestTools】地圖清單已更新")


# ============================================================
# 6. 取得地圖對應的出生點名稱
# ============================================================

func _get_spawn_marker_name(map_name: String) -> String:

	var normalized_name := map_name.to_upper()

	return str(
		MAP_SPAWN_OVERRIDES.get(
			normalized_name,
			DEFAULT_DEV_SPAWN
		)
	)


# ============================================================
# 7. 驗證目標地圖出生點
#
# 不使用 PortalSpawnPoint。
# 直接驗證各地圖指定的 Marker2D。
# ============================================================

func _resolve_spawn_marker(
	scene_path: String,
	map_name: String
) -> String:

	var spawn_name := _get_spawn_marker_name(map_name)

	var packed_scene := ResourceLoader.load(
		scene_path,
        "PackedScene"
	) as PackedScene

	if packed_scene == null:
		return ""

	var preview := packed_scene.instantiate()

	if preview == null:
		return ""

	var marker: Node = preview.find_child(
		spawn_name,
		true,
		false
	)

	var valid := marker is Node2D

	preview.free()

	if not valid:
		return ""

	return spawn_name


# ============================================================
# 8. 執行快速傳送
# ============================================================

func _request_map(map_data: Dictionary) -> void:

	if SceneTransition.is_transitioning:

		_update_status("目前正在轉場，請稍候。")

		return

	var scene_path := str(map_data["path"])
	var map_name := str(map_data["name"])

	# 不重複切換目前地圖。
	var current_scene := get_tree().current_scene

	if (
		is_instance_valid(current_scene)
		and current_scene.scene_file_path == scene_path
	):

		_update_status("目前已經在 " + map_name)

		return

	# 依照地圖選擇正確的出生點。
	var spawn_name := _resolve_spawn_marker(
		scene_path,
		map_name
	)

	if spawn_name.is_empty():

		var expected_name := _get_spawn_marker_name(map_name)

		push_warning(
            "【DevTestTools】"
			+ map_name
			+ " 缺少有效的 "
			+ expected_name
			+ "（Node2D）"
		)

		_update_status(
			"缺少出生點：" + expected_name
		)

		return

	# 清除舊版快速傳送旗標。
	DataManager.is_teleporting = false

	# 保留原本正式存檔工作階段。
	if not WorldProgress.has_active_session():

		push_warning(
            "【DevTestTools】目前沒有正式存檔工作階段，"
			+ "Boss 擊敗紀錄僅供測試。"
		)

	_update_status("正在前往 " + map_name)

	print("【DevTestTools】目標地圖：", map_name)
	print("【DevTestTools】使用出生點：", spawn_name)

	# 隱藏面板。
	_panel.visible = false

	# 使用既有 SceneTransition V3。
	# 不呼叫 WorldEntry。
	# 不修改正式畫架及死亡重生資料。
	SceneTransition.change_map(
		scene_path,
		spawn_name,
		Vector2.ZERO
	)


# ============================================================
# 9. 轉場結果
# ============================================================

func _on_transition_finished(scene_path: String) -> void:

	var map_name := scene_path.get_file().get_basename()

	_update_status("成功抵達 " + map_name)

	print("【DevTestTools】傳送成功：", map_name)


func _on_transition_failed(
	scene_path: String,
	reason: String
) -> void:

	_update_status("傳送失敗：" + reason)

	push_warning(
        "【DevTestTools】"
		+ scene_path
		+ " / "
		+ reason
	)


# ============================================================
# 10. 工作階段狀態
# ============================================================

func _update_status(extra_message: String = "") -> void:

	if not is_instance_valid(_status_label):
		return

	var current_map_name := "未知"

	var current_scene := get_tree().current_scene

	if is_instance_valid(current_scene):

		if not current_scene.scene_file_path.is_empty():

			current_map_name = (
				current_scene.scene_file_path.get_file().get_basename()
			)

	if WorldProgress.has_active_session():

		var slot_id := WorldProgress.get_loaded_slot_id()

		_status_label.text = (
            "目前地圖：%s\n正式存檔：Slot %02d"
			% [current_map_name, slot_id]
		)

	else:

		_status_label.text = (
            "目前地圖：%s\n未載入正式存檔（不保存 Boss 紀錄）"
			% current_map_name
		)

	if not extra_message.is_empty():

		_status_label.text += "\n" + extra_message


# ============================================================
# 11. 開關介面
# ============================================================

func _input(event: InputEvent) -> void:

	if not is_instance_valid(_panel):
		return

	if event is InputEventKey:

		var key_event := event as InputEventKey

		if (
			key_event.pressed
			and not key_event.echo
			and key_event.keycode == KEY_F10
			and key_event.ctrl_pressed
			and key_event.shift_pressed
		):

			_panel.visible = not _panel.visible

			_update_status()

			get_viewport().set_input_as_handled()


func _close_panel() -> void:

	_panel.visible = false
