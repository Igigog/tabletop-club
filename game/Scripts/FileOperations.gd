extends Node

var _ttc_dirs = []

func _ready() -> void:
	_prepare_dirs()
	

func _prepare_dirs() -> void:
	var exec_dir = OS.get_executable_path().get_base_dir()
	var downloads_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	var documents_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if downloads_dir.is_empty():
		downloads_dir = "."
	if documents_dir.is_empty():
		documents_dir = "."
	
	var args = OS.get_cmdline_args()
	var base_asset_dir_index = -1
	for index in range(args.size()):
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
		base_asset_dir,
		"%s/../Resources" % exec_dir, # macOS workaround.
		"%s/TabletopClub" % downloads_dir,
		"%s/TabletopClub" % documents_dir,
	]
	
func get_ttc_dirs() -> Array:
	return _ttc_dirs
	
# Get the list of asset directory paths the game will scan.
# Returns: The list of asset directory paths.
func get_asset_paths() -> Array:
	var out = []
	for path in get_ttc_dirs():
		out.append("%s/assets" % path)
	return out
