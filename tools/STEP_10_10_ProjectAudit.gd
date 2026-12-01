
@tool
extends EditorScript
# ============================================================
# 《眠境 RE:RECOLOR》
# STEP 10.10 Project Audit V1
# Godot 4.5.1
# 用途：自動盤點地圖、節點、腳本、Autoload、劇情及存檔
# 執行方式：在 Godot Script Editor 執行
# 輸出位置：res://STEP_10_10_PROJECT_AUDIT.txt
# 安全性：只讀取專案及存檔，不修改遊戲資料
# ============================================================
const OUTPUT_PATH: String = "res://STEP_10_10_PROJECT_AUDIT.txt"
const TARGET_SCENES: Array[String] = ["am002.tscn", "am009b.tscn"]
const EXCLUDED_DIRS: Array[String] = [".godot", ".git", "addons", "node_modules"]
const SCRIPT_NAME_HINTS: Array[String] = [
	"worldprogress", "checkpointmanager", "savemanager",
	"storyprogress", "playerprogress", "bossworldtracker",
	"merchant", "cargo", "door", "shortcut", "interact",
	"medium_box", "item"
]
const SCRIPT_KEYWORDS: Array[String] = [
	"mark_shortcut_opened", "is_shortcut_opened",
	"mark_unique_item_collected", "is_unique_item_collected",
	"save_boss_defeat", "got_cargo", "a014c", "a014d",
	"medium_box", "completion_flag_id", "quest_states",
	"npc_flags", "merchant_quest", "is_cutscene_completed",
	"mark_cutscene_completed", "defeated_bosses",
	"opened_shortcuts", "collected_unique_items"
]
const TEXT_EXTENSIONS: Array[String] = ["dtl", "tres", "txt", "cfg", "json", "csv"]
const TEXT_KEYWORDS: Array[String] = [
	"a014c", "a014d", "got_cargo", "merchant_quest",
	"medium_box", "defeated_bosses", "opened_shortcuts",
    "collected_unique_items"
]
const MAX_SOURCE_CHARS: int = 40000
const MAX_TEXT_RESOURCES: int = 100
var _report: PackedStringArray = PackedStringArray()
var _scene_paths: Array[String] = []
var _script_paths: Array[String] = []
var _script_seen: Dictionary = {}
var _inline_scripts: Dictionary = {}
var _text_paths: Array[String] = []
var _text_seen: Dictionary = {}
# ============================================================
# 1. 主執行入口
# ============================================================
func _run() -> void:
	_report.clear()
	_scene_paths.clear()
	_script_paths.clear()
	_script_seen.clear()
	_inline_scripts.clear()
	_text_paths.clear()
	_text_seen.clear()
	_add_section("眠境 RE:RECOLOR 專案自動盤點報告")
	_add("盤點時間：" + Time.get_datetime_string_from_system())
	_add("Godot 版本：" + str(Engine.get_version_info().get("string", "Unknown")))
	_add("輸出目的：STEP 10.10 地圖與永久狀態整合")
	_add("安全模式：唯讀盤點")
	_add("")
	_collect_autoloads()
	_find_target_scenes("res://")
	_scene_paths.sort()
	_add_section("一、目標地圖搜尋結果")
	if _scene_paths.is_empty():
		_add("沒有找到 AM002 或 AM009B 場景。")
	else:
		for scene_path in _scene_paths:
			_inspect_scene(scene_path)
	_add_section("二、專案相關腳本搜尋")
	_scan_project_files("res://")
	_script_paths.sort()
	_write_script_sources()
	_write_inline_scripts()
	_add_section("三、劇情及相關文字資源")
	_write_text_resources()
	_add_section("四、正式存檔及備份檢查")
	_inspect_all_save_slots()
	_add_section("五、盤點結束")
	_add("本次報告不會修改任何正式存檔。")
	_add("本次報告不會修改任何地圖或遊戲腳本。")
	_add("本次報告不會觸發 Boss、劇情或遊戲互動。")
	_add("如果有未儲存的編輯器變更，請先儲存後再執行盤點。")
	var output: FileAccess = FileAccess.open(OUTPUT_PATH, FileAccess.WRITE)
	if output == null:
		push_error("【ProjectAudit】無法建立報告：" + OUTPUT_PATH)
		return
	output.store_string("\n".join(_report))
	output.flush()
	output = null
	get_editor_interface().get_resource_filesystem().scan()
	print("========================================")
	print("【ProjectAudit】盤點完成")
	print("【ProjectAudit】報告位置：", OUTPUT_PATH)
	print("【ProjectAudit】地圖數量：", _scene_paths.size())
	print("【ProjectAudit】腳本數量：", _script_paths.size())
	print("【ProjectAudit】文字資源數量：", _text_paths.size())
	print("========================================")
