extends ReactivityTest
## Port of reactive-framework-test-suite 0.0.2 src/graphPropagation.ts.
##
## Changes propagate correctly through dependency graphs: each node evaluates at
## most once, topological order is respected, and value equality cuts propagation.
## [codeblock]
## S(x)   ref (source)
## C(x)   computed
## *C(x)  computed that always returns a constant (value-equality cut)
## E(x)   effect
## [/codeblock]


func test_1_diamond() -> void:
	#     S(a)
	#    /    \
	#  C(b)  C(c)
	#    \    /
	#     C(d)
	#
	# Classic diamond. d must evaluate only once per update.
	var a: ReactiveRef = Reactive.ref("a")
	var b: ReactiveComputed = Reactive.computed(func() -> String: return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> String: return a.value)

	var n: Dictionary = {d = 0}
	var d: ReactiveComputed = Reactive.computed(func() -> String:
		n.d += 1
		return b.value + " " + c.value)

	assert_eq(d.value, "a a")
	assert_eq(n.d, 1)

	a.value = "aa"
	assert_eq(d.value, "aa aa")
	assert_eq(n.d, 2)


func test_2_diamond_tail() -> void:
	#     S(a)
	#    /    \
	#  C(b)  C(c)
	#    \    /
	#     C(d)
	#      |
	#     C(e)
	#
	# Diamond with a tail. e must evaluate only once.
	var a: ReactiveRef = Reactive.ref("a")
	var b: ReactiveComputed = Reactive.computed(func() -> String: return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> String: return a.value)
	var d: ReactiveComputed = Reactive.computed(func() -> String: return b.value + " " + c.value)

	var n: Dictionary = {e = 0}
	var e: ReactiveComputed = Reactive.computed(func() -> String:
		n.e += 1
		return d.value)

	assert_eq(e.value, "a a")
	assert_eq(n.e, 1)

	a.value = "aa"
	assert_eq(e.value, "aa aa")
	assert_eq(n.e, 2)


func test_3_jagged_diamond_tails() -> void:
	#       S(a)
	#      /    \
	#    C(b)  C(c)
	#     |      |
	#     |    C(d)
	#      \    /
	#       C(e)
	#      /    \
	#    C(f)  C(g)
	#
	# Asymmetric diamond (different depths) with fan-out at the bottom.
	# e, f, g each evaluate only once.
	var a: ReactiveRef = Reactive.ref("a")
	var b: ReactiveComputed = Reactive.computed(func() -> String: return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> String: return a.value)
	var d: ReactiveComputed = Reactive.computed(func() -> String: return c.value)

	var n: Dictionary = {e = 0, f = 0, g = 0}
	var e: ReactiveComputed = Reactive.computed(func() -> String:
		n.e += 1
		return b.value + " " + d.value)
	var f: ReactiveComputed = Reactive.computed(func() -> String:
		n.f += 1
		return e.value)
	var g: ReactiveComputed = Reactive.computed(func() -> String:
		n.g += 1
		return e.value)

	assert_eq(f.value, "a a")
	assert_eq(g.value, "a a")

	n.e = 0
	n.f = 0
	n.g = 0

	a.value = "b"
	assert_eq(e.value, "b b")
	assert_eq(n.e, 1)
	assert_eq(f.value, "b b")
	assert_eq(n.f, 1)
	assert_eq(g.value, "b b")
	assert_eq(n.g, 1)


func test_5_drop_a_b_a_updates() -> void:
	#    S(a)
	#    / |
	#  C(b)|
	#    \ |
	#    C(c)
	#      |
	#    C(d)
	#
	# Skip-connection: c reads both a and b (a's child).
	# d must evaluate only once despite two paths from a to c.
	var a: ReactiveRef = Reactive.ref(2)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value - 1)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return a.value + b.value)

	var n: Dictionary = {d = 0}
	var d: ReactiveComputed = Reactive.computed(func() -> String:
		n.d += 1
		return "d: " + str(c.value))

	assert_eq(d.value, "d: 3")
	assert_eq(n.d, 1)

	a.value = 4
	assert_eq(d.value, "d: 7")
	assert_eq(n.d, 2)


