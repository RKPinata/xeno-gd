class_name Reactive
extends RefCounted
## Fine-grained reactive state: refs, lazy computed values and effects with
## automatic dependency tracking.
##
## A GDScript port of alien-signals 3.2.1 with a Vue-inspired API.
## [codeblock]
## var health: ReactiveRef = Reactive.ref(100)
## var is_dead: ReactiveComputed = Reactive.computed(func() -> bool: return health.value <= 0)
##
## func _ready() -> void:
##     Reactive.effect(func() -> void: $Bar.value = health.value)
##     Reactive.watch(is_dead, func(dead: bool) -> void: $Corpse.visible = dead)
## [/codeblock]
## Effects run synchronously, as soon as the write (or the outermost batch) that
## caused them completes. Use from the main thread only.
##
## [b]Lifetime.[/b] Every effect and scope has one owner, which stops it: the
## [code]owner[/code] node you pass, else the effect, scope or computed that is
## running when it is created, else the node its callback belongs to. A lambda
## belongs to a node only if it uses [code]self[/code] or one of its members.
## Creating an effect with none of these is an error. To manage effects yourself,
## create them in an [method effect_scope]; only scopes may go without an owner.

## The graph all of these functions operate on.
static var runtime: ReactiveRuntime = ReactiveRuntime.new()


# --- values ----------------------------------------------------------------


## Creates a reactive value. Values are compared with [method
## @GlobalScope.is_same], so arrays, dictionaries and objects only count as
## changed when replaced; see [method trigger] for changes made in place.
static func ref(initial_value: Variant = null) -> ReactiveRef:
	return ReactiveRef.new(initial_value)


## Creates a value derived by [param getter], which runs on the first read and
## then only when something it read has changed. A getter with a parameter, even
## an optional one, receives its previous result, or [code]null[/code] the first
## time.
static func computed(getter: Callable) -> ReactiveComputed:
	return ReactiveComputed.new(getter)


## Announces a change made inside a value, such as appending to an array held by
## a ref. [param source] is that [ReactiveRef], or a [Callable] that reads every
## changed one.
static func trigger(source: Variant) -> void:
	runtime.trigger(source if source is Callable else _read.bind(source))


# --- effects ---------------------------------------------------------------


## Runs [param fn] now, and again whenever something it read changes. If it
## returns a [Callable], that cleans up before the next run and on stop.
static func effect(fn: Callable, owner: Node = null) -> ReactiveEffect:
	var new_effect: ReactiveEffect = ReactiveEffect.new(fn)
	runtime.start_effect(new_effect, owner)
	return new_effect


## Calls [param callback] with the new and old value (it may take fewer
## arguments) when [param source] changes. [param source] is a [ReactiveRef], a
## [ReactiveComputed] or a getter [Callable]. The callback itself is not
## tracked. If it returns a [Callable], that cleans up like in [method effect].
##
## With [param immediate] it is also called right away, with [code]null[/code] as
## the old value, so do not give that parameter a type. Vararg callables such as
## [code]some_signal.emit[/code] get no arguments; wrap them in a lambda.
static func watch(
	source: Variant, callback: Callable, immediate: bool = false, owner: Node = null
) -> ReactiveEffect:
	if owner == null and runtime.active_sub == null:
		owner = callback.get_object() as Node
	var target: Variant = computed(source as Callable) if source is Callable else source
	var argument_count: int = callback.get_argument_count()
	# Lambdas capture by value, so what changes between runs lives in an array.
	var state: Array = [null, immediate]
	return effect(func() -> Variant:
		if not callback.is_valid():
			(runtime.active_sub as ReactiveEffect).stop()
			return null
		var args: Array = [_read(target), state[0]]
		var should_call: bool = state[1]
		state[0] = args[0]
		state[1] = true
		if not should_call:
			return null
		return untracked(callback.bindv(args.slice(0, argument_count)))
	, owner)


## Creates a scope that owns the effects created while [param fn], or a later
## [method ReactiveEffectScope.run], is running. Without an owner of its own, it
## lives until you call [method ReactiveEffectScope.stop].
static func effect_scope(fn: Callable = Callable(), owner: Node = null) -> ReactiveEffectScope:
	var scope: ReactiveEffectScope = ReactiveEffectScope.new()
	runtime.start_scope(scope, fn, owner)
	return scope


# --- control ---------------------------------------------------------------


## Calls [param fn], holding back effects until it (and any batch around it) is
## done. Returns its result.
static func batch(fn: Callable) -> Variant:
	runtime.start_batch()
	var result: Variant = ReactiveRuntime.invoke(fn)
	runtime.end_batch()
	return result


## Calls [param fn] without tracking what it reads. Returns its result. Effects
## created inside do not belong to the running effect either.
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


## The effect, scope or computed that is currently tracking reads, if any.
static func get_active_sub() -> ReactiveNode:
	return runtime.active_sub


## Changes what tracks reads and returns what did before.
static func set_active_sub(sub: ReactiveNode = null) -> ReactiveNode:
	var prev_sub: ReactiveNode = runtime.active_sub
	runtime.active_sub = sub
	return prev_sub


# --- type checks -----------------------------------------------------------


## Whether [param value] is a [ReactiveRef]. Unlike in Vue, a computed is not.
static func is_ref(value: Variant) -> bool:
	return value is ReactiveRef


static func is_computed(value: Variant) -> bool:
	return value is ReactiveComputed


static func is_effect(value: Variant) -> bool:
	return value is ReactiveEffect


static func is_effect_scope(value: Variant) -> bool:
	return value is ReactiveEffectScope


static func _read(source: Variant) -> Variant:
	if source is ReactiveRef:
		return (source as ReactiveRef).value
	if source is ReactiveComputed:
		return (source as ReactiveComputed).value
	assert(false, "Expected a ReactiveRef, a ReactiveComputed or a Callable.")
	return null
