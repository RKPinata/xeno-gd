class_name X
extends RefCounted
## Reactive state: values that update what uses them when they change.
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
##     X.effect(func(): value = player.health.value)
##     X.effect(func(): visible = not player.is_dead.value)
## [/codeblock]
## [method effect] creates an effect. Effects run synchronously, as soon as the write
## (or the outermost batch) that caused them completes. They only run again on the main
## thread, so from another one write with
## [code]state.set_deferred("value", new_value)[/code].
##
## An effect is for what is true now. For something that happens, such as a hit, send a
## Godot signal from the function that causes it.
##
## [b]Lifetime.[/b] Every effect and scope has one owner, which stops it: the
## [code]owner[/code] node you pass, else the scope or derived value that is running
## when it is created, else the node its callback belongs to, else the effect that
## is running. That effect comes first if it belongs to the same node. A lambda
## belongs to a node only if it uses [code]self[/code] or one of its members.
## Creating an effect with none of these is an error. To manage effects yourself,
## create them in a [method scope]; only scopes may go without an owner.

## The version of this xeno. To get the newest one, run
## [code]godot --headless --path . -s addons/xeno/update.gd[/code] in the folder of your
## project.
const VERSION: String = "0.2.0"

## Knows which node owns which effects. The graph itself is in the native [ReactiveCore].
static var runtime: ReactiveRuntime = ReactiveRuntime.new():
	set(value):
		runtime.pause()
		runtime = value
		runtime.resume()


# --- values ----------------------------------------------------------------


## Creates state that effects can follow. Values are compared with [method
## @GlobalScope.is_same], so arrays, dictionaries and objects only count as
## changed when replaced; see [method mark_changed] for changes made in place.
##
## A state that starts as an [int], [float], [bool], [String], [Vector2],
## [Vector2i], [Vector3], [Vector3i], [Color], [StringName] or [NodePath] keeps that
## type. Write the class down, and the editor knows it too:
## [codeblock]
## var health: ReactiveInt = X.state(100)
## [/codeblock]
## Any other state can hold anything. For a class of your own, see [ReactiveState].
static func state(initial_value: Variant = null) -> ReactiveAny:
	return ReactiveCore.state(initial_value)


## Creates a value derived by [param getter], which runs on the first read and
## then only when something it read has changed. A getter with a parameter, even
## an optional one, receives its previous result, or [code]null[/code] the first
## time.
static func derived(getter: Callable) -> ReactiveDerived:
	return ReactiveCore.derived(getter)


## Takes a value from another node, which may come and go. [param who] is the name of
## a group, or a node. [param read] receives the node and returns the value to take
## from it. While there is no node in the tree, the value is [param fallback]:
## [codeblock]
## var player_health := X.from("player", func(p): return p.health.value, 100)
## [/codeblock]
## In a group of several, it takes the node that joined first, and moves on to the
## next when that one goes. A typo in the name is not an error: it gives the fallback.
##
## A variable that uses a node has to be [code]@onready[/code], because exported and
## child nodes are not there before. The node counts as there from the moment it
## enters the tree, before its own [code]_ready[/code], so [param read] cannot use
## what is [code]@onready[/code] in that node.
##
## What this returns is a derived value: read-only, and worked out when it is read.
static func from(who: Variant, read: Callable, fallback: Variant) -> ReactiveDerived:
	var source: ReactiveFrom = ReactiveFrom.new(who)
	return derived(func() -> Variant:
		var node: Node = source.find()
		return fallback if node == null else read.call(node))


## Announces a change made inside a value, such as appending to an array.
## [param source] is the [ReactiveState] that holds it, or a [Callable] that reads
## every changed one.
static func mark_changed(source: Variant) -> void:
	ReactiveCore.mark_changed(source if source is Callable else _read.bind(source))


# --- effects ---------------------------------------------------------------


## Runs [param fn] now, and again whenever a value that it read changes. Use it to
## keep a node matching the state. If [param fn] returns a [Callable], that cleans up
## before the next run and on stop.
static func effect(fn: Callable, owner: Node = null) -> ReactiveEffect:
	return ReactiveCore.effect(fn, runtime.parent_of(owner, fn, true))