func test_6_one_unchanged_dep_does_not_block_update_from_changed_dep() -> void:
	#      S(a)
	#     /    \
	#   C(b)  *C(c)  <- c always returns "c"
	#     \    /
	#      C(d)
	#
	# One branch unchanged. d must still update from b.
	var a: ReactiveRef = Reactive.ref("a")
	var b: ReactiveComputed = Reactive.computed(func() -> String: return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> String:
		a.value
		return "c")

	var n: Dictionary = {d = 0}
	var d: ReactiveComputed = Reactive.computed(func() -> String:
		n.d += 1
		return b.value + " " + c.value)

	assert_eq(d.value, "a c")
	n.d = 0

	a.value = "aa"
	assert_eq(d.value, "aa c")
	assert_eq(n.d, 1)


func test_7_unchanged_computed_values_stop_propagation_to_downstream() -> void:
	#      S(a)
	#     /    \
	#   *C(b)  *C(c)  <- both always return constants
	#     \    /
	#      C(d)
	#
	# Both branches unchanged. d must NOT re-evaluate (propagation cut).
	var a: ReactiveRef = Reactive.ref("a")
	var b: ReactiveComputed = Reactive.computed(func() -> String:
		a.value
		return "b")
	var c: ReactiveComputed = Reactive.computed(func() -> String:
		a.value
		return "c")

	var n: Dictionary = {d = 0}
	var d: ReactiveComputed = Reactive.computed(func() -> String:
		n.d += 1
		return b.value + " " + c.value)

	assert_eq(d.value, "b c")
	n.d = 0

	a.value = "aa"
	assert_eq(d.value, "b c")
	assert_eq(n.d, 0)


func test_8_topological_order() -> void:
	#     S(a)
	#    /    \
	#  C(b)  C(c)
	#    \    /
	#     C(d)
	#
	# Evaluation order: d runs after both b and c.
	var a: ReactiveRef = Reactive.ref(0)
	var order: Array[String] = []

	var b: ReactiveComputed = Reactive.computed(func() -> int:
		var v: int = a.value
		order.push_back("b")
		return v)
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		var v: int = a.value
		order.push_back("c")
		return v)
	var d: ReactiveComputed = Reactive.computed(func() -> int:
		var v: int = b.value + c.value
		order.push_back("d")
		return v)

	assert_eq(d.value, 0)
	order.clear()

	a.value = 1
	assert_eq(d.value, 2)
	assert_gt(order.find("d"), order.find("b"))
	assert_gt(order.find("d"), order.find("c"))
	assert_eq(order.count("d"), 1)


func test_9_linear_convergence() -> void:
	# a->b, {a,b}->c, {a,c}->d
	#
	# Increasing fan-in at each level. Each node evaluates once.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value)

	var n: Dictionary = {c = 0, d = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		n.c += 1
		return a.value + b.value)
	var d: ReactiveComputed = Reactive.computed(func() -> int:
		n.d += 1
		return a.value + c.value)

	assert_eq(d.value, 0)
	n.c = 0
	n.d = 0

	a.value = 1
	assert_eq(d.value, 3)
	assert_eq(n.c, 1)
	assert_eq(n.d, 1)


func test_10_exponential_convergence() -> void:
	# a->b, {b,a}->c, {c,b}->d, {d,c}->e
	#
	# Each level reads the previous two. A naive implementation is O(2^n).
	# Each node must evaluate exactly once.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value)

	var n: Dictionary = {c = 0, d = 0, e = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		n.c += 1
		return b.value + a.value)
	var d: ReactiveComputed = Reactive.computed(func() -> int:
		n.d += 1
		return c.value + b.value)
	var e: ReactiveComputed = Reactive.computed(func() -> int:
		n.e += 1
		return d.value + c.value)

	assert_eq(e.value, 0)
	n.c = 0
	n.d = 0
	n.e = 0

	a.value = 1
	assert_eq(e.value, 5)
	assert_eq(n.c, 1)
	assert_eq(n.d, 1)
	assert_eq(n.e, 1)


