extends SceneTree
## One value changes in a HUD that shows many. How long until its label is right?
##   godot --headless --path . -s res://tools/bench/hud.gd
##
## Compares four ways to write the HUD: one signal that says which value changed, so
## that the HUD writes only that label; a signal for every value, connected to its own
## label; one signal for the whole HUD, which writes every label again; and xeno.
## Each number is the median of several rounds, minus an empty loop.

const ROUNDS: int = 9
const WRITES: int = 2000


class Wired extends Node:
	signal changed
	var health: int = 100:
		set(next):
			health = next
			changed.emit()


class Named extends Node:
	var hud: Hud
	var id: int
	var health: int = 100:
		set(next):
			health = next
			hud.value_changed.emit(id, next)


class Shared extends Node:
	var hud: Hud
	var health: int = 100:
		set(next):
			health = next
			hud.changed.emit()


class Hud extends Node:
	signal changed
	signal value_changed(id: int, value: int)


func _initialize() -> void:
	await process_frame
	for count: int in [20, 100, 500]:
		_compare(count)
	quit()


func _compare(count: int) -> void:
	var by_name: Array[Label] = _add_labels(count)
	var by_signal: Array[Label] = _add_labels(count)
	var by_refresh: Array[Label] = _add_labels(count)
	var by_xeno: Array[Label] = _add_labels(count)
	var named: Array[Named] = []
	var wired: Array[Wired] = []
	var shared: Array[Shared] = []
	var states: Array[ReactiveState] = []
	var hud: Hud = Hud.new()
	root.add_child(hud)
	for i: int in count:
		named.append(Named.new())
		named[i].hud = hud
		named[i].id = i
		hud.add_child(named[i])

		var one: Wired = Wired.new()
		var label: Label = by_signal[i]
		one.changed.connect(func() -> void: label.text = str(one.health))
		wired.append(one)
		hud.add_child(one)

		shared.append(Shared.new())
		shared[i].hud = hud
		hud.add_child(shared[i])

		var state: ReactiveState = X.state(100)
		var own: Label = by_xeno[i]
		X.effect(func() -> void: own.text = str(state.value), own)
		states.append(state)
	hud.value_changed.connect(func(id: int, value: int) -> void: by_name[id].text = str(value))
	hud.changed.connect(func() -> void:
		for i: int in count:
			by_refresh[i].text = str(shared[i].health))

	var empty: float = _measure(count, func(_i: int, _value: int) -> void: pass)
	print("%d labels, one changes" % count)
	print("  one signal, says which      %7.2f us" % (_measure(count, func(i: int, value: int) -> void: named[i].health = value) - empty))
	print("  a signal for each           %7.2f us" % (_measure(count, func(i: int, value: int) -> void: wired[i].health = value) - empty))
	print("  one signal, refresh all     %7.2f us" % (_measure(count, func(i: int, value: int) -> void: shared[i].health = value) - empty))
	print("  xeno                        %7.2f us" % (_measure(count, func(i: int, value: int) -> void: states[i].value = value) - empty))
	for i: int in count:
		assert(by_name[i].text == by_xeno[i].text)
		assert(by_signal[i].text == by_refresh[i].text and by_refresh[i].text == by_xeno[i].text)


func _add_labels(count: int) -> Array[Label]:
	var labels: Array[Label] = []
	for i: int in count:
		var label: Label = Label.new()
		label.text = "100"
		root.add_child(label)
		labels.append(label)
	return labels


func _measure(count: int, write: Callable) -> float:
	var rounds: Array[float] = []
	for turn: int in ROUNDS:
		var start: int = Time.get_ticks_usec()
		for i: int in WRITES:
			write.call(i % count, turn * WRITES + i)
		rounds.append(float(Time.get_ticks_usec() - start) / WRITES)
	rounds.sort()
	return rounds[ROUNDS / 2]
