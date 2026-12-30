extends SceneTree
## What the checks share.
var failures := 0

func check(what: String, got: Variant, want: Variant) -> void:
	var ok: bool = is_same(got, want) or (typeof(got) == typeof(want) and got == want)
	if not ok: failures += 1
	print("%s %s%s" % ["ok  " if ok else "FAIL", what, "" if ok else ": got %s, wanted %s" % [got, want]])

## Nothing is left running or tracking, and updates still work.
func healthy(what: String) -> void:
	var a := X.state(0)
	var seen := []
	var active := X.get_active_sub()
	var scope := X.scope(func(): X.sync(func(): seen.append(a.value)), null)
	a.value = 1
	scope.stop()
	check("healthy after " + what, [active, X.get_batch_depth(), X.runtime._run_depth, seen], [null, 0, 0, [0, 1]])

## How many nodes and links there are, and what else has to be gone when nothing runs. Nothing to see in the GDScript addon.
func usage() -> Array:
	if not ClassDB.class_exists("ReactiveCore"): return []
	return range(4).map(func(what): return ClassDB.class_call_static("ReactiveCore", "get_usage", what))

func done() -> void:
	print("FAILED %d" % failures if failures else "passed")
	quit(1 if failures else 0)
