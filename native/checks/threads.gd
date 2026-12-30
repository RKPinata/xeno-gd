extends "res://checks/lib/check.gd"
## States made and used on loader threads, also while the main thread is inside a callback.
const ROUNDS := 20000

class Payload extends RefCounted:
	static var alive := 0
	static var lock := Mutex.new()
	var freed_on := [0]
	func _init(where: Array) -> void: lock.lock(); alive += 1; lock.unlock(); freed_on = where
	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			lock.lock(); alive -= 1; lock.unlock()
			freed_on[0] = OS.get_thread_caller_id()

func on_thread(fn: Callable) -> Variant:
	var thread := Thread.new()
	thread.start(fn)
	return thread.wait_to_finish()

func basics() -> void:
	var where := [0]
	var result: Array = on_thread(func():
		var s := X.state(5)
		var d := X.derived(func(): return s.value * 2)
		var before: int = d.value
		s.value = 6
		var heavy := X.state(Payload.new(where))
		heavy = null
		return [before, d.value, s, d, str(s), X.get_active_sub(), OS.get_thread_caller_id()])
	check("used on a thread", result.slice(0, 2), [10, 12])
	check("text", result[4], "<ReactiveState: 6>")
	check("dropped on a thread is freed there", [Payload.alive, where[0]], [0, result[6]])
	result[2].value = 7
	check("goes on here", result[3].value, 14)
	# Made here, dropped there.
	var ours := [X.state(Payload.new(where)), X.derived(func(): return result[2].value)]
	ours[1].value
	on_thread(func(): ours.clear())
	check("made here, dropped there", Payload.alive, 0)
	healthy("basics")

func not_tracked() -> void:
	# While the main thread is inside a listener, a thread reads. That is not the listener's read.
	var a := X.state(0)
	var other := X.state(0)
	var runs := [0]
	var seen := []
	var scope := X.scope(func(): X.sync(func():
		runs[0] += 1
		a.value
		seen.append(on_thread(func():
			var before := [X.get_active_sub(), X.get_batch_depth()]
			other.value
			X.derived(func(): return other.value).value
			return before))
		check("still tracking here", X.get_active_sub() != null, true)))
	other.value = 1
	check("no rerun", runs, [1])
	a.value = 1
	check("a rerun", runs, [2])
	check("nothing active on the thread", seen, [[null, 0], [null, 0]])
	scope.stop()
	# The other way around: a getter on a thread, while this thread reads.
	var inside := Semaphore.new()
	var go := Semaphore.new()
	var mine := X.state(0)
	var made := []
	var count := [0]
	var thread := Thread.new()
	thread.start(func():
		var s := X.state(1)
		var d := X.derived(func(): count[0] += 1; inside.post(); go.wait(); return s.value)
		d.value
		made.append_array([s, d]))
	inside.wait()
	check("nothing active here", X.get_active_sub(), null)
	mine.value
	mine.value = 1
	for i in 100: X.state("garbage %d" % i).value = "more %d" % i
	go.post()
	thread.wait_to_finish()
	mine.value = 2
	check("the value from the thread", [made[1].value, count], [1, [1]])
	made[0].value = 5
	inside.post(); go.post()
	check("and its dependency", [made[1].value, count], [5, [2]])
	healthy("reads on another thread")

func batches() -> void:
	# A batch belongs to the thread that made it.
	var a := X.state(0)
	var seen := []
	var scope := X.scope(func(): X.sync(func(): seen.append(a.value)))
	var inside := Semaphore.new()
	var go := Semaphore.new()
	var thread := Thread.new()
	thread.start(func(): X.batch(func(): inside.post(); go.wait()))
	inside.wait()
	a.value = 1
	check("not held back", seen, [0, 1])
	go.post()
	thread.wait_to_finish()
	X.start_batch()
	a.value = 2
	on_thread(func(): X.batch(func(): pass))
	check("still held back", seen, [0, 1])
	X.end_batch()
	check("let go", seen, [0, 1, 2])
	scope.stop()
	healthy("batches")

func listeners() -> void:
	# Not supported: the listener waits for the main thread, and an error says so.
	var a := X.state(0)
	var b := X.state(0)
	var seen := []
	var scope := X.scope(func(): X.sync(func(): seen.append([a.value, OS.get_thread_caller_id() == OS.get_main_thread_id()])))
	var scope2 := X.scope(func(): X.sync(func(): b.value))
	on_thread(func(): a.value = 1)
	b.value = 1
	check("ran on the main thread", seen, [[0, true], [1, true]])
	scope.stop()
	scope2.stop()
	healthy("a write on a thread")
	# Making and stopping one there is fine.
	var log := []
	on_thread(func():
		var sc := X.scope(func(): X.sync(func(): log.append(a.value); return func(): log.append("stopped")))
		sc.stop())
	check("listener on a thread", log, [1, "stopped"])

