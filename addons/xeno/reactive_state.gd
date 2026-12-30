class_name ReactiveState
extends ReactiveNode
## State that listeners can follow. Create one with [method X.state].
##
## This is what all states have in common. The class that [method X.state] picks
## adds [code]value[/code]: [ReactiveInt], [ReactiveFloat], [ReactiveBool] and
## [ReactiveString] hold one type, [ReactiveAny] holds anything.
##
## For a type of your own, extend this class:
## [codeblock]
## class EnemyState extends ReactiveState:
##     var value: Enemy:
##         get: return read()
##         set(new_value): write(new_value)
##
## var target := EnemyState.new()
## [/codeblock]

var current_value: Variant
var pending_value: Variant


func _init() -> void:
	flags = Flags.MUTABLE


## Returns the value and tracks it in the running listener or derived value. For
## the getter of [code]value[/code] in a class of your own.
func read() -> Variant:
	return X.runtime.read_state(self)


## Changes the value and updates everything that depends on it. For the setter of
## [code]value[/code] in a class of your own.
func write(value: Variant) -> void:
	X.runtime.write_state(self, value)


# Makes a forgotten .value easy to spot, and does not track the read.
func _to_string() -> String:
	return "<ReactiveState: %s>" % [pending_value]
