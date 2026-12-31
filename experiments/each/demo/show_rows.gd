extends SceneTree
var ids: Dictionary = {}
func say(what: String, r: Node) -> void:
	var fresh: int = 0
	for c: Node in r.get_children(): if not ids.has(c.get_instance_id()): ids[c.get_instance_id()] = 1; fresh += 1
	var f: Control = root.gui_get_focus_owner()
	print("%-22s made %d | %-30s | selected: %s" % [what, fresh, ", ".join(r.get_children().map(func(c: Variant) -> String: return c.text)), f.text if f else "-"])
func _initialize() -> void:
	await process_frame
	var mk: Callable = func(n: String, c: int) -> Dictionary: return { title = n, count = X.state(c) }
	var bag: Variant = load("res://demo/bag.gd").new(); var r := VBoxContainer.new(); r.name = "Rows"; bag.add_child(r)
	bag.items.value = [mk.call("Sword", 1), mk.call("Potion", 3), mk.call("Bow", 1)]
	root.add_child(bag); say("start", r); r.get_child(1).grab_focus()
	r.get_child(1).pressed.emit(); say("press potion", r)
	r.get_child(1).pressed.emit(); say("press potion again", r)
	bag.items.value += [mk.call("Key", 1)]; say("add key", r)
	var a: Array = bag.items.value.duplicate(); a.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return x.title < y.title); bag.items.value = a; say("sort", r)
	var gone: Dictionary = bag.items.value[0]; bag.items.value = bag.items.value.slice(1); await process_frame; say("drop bow", r)
	print("listeners left on the dropped item: ", 0 if gone.count.subs == null else 1)
	quit()
