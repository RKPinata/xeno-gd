extends RefCounted
## Runs what happens in a turn-based game, one event at a time.
##
## An event is a Dictionary with a kind, such as {kind = "hit", to = "ghost", amount = 6}.
## The game says what each kind does, and adds rules that change events before they
## happen, or react to them afterwards. What an event causes happens right after it,
## before anything that was already waiting.

## Everything about the game that can change. Plain data, so that it can be copied.
var state := {}
## The events that happened, in order.
var happened: Array[Dictionary] = []
## Returns true when nothing more should happen.
var is_over := Callable()

var _effects := {}  # kind: Callable
var _before := {}  # kind: Array of Callables
var _after := {}
var _waiting: Array[Dictionary] = []
var _caused: Array[Dictionary] = []
var _is_running := false


## Says what an event of this kind does to the state.
func effect(kind: StringName, what: Callable) -> void:
	_effects[kind] = what


## A rule that changes or cancels an event. It must not change the state, because it
## also runs to answer questions, see [method peek]. Rules run in the order they are added.
func before(kind: StringName, rule: Callable) -> void:
	_before.get_or_add(kind, []).append(rule)


## A rule that reacts to an event that happened.
func after(kind: StringName, rule: Callable) -> void:
	_after.get_or_add(kind, []).append(rule)


## Makes something happen: now, or if something is happening already, right after it.
func do(kind: StringName, event := {}) -> Dictionary:
	event.kind = kind
	_caused.append(event)
	if not _is_running:
		_run()
	return event


## For a rule: this event does not happen.
func cancel(event: Dictionary) -> void:
	event.cancelled = true


## What an event would look like after all rules changed it. Nothing happens.
func peek(kind: StringName, event := {}) -> Dictionary:
	event.kind = kind
	var caused := _caused
	_caused = []
	_change(event)
	_caused = caused
	return event


## What would be if this was done: {state, happened}. Nothing really happens.
func preview(what: Callable) -> Dictionary:
	var real := [state, happened]
	state = state.duplicate(true)
	happened = []
	what.call()
	var result := {state = state, happened = happened}
	state = real[0]
	happened = real[1]
	return result


func _run() -> void:
	_is_running = true
	while true:
		_waiting = _caused + _waiting
		_caused = []
		if _waiting.is_empty() or (is_over.is_valid() and is_over.call()):
			break
		var event: Dictionary = _waiting.pop_front()
		_change(event)
		if event.has(&"cancelled"):
			continue
		happened.append(event)
		if _effects.has(event.kind):
			_effects[event.kind].call(event)
		for rule: Callable in _after.get(event.kind, []):
			rule.call(event)
	_waiting = []
	_is_running = false


func _change(event: Dictionary) -> void:
	for rule: Callable in _before.get(event.kind, []):
		if event.has(&"cancelled"):
			return
		rule.call(event)
