extends RefCounted

signal level_changed

var title := ""
var level := 1:
	set(value):
		level = value
		level_changed.emit()
