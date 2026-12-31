extends SceneTree
## Replaces this folder with the newest release of xeno, and shows what changed. Run it
## in the folder of your project:
## [codeblock lang=text]
## godot --headless --path . -s addons/xeno/update.gd
## [/codeblock]

const DOWNLOAD: String = "https://github.com/RKPinata/xeno-gd/releases/latest/download/xeno.zip"
const CHANGELOG: String = "https://github.com/RKPinata/xeno-gd/blob/main/CHANGELOG.md"
const FOLDER_IN_ZIP: String = "addons/xeno/"
const TEMP: String = "res://.godot/xeno_update/"

var _folder: String = (get_script() as Script).resource_path.get_base_dir() + "/"
# Has a new name each time, because _remove() leaves behind what is in use.
var _old: String = TEMP + "old_%d/" % OS.get_process_id()


func _initialize() -> void:
	var problem: String = await _update()
	_remove(TEMP)
	if problem != "":
		printerr(problem, "\nxeno was not updated.")
	quit(0 if problem == "" else 1)


# Returns what went wrong, or "".
func _update() -> String:
	if FileAccess.file_exists("res://native/package.blood"):
		return "This is the repository of xeno. Update it with git."
	_remove(TEMP)
	DirAccess.make_dir_recursive_absolute(TEMP)
	var problem: String = await _download(TEMP + "xeno.zip")
	if problem != "":
		return problem
	var files: Dictionary[String, PackedByteArray] = _unzip(TEMP + "xeno.zip")
	var installed: String = _version_in(FileAccess.get_file_as_string(_folder + "x.gd"))
	var newest: String = _version_in(_text(files, "x.gd"))
	if newest == "":
		return "The download is damaged, or not a xeno that this can install."
	if not _is_newer(newest, installed):
		print("xeno %s is the newest version." % installed)
		return ""
	problem = _check_godot(files)
	if problem == "":
		problem = _replace(files)
	if problem == "":
		print("Updated xeno from %s to %s.\n" % [installed, newest])
		print(_changes_since(installed, _text(files, "CHANGELOG.md")))
		print("The same with links: ", CHANGELOG)
		print("If the project is open in the editor, restart the editor.")
	return problem


func _download(to: String) -> String:
	await process_frame  # Before the first frame, the root is not in the tree.
	var http: HTTPRequest = HTTPRequest.new()
	http.download_file = to
	http.timeout = 120
	root.add_child(http)
	var error: Error = http.request(DOWNLOAD)
	if error != OK:
		return "Cannot download %s: %s." % [DOWNLOAD, error_string(error)]
	var response: Array = await http.request_completed
	if response[0] != HTTPRequest.RESULT_SUCCESS:
		return "Cannot download %s. Are you online? (HTTPRequest.Result %d)" % [DOWNLOAD, response[0]]
	if response[1] != 200:
		return "Cannot download %s: the server answered %d." % [DOWNLOAD, response[1]]
	return ""


# The content of each file that belongs in this folder.
func _unzip(path: String) -> Dictionary[String, PackedByteArray]:
	var files: Dictionary[String, PackedByteArray] = {}
	var zip: ZIPReader = ZIPReader.new()
	if zip.open(path) != OK:
		return files
	for file: String in zip.get_files():
		if file.begins_with(FOLDER_IN_ZIP) and not file.ends_with("/"):
			files[file.trim_prefix(FOLDER_IN_ZIP)] = zip.read_file(file)
	zip.close()
	return files


func _check_godot(files: Dictionary[String, PackedByteArray]) -> String:
	var extension: ConfigFile = ConfigFile.new()
	extension.parse(_text(files, "xeno_core.gdextension"))
	var needed: String = str(extension.get_value("configuration", "compatibility_minimum", ""))
	var godot: Dictionary = Engine.get_version_info()
	if _is_newer(needed, "%d.%d" % [godot.major, godot.minor]):
		return "The newest xeno needs Godot %s or later." % needed
	return ""


# A Godot that is running may have the library open. Writing to that file could crash it,
# and Windows allows neither that nor deleting it. Moving it away works everywhere.
func _replace(files: Dictionary[String, PackedByteArray]) -> String:
	for file: String in _files_in(_folder):
		if not _move(_folder + file, _old + file):
			_put_back()
			return "Cannot move %s." % (_folder + file)
	for file: String in files:
		if not _write(_folder + file, files[file]):
			_remove(_folder)
			_put_back()
			return "Cannot write %s." % (_folder + file)
	return ""


func _put_back() -> void:
	for file: String in _files_in(_old):
		_move(_old + file, _folder + file)


func _move(from: String, to: String) -> bool:
	DirAccess.make_dir_recursive_absolute(to.get_base_dir())
	return DirAccess.rename_absolute(from, to) == OK


func _write(path: String, content: PackedByteArray) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(content)
	file.close()
	return FileAccess.get_file_as_bytes(path) == content  # Not if the disk is full.


func _remove(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder + file)
	for inner: String in DirAccess.get_directories_at(folder):
		_remove(folder + inner + "/")
	DirAccess.remove_absolute(folder)


func _files_in(folder: String, inner: String = "") -> PackedStringArray:
	var files: PackedStringArray = []
	for file: String in DirAccess.get_files_at(folder + inner):
		files.append(inner + file)
	for next: String in DirAccess.get_directories_at(folder + inner):
		files.append_array(_files_in(folder, inner + next + "/"))
	return files


func _text(files: Dictionary[String, PackedByteArray], file: String) -> String:
	return files.get(file, PackedByteArray()).get_string_from_utf8()


# Not X.VERSION, which needs a core that loads.
func _version_in(script: String) -> String:
	var found: RegExMatch = RegEx.create_from_string('const VERSION: String = "(.+)"').search(script)
	return found.get_string(1) if found != null else ""


func _is_newer(version: String, than: String) -> bool:
	return version.naturalcasecmp_to(than) > 0  # 0.10.0 is newer than 0.9.0.


func _changes_since(version: String, changelog: String) -> String:
	var changes: PackedStringArray = []
	var is_new: bool = false
	for line: String in changelog.split("\n"):
		if line.begins_with("## "):
			is_new = _is_newer(line.get_slice(" ", 1), version)
		if is_new:
			changes.append(line)
	return RegEx.create_from_string(r"\[(.+?)\]\(.+?\)").sub("\n".join(changes), "$1", true)
