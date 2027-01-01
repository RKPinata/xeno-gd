extends SceneTree
## A grand strategy game in small: 5,000 provinces that change every day, and a panel
## with ten totals of one country. Built three ways, which have to show the same numbers.

const PROVINCES := 5000
const PER_COUNTRY := 100
const SHOWN: Array[StringName] = [&"people", &"tax", &"unrest", &"supply", &"control", &"level", &"recruits", &"trade", &"forts", &"garrison"]


class PlainProvince extends RefCounted:
	var people := 1000
	var tax := 10
	var unrest := 1
	var supply := 50
	var control := 80
	var level := 5
	var recruits := 100
	var trade := 7
	var forts := 1
	var garrison := 20

	func live_a_day(day: int):
		people += level
		tax = people / 100 + (day + level) % 3
		unrest = (unrest + day) % 7
		supply = 50 + (day + forts) % 5
		recruits += 1


class StateProvince extends RefCounted:
	var people: ReactiveInt = X.state(1000)
	var tax: ReactiveInt = X.state(10)
	var unrest: ReactiveInt = X.state(1)
	var supply: ReactiveInt = X.state(50)
	var control: ReactiveInt = X.state(80)
	var level: ReactiveInt = X.state(5)
	var recruits: ReactiveInt = X.state(100)
	var trade: ReactiveInt = X.state(7)
	var forts: ReactiveInt = X.state(1)
	var garrison: ReactiveInt = X.state(20)

	func live_a_day(day: int):
		people.value += level.value
		tax.value = people.value / 100 + (day + level.value) % 3
		unrest.value = (unrest.value + day) % 7
		supply.value = 50 + (day + forts.value) % 5
		recruits.value += 1


class CountryPanel extends VBoxContainer:
	var labels: Array[Label] = []

	func _init():
		for name in SHOWN:
			var label := Label.new()
			labels.append(label)
			add_child(label)

	func shown() -> Array:
		return labels.map(func(label): return label.text)


## 1. Plain: one signal for the whole game, and a panel that refreshes while it is on screen.
class PlainPanel extends CountryPanel:
	var changed: Signal
	var refreshes := 0
	var country: Array:
		set(value):
			country = value
			refresh()

	func _ready():
		changed.connect(refresh)
		visibility_changed.connect(refresh)

	func refresh():
		if not is_visible_in_tree():
			return
		refreshes += 1
		for i in SHOWN.size():
			var total := 0
			for province in country:
				total += province.get(SHOWN[i])
			labels[i].text = str(total)


## 2. States everywhere: every value of every province is a state.
class StatesPanel extends CountryPanel:
	var country := X.state([])

	func _ready():
		for i in SHOWN.size():
			X.effect(func():
				var total := 0
				for province in country.value:
					total += province.get(SHOWN[i]).value
				labels[i].text = str(total), self)


## 3. States for the panel: plain provinces, and one state that is written when they changed.
class MixedPanel extends CountryPanel:
	var country := X.state([])
	var changes: ReactiveState

	func _ready():
		for i in SHOWN.size():
			X.effect(func():
				var _depends_on: int = changes.value
				var total := 0
				for province in country.value:
					total += province.get(SHOWN[i])
				labels[i].text = str(total), self)


signal changed

var day := 0


