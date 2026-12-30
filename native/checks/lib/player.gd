extends Resource
var health := X.state(100)
var half := X.derived(func(): return health.value / 2)
var warm: int = half.value