# ============================================================
# 2. 報告排版
# ============================================================
func _add(value: String) -> void:
	_report.append(value)
func _add_section(title: String) -> void:
	_add("")
	_add("============================================================")
	_add(title)
	_add("============================================================")
# ============================================================
# 3. 搜尋 Autoload
# ============================================================
func _collect_autoloads() -> void:
	_add_section("Autoload 管理器")
	var project_text: String = FileAccess.get_file_as_string("res://project.godot")
	if project_text.is_empty():
		_add("無法讀取 project.godot")
		return
	var in_autoload: bool = false
	for raw_line in project_text.split("\n"):
		var line: String = raw_line.strip_edges()
		if line.begins_with("[") and line.ends_with("]"):
			in_autoload = line == "[autoload]"
			continue
		if not in_autoload or not line.contains("="):
			continue
		var separator: int = line.find("=")
		var manager_name: String = line.substr(0, separator).strip_edges()
		var raw_value: String = line.substr(separator + 1).strip_edges()
		var manager_path: String = raw_value.replace("\"", "").replace("'", "")
		if manager_path.begins_with("*"):
			manager_path = manager_path.substr(1)
		_add(manager_name + " -> " + manager_path)
		if manager_path.begins_with("res://") and manager_path.get_extension() == "gd":
			_queue_script(manager_path)
# ============================================================
# 4. 遞迴尋找指定地圖
# ============================================================
func _find_target_scenes(folder: String) -> void:
	var directory: DirAccess = DirAccess.open(folder)
	if directory == null:
		return
	directory.list_dir_begin()
	var entry: String = directory.get_next()
	while entry != "":
		if directory.current_is_dir():
			if not EXCLUDED_DIRS.has(entry):
				_find_target_scenes(folder.path_join(entry))
		elif TARGET_SCENES.has(entry.to_lower()):
			_scene_paths.append(folder.path_join(entry))
		entry = directory.get_next()
	directory.list_dir_end()
# ============================================================
# 5. 讀取地圖場景
# ============================================================
func _inspect_scene(scene_path: String) -> void:
	_add_section("地圖：" + scene_path)
	var packed_scene: PackedScene = ResourceLoader.load(scene_path) as PackedScene
	if packed_scene == null:
		_add("錯誤：無法載入場景")
		return
	var scene_root: Node = packed_scene.instantiate()
	if scene_root == null:
		_add("錯誤：無法建立場景節點")
		return
	_add("根節點：" + str(scene_root.name))
	_write_node_tree(scene_root, 0, scene_path + "::" + str(scene_root.name))
	scene_root.free()
# ============================================================
# 6. 遞迴記錄場景節點
# ============================================================
func _write_node_tree(node: Node, depth: int, node_path: String) -> void:
	var indent: String = "  ".repeat(depth)
	var node_line: String = indent + "- " + str(node.name) + " [" + node.get_class() + "]"
	var groups: Array = node.get_groups()
	if not groups.is_empty():
		node_line += " Groups=" + str(groups)
	_add(node_line)
	var script_resource: Script = node.get_script() as Script
	if script_resource != null:
		var script_path: String = script_resource.resource_path
		if script_path.begins_with("res://") and script_path.get_extension() == "gd" and not script_path.contains("::"):
			_add(indent + "  Script: " + script_path)
			_queue_script(script_path)
		else:
			_add(indent + "  Script: 內嵌腳本或無獨立路徑")
			if not script_resource.source_code.is_empty():
				_inline_scripts[node_path] = script_resource.source_code
	_write_exported_properties(node, indent)
	for child in node.get_children():
		_write_node_tree(child, depth + 1, node_path + "/" + str(child.name))
