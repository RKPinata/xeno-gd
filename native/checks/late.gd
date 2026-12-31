extends "res://checks/lib/check.gd"
## Quits with everything still alive. WHEN: idle, callback, getter, cleanup, thread, static, autoload.
class Keeper:
	static var state: Variant
	static var derived: Variant
	static var scope: Variant
	static var node: Variant

func setup() -> Array:
	var s := X.state(["heavy"])
	var d := X.derived(func(): return [s.value])
	var scope := X.scope(func(): X.effect(func(): d.value; s.value; return func(): s.value), root)
	return [s, d, scope]

func _init() -> void: go.call_deferred()

func go() -> void:
	var it := setup()
	var when := OS.get_environment("WHEN")
	# run.sh sets up lib/auto.gd as an autoload.
	print("quitting: ", when, ", autoload: ", root.get_node_or_null("KeepsStates"))
	match when:
		"callback": it[2].run(func(): X.effect(func(): it[0].value; quit())); return
		"getter": X.derived(func(): quit(); return 1).value; return
		"cleanup": X.scope(func(): X.effect(func(): return func(): quit())).stop(); return
		"batch": X.start_batch(); it[0].value = 1
		"active": X.set_active_sub(it[2])
		"static state": Keeper.state = it[0]
		"static derived": Keeper.derived = it[1]; Keeper.node = it[1].node
		"static scope": Keeper.scope = it[2]
		"thread": set_meta("t", Thread.new()); get_meta("t").start(func(): for i in 100000: X.state(i).value = i); quit(); get_meta("t").wait_to_finish(); return
		"crash out": OS.kill(OS.get_process_id())
	quit()
