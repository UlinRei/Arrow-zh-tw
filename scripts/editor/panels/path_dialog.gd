# Arrow
# Game Narrative Design Tool
# Mor. H. Golkar

# Path Dialog
# Acts as a general purpose file/dir path prompt. Check out `Settings::PATH_DIALOG_PROPERTIES`.
extends FileDialog

var IS_ANDROID := OS.get_name() == "Android"

@onready var Main = get_tree().get_root().get_child(0)
@onready var BlockingOverlay = $/root/Main/Overlays/Control/Blocker

var _DIALOG_BLOCKED_VIEW_PER_SE:bool = false 

var _CURRENT_CALLBACK_HOST:Object
var _CURRENT_CALLBACK_IDENT:String
var _CURRENT_EXTRA_ARGUMENTS:Array

func _ready() -> void:
	if IS_ANDROID:
		use_native_dialog = true
	register_connections()
	pass

func register_connections() -> void:
	self.dir_selected.connect(self._on_dir_selected, CONNECT_DEFERRED)
	self.file_selected.connect(self._on_file_selected, CONNECT_DEFERRED)
	self.files_selected.connect(self._on_files_selected, CONNECT_DEFERRED)
	self.visibility_changed.connect(self._on_hide, CONNECT_DEFERRED)
	pass
	
func refresh_prompt_for(
	callback_host:Object, callback_ident:String, extra_arguments:Array = [],
	dialog_options:Dictionary = {},
	display:bool = true
) -> void:
	_CURRENT_CALLBACK_HOST = callback_host
	_CURRENT_CALLBACK_IDENT = callback_ident
	_CURRENT_EXTRA_ARGUMENTS = extra_arguments.duplicate(true)
	for option in dialog_options:
		if option in self:
			self.set(option, dialog_options[option])
	if IS_ANDROID:
		if file_mode == FileDialog.FILE_MODE_OPEN_DIR:
			# The system picker hands back content:// URIs, which the project
			# files cannot be written through. Browse shared storage in-app.
			if not _prepare_android_shared_storage_dialog():
				return
		else:
			use_native_dialog = true
			filters = _android_native_filters(filters)
	if display:
		self.call_deferred("set_exclusive", true) # do not close by clicking outside the panel
		self.call_deferred("popup") # `display` and refresh
		if BlockingOverlay.is_visible() == false:
			_DIALOG_BLOCKED_VIEW_PER_SE = true
			BlockingOverlay.set_visible(true)
	pass

const ANDROID_SHARED_ROOT := "/storage/emulated/0"

func android_shared_storage_writable() -> bool:
	var probe_dir := ANDROID_SHARED_ROOT.path_join("Arrow")
	if not DirAccess.dir_exists_absolute(probe_dir):
		if DirAccess.make_dir_recursive_absolute(probe_dir) != OK:
			return false
	var probe_path := probe_dir.path_join(".write_test")
	var probe := FileAccess.open(probe_path, FileAccess.WRITE)
	if probe == null:
		return false
	probe.close()
	DirAccess.remove_absolute(probe_path)
	return true


func _prepare_android_shared_storage_dialog() -> bool:
	if not android_shared_storage_writable():
		# Opens the system "all files access" page for this app.
		OS.request_permissions()
		Main.Mind.show_error(
			"Storage Permission Needed",
			"ANDROID_STORAGE_PERMISSION_MESSAGE"
		)
		return false
	use_native_dialog = false
	access = FileDialog.ACCESS_FILESYSTEM
	var start_dir := ANDROID_SHARED_ROOT.path_join("Arrow")
	current_dir = start_dir
	var window_size := Vector2(get_tree().root.get_visible_rect().size)
	size = Vector2i(window_size * Vector2(0.8, 0.85))
	return true


func _android_native_filters(source_filters: PackedStringArray) -> PackedStringArray:
	var adjusted := PackedStringArray()
	for source_filter in source_filters:
		var parts := source_filter.split(";")
		var pattern := parts[0].strip_edges()
		var description := parts[1].strip_edges() if parts.size() > 1 else pattern
		var mime_types := _android_mime_types_for(pattern)
		adjusted.append("%s;%s;%s" % [pattern, description, mime_types])
	return adjusted


func _android_mime_types_for(pattern: String) -> String:
	var lowered := pattern.to_lower()
	var mime_types: Array[String] = []
	if "*.arrow" in lowered or "*.json" in lowered:
		mime_types.append("application/json")
	if "*.html" in lowered:
		mime_types.append("text/html")
	if "*.csv" in lowered:
		mime_types.append("text/csv")
	if "*.ttf" in lowered:
		mime_types.append("font/ttf")
	if "*.otf" in lowered:
		mime_types.append("font/otf")
	if "*.woff" in lowered:
		mime_types.append("font/woff")
	if "*.woff2" in lowered:
		mime_types.append("font/woff2")
	return ",".join(mime_types) if not mime_types.is_empty() else "application/octet-stream"


func callback_with_path(path_string_or_pool_string_array) -> void:
	_CURRENT_EXTRA_ARGUMENTS.push_front(path_string_or_pool_string_array)
	_CURRENT_CALLBACK_HOST.callv(_CURRENT_CALLBACK_IDENT, _CURRENT_EXTRA_ARGUMENTS)
	pass

func _on_file_selected(path:String) -> void:
	callback_with_path(path)
	pass

func _on_dir_selected(path:String) -> void:
	callback_with_path(path)
	pass

func _on_files_selected(paths:PackedStringArray) -> void:
	callback_with_path(paths)
	pass

func _on_hide() -> void:
	if self.is_visible() == false && _DIALOG_BLOCKED_VIEW_PER_SE == true:
		_DIALOG_BLOCKED_VIEW_PER_SE = false
		BlockingOverlay.set_visible(false)
	pass
