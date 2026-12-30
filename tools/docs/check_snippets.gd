extends SceneTree
## Compiles every GDScript example in the README, the docs and the skill for agents.
##
##   godot --headless --path . -s res://tools/docs/check_snippets.gd
##
## An example that declares functions, signals or a base class is compiled as a
## script, any other as the body of a function. Names that an example takes for
## granted are declared in a comment above it, which readers do not see:
## [codeblock lang=text]
## <!-- given: var health := X.state(100) -->
## [/codeblock]
## [code]<!-- no-check: reason -->[/code] skips the example below it.

const SCRIPT_LEVEL: String = r"(?m)^(func|static|signal|extends|class_name|class|enum)\b"


func _initialize() -> void:
	# The strict typing rules are for the addon. Examples may be as terse as the
	# code of a project with Godot's default settings.
	ProjectSettings.set_setting("debug/gdscript/warnings/untyped_declaration", 0)
	ProjectSettings.settings_changed.emit()
	var files: PackedStringArray = ["res://README.md"]
	_find_markdown("res://docs", files)
	_find_markdown("res://skills", files)
	var checked: int = 0
	var failed: int = 0
	for file: String in files:
		for example: Dictionary in _examples_in(file):
			checked += 1
			if not _compiles(example.code as String):
				failed += 1
				printerr("^ %s:%d\n" % [file.trim_prefix("res://"), example.line])
	print("%d examples in %d files, %d failed" % [checked, files.size(), failed])
	quit(1 if failed > 0 or checked == 0 else 0)


func _find_markdown(path: String, into: PackedStringArray) -> void:
	for directory: String in DirAccess.get_directories_at(path):
		if directory != "node_modules" and not directory.begins_with("."):
			_find_markdown(path.path_join(directory), into)
	for file: String in DirAccess.get_files_at(path):
		if file.ends_with(".md"):
			into.append(path.path_join(file))


func _examples_in(file: String) -> Array[Dictionary]:
	var examples: Array[Dictionary] = []
	var given: PackedStringArray = []
	var skip: bool = false
	var code: PackedStringArray = []
	var start: int = 0
	var margin: String = ""
	var number: int = 0
	for line: String in FileAccess.get_file_as_string(file).split("\n"):
		number += 1
		var text: String = line.strip_edges()
		if start > 0:
			if text == "```":
				if not skip:
					examples.append({line = start, code = _as_script(code, given)})
				start = 0
				skip = false
				given = []
			else:
				code.append(line.trim_prefix(margin))
		elif text.begins_with("```gdscript"):
			start = number
			# An example in a list is indented along with the list.
			margin = line.left(line.find("`"))
			code = []
		elif text.begins_with("<!-- given:"):
			given.append(text.trim_prefix("<!-- given:").trim_suffix("-->").strip_edges())
		elif text.begins_with("<!-- no-check"):
			skip = true
	return examples


func _as_script(code: PackedStringArray, given: PackedStringArray) -> String:
	var source: String = "\n".join(code)
	var is_script: bool = RegEx.create_from_string(SCRIPT_LEVEL).search(source) != null
	if not is_script:
		source = "func _example():\n\tpass\n" + source.indent("\t")
	# Below the example, because `extends` has to come first.
	source += "\n\n" + "\n".join(given) + "\n"
	return source if source.contains("extends ") else "extends Node\n" + source


func _compiles(source: String) -> bool:
	var script: GDScript = GDScript.new()
	script.source_code = source
	return script.reload() == OK
