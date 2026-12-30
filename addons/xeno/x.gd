class_name X
extends RefCounted
## Reactive state: values that tell their listeners when they change.
##
## [codeblock]
## # player.gd
## var health := X.state(100)
## var is_dead := X.derived(func(): return health.value <= 0)
##
## # health_bar.gd
## @export var player: Player
##
## func _ready():
##     X.sync(func(): value = player.health.value)
##     X.on_change(player.is_dead, func(dead): if dead: $DeathSound.play())
## [/codeblock]
## [method sync] and [method on_change] each create a listener. Listeners run
## synchronously, as soon as the write (or the outermost batch) that caused them
## completes. Use from the main thread only.
##
## [b]Lifetime.[/b] Every listener and scope has one owner, which stops it: the
## [code]owner[/code] node you pass, else the listener, scope or derived value
## that is running when it is created, else the node its callback belongs to. A
## lambda belongs to a node only if it uses [code]self[/code] or one of its
## members. Creating a listener with none of these is an error. To manage
## listeners yourself, create them in a [method scope]; only scopes may go
## without an owner.

## The graph all of these functions operate on.
static var runtime: ReactiveRuntime = ReactiveRuntime.new()


# --- values ----------------------------------------------------------------


## Creates state that listeners can follow. Values are compared with [method
## @GlobalScope.is_same], so arrays, dictionaries and objects only count as
## changed when replaced; see [method mark_changed] for changes made in place.
##
## A state that starts as an [int], [float], [bool] or [String] keeps that type.
## Write the class down, and the editor knows it too:
## [codeblock]
## var health: ReactiveInt = X.state(100)
## [/codeblock]
## Any other state can hold anything. For a class of your own, see [ReactiveState].
static func state(initial_value: Variant = null) -> ReactiveState:
	var made: ReactiveState
	match typeof(initial_value):
		TYPE_INT: made = ReactiveInt.new()
		TYPE_FLOAT: made = ReactiveFloat.new()
		TYPE_BOOL: made = ReactiveBool.new()
		TYPE_STRING: made = ReactiveString.new()
		_: made = ReactiveAny.new()
	made.current_value = initial_value
	made.pending_value = initial_value
	return made


## Creates a value derived by [param getter], which runs on the first read and
## then only when something it read has changed. A getter with a parameter, even
## an optional one, receives its previous result, or [code]null[/code] the first
## time.
static func derived(getter: Callable) -> ReactiveDerived:
	return ReactiveDerived.new(getter)


## Announces a change made inside a value, such as appending to an array.
## [param source] is the [ReactiveState] that holds it, or a [Callable] that reads
## every changed one.
static func mark_changed(source: Variant) -> void:
	runtime.mark_changed(source if source is Callable else _read.bind(source))


# --- listeners -------------------------------------------------------------


## Keeps something in sync with the state that [param fn] reads: runs [param fn]
## now, and again whenever something it read changes. If it returns a [Callable],
## that cleans up before the next run and on stop.
static func sync(fn: Callable, owner: Node = null) -> ReactiveListener:
	var listener: ReactiveListener = ReactiveListener.new(fn)
	runtime.start_listener(listener, owner)
	return listener


## Like [method sync], for each item of a list: keeps one node in [param parent]
## per item, in the order of the list. [param build] receives an item and returns
## a new node for it, or [code]null[/code] for none. This adds the node, and frees
## it when its item leaves the list. Give the nodes a parent of their own.
##
## [param source] is a [ReactiveState] or [ReactiveDerived] that holds an array, or
## a getter [Callable]. [param sort_key] receives an item and returns what to sort
## its node by, lowest first: a number, a string, or an array of several.
##
## If [param build] itself reads state, a change builds that one node again. To
## change only a part of it, read the state in a [method sync], in the node's own
## [code]_ready[/code] or inside [param build].
##
## It ends, and frees its nodes, when [param parent] is freed, or when a [method
## sync] in the same place would stop. To end it yourself, call [method
## ReactiveScope.stop] on what it returns.
static func sync_each(
	source: Variant, parent: Node, build: Callable, sort_key: Callable = Callable()
) -> ReactiveScope:
	return ReactiveEach.new(parent, build, sort_key).start(source)


