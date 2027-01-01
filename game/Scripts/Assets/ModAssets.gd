extends RefCounted
class_name ModAssets

var mutex: Mutex = Mutex.new()
var hash_to_asset: Dictionary = {}

func add_file(filepath: String) -> FileOperations.ModAsset:
	var asset: FileOperations.ModAsset = FileOperations.analyze_asset(filepath)
	if asset == null:
		return null
	
	mutex.lock()
	var out: FileOperations.ModAsset = hash_to_asset.get_or_add(asset.md5, asset)	# in case another thread already added one
	mutex.unlock()
	return out

func get_by_hash(md5: String) -> FileOperations.ModAsset: # null when not found
	mutex.lock()
	var asset: FileOperations.ModAsset = hash_to_asset.get(md5, null)
	if asset == null:
		mutex.unlock()
		return null
	
	var changed: bool = asset.has_changed()
	if changed:
		hash_to_asset.erase(md5)

	mutex.unlock()
	return null if changed else asset

func _init() -> void:
	print(add_file("res://Pieces/Tokens/Cube.tscn"))
	add_file("res://Pieces/Tokens/Cylinder.tscn")
	add_file("res://Pieces/Card.tscn")
	add_file("res://Pieces/StackLasagne.tscn")
	add_file("res://Pieces/StackSandwich.tscn")
