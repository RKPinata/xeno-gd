class_name ReactiveComputed
extends RefCounted
## A lazy, cached value derived from other reactive values (Vue's and
## alien-signals' [code]computed()[/code]). Create one with
## [method Reactive.computed].
##
## This is a handle. The graph holds on to [member node] in both directions,
## which is a reference cycle, so dropping the handle is what detaches a
## computed that nobody subscribes to.

## Evaluates the getter if a dependency changed since the last read, and tracks
## the result in the running effect or computed. Read-only.
var value: Variant:
	get:
		return _runtime.read_computed(node)
	set(_new_value):
		push_error("A computed value is read-only.")

## The graph vertex behind this handle.
var node: ComputedNode

# Kept here because, on exit, Reactive may be gone before the last computed.
var _runtime: ReactiveRuntime = Reactive.runtime


func _init(getter: Callable) -> void:
	node = ComputedNode.new()
	node.getter = getter
	node.takes_previous = getter.get_argument_count() > 0


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_runtime.release_computed(node)


class ComputedNode extends ReactiveNode:
	var value: Variant
	var getter: Callable
	var takes_previous: bool
	## The handle is gone: only subscribers keep this node alive.
	var released: bool = false

	func evaluate() -> Variant:
		return getter.call(value) if takes_previous else getter.call()
