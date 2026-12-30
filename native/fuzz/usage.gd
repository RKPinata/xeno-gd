## What is in use inside the native core.


static func nodes() -> int:
	return ReactiveCore.get_usage(0)


static func links() -> int:
	return ReactiveCore.get_usage(1)


static func queued() -> int:
	return ReactiveCore.get_usage(2)


static func running() -> int:
	return ReactiveCore.get_usage(3)
