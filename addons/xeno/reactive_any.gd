class_name ReactiveAny
extends ReactiveState
## State that can hold anything. [method X.state] makes one for every type
## without a class of its own, and for [code]X.state()[/code].

## Reading tracks the value in the running listener or derived value;
## writing a different value updates everything that depends on it.
var value: Variant:
	get:
		return X.runtime.read_state(self)
	set(new_value):
		X.runtime.write_state(self, new_value)
