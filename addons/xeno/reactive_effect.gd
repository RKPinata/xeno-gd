class_name ReactiveEffect
extends ReactiveNode
## A callback that re-runs when something it read changes (Vue's and
## alien-signals' [code]effect()[/code]). Create one with
## [method Reactive.effect] or [method Reactive.watch].
##
## An effect lives until it is stopped, whether or not this object is kept.

## False once the effect has been stopped. Stopping is final.
var active: bool = true

var fn: Callable
var cleanup: Callable


func _init(callback: Callable) -> void:
	fn = callback
	flags = Flags.WATCHING | Flags.RECURSED_CHECK


## Unsubscribes from everything, stops nested effects and runs the pending
## cleanup. Safe to call twice.
func stop() -> void:
	Reactive.runtime.stop_effect(self)