func test_116_other_listeners_still_notified_after_one_disposes() -> void:
	# S(a) -> C(c) <- E(e1)  [disposed]
	#              <- E(e2)  [still alive]
	#
	# Two effects share one computed. After e1 disposes, e2 must still
	# receive updates.
	var a: ReactiveRef = Reactive.ref(0)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return a.value * 2)
	var n: Dictionary = {runs1 = 0, runs2 = 0}

	var effect1: ReactiveEffect = Reactive.effect(func() -> void:
		c.value
		n.runs1 += 1)

	Reactive.effect(func() -> void:
		c.value
		n.runs2 += 1)

	assert_eq(n.runs1, 1)
	assert_eq(n.runs2, 1)

	effect1.stop()

	a.value = 1
	assert_eq(n.runs1, 1)
	assert_eq(n.runs2, 2)

	a.value = 2
	assert_eq(n.runs1, 1)
	assert_eq(n.runs2, 3)


func test_157_three_way_diamond_sub_updates_when_two_of_three_deps_unmark() -> void:
	#       S(a)
	#      / |  \
	#   C(b) *C(c) *C(d)  <- c, d always return constants
	#      \ |  /
	#       C(e)
	#
	# Three-way diamond, two branches constant. e must still update from b.
	var a: ReactiveRef = Reactive.ref("a")
	var b: ReactiveComputed = Reactive.computed(func() -> String: return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> String:
		a.value
		return "c")
	var d: ReactiveComputed = Reactive.computed(func() -> String:
		a.value
		return "d")

	var n: Dictionary = {e = 0}
	var e: ReactiveComputed = Reactive.computed(func() -> String:
		n.e += 1
		return b.value + " " + c.value + " " + d.value)

	assert_eq(e.value, "a c d")
	n.e = 0

	a.value = "aa"
	assert_eq(e.value, "aa c d")
	assert_eq(n.e, 1)


func test_187_effect_disposal_deactivates_upstream_computed() -> void:
	#      S(a)
	#     /    \
	#   C(b)   C(d)
	#     |
	#   C(c)
	#     |
	#   E(eff) -> dispose
	#
	# b, c only alive via effect. After disposing, a write must NOT
	# re-evaluate b or c (they have no subscribers left).
	var a: ReactiveRef = Reactive.ref("a")
	var n: Dictionary = {b = 0, c = 0, result = ""}
	var b: ReactiveComputed = Reactive.computed(func() -> String:
		n.b += 1
		return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> String:
		n.c += 1
		return b.value)
	var d: ReactiveComputed = Reactive.computed(func() -> String: return a.value)

	var effect: ReactiveEffect = Reactive.effect(func() -> void: n.result = c.value)

	assert_eq(n.result, "a")
	assert_eq(d.value, "a")

	n.b = 0
	n.c = 0
	effect.stop()

	a.value = "aa"

	assert_eq(n.b, 0)
	assert_eq(n.c, 0)
	assert_eq(d.value, "aa")


func test_188_batch_dynamic_deps_unnecessary_recompute_avoided() -> void:
	#  S(a)  S(b)
	#    |     |
	#    |   C(c)  <- c reads b
	#     \  /
	#     C(d)     <- d reads c only when a == 0
	#
	# Batch: a=1 and b=1. After the batch, a != 0, so d skips c.
	# c must NOT recompute (unreachable).
	var n: Dictionary = {c = 0}
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveRef = Reactive.ref(0)
	var c: ReactiveComputed = Reactive.computed(func() -> void:
		b.value
		n.c += 1)
	var d: ReactiveComputed = Reactive.computed(func() -> void:
		if a.value == 0:
			c.value)
	d.value
	assert_eq(n.c, 1)

	Reactive.batch(func() -> void:
		b.value = 1
		a.value = 1)
	d.value
	assert_eq(n.c, 1)


