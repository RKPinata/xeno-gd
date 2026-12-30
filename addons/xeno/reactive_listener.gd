class_name ReactiveListener
extends ReactiveNode
## A callback that re-runs when something it read changes. Create one with
## [method X.sync] or [method X.on_change].
##
## A listener lives until it is stopped, whether or not this object is kept.

## False once the listener has been stopped. Stopping is final.
var active: bool = true

var fn: Callable
var cleanup: Callable


func _init(callback: Callable) -> void:
	fn = callback
	flags = Flags.WATCHING | Flags.RECURSED_CHECK


## Unsubscribes from everything, stops nested listeners and runs the pending
## cleanup. Safe to call twice.
func stop() -> void:
	X.runtime.stop_listener(self)
