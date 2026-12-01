
@tool
extends EditorScript
# ============================================================
# 《眠境 RE:RECOLOR》
# STEP 10.10｜ShopNPC 全場景定位工具
# Godot 4.5.1
# 用途：掃描全部場景，尋找掛載 shop_npc.gd 的節點
# 安全性：只讀，不修改場景、存檔及玩家資料
# ============================================================
const TARGET_SCRIPT_PATH: String = "res://ShopUI/shop_npc.gd"
func _run() -> void:
	print("========================================")
	print("【STEP 10.10】開始搜尋商人所在場景")
	print("========================================")
	var scene_paths: Array[String] = []
	_collect_scene_paths("res://", scene_paths)
	scene_paths.sort()
	var results: Array[String] = []
	var scanned_count: int = 0
	for scene_path in scene_paths:
		var packed_scene: PackedScene = ResourceLoader.load(scene_path) as PackedScene
		if packed_scene == null:
			continue
		var scene_root: Node = packed_scene.instantiate()
		if scene_root == null:
			continue
		scanned_count += 1
		_scan_node(scene_root, scene_path, results)
		scene_root.free()
	print("【掃描完成】場景數量：", scanned_count)
	if results.is_empty():
		print("【搜尋結果】沒有找到直接掛載 ShopNPC 的場景")
		print("目前沒有任何已掃描場景直接使用：", TARGET_SCRIPT_PATH)
		print("需要進一步確認是否由程式動態建立。")
	else:
		print("【找到商人】")
		for result in results:
			print(result)
	print("========================================")
	print("【STEP 10.10】搜尋結束")
	print("========================================")
func _collect_scene_paths(folder_path: String, output: Array[String]) -> void:
	var directory: DirAccess = DirAccess.open(folder_path)
	if directory == null:
		push_warning("無法讀取資料夾：" + folder_path)
		return
	directory.list_dir_begin()
	var entry_name: String = directory.get_next()
	while entry_name != "":
		if entry_name == "." or entry_name == "..":
			entry_name = directory.get_next()
			continue
		var full_path: String = folder_path.path_join(entry_name)
		if directory.current_is_dir():
			if entry_name != ".godot" and entry_name != ".git":
				_collect_scene_paths(full_path, output)
		else:
			var extension: String = entry_name.get_extension().to_lower()
			if extension == "tscn" or extension == "scn":
				output.append(full_path)
		entry_name = directory.get_next()
	directory.list_dir_end()
func _scan_node(node: Node, scene_path: String, results: Array[String]) -> void:
	var attached_script: Script = node.get_script() as Script
	if attached_script != null:
		if attached_script.resource_path == TARGET_SCRIPT_PATH:
			results.append(
				"場景：" + scene_path
				+ " | 節點：" + str(node.get_path())
				+ " | 名稱：" + node.name
			)
	for child in node.get_children():
		_scan_node(child, scene_path, results)