func test_189_multi_signal_change_topological_ordering_preserved() -> void:
	#  S(a)  S(b)  S(c)
	#    |    |      |
	#    |    |    C(d)  <- d reads c
	#     \   |    /
	#        C(e)        <- e reads b, d when a > 0; only b when a <= 0
	#
	# Three refs change. d recomputes once, e recomputes once.
	# When a <= 0, d becomes unreachable and should NOT recompute.
	var a: ReactiveRef = Reactive.ref(1)
	var b: ReactiveRef = Reactive.ref(1)
	var c: ReactiveRef = Reactive.ref(1)

	var n: Dictionary = {d = 0}
	var d: ReactiveComputed = Reactive.computed(func() -> int:
		n.d += 1
		return c.value)

	var e: ReactiveComputed = Reactive.computed(func() -> void:
		if a.value > 0:
			b.value
			d.value
		else:
			b.value)

	e.value
	n.d = 0

	a.value = 2
	b.value = 2
	c.value = 2
	e.value
	assert_eq(n.d, 1)

	n.d = 0
	a.value = -1
	b.value = -1
	c.value = -1
	e.value
	assert_eq(n.d, 0)


func test_190_computed_notifies_newly_subscribed_effect_after_prior_read() -> void:
	# S(a) -> C(b) -> C(c) -> E(eff)  <- subscribes after c was read
	#
	# The computed is read directly first, then an effect subscribes.
	# The effect must still be notified on subsequent changes.
	var a: ReactiveRef = Reactive.ref(0)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return b.value)
	c.value

	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		c.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	a.value = 1
	assert_eq(n.runs, 2)


func test_191_effect_sees_latest_computed_value_when_subscribing_after_source_change() -> void:
	# S(s) -> C(c) -> E(eff)  <- subscribes after s already changed
	#
	# The effect must see the latest value, not a stale one.
	var s: ReactiveRef = Reactive.ref(0)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return s.value)
	c.value

	s.value = 1

	var n: Dictionary = {seen = null}
	Reactive.effect(func() -> void: n.seen = c.value)
	assert_eq(n.seen, 1)


func test_192_effect_not_rerun_when_computed_dep_value_unchanged() -> void:
	# S(s) -> *C(c) -> E(eff)  <- c always returns 0
	#
	# The computed value is unchanged despite the source change.
	# The effect must NOT re-run (propagation cut by value equality).
	var s: ReactiveRef = Reactive.ref(0)
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		s.value
		return 0)
	var n: Dictionary = {runs = 0}
	Reactive.effect(func() -> void:
		c.value
		n.runs += 1)
	assert_eq(n.runs, 1)

	s.value = 1
	assert_eq(n.runs, 1)


func test_204_multi_source_fan_in() -> void:
	#  S(a)  S(b)
	#    \    /
	#     C(c)
	#      |
	#    E(eff)
	#
	# Two independent refs feed one computed.
	# Both change: c and the effect must evaluate only once each.
	var a: ReactiveRef = Reactive.ref(1)
	var b: ReactiveRef = Reactive.ref(10)

	var n: Dictionary = {c = 0, runs = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		n.c += 1
		return a.value + b.value)

	Reactive.effect(func() -> void:
		c.value
		n.runs += 1)
	assert_eq(c.value, 11)
	assert_eq(n.runs, 1)
	n.c = 0
	n.runs = 0

	Reactive.batch(func() -> void:
		a.value = 2
		b.value = 20)
	assert_eq(c.value, 22)
	assert_eq(n.c, 1)
	assert_eq(n.runs, 1)


