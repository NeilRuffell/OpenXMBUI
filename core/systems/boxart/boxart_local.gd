extends BoxArtProvider

## Images are named after the encoded ID of a game, or after its name. The ID is needed if
## several games have the same name.

const _boxart_dir = "user://boxart/local"
const _supported_ext = [".png", ".jpg", ".jpeg"]

# Maps the layout to a file suffix
var layout_map: Dictionary = {
	LAYOUT.GRID_PORTRAIT: "-portrait",
	LAYOUT.GRID_LANDSCAPE: "-landscape",
	LAYOUT.BANNER: "-banner",
	LAYOUT.LOGO: "-logo",
	LAYOUT.ICON: "-icon",
	LAYOUT.BACKGROUND: "-background",
	LAYOUT.FOREGROUND: "-foreground",
}


func _init() -> void:
	super()
	# Create the data directory if it doesn't exist
	DirAccess.make_dir_recursive_absolute(_boxart_dir)
	provider_id = "local"
	logger_name = "BoxArtLocal"


func _ready() -> void:
	logger.info("Local BoxArt provider loaded")


func get_supported_layouts() -> Array[LAYOUT]:
	var layouts: Array[LAYOUT] = []
	layouts.assign(layout_map.keys())
	return layouts


# Looks for boxart in the local user directory
func get_artwork_path(item: LibraryItem, kind: LAYOUT) -> String:
	if not kind in layout_map:
		logger.error("Unsupported boxart layout: {0}".format([kind]))
		return ""
	for file_name: String in [item._id.uri_encode(), item.name]:
		for ext: String in _supported_ext:
			var path := _boxart_dir.path_join("%s%s%s" % [file_name, layout_map[kind], ext])
			if FileAccess.file_exists(path):
				return path
	return ""


func get_boxart(item: LibraryItem, kind: LAYOUT) -> Texture2D:
	var path := get_artwork_path(item, kind)
	if path.is_empty():
		return null
	var image := Image.new()
	if image.load(path) != OK:
		logger.error("Unable to load artwork at " + path)
		return null
	return ImageTexture.create_from_image(image)