## Keeps a node in [param parent] for each item of [param list], in the order of the
## list. [param make] receives an item and returns a new node for it. This adds the
## node, and frees it when its item leaves the list. The nodes of items that stay are
## kept. Call it once, in [code]_ready[/code]:
## [codeblock]
## func _ready():
##     X.each(cities, $Rows, make_row)
## [/codeblock]
## [param list] is a [ReactiveState] or [ReactiveDerived] that holds an array, or a
## [Callable] that returns one. Pass [code]cities[/code], not [code]cities.value[/code].
## [code]null[/code] counts as an empty list. To sort or filter, pass a [method derived]
## value that does so with a copy, [code]cities.value.duplicate()[/code].
##
## [param make] runs once for each item, whatever it reads, and before the new node is
## in the tree. What changes about an item has to be a state of its own, such as
## [code]city.size[/code], that a [method effect] reads, in the [code]_ready[/code] of
## the new node or in [param make].
##
## Items are told apart by [method @GlobalScope.is_same]: two equal strings are the same
## item twice, and a copy of a dictionary is another item.
##
## It ends when [param parent] is freed. To end it earlier, and free its nodes, call
## [method ReactiveScope.stop] on what it returns. A parent shows one list at a time.
static func each(list: Variant, parent: Node, make: Callable) -> ReactiveScope:
	return ReactiveEach.new(parent, make).start(list)


## Creates a scope that owns the effects created while [param fn], or a later
## [method ReactiveScope.run], is running. Without an owner of its own, it lives
## until you call [method ReactiveScope.stop].
static func scope(fn: Callable = Callable(), owner: Node = null) -> ReactiveScope:
	var new_scope: ReactiveScope = ReactiveCore.scope(runtime.parent_of(owner, fn, false))
	if fn.is_valid():
		new_scope.run(fn)
	return new_scope


# --- control ---------------------------------------------------------------


## Calls [param fn], holding back effects until it (and any batch around it) is
## done. Returns its result.
static func batch(fn: Callable) -> Variant:
	return ReactiveCore.batch(fn)


## Calls [param fn] without tracking what it reads. Returns its result.
## Effects created inside do not belong to the running effect either.
static func untracked(fn: Callable) -> Variant:
	return ReactiveCore.untracked(fn)


## Low-level form of [method batch]. Pair every call with [method end_batch].
static func start_batch() -> void:
	ReactiveCore.start_batch()


## Closes a [method start_batch]. Closing the outermost one runs what was held back.
static func end_batch() -> void:
	ReactiveCore.end_batch()


## How many batches are open right now. 0 outside of any.
static func get_batch_depth() -> int:
	return ReactiveCore.get_batch_depth()


## The effect, scope or derived value that is currently tracking reads, if any.
static func get_active_sub() -> ReactiveNode:
	return ReactiveCore.get_active()


## Changes what tracks reads and returns what did before.
static func set_active_sub(sub: ReactiveNode = null) -> ReactiveNode:
	return ReactiveCore.set_active(sub.id if sub != null else 0)


# --- type checks -----------------------------------------------------------


## Whether [param value] is a [ReactiveState]. A derived value is not.
static func is_state(value: Variant) -> bool:
	return value is ReactiveState


## Whether [param value] is a [ReactiveDerived].
static func is_derived(value: Variant) -> bool:
	return value is ReactiveDerived


## Whether [param value] is a [ReactiveEffect], from [method effect].
static func is_effect(value: Variant) -> bool:
	return value is ReactiveEffect


## Whether [param value] is a [ReactiveScope].
static func is_scope(value: Variant) -> bool:
	return value is ReactiveScope


static func _read(source: Variant) -> Variant:
	if source is Callable:
		return (source as Callable).call()
	if source is ReactiveState:
		return (source as ReactiveState).read()
	if source is ReactiveDerived:
		return (source as ReactiveDerived).value
	assert(false, "Expected a ReactiveState, a ReactiveDerived or a Callable.")
	return null
