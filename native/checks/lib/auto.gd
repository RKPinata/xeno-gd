extends Node
## An autoload that holds states when the game quits. See late.gd.
var health := X.state(["heavy"])
var half := X.derived(func(): return health.value.size())
static var shared: ReactiveState = X.state({"a": 1})
func _ready() -> void:
	X.effect(func(): half.value; shared.value; return func(): health.value)
	print("autoload ready ", half.value)
