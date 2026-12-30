class_name ReactiveFloat
extends ReactiveState
## State that only holds numbers with a fraction, such as [code]X.state(1.5)[/code].

## Reading tracks the value in the running listener or derived value;
## writing a different value updates everything that depends on it.
var value: float:
	get:
		return X.runtime.read_state(self)
	set(new_value):
		X.runtime.write_state(self, new_value)


# Not around the type of value.
func write(new_value: Variant) -> void:
	value = new_value
