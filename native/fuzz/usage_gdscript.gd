## The same questions for the GDScript addon, where nodes and links are objects and counted as such.


static func nodes() -> int:
	return 0


static func links() -> int:
	return 0


static func queued() -> int:
	return X.runtime._queued_length - X.runtime._notify_index


static func running() -> int:
	return X.runtime._run_depth + X.runtime._stack.size() + X.runtime._notify_index
