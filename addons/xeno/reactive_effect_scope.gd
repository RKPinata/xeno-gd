class_name ReactiveEffectScope
extends ReactiveNode
## Owns the effects created inside it and stops them together (Vue's and
## alien-signals' [code]effectScope()[/code]). Create one with
## [method Reactive.effect_scope].

## False once the scope has been stopped. Stopping is final.
var active: bool = true


func _init() -> void:
	flags = Flags.MUTABLE


## Runs [param fn] so that the effects it creates belong to this scope, and
## returns its result.
func run(fn: Callable) -> Variant:
	return Reactive.runtime.run_in_scope(self, fn)


## Stops every effect in this scope, newest first. Safe to call twice.
func stop() -> void:
	Reactive.runtime.stop_scope(self)
