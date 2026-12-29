class_name ReactiveRef
extends ReactiveNode
## A reactive value (Vue's [code]ref()[/code], alien-signals'
## [code]signal()[/code]). Create one with [method Reactive.ref].

## Reading tracks the value in the running effect or computed; writing a
## different value updates everything that depends on it.
var value: Variant:
	get:
		return Reactive.runtime.read_ref(self)
	set(new_value):
		Reactive.runtime.write_ref(self, new_value)

var current_value: Variant
var pending_value: Variant


func _init(initial_value: Variant = null) -> void:
	flags = Flags.MUTABLE
	current_value = initial_value
	pending_value = initial_value
