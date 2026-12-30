extends Control
## A small shooting gallery. Click an enemy to hit it, press R to reload.
##
## The panel on the right draws the reactive graph of the running game.

const State := preload("state.gd")
const Enemy := preload("enemy.gd")
const EnemyScene := preload("enemy.tscn")

const MAX_ENEMIES := 4

var state := State.new()


func _ready() -> void:
	for property: String in ["score", "ammo", "shots", "hits", "show_accuracy", "wave", "is_empty", "accuracy"]:
		%Graph.track(property, state.get(property))
	%Hud.setup(state, %Graph)

	# Every wave adds an enemy. The first wave starts now.
	_start_wave(state.wave.value)
	X.on_change(state.wave, _start_wave)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") or (event is InputEventKey and event.pressed and event.physical_keycode == KEY_R):
		state.reload()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if %Arena.get_global_rect().has_point(event.position) and not state.is_empty.value:
			_shoot(event.position)


func _shoot(at: Vector2) -> void:
	for enemy: Enemy in %Enemies.get_children():
		if not enemy.is_dead.value and enemy.position.distance_to(at) < Enemy.RADIUS:
			state.shoot(true)
			enemy.hit()
			return
	state.shoot(false)


func _start_wave(wave: int) -> void:
	_spawn_up_to(wave + 1)


func _spawn_up_to(count: int) -> void:
	while %Enemies.get_child_count() < mini(count, MAX_ENEMIES):
		_spawn()


func _spawn() -> void:
	var enemy: Enemy = EnemyScene.instantiate()
	enemy.bounds = %Arena.get_global_rect().grow_individual(-80, -190, -80, -120)
	enemy.position = enemy.bounds.position + enemy.bounds.size * Vector2(randf(), randf())
	enemy.died.connect(_on_enemy_died)
	%Enemies.add_child(enemy)
	enemy.setup(%Graph)


func _on_enemy_died() -> void:
	state.score.value += State.POINTS
	await get_tree().create_timer(0.7).timeout
	_spawn_up_to(state.wave.value + 1)
