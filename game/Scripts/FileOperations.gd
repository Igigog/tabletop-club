extends Node

var _ttc_dirs: Array[String] = []

const OUTPUT_DIR: String = "user://"
const SAVE_DIR: String = OUTPUT_DIR + "saves/"
var _filename_regex: RegEx = RegEx.create_from_string("[^a-zA-Z0-9]+")

func _ready() -> void:
	_prepare_dirs()
	

func _prepare_dirs() -> void:
	var exec_dir: String = OS.get_executable_path().get_base_dir()
	var downloads_dir: String = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	var documents_dir: String = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if downloads_dir.is_empty():
		downloads_dir = "."
	if documents_dir.is_empty():
		documents_dir = "."
	
	var args: PackedStringArray = OS.get_cmdline_args()
	var base_asset_dir_index: int = -1
	for index: int in range(args.size()):
		if args[index] == "--base-asset-dir":
			base_asset_dir_index = index
			break
	
	var base_asset_dir: String = "."
	if base_asset_dir_index >= 0:
		if base_asset_dir_index < args.size() - 1:
			var dir_path: String = args[base_asset_dir_index + 1]
			
			if DirAccess.dir_exists_absolute(dir_path):
				dir_path = dir_path.trim_suffix("/")
				dir_path = dir_path.trim_suffix("\\")
				base_asset_dir = dir_path
			else:
				push_error("DirAccess '%s' does not exist!" % dir_path)
		else:
			push_error("No path given for --base-asset-dir!")
	
	_ttc_dirs = [
		OUTPUT_DIR,
		base_asset_dir,
		"%s/../Resources" % exec_dir, # macOS workaround.
		"%s/TabletopClub" % downloads_dir,
		"%s/TabletopClub" % documents_dir,
	]
	
func get_ttc_dirs() -> Array[String]:
	return _ttc_dirs
	
# Get the list of asset directory paths the game will scan.
# Returns: The list of asset directory paths.
func get_asset_paths() -> Array[String]:
	var out: Array = []
	for path: String in get_ttc_dirs():
		out.append("%s/assets" % path)
	return out

func get_output_subdir(subfolder: String) -> DirAccess:
	var dir: DirAccess = DirAccess.open(OUTPUT_DIR)
	if not dir.dir_exists(subfolder):
		if dir.make_dir_recursive(subfolder) != OK:
			print("Failed to create the '%s' subfolder!" % subfolder)
			return null
	
	if dir.change_dir(subfolder) != OK:
		print("Failed to change to the '%s' subfolder!" % subfolder)
		return null
	
	return dir

func import_tts_asset(tts_dir: DirAccess, file_relative_path: String, modname: String) -> Error:
	if !tts_dir.file_exists(file_relative_path):
		print("file [%s/%s] does not exist" % [tts_dir.get_current_dir(), file_relative_path])
		return Error.ERR_DOES_NOT_EXIST

	var mod_dir: DirAccess = get_output_subdir("assets/%s" % modname)
	if mod_dir == null:
		print("Error while creating mod subdir [%s]" % modname)
		return Error.ERR_FILE_CANT_WRITE
	
	var mkdir_err: Error = mod_dir.make_dir_recursive(file_relative_path.get_base_dir())
	if mkdir_err != Error.OK:
		print("Error while creating file directory [%s]" % file_relative_path)
		return mkdir_err
	
	var copy_err: Error = DirAccess.copy_absolute("%s/%s" % [tts_dir.get_current_dir(), file_relative_path], "%s/%s" % [mod_dir.get_current_dir(), file_relative_path])
	if copy_err != Error.OK:
		print("Error while copying asset [%s/%s] to [%s/%s]" % [tts_dir.get_current_dir(), file_relative_path, mod_dir.get_current_dir(), file_relative_path])
		return copy_err
		
	return Error.OK
	
func get_tts_pack_dir(pack: String) -> DirAccess:
	return get_output_subdir("assets/%s" % pack)
	
func analyze_asset(filepath: String) -> ModAsset:	# null when not found
	if filepath.begins_with("uid://"):
		var uid: int = ResourceLoader.get_resource_uid(filepath)
		if uid == -1:
			return null
		return ModAsset.new(str(uid), filepath, 0)

	var file: FileAccess = FileAccess.open(filepath, FileAccess.READ)
	var err: Error = FileAccess.get_open_error()
	if err != OK:
		print("Error opening file %s: %s" % [filepath, err])
		return null
	var md5: String = FileAccess.get_md5(file.get_path())
	var mod_time: int = FileAccess.get_modified_time(file.get_path())
	return ModAsset.new(md5, file.get_path(), mod_time)


class ModAsset extends RefCounted:
	var md5: String
	var path: String
	var modified_time: int

	func _init(v_md5: String, v_path: String, v_modified_time: int) -> void:
		self.md5 = v_md5
		self.path = v_path
		self.modified_time = v_modified_time

	func has_changed() -> bool:
		var mod_time: int = FileAccess.get_modified_time(path)
		if mod_time == modified_time:
			return false
			
		if md5 == FileAccess.get_md5(path):
			modified_time = mod_time
			return false
		return true
		