# ============================================================
# 7. 讀取 Inspector 匯出變數
# ============================================================
func _write_exported_properties(node: Node, indent: String) -> void:
	for property_info in node.get_property_list():
		var usage: int = int(property_info.get("usage", 0))
		if (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0:
			continue
		var property_name: String = String(property_info.get("name", ""))
		var property_value: Variant = node.get(property_name)
		_add(indent + "  @export " + property_name + " = " + _format_value(property_value))
# ============================================================
# 8. 格式化 Inspector 數值
# ============================================================
func _format_value(value: Variant) -> String:
	if value is Resource:
		var resource_path: String = value.resource_path
		if not resource_path.is_empty():
			return resource_path
		return "<Resource:" + value.get_class() + ">"
	if value is Node:
		return "<Node:" + str(value.name) + ">"
	if typeof(value) == TYPE_ARRAY or typeof(value) == TYPE_DICTIONARY:
		return var_to_str(value)
	return str(value)
# ============================================================
# 9. 將腳本加入待收集清單
# ============================================================
func _queue_script(script_path: String) -> void:
	if script_path.is_empty() or _script_seen.has(script_path):
		return
	_script_seen[script_path] = true
	_script_paths.append(script_path)
# ============================================================
# 10. 搜尋專案內相關腳本及資源
# ============================================================
func _scan_project_files(folder: String) -> void:
	var directory: DirAccess = DirAccess.open(folder)
	if directory == null:
		return
	directory.list_dir_begin()
	var entry: String = directory.get_next()
	while entry != "":
		if directory.current_is_dir():
			if not EXCLUDED_DIRS.has(entry):
				_scan_project_files(folder.path_join(entry))
		else:
			var full_path: String = folder.path_join(entry)
			var extension: String = entry.get_extension().to_lower()
			if extension == "gd":
				_consider_script(full_path)
			elif TEXT_EXTENSIONS.has(extension):
				_consider_text_resource(full_path)
		entry = directory.get_next()
	directory.list_dir_end()
# ============================================================
# 11. 判斷腳本是否與本次工作相關
# ============================================================
func _consider_script(script_path: String) -> void:
	var lower_path: String = script_path.to_lower()
	for hint in SCRIPT_NAME_HINTS:
		if lower_path.contains(hint):
			_queue_script(script_path)
			return
	var source: String = FileAccess.get_file_as_string(script_path)
	if source.is_empty():
		return
	var lower_source: String = source.to_lower()
	for keyword in SCRIPT_KEYWORDS:
		if lower_source.contains(keyword.to_lower()):
			_queue_script(script_path)
			return
# ============================================================
# 12. 判斷劇情及文字資源
# ============================================================
func _consider_text_resource(resource_path: String) -> void:
	var source: String = FileAccess.get_file_as_string(resource_path)
	if source.is_empty():
		return
	var lower_source: String = source.to_lower()
	var lower_path: String = resource_path.to_lower()
	var matched: bool = false
	for keyword in TEXT_KEYWORDS:
		if lower_source.contains(keyword.to_lower()) or lower_path.contains(keyword.to_lower()):
			matched = true
			break
	if matched and not _text_seen.has(resource_path):
		_text_seen[resource_path] = true
		if _text_paths.size() < MAX_TEXT_RESOURCES:
			_text_paths.append(resource_path)
# ============================================================
# 13. 輸出完整相關腳本
# ============================================================
func _write_script_sources() -> void:
	_add_section("相關 GDScript 完整原始碼")
	if _script_paths.is_empty():
		_add("沒有找到相關 GDScript。")
		return
	for script_path in _script_paths:
		_add("")
		_add("========== SCRIPT: " + script_path + " ==========")
		var script_resource: Script = ResourceLoader.load(script_path) as Script
		var source: String = ""
		if script_resource != null:
			source = script_resource.source_code
		if source.is_empty():
			source = FileAccess.get_file_as_string(script_path)
		if source.is_empty():
			_add("無法讀取腳本內容。")
		else:
			_add(_truncate(source, MAX_SOURCE_CHARS))
# ============================================================
# 14. 輸出內嵌腳本
# ============================================================
func _write_inline_scripts() -> void:
	_add_section("場景內嵌腳本")
	if _inline_scripts.is_empty():
		_add("沒有找到內嵌腳本。")
		return
	for node_path in _inline_scripts:
		_add("========== INLINE SCRIPT: " + str(node_path) + " ==========")
		_add(_truncate(str(_inline_scripts[node_path]), MAX_SOURCE_CHARS))
# ============================================================
# 15. 輸出相關劇情資源
# ============================================================
func _write_text_resources() -> void:
	if _text_paths.is_empty():
		_add("沒有找到符合關鍵字的文字資源。")
		return
	_text_paths.sort()
	for resource_path in _text_paths:
		_add("")
		_add("========== RESOURCE: " + resource_path + " ==========")
		var source: String = FileAccess.get_file_as_string(resource_path)
		_add(_truncate(source, MAX_SOURCE_CHARS))
# ============================================================
# 16. 檢查文字長度
# ============================================================
func _truncate(source: String, maximum: int) -> String:
	if source.length() <= maximum:
		return source
	return source.substr(0, maximum) + "\n...[內容過長，已截斷]"
# ============================================================
# 17. 檢查四格存檔及備份
# ============================================================
func _inspect_all_save_slots() -> void:
	for slot_id in range(1, SaveManagerSlotCount()):
		_add("")
		_add("========== SLOT %02d ==========" % slot_id)
		_inspect_save_file("user://saves/slot_%02d.json" % slot_id)
		_inspect_save_file("user://saves/slot_%02d.json.bak" % slot_id)
		_inspect_save_file("user://saves/slot_%02d.json.tmp" % slot_id)
# ============================================================
# 18. 存檔數量
# ============================================================
func SaveManagerSlotCount() -> int:
	return 5
# ============================================================
# 19. 只讀取存檔中的檢查點及世界永久資料
# 不讀取玩家金幣、背包或裝備
# ============================================================
func _inspect_save_file(save_path: String) -> void:
	_add("")
	_add("檔案：" + save_path)
	if not FileAccess.file_exists(save_path):
		_add("狀態：不存在")
		return
	var content: String = FileAccess.get_file_as_string(save_path)
	if content.is_empty():
		_add("狀態：空白或無法讀取")
		return
	var parser: JSON = JSON.new()
	var parse_error: Error = parser.parse(content)
	if parse_error != OK:
		_add("狀態：JSON 解析失敗")
		_add("錯誤：" + parser.get_error_message())
		return
	if typeof(parser.data) != TYPE_DICTIONARY:
		_add("狀態：JSON 根資料不是 Dictionary")
		return
	var data: Dictionary = parser.data
	_add("狀態：JSON 可讀取")
	_add("Slot ID：" + str(data.get("slot_id", "未知")))
	_add("Schema Version：" + str(data.get("schema_version", "未知")))
	var checkpoint: Variant = data.get("checkpoint", {})
	_add("Checkpoint：" + JSON.stringify(checkpoint, "\t"))
	var raw_meta: Variant = data.get("meta", {})
	if typeof(raw_meta) == TYPE_DICTIONARY:
		var meta: Dictionary = raw_meta
		var meta_summary: Dictionary = {
			"map_display_name": meta.get("map_display_name", ""),
			"updated_at_unix": meta.get("updated_at_unix", 0)
		}
		_add("Meta 摘要：" + JSON.stringify(meta_summary, "\t"))
	var world: Variant = data.get("world", {})
	if typeof(world) == TYPE_DICTIONARY:
		_add("World 永久資料：")
		_add(JSON.stringify(world, "\t"))
	else:
		_add("World 格式異常")
