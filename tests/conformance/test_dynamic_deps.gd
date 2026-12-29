extends ReactivityTest
## Port of reactive-framework-test-suite 0.0.2 src/dynamicDeps.ts.
##
## Legend: S ref, C computed, E effect, -> dependency, ?-> conditional dependency.


func test_12_active_dep_triggers_inactive_dep_does_not() -> void:
	# S(cond)  -> C(c)
	# S(a)    ?-> C(c)   (when cond = true)
	# S(b)    ?-> C(c)   (when cond = false)
	var a: ReactiveRef = Reactive.ref("a")
	var b: ReactiveRef = Reactive.ref("b")
	var cond: ReactiveRef = Reactive.ref(true)

	var n: Dictionary = {c = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> String:
		n.c += 1
		return a.value if cond.value else b.value)

	assert_eq(c.value, "a")
	assert_eq(n.c, 1)

	# b is inactive, changing it should not trigger c
	b.value = "bb"
	assert_eq(c.value, "a")
	assert_eq(n.c, 1)

	# a is active, changing it should trigger c
	a.value = "aa"
	assert_eq(c.value, "aa")
	assert_eq(n.c, 2)


func test_13_switching_branches_deactivates_old_deps() -> void:
	# S(cond)  -> C(c)
	# S(a)    ?-> C(c)   (when cond = true)
	# S(b)    ?-> C(c)   (when cond = false)
	var a: ReactiveRef = Reactive.ref("a")
	var b: ReactiveRef = Reactive.ref("b")
	var cond: ReactiveRef = Reactive.ref(true)

	var n: Dictionary = {c = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> String:
		n.c += 1
		return a.value if cond.value else b.value)

	assert_eq(c.value, "a")
	n.c = 0

	# Switch to b branch
	cond.value = false
	assert_eq(c.value, "b")
	n.c = 0

	# a is now inactive
	a.value = "aa"
	assert_eq(c.value, "b")
	assert_eq(n.c, 0)

	# b is now active
	b.value = "bb"
	assert_eq(c.value, "bb")
	assert_eq(n.c, 1)


func test_14_new_deps_updated_before_dependee() -> void:
	# S(a)     -> C(c)
	# S(cond)  -> C(d)
	# C(c)    ?-> C(d)   (when cond = true)
	# S(b)    ?-> C(d)   (when cond = false)
	var a: ReactiveRef = Reactive.ref(1)
	var b: ReactiveRef = Reactive.ref(10)
	var cond: ReactiveRef = Reactive.ref(false)

	var c: ReactiveComputed = Reactive.computed(func() -> int: return a.value)
	var d: ReactiveComputed = Reactive.computed(func() -> int:
		return c.value if cond.value else b.value)

	assert_eq(d.value, 10)

	# Switch to c branch, and change a at the same time
	cond.value = true
	a.value = 2
	# d should see the updated a through c
	assert_eq(d.value, 2)


func test_16_lazy_branch() -> void:
	# S(a)  -> C(b)
	# S(a)  -> C(c)
	# C(b) ?-> C(c)   (when a <= 0)
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		return a.value if a.value > 0 else b.value)

	assert_eq(c.value, 0)
	a.value = 1
	assert_eq(c.value, 1)
	a.value = 0
	assert_eq(c.value, 0)


func test_165_computed_dep_cleanup_doesnt_delete_sibling_subscription() -> void:
	# S(toggle)  -> C(p) -> E
	# S(state)  ?-> C(p)   (when toggle = true)
	# S(state)   -> C(pp)
	# p dropping its subscription to state must not remove pp's.
	var toggle: ReactiveRef = Reactive.ref(true)
	var state: ReactiveRef = Reactive.ref(1)

	var p: ReactiveComputed = Reactive.computed(func() -> int:
		return state.value if toggle.value else 111)
	var pp: ReactiveComputed = Reactive.computed(func() -> int: return state.value)

	Reactive.effect(func() -> void: p.value)

	toggle.value = false
	assert_eq(p.value, 111)

	state.value = 2
	assert_eq(pp.value, 2)


