extends SceneTree
# A small tower defence game. No scenes, so that it runs headless: print() is the screen.

# ---- X.state: a value that tells others when it changes
class Game:
	var gold := X.state(100)
	var lives := X.state(3)
	var wave := X.state(1)
	var towers := X.state([])
	# ---- X.derived: worked out from other values, and only when one of them changed
	var income := X.derived(func():
		print("    (adding up income)")
		return towers.value.reduce(func(sum, t): return sum + t.level.value * 5, 0))
	var is_over := X.derived(func(): return lives.value <= 0)

class Tower:
	var title: String
	var level := X.state(1)
	func _init(t): title = t

# ---- X.effect: keep something on screen matched to the values it reads
class Hud extends Node:
	var game: Game
	func _ready():
		X.effect(func(): print("    HUD: %d gold, +%d per wave" % [game.gold.value, game.income.value]))
		# ---- X.on_change: something happened, react to it once. `self` is the owner: free the HUD
		# and it stops. X.effect above finds that out by itself, because it uses `game`.
		X.on_change(game.lives, func(now, before): print("    HUD: flash red, lost %d" % (before - now)), self)
		X.on_change(game.is_over, func(over): if over: print("    HUD: game over screen"), self)

# ---- cleanup: what an effect returns runs before the next run and when it stops
class Music extends Node:
	var game: Game
	func _ready():
		X.effect(func():
			var track = "boss" if game.wave.value % 5 == 0 else "calm"
			print("    play ", track)
			return func(): print("    stop ", track))

func step(what): print("\n", what)
func _initialize():
	var game := Game.new()
	var hud := Hud.new(); hud.game = game; root.add_child(hud)
	var music := Music.new(); music.game = game; root.add_child(music)
	await process_frame

	step("Buy a tower. Two values change, the HUD updates once:")
	var archer := Tower.new("Archer")
	# ---- X.batch: several changes, one update
	X.batch(func():
		game.gold.value -= 50
		game.towers.value += [archer])

	step("Upgrade it. Income changes, though nobody told the HUD:")
	archer.level.value += 1

	step("Earn gold. Income is not worked out again:")
	game.gold.value += 10

	step("Lose a life:")
	game.lives.value -= 1

	step("Wave 5. The old music stops first:")
	game.wave.value = 5

	step("Open a shop window. Close it, and everything it set up stops:")
	# ---- X.scope: stop a group of effects together
	var shop := X.scope(func():
		X.effect(func(): print("    shop: ", "can buy" if game.gold.value >= 100 else "too expensive"))
		X.effect(func(): print("    shop: ", game.towers.value.size(), " towers owned")))
	game.gold.value = 100
	shop.stop()
	game.gold.value = 0

	step("Save the game when the wave changes. Gold is read, but does not trigger a save:")
	# ---- X.untracked: read a value without following it
	var autosave := X.scope(func():
		X.effect(func():
			var wave = game.wave.value
			X.untracked(func(): print("    saved wave %d with %d gold" % [wave, game.gold.value]))))
	game.gold.value = 30
	game.wave.value = 6
	autosave.stop()

	step("Change an array in place, then say so:")
	# ---- X.mark_changed: for changes made inside a value
	game.towers.value.append(Tower.new("Mage"))
	X.mark_changed(game.towers)

	step("Free the HUD node. Its effects stop by themselves:")
	hud.free()
	game.gold.value = 999
	print("    (silence)")
	music.free(); quit()