func busy() -> void:
	# Everyone at once, on their own states and on shared ones.
	var shared := X.state(0)
	var stop := [false]
	var work := func(id: int) -> int:
		var wrong := 0
		for i in ROUNDS:
			var s := X.state("a %d %d" % [id, i])
			var d := X.derived(func(): return [s.value, shared.value])
			if d.value[0] != "a %d %d" % [id, i]: wrong += 1
			s.value = [id, i]
			if d.value[0] != [id, i]: wrong += 1
			if X.get_active_sub() != null: wrong += 1
			if i % 100 == 0: X.batch(func(): s.value = 1; X.untracked(func(): s.value = 2)); wrong += int(d.value[0] != 2)
		return wrong
	var threads: Array[Thread] = []
	for id in 3:
		threads.append(Thread.new())
		threads[id].start(work.bind(id))
	var runs := [0]
	var tick := X.state(0)
	var scope := X.scope(func(): X.sync(func():
		tick.value
		runs[0] += 1
		for i in 20: X.state([str(i)]).value = [i]
		X.derived(func(): return tick.value).value))
	for i in ROUNDS / 4: tick.value += 1
	var wrong := work.call(9) as int
	for t in threads: wrong += t.wait_to_finish()
	check("no wrong values", wrong, 0)
	check("the listener ran for its own state only", runs[0], 1 + ROUNDS / 4)
	scope.stop()
	healthy("four busy threads")

func letting_go() -> void:
	# This thread lets go of long chains, whose cleanups, callbacks and values are let go of in the middle,
	# while others make and drop their own. Whatever is let go of here has to be so on this thread.
	var elsewhere := [0]
	var me := OS.get_thread_caller_id()
	var stop := [false]
	var churn := func() -> int:
		var wrong := 0
		var home := OS.get_thread_caller_id()
		while not stop[0]:
			var cleaned := [0]
			var at := X.scope()
			var top := at
			for i in 300: at = at.run(func(): X.sync(func(): return func(): cleaned[0] += int(OS.get_thread_caller_id() == home)); return X.scope())
			top.stop()
			if cleaned[0] != 300: wrong += 1
			var where := [0]
			X.state(Payload.new(where)).value = 1
			if where[0] != home: wrong += 1
		return wrong
	var threads: Array[Thread] = []
	for i in 2: threads.append(Thread.new()); threads[i].start(churn)
	for round in 15:
		var top := X.scope()
		var at := top
		var count := [0]
		for i in 1000:
			at = at.run(func():
				var where := [me]
				var it := Payload.new(where)
				X.sync(func():
					it.freed_on
					return func():
						count[0] += 1
						if OS.get_thread_caller_id() != me: elsewhere[0] += 1)
				return X.scope())
		top.stop()
		if count[0] != 1000: check("all cleaned up", count[0], 1000)
	stop[0] = true
	var wrong := 0
	for t in threads: wrong += t.wait_to_finish()
	check("wrong on the threads", wrong, 0)
	check("cleaned up on another thread", elsewhere[0], 0)
	check("no payload left", Payload.alive, 0)
	healthy("letting go on three threads")

func stopped_elsewhere() -> void:
	# A thread stops a listener that this thread is running. Its callback has to stay until it is done.
	for i in 50:
		var s := X.state(0)
		var text := ["still here ", i]
		var got := []
		var listener := [null]
		var scope := X.scope()
		listener[0] = scope.run(func(): return X.sync(func():
			if s.value == 0: return null
			on_thread(func(): listener[0].stop(); for j in 100: X.state(str(j)))
			got.append(text[0] + str(text[1]))
			return func(): got.append("cleaned up")))
		s.value = 1
		if got != ["still here %d" % i, "cleaned up"]: check("ran to its end", got, ["still here %d" % i, "cleaned up"]); break
		listener.clear()
		scope.stop()
	healthy("a listener stopped on another thread")

func loading() -> void:
	# What games do: a resource whose script makes states, loaded in the background.
	for i in 20:
		ResourceLoader.load_threaded_request("res://checks/lib/player.tres", "", true, ResourceLoader.CACHE_MODE_IGNORE)
		X.state(0).value = i
		var it: Resource = ResourceLoader.load_threaded_get("res://checks/lib/player.tres")
		if it.health == null or it.health.value != 100 or it.half.value != 50:
			check("loaded", [it.health, it.half], [100, 50])
			return
		it.health.value = 10
		if it.half.value != 5: check("derived after loading", it.half.value, 5)
		it.half = null  # Its getter holds the resource: a circle.
	check("loaded in the background", true, true)

func _init() -> void:
	var only := OS.get_environment("PART")
	for part in ["basics", "not_tracked", "batches", "listeners", "busy", "letting_go", "stopped_elsewhere", "loading"]:
		if only and part != only: continue
		print("-- ", part)
		var before := usage()
		call(part)
		check("nothing left after " + part, usage(), before)
	done()
