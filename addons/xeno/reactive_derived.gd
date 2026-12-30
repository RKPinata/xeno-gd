class_name ReactiveDerived
extends RefCounted
## A lazy, cached value derived from other reactive values. Create one with
## [method X.derived].
##
## This is a handle. The graph holds on to [member node] in both directions,
## which is a reference cycle, so dropping the handle is what detaches a
## derived value that nobody listens to.

## Evaluates the getter if a dependency changed since the last read, and tracks
## the result in the running listener or derived value. Read-only.
var value: Variant:
	get:
		return _runtime.read_derived(node)
	set(_new_value):
		push_error("A derived value is read-only.")

## The graph vertex behind this handle.
var node: DerivedNode

# Kept here because, on exit, X may be gone before the last derived value.
var _runtime: ReactiveRuntime = X.runtime


func _init(getter: Callable) -> void:
	node = DerivedNode.new()
	node.getter = getter
	node.takes_previous = getter.get_argument_count() > 0


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_runtime.release_derived(node)


# Makes a forgotten .value easy to spot. Does not run the getter.
func _to_string() -> String:
	return "<ReactiveDerived: read it with .value>"


class DerivedNode extends ReactiveNode:
	var value: Variant
	var getter: Callable
	var takes_previous: bool
	## The handle is gone: only subscribers keep this node alive.
	var released: bool = false

	func evaluate() -> Variant:
		return getter.call(value) if takes_previous else getter.call()
