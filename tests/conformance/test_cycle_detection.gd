extends ReactivityTest
## Port of reactive-framework-test-suite 0.0.2 src/cycleDetection.ts.
##
## Upstream lets a framework either stop or throw on a cycle. alien-signals
## never throws, so upstream's try/catch is dropped: an error in a loop fails the
## test instead of passing for a bounded one.
##
## Legend: S ref, C computed, E effect, -> dependency or write.


func test_61_indirect_cycle_through_effects() -> void:
	# S(a) -> E -> S(a)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {iterations = 0}

	Reactive.effect(func() -> void:
		var v: int = a.value
		n.iterations += 1
		if n.iterations <= 100:
			a.value = v + 1)

	# Should be bounded
	assert_lte(n.iterations, 200)


func test_63_cycle_from_modifying_a_branch_dynamic_cycle_creation() -> void:
	# The effect is safe while cond = false. Setting cond = true creates a
	# dynamic read-write cycle on a.
	var cond: ReactiveRef = Reactive.ref(false)
	var a: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {iterations = 0}

	Reactive.effect(func() -> void:
		n.iterations += 1
		if n.iterations > 101:
			assert(raise("bail"))
		if cond.value:
			a.value = a.value + 1
		else:
			a.value)

	cond.value = true

	assert_lte(n.iterations, 200)


func test_153_computed_self_dep_recovery_after_catching_cycle_error() -> void:
	# S(a) -> C(c), and c reads itself while a = 0.
	# Upstream's getter falls back to -1 if that read throws. In alien-signals
	# it does not throw but returns the cached value, and neither does it here.
	# After setting a = 1, c must recover and return a's value.
	var a: ReactiveRef = Reactive.ref(0)
	var late: Dictionary = {}

	var c: ReactiveComputed = Reactive.computed(func() -> Variant:
		if a.value == 0:
			return late.c.value
		return a.value)
	late.c = c

	c.value

	a.value = 1
	assert_eq(c.value, 1)

	late.clear()


func test_64_max_iteration_limit_reached() -> void:
	# S(a) -> E(e1) -> S(b) -> E(e2) -> S(a)
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {iterations = 0}

	Reactive.effect(func() -> void:
		n.iterations += 1
		var v: int = a.value
		if v < 100:
			b.value = v)
	Reactive.effect(func() -> void:
		var v: int = b.value
		if v < 100:
			a.value = v + 1)

	# Should be bounded
	assert_lte(n.iterations, 300)


func test_221_three_effect_cycle_stays_bounded() -> void:
	# S(a) -> E(e1) -> S(b) -> E(e2) -> S(c) -> E(e3) -> S(a)
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var c: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {iterations = 0}

	Reactive.effect(func() -> void:
		n.iterations += 1
		var v: int = a.value
		if v < 100:
			b.value = v)
	Reactive.effect(func() -> void:
		var v: int = b.value
		if v < 100:
			c.value = v)
	Reactive.effect(func() -> void:
		var v: int = c.value
		if v < 100:
			a.value = v + 1)

	assert_lte(n.iterations, 300)


func test_223_cycle_through_computed_stays_bounded() -> void:
	# S(a) -> E(e1) -> S(b) -> C(c) -> E(e2) -> S(a)
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return b.value)
	var n: Dictionary = {iterations = 0}

	Reactive.effect(func() -> void:
		n.iterations += 1
		var v: int = a.value
		if v < 100:
			b.value = v)
	Reactive.effect(func() -> void:
		var v: int = c.value
		if v < 100:
			a.value = v + 1)

	assert_lte(n.iterations, 300)
