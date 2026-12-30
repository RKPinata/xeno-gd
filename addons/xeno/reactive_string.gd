class_name ReactiveString
extends ReactiveState
## State that only holds text, such as [code]X.state("")[/code].

## Reading tracks the value in the running listener or derived value;
## writing a different value updates everything that depends on it.
var value: String:
	get:
		return X.runtime.read_state(self)
	set(new_value):
		X.runtime.write_state(self, new_value)


# Not around the type of value.
func write(new_value: Variant) -> void:
	value = new_value