## Calls [param callback] with the new and old value (it may take fewer
## arguments) each time [param source] changes, and not before. [param source] is
## a [ReactiveState], a [ReactiveDerived] or a getter [Callable]. The callback
## itself is not tracked. If it returns a [Callable], that cleans up like in
## [method sync].
##
## Vararg callables such as [code]some_signal.emit[/code] get no arguments; wrap
## them in a lambda.
static func on_change(source: Variant, callback: Callable, owner: Node = null) -> ReactiveListener:
	if owner == null and runtime.active_sub == null:
		owner = callback.get_object() as Node
	var target: Variant = derived(source as Callable) if source is Callable else source
	# Below 0 for a vararg callable with bound arguments.
	var argument_count: int = maxi(callback.get_argument_count(), 0)
	# Lambdas capture by value, so what changes between runs lives in an array:
	# the last value, and whether there is one.
	var last: Array = [null, false]
	return sync(func() -> Variant:
		if not callback.is_valid():
			(runtime.active_sub as ReactiveListener).stop()
			return null
		var args: Array = [_read(target), last[0]]
		var is_change: bool = last[1]
		last[0] = args[0]
		last[1] = true
		if not is_change:
			return null
		return untracked(callback.bindv(args.slice(0, argument_count)))
	, owner)


## Creates a scope that owns the listeners created while [param fn], or a later
## [method ReactiveScope.run], is running. Without an owner of its own, it lives
## until you call [method ReactiveScope.stop].
static func scope(fn: Callable = Callable(), owner: Node = null) -> ReactiveScope:
	var new_scope: ReactiveScope = ReactiveScope.new()
	runtime.start_scope(new_scope, fn, owner)
	return new_scope


# --- control ---------------------------------------------------------------


## Calls [param fn], holding back listeners until it (and any batch around it) is
## done. Returns its result.
static func batch(fn: Callable) -> Variant:
	runtime.start_batch()
	var result: Variant = ReactiveRuntime.invoke(fn)
	runtime.end_batch()
	return result


## Calls [param fn] without tracking what it reads. Returns its result.
## Listeners created inside do not belong to the running listener either.
static func untracked(fn: Callable) -> Variant:
	var prev_sub: ReactiveNode = set_active_sub(null)
	var result: Variant = ReactiveRuntime.invoke(fn)
	set_active_sub(prev_sub)
	return result


## Low-level form of [method batch]. Pair every call with [method end_batch].
static func start_batch() -> void:
	runtime.start_batch()


static func end_batch() -> void:
	runtime.end_batch()


static func get_batch_depth() -> int:
	return runtime.batch_depth


## The listener, scope or derived value that is currently tracking reads, if any.
static func get_active_sub() -> ReactiveNode:
	return runtime.active_sub


## Changes what tracks reads and returns what did before.
static func set_active_sub(sub: ReactiveNode = null) -> ReactiveNode:
	var prev_sub: ReactiveNode = runtime.active_sub
	runtime.active_sub = sub
	return prev_sub


# --- type checks -----------------------------------------------------------


## Whether [param value] is a [ReactiveState]. A derived value is not.
static func is_state(value: Variant) -> bool:
	return value is ReactiveState


static func is_derived(value: Variant) -> bool:
	return value is ReactiveDerived


static func is_listener(value: Variant) -> bool:
	return value is ReactiveListener


static func is_scope(value: Variant) -> bool:
	return value is ReactiveScope


static func _read(source: Variant) -> Variant:
	if source is ReactiveState:
		return (source as ReactiveState).read()
	if source is ReactiveDerived:
		return (source as ReactiveDerived).value
	assert(false, "Expected a ReactiveState, a ReactiveDerived or a Callable.")
	return null
