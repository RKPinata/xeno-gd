class_name ReactiveState
extends ReactiveNode
## State that listeners can follow. Create one with [method X.state].

## Reading tracks the value in the running listener or derived value;
## writing a different value updates everything that depends on it.
var value: Variant:
	get:
		return X.runtime.read_state(self)
	set(new_value):
		X.runtime.write_state(self, new_value)

var current_value: Variant
var pending_value: Variant


func _init(initial_value: Variant = null) -> void:
	flags = Flags.MUTABLE
	current_value = initial_value
	pending_value = initial_value


# Makes a forgotten .value easy to spot, and does not track the read.
func _to_string() -> String:
	return "<ReactiveState: %s>" % [pending_value]