func test_205_multi_source_cross_diamond() -> void:
	#  S(a)    S(b)
	#    | \  / |
	#    |  \/  |
	#    |  /\  |
	#    | /  \ |
	#  C(c)   C(d)
	#     \   /
	#      C(e)
	#
	# Two refs cross-feed two computeds joining at e.
	# Both refs change: c, d, e each evaluate once.
	var a: ReactiveRef = Reactive.ref(1)
	var b: ReactiveRef = Reactive.ref(10)

	var n: Dictionary = {c = 0, d = 0, e = 0}
	var c: ReactiveComputed = Reactive.computed(func() -> int:
		n.c += 1
		return a.value + b.value)
	var d: ReactiveComputed = Reactive.computed(func() -> int:
		n.d += 1
		return a.value * b.value)
	var e: ReactiveComputed = Reactive.computed(func() -> int:
		n.e += 1
		return c.value + d.value)

	assert_eq(e.value, 21)
	n.c = 0
	n.d = 0
	n.e = 0

	a.value = 2
	b.value = 20
	assert_eq(e.value, 62)
	assert_eq(n.c, 1)
	assert_eq(n.d, 1)
	assert_eq(n.e, 1)


func test_206_stacked_diamonds() -> void:
	#       S(a)
	#      /    \
	#    C(b)  C(c)
	#      \    /
	#       C(d)
	#      /    \
	#    C(e)  C(f)
	#      \    /
	#       C(g)
	#
	# Two diamonds stacked. Each node evaluates once.
	var a: ReactiveRef = Reactive.ref(1)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return a.value)

	var n: Dictionary = {d = 0, g = 0}
	var d: ReactiveComputed = Reactive.computed(func() -> int:
		n.d += 1
		return b.value + c.value)

	var e: ReactiveComputed = Reactive.computed(func() -> int: return d.value)
	var f: ReactiveComputed = Reactive.computed(func() -> int: return d.value)

	var g: ReactiveComputed = Reactive.computed(func() -> int:
		n.g += 1
		return e.value + f.value)

	assert_eq(g.value, 4)
	n.d = 0
	n.g = 0

	a.value = 2
	assert_eq(g.value, 8)
	assert_eq(n.d, 1)
	assert_eq(n.g, 1)


func test_207_wide_fan_out_all_effects_fire_once() -> void:
	#             S(a)
	#       / / |  |  \ \
	#     C0 C1 C2 C3 C4 C5
	#      |  |  |  |  |  |
	#     E0 E1 E2 E3 E4 E5
	#
	# Wide fan-out: one ref, many computed+effect pairs.
	# All effects fire exactly once.
	var a: ReactiveRef = Reactive.ref(0)
	const N: int = 6
	var runs: Array[int] = []
	runs.resize(N)
	runs.fill(0)

	for i: int in N:
		var c: ReactiveComputed = Reactive.computed(func() -> int: return a.value + i)
		Reactive.effect(func() -> void:
			c.value
			runs[i] += 1)

	for i: int in N:
		assert_eq(runs[i], 1)

	a.value = 1
	for i: int in N:
		assert_eq(runs[i], 2)

	a.value = 2
	for i: int in N:
		assert_eq(runs[i], 3)


func test_208_deep_asymmetric_join_depth_3_vs_1() -> void:
	# S(a) -> C(b) -> C(c) -> C(d) -> C(f)
	# S(a) -> C(e) -----------------> C(f)
	#
	# A depth-3 path and a depth-1 path join at f.
	# f must evaluate only once despite the large depth difference.
	var a: ReactiveRef = Reactive.ref(1)
	var b: ReactiveComputed = Reactive.computed(func() -> int: return a.value)
	var c: ReactiveComputed = Reactive.computed(func() -> int: return b.value)
	var d: ReactiveComputed = Reactive.computed(func() -> int: return c.value)
	var e: ReactiveComputed = Reactive.computed(func() -> int: return a.value)

	var n: Dictionary = {f = 0}
	var f: ReactiveComputed = Reactive.computed(func() -> int:
		n.f += 1
		return d.value + e.value)

	assert_eq(f.value, 2)
	n.f = 0

	a.value = 2
	assert_eq(f.value, 4)
	assert_eq(n.f, 1)
