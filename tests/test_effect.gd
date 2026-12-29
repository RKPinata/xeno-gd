extends ReactivityTest
## Port of alien-signals 3.2.1 tests/effect.spec.ts.


func test_should_support_custom_recurse_effect() -> void:
	var src: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {triggers = 0}

	Reactive.effect(func() -> void:
		Reactive.get_active_sub().flags &= ~ReactiveNode.Flags.RECURSED_CHECK
		n.triggers += 1
		src.value = mini(src.value + 1, 5))

	assert_eq(n.triggers, 6)


func test_cleanup_order_on_outer_rerun_inner_before_outer_before_new_run() -> void:
	var log: Array[String] = []
	var a: ReactiveRef = Reactive.ref(0)

	Reactive.effect(func() -> Callable:
		a.value
		log.push_back("outer:run")
		Reactive.effect(func() -> Callable:
			log.push_back("inner:run")
			return func() -> void: log.push_back("inner:cleanup"))
		return func() -> void: log.push_back("outer:cleanup"))
	assert_eq(log, ["outer:run", "inner:run"])

	log.clear()
	a.value = 1
	assert_eq(log, ["inner:cleanup", "outer:cleanup", "outer:run", "inner:run"])


func test_cleanup_order_on_dispose_inner_before_outer() -> void:
	var log: Array[String] = []

	var outer: ReactiveEffect = Reactive.effect(func() -> Callable:
		log.push_back("outer:run")
		Reactive.effect(func() -> Callable:
			log.push_back("inner:run")
			return func() -> void: log.push_back("inner:cleanup"))
		return func() -> void: log.push_back("outer:cleanup"))
	log.clear()
	outer.stop()
	assert_eq(log, ["inner:cleanup", "outer:cleanup"])


func test_sibling_cleanup_order_on_dispose_reverse_creation() -> void:
	var log: Array[String] = []

	var outer: ReactiveEffect = Reactive.effect(func() -> Callable:
		Reactive.effect(func() -> Callable:
			return func() -> void: log.push_back("inner1:cleanup"))
		Reactive.effect(func() -> Callable:
			return func() -> void: log.push_back("inner2:cleanup"))
		Reactive.effect(func() -> Callable:
			return func() -> void: log.push_back("inner3:cleanup"))
		return func() -> void: log.push_back("outer:cleanup"))
	outer.stop()
	assert_eq(log, ["inner3:cleanup", "inner2:cleanup", "inner1:cleanup", "outer:cleanup"])


func test_sibling_cleanup_order_on_outer_rerun_reverse_creation() -> void:
	var log: Array[String] = []
	var a: ReactiveRef = Reactive.ref(0)

	Reactive.effect(func() -> Callable:
		a.value
		Reactive.effect(func() -> Callable:
			return func() -> void: log.push_back("inner1:cleanup"))
		Reactive.effect(func() -> Callable:
			return func() -> void: log.push_back("inner2:cleanup"))
		Reactive.effect(func() -> Callable:
			return func() -> void: log.push_back("inner3:cleanup"))
		return func() -> void: log.push_back("outer:cleanup"))
	log.clear()

	a.value = 1
	assert_eq(log.slice(0, 4), ["inner3:cleanup", "inner2:cleanup", "inner1:cleanup", "outer:cleanup"])


func test_three_level_nested_cleanup_on_dispose_deepest_first() -> void:
	var log: Array[String] = []

	var outer: ReactiveEffect = Reactive.effect(func() -> Callable:
		Reactive.effect(func() -> Callable:
			Reactive.effect(func() -> Callable:
				return func() -> void: log.push_back("grandchild:cleanup"))
			return func() -> void: log.push_back("child:cleanup"))
		return func() -> void: log.push_back("outer:cleanup"))
	outer.stop()
	assert_eq(log, ["grandchild:cleanup", "child:cleanup", "outer:cleanup"])


func test_computed_unwatched_child_effect_cleanups_run_in_reverse_creation() -> void:
	# When the computed loses its last subscriber and gets unwatched, any
	# effects it created during its getter must be cleaned up LIFO, not FIFO.
	var log: Array[String] = []
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		Reactive.effect(func() -> Callable: return func() -> void: log.push_back("e1"))
		Reactive.effect(func() -> Callable: return func() -> void: log.push_back("e2"))
		Reactive.effect(func() -> Callable: return func() -> void: log.push_back("e3"))
		return 0)
	var watcher: ReactiveEffect = Reactive.effect(func() -> void: c.value)
	log.clear()
	watcher.stop()
	assert_eq(log, ["e3", "e2", "e1"])


func test_effect_created_inside_computed_old_cleanup_runs_before_new_setup() -> void:
	# When a computed re-evaluates, any effects its getter created on the
	# previous run must be disposed (with cleanup) before the getter runs
	# again. Otherwise the old inner's cleanup ends up running after the
	# new inner has already been set up.
	var a: ReactiveRef = Reactive.ref(0)
	var log: Array[String] = []

	var c: ReactiveComputed = Reactive.computed(func() -> int:
		log.push_back("computed:eval")
		Reactive.effect(func() -> Callable:
			log.push_back("inner:run")
			return func() -> void: log.push_back("inner:cleanup"))
		return a.value)

	Reactive.effect(func() -> void: c.value)
	log.clear()

	a.value = 1
	assert_eq(log, ["inner:cleanup", "computed:eval", "inner:run"])


func test_cleanup_order_is_correct_on_outer_rerun_after_a_prior_inner_only_rerun() -> void:
	# Regression: inner re-running alone routes outer through the not-dirty
	# branch (restore WATCHING), which must preserve any "has child effect"
	# tracking so the next real outer re-run still disposes children before
	# its own cleanup.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var log: Array[String] = []

	Reactive.effect(func() -> Callable:
		a.value
		log.push_back("outer:run")
		Reactive.effect(func() -> Callable:
			b.value
			log.push_back("inner:run")
			return func() -> void: log.push_back("inner:cleanup"))
		return func() -> void: log.push_back("outer:cleanup"))

	b.value = 1  # inner re-runs alone; outer is touched via the notify chain
	log.clear()

	a.value = 1
	assert_eq(log, ["inner:cleanup", "outer:cleanup", "outer:run", "inner:run"])


func test_outer_effect_keeps_responding_to_its_own_dep_after_inner_reruns() -> void:
	# https://github.com/stackblitz/alien-signals/issues/115
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {outer = 0, inner = 0}

	Reactive.effect(func() -> void:
		a.value
		n.outer += 1
		Reactive.effect(func() -> void:
			b.value
			n.inner += 1))
	assert_eq(n.outer, 1)
	assert_eq(n.inner, 1)

	b.value = 1
	assert_eq(n.outer, 1)
	assert_gte(n.inner, 2)

	a.value = 1
	assert_eq(n.outer, 2)
