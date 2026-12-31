extends SceneTree
## Random calls to a script's own ReactiveSystem, whose methods make more of them. Prints a hash of
## everything that happened. The one for the first 300 seeds was made when a second xeno, in GDScript,
## did exactly the same.
##   godot --headless --path DIR -s res://checks/system.gd -- FIRST_SEED COUNT [seed to log]

const NODES: int = 9
const EXPECTED: int = 2809539996  # Of the first 300 seeds. Change it if xeno behaves differently on purpose.
const Usage: GDScript = preload("usage.gd")

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _log: PackedStringArray
var _nodes: Array[ReactiveNode]
var _system: System
var _depth: int
var _version: int


class System extends ReactiveSystem:
	var update: Callable
	var notify: Callable
	var unwatch: Callable

	func _update(node: ReactiveNode) -> bool:
		return update.call(node)

	func _notify(node: ReactiveNode) -> void:
		notify.call(node)

	func _unwatched(node: ReactiveNode) -> void:
		unwatch.call(node)


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var fixed: bool = args.is_empty()
	if fixed:
		args = ["1", "300"]
	var hashes: Array[int] = []
	_program(0)
	var before: Array[int] = [int(Performance.get_monitor(Performance.OBJECT_COUNT)), Usage.nodes(), Usage.links()]
	for seed_number: int in range(int(args[0]), int(args[0]) + int(args[1])):
		_program(seed_number)
		hashes.push_back(" ".join(_log).hash())
		if args.size() > 2 and int(args[2]) == seed_number:
			print("\n".join(_log))
		if [int(Performance.get_monitor(Performance.OBJECT_COUNT)), Usage.nodes(), Usage.links()] != before or Usage.running() != 0:
			print("seed %d leaks" % seed_number)
			break
	var fingerprint: int = str(hashes).hash()
	print("system: ", hashes.size(), " programs, fingerprint ", fingerprint)
	if fixed and fingerprint != EXPECTED:
		print("expected ", EXPECTED)
	quit(1 if hashes.size() < int(args[1]) or (fixed and fingerprint != EXPECTED) else 0)


func _program(seed_number: int) -> void:
	_rng.seed = seed_number
	_log = []
	_version = 0
	_depth = 0
	_system = System.new()
	_system.update = func(node: ReactiveNode) -> bool:
		_log.push_back("update%d" % _nodes.find(node))
		node.flags = ReactiveNode.Flags.MUTABLE
		_nested()
		return _rng.randf() < 0.6
	_system.notify = func(node: ReactiveNode) -> void:
		_log.push_back("notify%d" % _nodes.find(node))
		node.flags &= ~ReactiveNode.Flags.WATCHING
		_nested()
	_system.unwatch = func(node: ReactiveNode) -> void:
		_log.push_back("unwatched%d" % _nodes.find(node))
		_nested()
	for i: int in NODES:
		_nodes.push_back(ReactiveNode.new())
		_nodes[i].flags = 1 if i < NODES - 3 else 2
	for i: int in 12:
		_link()
	for i: int in 40:
		_step()
		for node: ReactiveNode in _nodes:
			_log.push_back("%d%s%s" % [node.flags, "d" if node.deps != null else "", "s" if node.subs != null else ""])
	_depth = 100
	for node: ReactiveNode in _nodes:
		while node.deps != null:
			_system.unlink(node.deps, node)
	_nodes.clear()
	_system = null


func _nested() -> void:
	if _depth < 3 and _rng.randf() < 0.15:
		_depth += 1
		_step()
		_depth -= 1


func _link() -> void:
	var sub: int = _rng.randi_range(1, NODES - 1)
	var dep: int = _rng.randi_range(0, sub - 1)
	_version += _rng.randi_range(0, 1)
	_log.push_back("link%d-%d" % [dep, sub])
	_system.link(_nodes[dep], _nodes[sub], _version)


func _step() -> void:
	var node: ReactiveNode = _nodes[_rng.randi_range(0, NODES - 1)]
	var number: int = _nodes.find(node)
	match _rng.randi_range(0, 7):
		0, 1:
			_link()
		2:
			if node.deps != null:
				_log.push_back("unlink%d" % number)
				_log.push_back("next" if _system.unlink(node.deps, node) != null else "last")
		3, 4:
			if node.subs != null:
				_log.push_back("propagate%d" % number)
				node.flags |= ReactiveNode.Flags.DIRTY
				_system.propagate(node.subs, _rng.randf() < 0.3)
		5, 6:
			_log.push_back("check%d" % number)
			_log.push_back(str(_system.check_dirty(node.deps, node)))
		7:
			if _rng.randf() < 0.5:
				node.flags = _rng.randi_range(0, 63)
			elif node.subs != null:
				_log.push_back("shallow%d" % number)
				_system.shallow_propagate(node.subs)
