extends Window

@onready var text_edit: TextEdit = $VBoxContainer/HBoxContainer/TextEdit
@onready var scan_button: Button = $VBoxContainer/HBoxContainer/ScanButton
@onready var label: Label = $VBoxContainer/HBoxContainer2/Label
@onready var _mods_container: HBoxContainer = $VBoxContainer/ScrollContainer/HBoxContainer
@onready var _missing_files_dialog: AcceptDialog = $MissingFilesDialog
var _filename_regex: RegEx = RegEx.create_from_string("[^a-zA-Z0-9]+")

const MOD_PREVIEW: PackedScene = preload("uid://c45svlpc24u65")
const TYPE_IMG: StringName = StringName("Images")
const TYPE_MESH: StringName = StringName("Models")
const NOT_FOUND: StringName = StringName("NotFound")

var _tts_dir: DirAccess

func _scan_dir_for_mods(dir: DirAccess) -> Dictionary:
	var out: Dictionary = {}
	dir = DirAccess.open(dir.get_current_dir(true))
	dir.change_dir("Workshop")
	var files: PackedStringArray = dir.get_files()
	for file: String in files:
		if file.ends_with(".json") and !file.begins_with("WorkshopFileInfos"):
			var data: FileAccess = FileAccess.open(dir.get_current_dir(true) + "/" + file, FileAccess.READ)
			out[file.replace(".json", "")] = JSON.parse_string(data.get_as_text())
	
	return out


func _on_scan_button_pressed() -> void:
	var dir: DirAccess = DirAccess.open(text_edit.text + "/Mods")
	var err: Error = DirAccess.get_open_error()
	if err != Error.OK:
		label.text = "Directory can't be used! %s" % err
		return
	
	_tts_dir = dir
	
	var mods: Dictionary = _scan_dir_for_mods(dir)
	for mod: String in mods:
		var data: Dictionary = mods[mod]
		var name: String = data.get("SaveName", "???")
		var image: Image = Image.load_from_file("%s/Workshop/%s.png" % [dir.get_current_dir(true), mod])
		var preview: ModPreview = MOD_PREVIEW.instantiate()
		preview.set_meta("mod_json", data)
		preview.set_meta("mod_id", mod)
		_mods_container.add_child(preview)
		preview.set_text(name, mod)
		if image != null:
			preview.set_image(image)


func _on_import_button_pressed() -> void:
	var mod_id: String
	var mod_json: Dictionary
	for child: Node in _mods_container.get_children():
		if child is ModPreview and child.selected:
			mod_id = child.get_meta("mod_id")
			mod_json = child.get_meta("mod_json")
			break
			
	if mod_id == null:
		push_error("No mod selected")
		return
	
	var links: Dictionary = TtsImport.collect_links(mod_json["ObjectStates"], {})
	TtsImport.collect_links([mod_json], links)	# collect top-level stuff (skybox etc)
	var files: Dictionary = TtsImport.find_files(links, _tts_dir)
	
	var missing_files: Array[String] = []
	for file: String in files:
		if files[file] == NOT_FOUND:
			missing_files.append(file)
	
	if missing_files.is_empty():
		_copy_files_from_tts(mod_id, mod_json, files)
	else:
		print("Files missing: %s" % [missing_files])
		_missing_files_dialog.dialog_text = "There are %s missing files. TTS might have not loaded them because they're in containers. Proceed anyway?" % [missing_files.size()]
		_missing_files_dialog.set_meta("mod", [mod_id, mod_json, files])
		_missing_files_dialog.popup_centered()


func _copy_files_from_tts(mod_id: String, mod_json: Dictionary, files: Dictionary) -> void:
	var modname: String = TtsImport.clean_url(mod_json.get("SaveName", mod_id))
	FileOperations.import_tts_asset(_tts_dir, "Workshop/%s.json" % mod_id, modname)
	FileOperations.import_tts_asset(_tts_dir, "Workshop/%s.png" % mod_id, modname)
	for file: String in files:
		if files[file] == NOT_FOUND:
			continue
		var err: Error = FileOperations.import_tts_asset(_tts_dir, files[file], modname)
		if err != Error.OK:
			print("Error while importing [%s]: %s" % [mod_id, err])
	
	label.text = "Imported mod %s as %s" % [mod_id, modname]


func _on_missing_files_dialog_confirmed() -> void:
	var data: Dictionary = _missing_files_dialog.get_meta("mod")
	if data == null:
		return
	_copy_files_from_tts(data[0], data[1], data[2])