func test_166_after_dep_removed_via_branch_switch_re_subscribing_works() -> void:
	# S(flag)  -> C(c) -> E
	# S(src)  ?-> C(c)   (when flag = true)
	var flag: ReactiveRef = Reactive.ref(true)
	var src: ReactiveRef = Reactive.ref(1)
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		return src.value if flag.value else 0)
	var n: Dictionary = {seen = -1}

	Reactive.effect(func() -> void: n.seen = c.value)
	assert_eq(n.seen, 1)

	flag.value = false
	assert_eq(n.seen, 0)

	src.value = 2

	flag.value = true
	assert_eq(n.seen, 2)


func test_193_sequential_dirty_check_branch_switch_skips_unreachable_computed() -> void:
	# a -> b, b -> c, d reads c only when b is truthy.
	# When a becomes null, b becomes null, d skips c.
	# c should NOT re-evaluate even though its dep b changed.
	var n: Dictionary = {c = 0}
	var a: ReactiveRef = Reactive.ref({v = 1})
	var b: ReactiveComputed = Reactive.computed(func() -> Variant: return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> Variant:
		n.c += 1
		var object: Variant = b.value
		return object.v if object != null else null)
	var d: ReactiveComputed = Reactive.computed(func() -> Variant:
		if b.value != null:
			return c.value
		return 0)

	d.value
	assert_eq(n.c, 1)

	a.value = null
	d.value
	# c should not have been re-evaluated: d skipped it
	assert_eq(n.c, 1)


func test_194_chained_computed_dirty_reallocation_via_effect() -> void:
	# S(items) -> C(is_loaded) -> C(msg) -> E
	var n: Dictionary = {seen = ""}
	var items: ReactiveRef = Reactive.ref(null)
	var is_loaded: ReactiveComputed = Reactive.computed(func() -> bool:
		return items.value != null)
	var msg: ReactiveComputed = Reactive.computed(func() -> String:
		return "loaded" if is_loaded.value else "not loaded")

	Reactive.effect(func() -> void: n.seen = msg.value)
	assert_eq(n.seen, "not loaded")

	items.value = [1, 2, 3]
	assert_eq(n.seen, "loaded")

	items.value = [4, 5]
	assert_eq(n.seen, "loaded")

	items.value = null
	assert_eq(n.seen, "not loaded")


func test_195_chained_computed_dirty_reallocation_via_manual_read() -> void:
	# Same chain as #194 but driven by manual reads with
	# intermediate computed reads interleaved.
	var items: ReactiveRef = Reactive.ref(null)
	var is_loaded: ReactiveComputed = Reactive.computed(func() -> bool:
		return items.value != null)
	var msg: ReactiveComputed = Reactive.computed(func() -> String:
		return "loaded" if is_loaded.value else "not loaded")

	assert_eq(msg.value, "not loaded")

	items.value = [1, 2, 3]
	# Read intermediate computed before final
	is_loaded.value
	assert_eq(msg.value, "loaded")

	items.value = null
	assert_eq(msg.value, "not loaded")


func test_196_maybe_dirty_diamond_first_dep_unmarked_second_still_triggers() -> void:
	# c1 = src1, c2 = (src1 % 2) + src2, c3 = f(c1, c2)
	# When src1: 0->2, c1 changes but c2 stays 0. c3 must still re-evaluate.
	# When src2: 0->1, c2 changes. c3 must re-evaluate again.
	var n: Dictionary = {c3 = 0}
	var src1: ReactiveRef = Reactive.ref(0)
	var src2: ReactiveRef = Reactive.ref(0)
	var c1: ReactiveComputed = Reactive.computed(func() -> int: return src1.value)
	var c2: ReactiveComputed = Reactive.computed(func() -> int:
		return (src1.value % 2) + src2.value)
	var c3: ReactiveComputed = Reactive.computed(func() -> int:
		n.c3 += 1
		return c1.value + c2.value)

	c3.value
	assert_eq(n.c3, 1)

	src1.value = 2
	c3.value
	assert_eq(n.c3, 2)

	src2.value = 1
	c3.value
	assert_eq(n.c3, 3)


