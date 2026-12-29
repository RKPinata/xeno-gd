extends ReactivityTest
## Port of alien-signals 3.2.1 tests/effectScope.spec.ts.


func test_scope_dispose_runs_child_effect_cleanup() -> void:
	var log: Array[String] = []
	var scope: ReactiveEffectScope = Reactive.effect_scope(func() -> void:
		Reactive.effect(func() -> Callable:
			return func() -> void: log.push_back("inner:cleanup")))
	scope.stop()
	assert_eq(log, ["inner:cleanup"])


func test_scope_dispose_sibling_effects_clean_up_in_reverse_creation() -> void:
	var log: Array[String] = []
	var scope: ReactiveEffectScope = Reactive.effect_scope(func() -> void:
		Reactive.effect(func() -> Callable:
			return func() -> void: log.push_back("e1:cleanup"))
		Reactive.effect(func() -> Callable:
			return func() -> void: log.push_back("e2:cleanup"))
		Reactive.effect(func() -> Callable:
			return func() -> void: log.push_back("e3:cleanup")))
	scope.stop()
	assert_eq(log, ["e3:cleanup", "e2:cleanup", "e1:cleanup"])


func test_scope_dispose_nested_effect_cleanup_runs_depth_first_reverse() -> void:
	var log: Array[String] = []
	var scope: ReactiveEffectScope = Reactive.effect_scope(func() -> void:
		Reactive.effect(func() -> Callable:
			Reactive.effect(func() -> Callable:
				return func() -> void: log.push_back("grandchild:cleanup"))
			return func() -> void: log.push_back("child:cleanup")))
	scope.stop()
	assert_eq(log, ["grandchild:cleanup", "child:cleanup"])


func test_scope_as_intermediate_parent_cleanup_order_respects_nesting() -> void:
	# When an effect scope is used as an intermediate scope inside an outer
	# effect, the outer's re-run must still dispose the scope (and its
	# effects) before running the outer's own cleanup.
	var a: ReactiveRef = Reactive.ref(0)
	var log: Array[String] = []

	Reactive.effect(func() -> Callable:
		a.value
		log.push_back("outer:run")
		Reactive.effect_scope(func() -> void:
			Reactive.effect(func() -> Callable:
				log.push_back("inner:run")
				return func() -> void: log.push_back("inner:cleanup")))
		return func() -> void: log.push_back("outer:cleanup"))
	log.clear()

	a.value = 1
	assert_eq(log, ["inner:cleanup", "outer:cleanup", "outer:run", "inner:run"])
