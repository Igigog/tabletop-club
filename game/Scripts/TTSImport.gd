extends Node

var _filename_regex: RegEx = RegEx.create_from_string("[^a-zA-Z0-9]+")

const TYPE_IMG: StringName = StringName("Images")
const TYPE_MESH: StringName = StringName("Models")
const NOT_FOUND: StringName = StringName("NotFound")


func collect_links(objects: Array[Dictionary], out: Dictionary) -> Dictionary:
	for object: Dictionary in objects:
		if object.get("TableURL", "") != "":
			out[clean_url(object["TableURL"])] = TYPE_IMG
		if object.get("SkyURL", "") != "":
			out[clean_url(object["SkyURL"])] = TYPE_IMG
		
		if object.has("CustomImage"):
			var img: Dictionary = object["CustomImage"]
			if img.get("ImageURL", "") != "":
				out[clean_url(img["ImageURL"])] = TYPE_IMG
				
		if object.has("CustomMesh"):
			var mesh_obj: Dictionary = object["CustomMesh"]
			if mesh_obj.get("MeshURL", "") != "":
				out[clean_url(mesh_obj["MeshURL"])] = TYPE_MESH
			if mesh_obj.get("DiffuseURL", "") != "":
				out[clean_url(mesh_obj["DiffuseURL"])] = TYPE_IMG
			if mesh_obj.get("NormalURL", "") != "":
				out[clean_url(mesh_obj["NormalURL"])] = TYPE_IMG
		
		if object.has("CustomDeck"):
			var deck: Dictionary = object["CustomDeck"]
			for key: Variant in deck:
				var deck_obj: Dictionary = deck[key]
				if deck_obj.get("FaceURL", "") != "":
					out[clean_url(deck_obj["FaceURL"])] = TYPE_IMG
				if deck_obj.get("BackURL", "") != "":
					out[clean_url(deck_obj["BackURL"])] = TYPE_IMG
		
		if object.has("ContainedObjects"):
			collect_links(object["ContainedObjects"], out)

	return out
	
func find_files(links: Dictionary, tts_dir: DirAccess) -> Dictionary:
	var out: Dictionary = {}
	for link: String in links:
		var type: StringName = links[link]
		if type == TYPE_IMG:
			for format: String in ["png", "jpg"]:
				if tts_dir.file_exists("Images/%s.%s" % [link, format]):
					out[link] = "Images/%s.%s" % [link, format]
				if tts_dir.file_exists("Images/%s.%s" % [link.replace("httpcloud3steamusercontentcom", "httpssteamusercontentaakamaihdnet"), format]):
					out[link] = "Images/%s.%s" % [link.replace("httpcloud3steamusercontentcom", "httpssteamusercontentaakamaihdnet"), format]
		
		if type == TYPE_MESH:
			for format: String in ["obj"]:
				if tts_dir.file_exists("Models/%s.%s" % [link, format]):
					out[link] = "Models/%s.%s" % [link, format]
				if tts_dir.file_exists("Models/%s.%s" % [link.replace("httpcloud3steamusercontentcom", "httpssteamusercontentaakamaihdnet"), format]):
					out[link] = "Models/%s.%s" % [link.replace("httpcloud3steamusercontentcom", "httpssteamusercontentaakamaihdnet"), format]

		if !out.has(link):
			out[link] = NOT_FOUND
	
	return out
	
func clean_url(url: String) -> String:
	return _filename_regex.sub(url, "", true)
	
func tts_mod_from_path(path: String) -> Dictionary:
	var file: String = FileAccess.get_file_as_string(path)
	var mod_dir: String = DirAccess.open(path.get_base_dir() + "/../").get_current_dir()
	return {
		"mod" = mod_dir.right(-DirAccess.open(mod_dir + "/../").get_current_dir().length() - 1),
		"json" = JSON.parse_string(file)
	}