func test_197_chained_value_equality_stops_propagation_across_multiple_writes() -> void:
	# src -> c1 (src % 2) -> c2 (c1 + 1) -> effect
	# Multiple writes to src that don't change c1's output.
	# c2 and effect should not re-run.
	var n: Dictionary = {c1 = 0, c2 = 0, effect = 0}

	var src: ReactiveRef = Reactive.ref(0)
	var c1: ReactiveComputed = Reactive.computed(func() -> int:
		n.c1 += 1
		return src.value % 2)
	var c2: ReactiveComputed = Reactive.computed(func() -> int:
		n.c2 += 1
		return c1.value + 1)

	Reactive.effect(func() -> void:
		c2.value
		n.effect += 1)

	assert_eq(n.effect, 1)
	n.c1 = 0
	n.c2 = 0
	n.effect = 0

	# All even numbers: c1 stays 0
	src.value = 2
	src.value = 4
	src.value = 6

	assert_gte(n.c1, 1)
	assert_eq(n.c2, 0)
	assert_eq(n.effect, 0)


func test_198_effect_discovers_new_branch_deps() -> void:
	# S(cond)  -> E
	# S(a)    ?-> E   (when cond = true, initially false)
	var cond: ReactiveRef = Reactive.ref(false)
	var a: ReactiveRef = Reactive.ref("value")
	var n: Dictionary = {runs = 0, seen = ""}

	Reactive.effect(func() -> void:
		n.runs += 1
		n.seen = a.value if cond.value else "other")

	assert_eq(n.seen, "other")
	assert_eq(n.runs, 1)

	# a is inactive: should not trigger
	a.value = "Hi"
	assert_eq(n.seen, "other")
	assert_eq(n.runs, 1)

	# Switch branch: a becomes active
	cond.value = true
	assert_eq(n.seen, "Hi")
	assert_eq(n.runs, 2)

	# a is now active
	a.value = "World"
	assert_eq(n.seen, "World")
	assert_eq(n.runs, 3)


func test_199_effect_ignores_inactive_branch_dep() -> void:
	# S(cond)  -> E
	# S(a)    ?-> E   (when cond = true, initially true)
	var cond: ReactiveRef = Reactive.ref(true)
	var a: ReactiveRef = Reactive.ref("value")
	var n: Dictionary = {runs = 0, seen = ""}

	Reactive.effect(func() -> void:
		n.runs += 1
		n.seen = a.value if cond.value else "other")

	assert_eq(n.seen, "value")
	assert_eq(n.runs, 1)

	# Switch to inactive branch
	cond.value = false
	assert_eq(n.seen, "other")
	assert_eq(n.runs, 2)

	# a is now inactive: should not trigger
	a.value = "changed"
	assert_eq(n.seen, "other")
	assert_eq(n.runs, 2)


func test_200_independent_dep_tracking_across_effects_with_dynamic_deps() -> void:
	# Two effects with overlapping deps that change branches
	# based on a shared condition signal.
	# fx1: c<2 -> reads a; c>1 -> reads b
	# fx2: c>1 -> reads a; c<3 -> reads b; also reads fx1 output
	var a: ReactiveRef = Reactive.ref(1)
	var b: ReactiveRef = Reactive.ref(2)
	var c: ReactiveRef = Reactive.ref(0)
	var fx1_out: ReactiveRef = Reactive.ref(0)
	var fx2_out: ReactiveRef = Reactive.ref(0)
	var n: Dictionary = {fx1 = 0, fx2 = 0}

	Reactive.effect(func() -> void:
		n.fx1 += 1
		var result: int = 0
		if c.value < 2:
			result += a.value
		if c.value > 1:
			result += b.value
		fx1_out.value = result)

	Reactive.effect(func() -> void:
		n.fx2 += 1
		var result: int = 0
		if c.value > 1:
			result += a.value
		if c.value < 3:
			result += b.value
		result += fx1_out.value
		fx2_out.value = result)

	# c=0: fx1 reads a(1) = 1, fx2 reads b(2)+fx1_out(1) = 3
	assert_eq(fx1_out.value, 1)
	assert_eq(fx2_out.value, 3)

	n.fx1 = 0
	n.fx2 = 0

	# b changes: fx1 doesn't read b (c<2 only), fx2 reads b
	b.value = 3
	assert_eq(fx1_out.value, 1)
	assert_eq(fx2_out.value, 4)
	assert_eq(n.fx1, 0)
	assert_eq(n.fx2, 1)

	n.fx1 = 0
	n.fx2 = 0

	# c=2: fx1 reads b(3) = 3, fx2 reads a(1)+b(3)+fx1_out(3) = 7
	c.value = 2
	assert_eq(fx1_out.value, 3)
	assert_eq(fx2_out.value, 7)