func _initialize():
	await process_frame
	var plain := []
	var states := []
	var mixed := []
	print("Memory for %d provinces" % PROVINCES)
	_report_memory("plain", func(): for i in PROVINCES: plain.append(PlainProvince.new()))
	_report_memory("states", func(): for i in PROVINCES: states.append(StateProvince.new()))
	for i in PROVINCES:
		mixed.append(PlainProvince.new())
	var changes := X.state(0)

	var live := func(provinces: Array):
		day += 1
		for province in provinces:
			province.live_a_day(day)

	print("\nOne day, no panel (ms)")
	_report("plain", 25, func(_i): live.call(plain))
	_report("states", 25, func(_i): live.call(states))

	var a := PlainPanel.new()
	a.changed = changed
	var b := StatesPanel.new()
	var c := MixedPanel.new()
	c.changes = changes
	for panel in [a, b, c]:
		root.add_child(panel)
	a.country = plain.slice(0, PER_COUNTRY)
	b.country.value = states.slice(0, PER_COUNTRY)
	c.country.value = mixed.slice(0, PER_COUNTRY)

	print("\nOne day, panel open (ms)")
	_report("plain", 25, func(_i): live.call(plain); changed.emit())
	_report("states, in X.batch", 25, func(_i): X.batch(func(): live.call(states)))
	_report("states, no batch", 7, func(_i): live.call(states))
	_report("states for the panel", 25, func(_i): live.call(mixed); changes.value += 1)

	print("\nShow another country (ms)")
	_report("plain", 25, func(i): a.country = plain.slice(i * PER_COUNTRY, (i + 1) * PER_COUNTRY))
	_report("states", 25, func(i): b.country.value = states.slice(i * PER_COUNTRY, (i + 1) * PER_COUNTRY))
	_report("states for the panel", 25, func(i): c.country.value = mixed.slice(i * PER_COUNTRY, (i + 1) * PER_COUNTRY))

	_check(a, b, c, changes)
	quit()


## Random days, actions of the player, countries and hidden panels, from the same start.
func _check(a: PlainPanel, b: StatesPanel, c: MixedPanel, changes: ReactiveState):
	seed(7)
	var plain := []
	var states := []
	var mixed := []
	for i in 300:
		plain.append(PlainProvince.new())
		states.append(StateProvince.new())
		mixed.append(PlainProvince.new())
	a.country = plain.slice(0, PER_COUNTRY)
	b.country.value = states.slice(0, PER_COUNTRY)
	c.country.value = mixed.slice(0, PER_COUNTRY)
	var first := 0
	var wrong := 0
	var hidden_refreshes := 0
	for step in 400:
		var before := a.refreshes
		var was_hidden := not a.visible
		match randi() % 4:
			0:
				day += 1
				X.batch(func():
					for i in plain.size():
						plain[i].live_a_day(day)
						states[i].live_a_day(day)
						mixed[i].live_a_day(day))
				changed.emit()
				changes.value += 1
			1:
				var i := randi() % plain.size()
				plain[i].forts += 1
				changed.emit()
				states[i].forts.value += 1
				mixed[i].forts += 1
				changes.value += 1
			2:
				first = randi() % 3 * PER_COUNTRY
				a.country = plain.slice(first, first + PER_COUNTRY)
				b.country.value = states.slice(first, first + PER_COUNTRY)
				c.country.value = mixed.slice(first, first + PER_COUNTRY)
			3:
				a.visible = not a.visible
		if was_hidden and not a.visible:
			hidden_refreshes += a.refreshes - before
		var right := SHOWN.map(func(name):
			return str(plain.slice(first, first + PER_COUNTRY).reduce(func(sum, province): return sum + province.get(name), 0)))
		if (a.visible and a.shown() != right) or b.shown() != right or c.shown() != right:
			wrong += 1
	print("\n400 random steps: %d with a wrong number, %d refreshes of a hidden plain panel" % [wrong, hidden_refreshes])


func _report(label: String, rounds: int, work: Callable):
	var times := []
	for i in rounds:
		var start := Time.get_ticks_usec()
		work.call(i)
		times.append(Time.get_ticks_usec() - start)
	times.sort()
	print("  %-22s %6.2f" % [label, times[rounds / 2] / 1000.0])


# What the process takes, because Godot does not count the memory of xeno's core.
func _report_memory(label: String, work: Callable):
	var before := _resident()
	work.call()
	print("  %-22s %6.1f MB" % [label, _resident() - before])


func _resident() -> float:
	var status := FileAccess.open("/proc/self/status", FileAccess.READ)  # Linux only.
	if status == null:
		return NAN
	# The size of this file is 0, so it cannot be read at once.
	while not status.eof_reached():
		var line := status.get_line()
		if line.begins_with("VmRSS"):
			return line.to_int() / 1024.0
	return NAN
