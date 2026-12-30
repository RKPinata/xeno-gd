class_name ReactiveScope
extends ReactiveNode
## Owns the listeners created inside it and stops them together. Create one with
## [method X.scope].

## False once the scope has been stopped. Stopping is final.
var active: bool = true


func _init() -> void:
	flags = Flags.MUTABLE


## Runs [param fn] so that the listeners it creates belong to this scope, and
## returns its result.
func run(fn: Callable) -> Variant:
	return X.runtime.run_in_scope(self, fn)


## Stops every listener in this scope, newest first. Safe to call twice.
func stop() -> void:
	X.runtime.stop_scope(self)
