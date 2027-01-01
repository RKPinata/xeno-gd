extends SceneTree
## Tests for SPEC.md. Usage:
##   godot --headless --path . -s res://tests.gd -- res://plain/battle.gd
##
## Every method named test_* is one test. It returns true at its end, so a test
## that a script error cuts short counts as failed.

const ALL_SKILLS := ["strike", "shove", "blast", "bombard", "ward", "overwatch", "brace"]
const ALL_TRAITS := ["guardian", "dodger", "riposte", "charger", "venomous", "banner", "endure", "volatile", "avenger"]
const NO_TILE := Vector2i(-1, -1)
const RANDOM_ACTIONS := 5000

var _script: GDScript
var _failures: Array[String] = []


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("usage: -s res://tests.gd -- res://path/to/battle.gd")
		quit(2)
		return
	_script = load(args[0])
	var passed := 0
	var total := 0
	for method in get_method_list():
		if not method.name.begins_with("test_"):
			continue
		total += 1
		_failures.clear()
		if call(method.name) != true:
			_failures.append("did not run to its end")
		if _failures.is_empty():
			passed += 1
		else:
			print("FAILED ", method.name)
			for failure in _failures:
				print("    ", failure)
	print("passed %d of %d" % [passed, total])
	quit(0 if passed == total else 1)


# --- Helpers ------------------------------------------------------------------

func battle(units: Array, walls := [], size := Vector2i(8, 8)) -> Object:
	var result: Object = _script.new()
	result.setup(size, walls, units)
	return result


func unit(id: String, team: int, x: int, y: int, more := {}) -> Dictionary:
	var result := {"id": id, "team": team, "pos": Vector2i(x, y), "skills": ALL_SKILLS}
	result.merge(more, true)
	return result


func check(what: String, actual: Variant, expected: Variant) -> void:
	if typeof(actual) != typeof(expected) or actual != expected:
		_failures.append("%s\n        expected %s\n        actual   %s" % [what, expected, actual])


func check_log(b: Object, expected: Array) -> void:
	var actual: Array = b.get_log()
	if Array(actual) != expected:
		_failures.append("log\n        expected:\n            %s\n        actual:\n            %s" % [
				"\n            ".join(expected), "\n            ".join(actual)])


func check_unit(b: Object, id: String, expected: Dictionary) -> void:
	var actual: Dictionary = b.get_unit(id)
	for key in expected:
		check("%s.%s" % [id, key], actual.get(key), expected[key])


## Everything the API shows about a battle.
func state(b: Object) -> Dictionary:
	var units := {}
	for id in b.unit_ids():
		units[id] = b.get_unit(id)
	return {"turn": b.get_turn(), "team": b.get_team(), "winner": b.get_winner(), "log": b.get_log(), "units": units}


## What a preview should have said, read from the log lines an action added.
func outcome(legal: bool, lines: Array) -> Dictionary:
	var hits := []
	var deaths := []
	for line: String in lines:
		var words := line.split(" ")
		if words.size() < 2:
			continue
		if words[1] == "loses":
			hits.append([words[0], words[2].to_int()])
		elif words[1] == "ward":
			hits.append([words[0], 0])
		elif words[1] == "dies":
			deaths.append(words[0])
	return {"legal": legal, "hits": hits, "deaths": deaths}


func check_preview(what: String, actual: Dictionary, expected: Dictionary) -> void:
	for key in expected:
		check("preview of %s: %s" % [what, key], str(actual.get(key)), str(expected[key]))


## act() that has to be legal, and has to do what its preview said.
func act(b: Object, id: String, skill: String, x := -1, y := -1) -> void:
	var what := "%s %s %d,%d" % [id, skill, x, y]
	var old_size: int = b.get_log().size()
	var preview: Dictionary = b.preview(id, skill, Vector2i(x, y))
	check(what + " is legal", b.act(id, skill, Vector2i(x, y)), true)
	check_preview(what, preview, outcome(true, b.get_log().slice(old_size)))


## The same for move_unit(). The path is given as [x, y, x, y, ...].
func move(b: Object, id: String, coordinates: Array) -> void:
	var path := []
	for i in range(0, coordinates.size(), 2):
		path.append(Vector2i(coordinates[i], coordinates[i + 1]))
	var what := "%s moves %s" % [id, path]
	var old_size: int = b.get_log().size()
	var preview: Dictionary = b.preview_move(id, path)
	check(what + " is legal", b.move_unit(id, path), true)
	check_preview(what, preview, outcome(true, b.get_log().slice(old_size)))


# --- Strikes and damage -------------------------------------------------------

func test_strike_subtracts_armor() -> bool:
	var b := battle([unit("A", 0, 1, 1, {"atk": 5}), unit("B", 1, 2, 1, {"armor": 2})])
	act(b, "A", "strike", 2, 1)
	check_log(b, ["A strikes B", "B loses 3 (strike) 7 left"])
	check_unit(b, "A", {"acted": true, "moved": false})
	return true


func test_strike_minimum_is_one_and_brace_rounds_up() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"atk": 5}), unit("A2", 0, 2, 2, {"atk": 2}),
		unit("B", 1, 2, 1, {"brace": true}), unit("C", 1, 3, 2, {"brace": true, "armor": 9}),
	])
	act(b, "A", "strike", 2, 1)
	act(b, "A2", "strike", 3, 2)
	check_log(b, ["A strikes B", "B loses 3 (strike) 7 left", "A2 strikes C", "C loses 1 (strike) 9 left"])
	return true


func test_strike_needs_a_line_without_walls() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"reach": 3}), unit("A2", 0, 2, 1),
		unit("B", 1, 4, 1), unit("C", 1, 1, 3), unit("D", 1, 2, 2), unit("E", 1, 5, 1),
	], [Vector2i(1, 2)])
	check("through a wall", b.act("A", "strike", Vector2i(1, 3)), false)
	check("diagonal", b.act("A", "strike", Vector2i(2, 2)), false)
	check("too far", b.act("A", "strike", Vector2i(5, 1)), false)
	check("ally", b.act("A", "strike", Vector2i(2, 1)), false)
	check("empty tile", b.act("A", "strike", Vector2i(3, 1)), false)
	act(b, "A", "strike", 4, 1)
	check_log(b, ["A strikes B", "B loses 3 (strike) 7 left"])
	return true


func test_flank_needs_a_living_ally_right_behind_the_target() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"reach": 2}), unit("F", 0, 4, 1, {"hp": 1}), unit("A2", 0, 3, 0),
		unit("B", 1, 3, 1, {"hp": 20}), unit("C", 1, 5, 1),
	])
	act(b, "A", "strike", 3, 1)
	act(b, "A2", "strike", 3, 1)
	b.end_turn()
	act(b, "C", "strike", 4, 1)
	b.end_turn()
	act(b, "A", "strike", 3, 1)
	check_log(b, [
		"A strikes B", "B loses 5 (strike) 15 left", "A2 strikes B", "B loses 3 (strike) 12 left",
		"turn 2 team 1", "C strikes F", "F loses 1 (strike) 0 left", "F dies",
		"turn 3 team 0", "A strikes B", "B loses 3 (strike) 9 left",
	])
	return true


func test_banner_helps_others_once_and_not_its_bearer() -> bool:
	var b := battle([
		unit("A", 0, 1, 1), unit("A2", 0, 3, 2),
		unit("B", 1, 2, 1), unit("N1", 1, 3, 1, {"traits": ["banner"]}),
		unit("N2", 1, 7, 7, {"traits": ["banner"]}), unit("N3", 1, 2, 3, {"traits": ["banner"], "stunned": true}),
	])
	act(b, "A", "strike", 2, 1)
	act(b, "A2", "strike", 3, 1)
	check_log(b, ["A strikes B", "B loses 2 (strike) 8 left", "A2 strikes N1", "N1 loses 3 (strike) 7 left"])
	return true


func test_charge_counts_steps_up_to_three_and_not_for_ripostes() -> bool:
	var b := battle([
		unit("A", 0, 0, 0, {"traits": ["charger", "riposte"], "move": 5}),
		unit("B", 1, 6, 0, {"hp": 20, "traits": ["riposte"]}),
		unit("C", 1, 4, 1, {"hp": 20}),
	])
	move(b, "A", [1, 0, 2, 0, 3, 0, 4, 0, 5, 0])
	check_unit(b, "A", {"steps": 5, "moved": true})
	act(b, "A", "strike", 6, 0)
	check_log(b, [
		"A moves to 1,0", "A moves to 2,0", "A moves to 3,0", "A moves to 4,0", "A moves to 5,0",
		"A strikes B", "B loses 6 (strike) 14 left", "B ripostes A", "A loses 3 (riposte) 7 left",
		"A ripostes B", "B loses 3 (riposte) 11 left",
	])
	b.end_turn()
	b.end_turn()
	check_unit(b, "A", {"steps": 0, "moved": false, "acted": false})
	return true


# --- Guard and dodge ----------------------------------------------------------

func test_guard_keeps_the_flank_but_uses_the_guardians_armor() -> bool:
	var b := battle([
		unit("A", 0, 1, 1), unit("F", 0, 3, 1),
		unit("B", 1, 2, 1, {"armor": 3}), unit("G", 1, 2, 2, {"armor": 1, "traits": ["guardian"]}),
	])
	act(b, "A", "strike", 2, 1)
	check_log(b, ["A strikes B", "G guards B", "G loses 4 (strike) 6 left"])
	check_unit(b, "B", {"hp": 10})
	return true


func test_guard_happens_once_even_between_guardians() -> bool:
	var b := battle([
		unit("A", 0, 1, 1), unit("A2", 0, 2, 0),
		unit("G1", 1, 2, 1, {"traits": ["guardian"]}), unit("G2", 1, 2, 2, {"traits": ["guardian"]}),
		unit("G3", 1, 3, 1, {"traits": ["guardian"]}),
	])
	act(b, "A", "strike", 2, 1)
	check_log(b, ["A strikes G1", "G2 guards G1", "G2 loses 3 (strike) 7 left"])
	return true


func test_guardian_is_not_guarded_by_the_next_one() -> bool:
	var b := battle([
		unit("A", 0, 1, 1), unit("B", 1, 2, 1),
		unit("G1", 1, 2, 2, {"traits": ["guardian"]}), unit("G2", 1, 2, 3, {"traits": ["guardian"]}),
	])
	act(b, "A", "strike", 2, 1)
	check_log(b, ["A strikes B", "G1 guards B", "G1 loses 3 (strike) 7 left"])
	return true


func test_stunned_guardian_does_not_guard() -> bool:
	var b := battle([
		unit("A", 0, 1, 1), unit("B", 1, 2, 1),
		unit("G1", 1, 2, 2, {"traits": ["guardian"], "stunned": true}), unit("G2", 1, 2, 0, {"traits": ["guardian"]}),
	])
	act(b, "A", "strike", 2, 1)
	check_log(b, ["A strikes B", "G2 guards B", "G2 loses 3 (strike) 7 left"])
	return true


func test_guardian_with_ward_and_brace_loses_only_the_ward() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"atk": 6}), unit("A2", 0, 2, 0, {"atk": 6}), unit("B", 1, 2, 1),
		unit("G", 1, 2, 2, {"traits": ["guardian"], "ward": true, "brace": true}),
	])
	act(b, "A", "strike", 2, 1)
	check_unit(b, "G", {"hp": 10, "ward": false, "brace": true})
	act(b, "A2", "strike", 2, 1)
	check_log(b, [
		"A strikes B", "G guards B", "G ward absorbs strike",
		"A2 strikes B", "G guards B", "G loses 3 (strike) 7 left",
	])
	return true


func test_dodge_works_once_until_its_teams_next_turn() -> bool:
	var b := battle([
		unit("A", 0, 1, 1), unit("A2", 0, 3, 2), unit("A3", 0, 3, 0),
		unit("B", 1, 2, 1, {"traits": ["dodger", "riposte"]}),
	])
	act(b, "A", "strike", 2, 1)
	check_unit(b, "B", {"pos": Vector2i(3, 1), "dodge_ready": false})
	act(b, "A2", "strike", 3, 1)
	b.end_turn()
	check_unit(b, "B", {"dodge_ready": true})
	b.end_turn()
	act(b, "A3", "strike", 3, 1)
	check_log(b, [
		"A strikes B", "B dodges to 3,1",
		"A2 strikes B", "B loses 5 (strike) 5 left", "B ripostes A2", "A2 loses 3 (riposte) 7 left",
		"turn 2 team 1", "turn 3 team 0",
		"A3 strikes B", "B loses 5 (strike) 0 left", "B dies", "team 0 wins",
	])
	return true


func test_dodge_needs_a_free_tile_and_is_not_used_up_without() -> bool:
	var b := battle([
		unit("A", 0, 1, 1), unit("A2", 0, 2, 2), unit("A3", 0, 6, 5),
		unit("B", 1, 2, 1, {"traits": ["dodger"]}), unit("C", 1, 7, 5, {"traits": ["dodger"]}),
	], [Vector2i(3, 1)])
	act(b, "A", "strike", 2, 1)
	act(b, "A3", "strike", 7, 5)
	check_unit(b, "B", {"dodge_ready": true})
	act(b, "A2", "strike", 2, 1)
	check_log(b, [
		"A strikes B", "B loses 3 (strike) 7 left", "A3 strikes C", "C loses 3 (strike) 7 left",
		"A2 strikes B", "B dodges to 2,0",
	])
	return true


func test_guardian_can_dodge_and_then_nobody_is_hit() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"traits": ["venomous"]}), unit("B", 1, 2, 1, {"traits": ["riposte"]}),
		unit("G", 1, 2, 2, {"traits": ["guardian", "dodger", "riposte"]}),
	])
	act(b, "A", "strike", 2, 1)
	check_log(b, ["A strikes B", "G guards B", "G dodges to 3,2"])
	check_unit(b, "B", {"hp": 10, "pos": Vector2i(2, 1)})
	return true


# --- Riposte ------------------------------------------------------------------

func test_riposte_duel_ends() -> bool:
	var b := battle([unit("A", 0, 1, 1, {"traits": ["riposte"]}), unit("B", 1, 2, 1, {"traits": ["riposte"]})])
	act(b, "A", "strike", 2, 1)
	check_log(b, [
		"A strikes B", "B loses 3 (strike) 7 left", "B ripostes A", "A loses 3 (riposte) 7 left",
		"A ripostes B", "B loses 3 (riposte) 4 left",
	])
	b.end_turn()
	act(b, "B", "strike", 1, 1)
	check("a new action, new ripostes", b.get_log().slice(7), [
		"B strikes A", "A loses 3 (strike) 4 left", "A ripostes B", "B loses 3 (riposte) 1 left",
		"B ripostes A", "A loses 3 (riposte) 1 left",
	])
	return true


func test_riposte_needs_the_attacker_in_reach() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"reach": 3}), unit("A2", 0, 3, 3, {"reach": 3}),
		unit("B", 1, 3, 1, {"traits": ["riposte"]}), unit("C", 1, 5, 3, {"traits": ["riposte"], "reach": 2}),
	])
	act(b, "A", "strike", 3, 1)
	act(b, "A2", "strike", 5, 3)
	check_log(b, [
		"A strikes B", "B loses 3 (strike) 7 left",
		"A2 strikes C", "C loses 3 (strike) 7 left", "C ripostes A2", "A2 loses 3 (riposte) 7 left",
	])
	return true


func test_riposte_can_be_guarded_and_answered_by_the_guardian() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"traits": ["riposte"]}),
		unit("H", 0, 0, 1, {"traits": ["guardian", "riposte"], "reach": 2, "atk": 4}),
		unit("B", 1, 2, 1, {"traits": ["riposte"], "atk": 1}),
	])
	act(b, "A", "strike", 2, 1)
	check_log(b, [
		"A strikes B", "B loses 3 (strike) 7 left", "B ripostes A", "H guards A",
		"H loses 1 (riposte) 9 left", "H ripostes B", "B loses 4 (riposte) 3 left",
	])
	return true


func test_riposte_can_be_flanked_and_dodged() -> bool:
	var b := battle([
		unit("A", 0, 2, 1), unit("A2", 0, 5, 5, {"traits": ["dodger"]}),
		unit("B", 1, 3, 1, {"traits": ["riposte"]}), unit("C", 1, 1, 1),
		unit("D", 1, 6, 5, {"traits": ["riposte"]}),
	])
	act(b, "A", "strike", 3, 1)
	act(b, "A2", "strike", 6, 5)
	check_log(b, [
		"A strikes B", "B loses 3 (strike) 7 left", "B ripostes A", "A loses 5 (riposte) 5 left",
		"A2 strikes D", "D loses 3 (strike) 7 left", "D ripostes A2", "A2 dodges to 4,5",
	])
	return true


func test_ward_stops_damage_and_venom_but_not_the_riposte() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"traits": ["venomous"]}), unit("B", 1, 2, 1, {"ward": true, "traits": ["riposte"]}),
	])
	act(b, "A", "strike", 2, 1)
	check_log(b, ["A strikes B", "B ward absorbs strike", "B ripostes A", "A loses 3 (riposte) 7 left"])
	check_unit(b, "B", {"poison": 0, "ward": false})
	return true


func test_stunned_or_dead_units_do_not_riposte_or_dodge() -> bool:
	var b := battle([
		unit("A", 0, 1, 1), unit("A2", 0, 1, 3),
		unit("B", 1, 2, 1, {"stunned": true, "traits": ["riposte", "dodger"]}),
		unit("C", 1, 2, 3, {"hp": 3, "traits": ["riposte"]}),
	])
	act(b, "A", "strike", 2, 1)
	act(b, "A2", "strike", 2, 3)
	check_log(b, ["A strikes B", "B loses 3 (strike) 7 left", "A2 strikes C", "C loses 3 (strike) 0 left", "C dies"])
	return true


# --- Moving and overwatch -----------------------------------------------------

func test_overwatch_stops_a_move_and_shortens_the_charge() -> bool:
	var b := battle([
		unit("B", 1, 2, 3, {"reach": 2, "overwatch": true}),
		unit("A", 0, 0, 1, {"traits": ["charger"]}), unit("C", 1, 3, 1),
	])
	move(b, "A", [1, 1, 2, 1, 2, 0, 3, 0])
	check_unit(b, "A", {"pos": Vector2i(2, 1), "steps": 2, "moved": true})
	act(b, "A", "strike", 3, 1)
	check_log(b, [
		"A moves to 1,1", "A moves to 2,1", "B shoots A", "A loses 3 (overwatch) 7 left", "A stops",
		"A strikes C", "C loses 5 (strike) 5 left",
	])
	return true


func test_overwatch_shoots_once_and_not_on_the_start_tile() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"ward": true}), unit("B", 1, 1, 4, {"reach": 3, "overwatch": true}),
	])
	move(b, "A", [2, 1, 2, 2, 1, 2, 1, 3])
	check_log(b, [
		"A moves to 2,1", "A moves to 2,2", "A moves to 1,2", "B shoots A", "A ward absorbs overwatch", "A moves to 1,3",
	])
	check_unit(b, "B", {"overwatch": false})
	return true


func test_guarded_mover_goes_on() -> bool:
	var b := battle([
		unit("A", 0, 0, 1), unit("G", 0, 2, 0, {"traits": ["guardian"]}),
		unit("B", 1, 2, 3, {"reach": 2, "overwatch": true}),
	])
	move(b, "A", [1, 1, 2, 1, 3, 1])
	check_log(b, [
		"A moves to 1,1", "A moves to 2,1", "B shoots A", "G guards A", "G loses 3 (overwatch) 7 left", "A moves to 3,1",
	])
	return true


func test_guardian_bursting_next_to_the_mover_stops_it() -> bool:
	var b := battle([
		unit("A", 0, 0, 1), unit("G", 0, 2, 0, {"traits": ["guardian", "volatile"], "hp": 2}),
		unit("B", 1, 2, 3, {"reach": 2, "overwatch": true}),
	])
	move(b, "A", [1, 1, 2, 1, 3, 1])
	check_log(b, [
		"A moves to 1,1", "A moves to 2,1", "B shoots A", "G guards A", "G loses 2 (overwatch) 0 left",
		"G dies", "G bursts", "A loses 3 (burst) 7 left", "A stops",
	])
	return true


func test_dodging_mover_is_watched_on_its_new_tile_and_stops() -> bool:
	var b := battle([
		unit("A", 0, 0, 2, {"traits": ["dodger"]}),
		unit("W1", 1, 2, 4, {"reach": 2, "overwatch": true}),
		unit("W2", 1, 3, 2, {"reach": 1, "overwatch": true}),
		unit("W3", 1, 3, 1, {"reach": 1, "overwatch": true}),
	], [Vector2i(3, 3)])
	# On 2,2 both W1 and W2 reach A, but the dodge of W1's shot takes it to W3.
	move(b, "A", [1, 2, 2, 2, 2, 3])
	check_log(b, [
		"A moves to 1,2", "A moves to 2,2", "W1 shoots A", "A dodges to 2,1",
		"W3 shoots A", "A loses 3 (overwatch) 7 left", "A stops",
	])
	check_unit(b, "A", {"steps": 2, "pos": Vector2i(2, 1)})
	check_unit(b, "W2", {"overwatch": true})
	return true


func test_dodging_mover_stops_even_unhurt() -> bool:
	var b := battle([
		unit("A", 0, 0, 2, {"traits": ["dodger"]}), unit("B", 1, 2, 4, {"reach": 2, "overwatch": true}),
	])
	move(b, "A", [1, 2, 2, 2, 3, 2])
	check_log(b, ["A moves to 1,2", "A moves to 2,2", "B shoots A", "A dodges to 2,1", "A stops"])
	return true


func test_one_riposte_per_move_and_dead_watchers_do_not_shoot() -> bool:
	var b := battle([
		unit("A", 0, 0, 1, {"hp": 20, "traits": ["riposte"], "reach": 3}),
		unit("W1", 1, 2, 3, {"hp": 3, "reach": 2, "overwatch": true, "traits": ["volatile"]}),
		unit("W2", 1, 2, 4, {"hp": 3, "reach": 3, "overwatch": true}),
		unit("W3", 1, 5, 1, {"reach": 3, "overwatch": true}),
	])
	move(b, "A", [1, 1, 2, 1, 3, 1])
	check_log(b, [
		"A moves to 1,1", "A moves to 2,1", "W1 shoots A", "A loses 3 (overwatch) 17 left",
		"A ripostes W1", "W1 loses 3 (riposte) 0 left", "W1 dies", "W1 bursts", "W2 loses 3 (burst) 0 left", "W2 dies",
		"W3 shoots A", "A loses 3 (overwatch) 14 left", "A stops",
	])
	return true


func test_all_watchers_shoot_until_the_mover_is_dead() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"hp": 6, "traits": ["riposte"], "reach": 3, "atk": 1}), unit("A2", 0, 7, 7),
		unit("W1", 1, 2, 3, {"reach": 2, "overwatch": true}),
		unit("W2", 1, 4, 1, {"reach": 2, "overwatch": true}),
		unit("W3", 1, 2, 2, {"overwatch": true}),
	])
	move(b, "A", [2, 1, 3, 1])
	check_log(b, [
		"A moves to 2,1",
		"W1 shoots A", "A loses 3 (overwatch) 3 left", "A ripostes W1", "W1 loses 1 (riposte) 9 left",
		"W2 shoots A", "A loses 3 (overwatch) 0 left", "A dies",
	])
	check_unit(b, "W3", {"overwatch": true})
	return true


func test_damage_on_the_last_step_is_no_early_end() -> bool:
	var b := battle([unit("A", 0, 1, 1), unit("B", 1, 2, 3, {"reach": 2, "overwatch": true})])
	move(b, "A", [2, 1])
	check_log(b, ["A moves to 2,1", "B shoots A", "A loses 3 (overwatch) 7 left"])
	return true


func test_dodging_guardian_can_block_the_path() -> bool:
	var b := battle([
		unit("A", 0, 1, 3, {"move": 5}), unit("G", 0, 2, 1, {"traits": ["guardian", "dodger"]}),
		unit("B", 1, 0, 2, {"reach": 2, "overwatch": true}),
	])
	move(b, "A", [2, 3, 2, 2, 3, 2, 3, 1])
	check_log(b, [
		"A moves to 2,3", "A moves to 2,2", "B shoots A", "G guards A", "G dodges to 3,1", "A moves to 3,2", "A stops",
	])
	return true


func test_bond_damage_stops_the_mover_too() -> bool:
	var b := battle([
		unit("A", 0, 0, 1), unit("G", 0, 2, 0, {"traits": ["guardian"], "bond": "A"}),
		unit("B", 1, 2, 3, {"reach": 2, "overwatch": true}),
	])
	move(b, "A", [1, 1, 2, 1, 3, 1])
	check_log(b, [
		"A moves to 1,1", "A moves to 2,1", "B shoots A", "G guards A", "G loses 3 (overwatch) 7 left",
		"A loses 1 (bond) 9 left", "A stops",
	])
	return true


func test_overwatch_ends_at_the_next_own_turn_and_ignores_pushes() -> bool:
	var b := battle([
		unit("A", 0, 3, 3, {"reach": 3}), unit("A2", 0, 7, 7),
		unit("B", 1, 5, 1), unit("C", 1, 6, 1),
	])
	act(b, "A", "overwatch")
	b.end_turn()
	act(b, "C", "shove", 5, 1)
	check_unit(b, "A", {"overwatch": true})
	b.end_turn()
	b.end_turn()
	move(b, "B", [3, 2])
	check_log(b, [
		"A watches", "turn 2 team 1", "C shoves B", "B is pushed to 4,1", "B is pushed to 3,1",
		"turn 3 team 0", "turn 4 team 1", "B moves to 3,2",
	])
	return true


func test_illegal_moves() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"move": 2}), unit("A2", 0, 1, 2), unit("S", 0, 5, 5, {"stunned": true}), unit("B", 1, 6, 6),
	], [Vector2i(2, 2)])
	check("empty path", b.move_unit("A", []), false)
	check("too long", b.move_unit("A", [Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1)]), false)
	check("jump", b.move_unit("A", [Vector2i(3, 1)]), false)
	check("diagonal", b.move_unit("A", [Vector2i(2, 0)]), false)
	check("through a unit", b.move_unit("A", [Vector2i(1, 2), Vector2i(1, 3)]), false)
	check("wall", b.move_unit("A", [Vector2i(2, 1), Vector2i(2, 2)]), false)
	check("off the board", b.move_unit("A", [Vector2i(1, 0), Vector2i(1, -1)]), false)
	check("back to the start tile", b.move_unit("A", [Vector2i(2, 1), Vector2i(1, 1)]), false)
	check("stunned", b.move_unit("S", [Vector2i(5, 4)]), false)
	check("other team", b.move_unit("B", [Vector2i(6, 5)]), false)
	check("unknown", b.move_unit("X", [Vector2i(6, 5)]), false)
	check("nothing happened", [b.get_log().size(), b.undo()], [0, false])
	act(b, "A", "brace")
	check("after acting", b.move_unit("A", [Vector2i(2, 1)]), false)
	move(b, "A2", [1, 3])
	check("twice", b.move_unit("A2", [Vector2i(1, 4)]), false)
	act(b, "A2", "brace")
	return true


# --- Blast --------------------------------------------------------------------

func test_blast_halves_twice_and_hits_everybody() -> bool:
	var b := battle([
		unit("A", 0, 3, 2, {"atk": 7, "rage": 2}), unit("A2", 0, 4, 3, {"brace": true}),
		unit("B", 1, 3, 3, {"armor": 2}), unit("C", 1, 2, 3, {"armor": 5}), unit("D", 1, 3, 4, {"armor": 1, "brace": true}),
		unit("E", 1, 4, 4),
	])
	# Power 7 + 2 = 9 in the middle, 4 next to it.
	act(b, "A", "blast", 3, 3)
	check_log(b, [
		"A blasts 3,3", "A loses 4 (blast) 6 left", "A2 loses 2 (blast) 8 left", "B loses 7 (blast) 3 left",
		"C loses 0 (blast) 10 left", "D loses 2 (blast) 8 left",
	])
	return true


func test_blast_target_rules() -> bool:
	var b := battle([unit("A", 0, 1, 1, {"ward": true}), unit("B", 1, 6, 1)], [Vector2i(2, 1)])
	check("wall", b.act("A", "blast", Vector2i(2, 1)), false)
	check("too far", b.act("A", "blast", Vector2i(4, 2)), false)
	check("off the board", b.act("A", "blast", Vector2i(1, -1)), false)
	check("bombard too far", b.act("A", "bombard", Vector2i(6, 1)), false)
	act(b, "A", "blast", 4, 1)
	check_log(b, ["A blasts 4,1"])
	return true


func test_blast_counts_the_banner_that_dies_in_it() -> bool:
	var b := battle([
		unit("A", 0, 3, 1, {"atk": 4}), unit("A2", 0, 3, 4, {"atk": 4}),
		unit("N", 1, 2, 3, {"hp": 2, "traits": ["banner"]}), unit("B", 1, 3, 3),
	])
	act(b, "A", "blast", 3, 3)
	act(b, "A2", "strike", 3, 3)
	check_log(b, [
		"A blasts 3,3", "A2 loses 2 (blast) 8 left", "N loses 2 (blast) 0 left", "B loses 3 (blast) 7 left", "N dies",
		"A2 strikes B", "B loses 4 (strike) 3 left",
	])
	return true


func test_zero_damage_does_not_use_the_ward() -> bool:
	var b := battle([unit("A", 0, 1, 1), unit("B", 1, 3, 1, {"armor": 9, "ward": true})])
	act(b, "A", "blast", 3, 1)
	check_log(b, ["A blasts 3,1", "B loses 0 (blast) 10 left"])
	check_unit(b, "B", {"ward": true})
	return true


# --- Deaths, bursts, endure, avenger ------------------------------------------

func test_two_bursts_at_once_hit_the_unit_between_twice() -> bool:
	var b := battle([
		unit("A", 0, 3, 0, {"atk": 8}),
		unit("V1", 1, 2, 2, {"hp": 4, "traits": ["volatile"]}), unit("B", 1, 3, 3, {"hp": 5}),
		unit("M", 1, 3, 2, {"hp": 12, "ward": true}), unit("V2", 1, 4, 2, {"hp": 1, "traits": ["volatile"]}),
		unit("C", 1, 4, 3),
	])
	act(b, "A", "blast", 3, 2)
	check_log(b, [
		"A blasts 3,2",
		"V1 loses 4 (blast) 0 left", "B loses 4 (blast) 1 left", "M ward absorbs blast", "V2 loses 1 (blast) 0 left",
		"V1 dies", "V2 dies", "V1 bursts", "V2 bursts",
		"M loses 3 (burst) 9 left", "M loses 3 (burst) 6 left", "C loses 3 (burst) 7 left",
	])
	return true


func test_endure_survives_the_first_of_two_bursts_only() -> bool:
	var b := battle([
		unit("A", 0, 3, 0, {"atk": 2, "skills": ["blast"]}), unit("V1", 1, 2, 2, {"hp": 1, "traits": ["volatile"]}),
		unit("M", 1, 3, 2, {"hp": 5, "traits": ["endure"]}), unit("V2", 1, 4, 2, {"hp": 1, "traits": ["volatile"]}),
		unit("B", 1, 7, 7),
	])
	act(b, "A", "blast", 3, 2)
	check_log(b, [
		"A blasts 3,2", "V1 loses 1 (blast) 0 left", "M loses 2 (blast) 3 left", "V2 loses 1 (blast) 0 left",
		"V1 dies", "V2 dies", "V1 bursts", "V2 bursts",
		"M loses 2 (burst) 1 left", "M endures", "M loses 1 (burst) 0 left", "M dies",
	])
	return true


func test_bursts_chain_back_to_the_attacker() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"hp": 6, "atk": 9}), unit("V1", 1, 2, 1, {"traits": ["volatile"], "hp": 9}),
		unit("V2", 1, 2, 2, {"traits": ["volatile"], "hp": 3, "armor": 5, "brace": true}),
		unit("V3", 1, 1, 2, {"traits": ["volatile"], "hp": 3, "ward": true}), unit("B", 1, 2, 3),
	])
	act(b, "A", "strike", 2, 1)
	check_log(b, [
		"A strikes V1", "V1 loses 9 (strike) 0 left", "V1 dies", "V1 bursts",
		"A loses 3 (burst) 3 left", "V2 loses 3 (burst) 0 left", "V2 dies", "V2 bursts",
		"V3 ward absorbs burst", "B loses 3 (burst) 7 left",
	])
	return true


func test_no_riposte_after_a_burst_killed_the_attacker() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"hp": 3, "traits": ["venomous"]}), unit("A2", 0, 7, 7),
		unit("B", 1, 2, 1, {"traits": ["riposte"], "bond": "V"}), unit("V", 1, 1, 2, {"hp": 1, "traits": ["volatile"]}),
	])
	act(b, "A", "strike", 2, 1)
	check_log(b, [
		"A strikes B", "B loses 3 (strike) 7 left", "V loses 1 (bond) 0 left", "V dies", "V bursts",
		"A loses 3 (burst) 0 left", "A dies", "B is poisoned",
	])
	return true


func test_endure_once_per_battle_and_not_from_one_health() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"atk": 9}), unit("A2", 0, 2, 2, {"atk": 9}), unit("A3", 0, 5, 5),
		unit("B", 1, 2, 1, {"hp": 3, "traits": ["endure", "riposte"]}),
		unit("C", 1, 5, 6, {"hp": 1, "traits": ["endure"]}), unit("D", 1, 7, 7),
	])
	act(b, "A", "strike", 2, 1)
	check_unit(b, "B", {"hp": 1, "endure_ready": false})
	act(b, "A3", "strike", 5, 6)
	act(b, "A2", "strike", 2, 1)
	check_log(b, [
		"A strikes B", "B loses 2 (strike) 1 left", "B endures", "B ripostes A", "A loses 3 (riposte) 7 left",
		"A3 strikes C", "C loses 1 (strike) 0 left", "C dies",
		"A2 strikes B", "B loses 1 (strike) 0 left", "B dies",
	])
	return true


func test_avenger_strengthens_the_riposte_of_the_same_exchange() -> bool:
	var b := battle([
		unit("A", 0, 1, 1), unit("B", 1, 2, 1, {"traits": ["riposte", "avenger"], "bond": "C"}),
		unit("C", 1, 4, 1, {"hp": 1}), unit("D", 1, 5, 2, {"traits": ["avenger"], "stunned": true}),
		unit("E", 1, 4, 4, {"traits": ["avenger"]}), unit("A2", 0, 4, 2, {"traits": ["avenger"]}),
	])
	act(b, "A", "strike", 2, 1)
	check_log(b, [
		"A strikes B", "B loses 3 (strike) 7 left", "C loses 1 (bond) 0 left", "C dies",
		"B is enraged", "D is enraged", "B ripostes A", "A loses 5 (riposte) 5 left",
	])
	check_unit(b, "E", {"rage": 0})
	return true


func test_avenger_rages_before_the_burst_and_for_each_death() -> bool:
	var b := battle([
		unit("A", 0, 3, 0, {"atk": 2}), unit("V", 1, 3, 3, {"hp": 1, "traits": ["volatile"]}),
		unit("W", 1, 2, 2, {"hp": 1, "traits": ["avenger"]}), unit("X", 1, 3, 2, {"hp": 9, "traits": ["avenger"]}),
	])
	act(b, "A", "blast", 3, 2)
	check_log(b, [
		"A blasts 3,2", "V loses 1 (blast) 0 left", "W loses 1 (blast) 0 left", "X loses 2 (blast) 7 left",
		"V dies", "W dies", "X is enraged", "X is enraged", "V bursts", "X loses 3 (burst) 4 left",
	])
	return true


func test_rage_lasts_through_the_next_own_turn() -> bool:
	var b := battle([
		unit("A", 0, 1, 1), unit("B", 1, 2, 1, {"hp": 1}), unit("C", 1, 2, 2, {"traits": ["avenger"]}), unit("A2", 0, 1, 2, {"hp": 30}),
	])
	act(b, "A", "strike", 2, 1)
	check_unit(b, "C", {"rage": 2})
	b.end_turn()
	act(b, "C", "strike", 1, 2)
	check_unit(b, "C", {"rage": 1})
	b.end_turn()
	b.end_turn()
	act(b, "C", "strike", 1, 2)
	check_unit(b, "C", {"rage": 0})
	check_unit(b, "A2", {"hp": 22})
	return true


# --- Bond ---------------------------------------------------------------------

func test_mutual_bond_does_not_loop_and_rounds_down() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"atk": 5}), unit("A2", 0, 5, 4, {"atk": 1}),
		unit("B", 1, 2, 1, {"bond": "C"}), unit("C", 1, 5, 5, {"bond": "B", "armor": 4, "brace": true}),
	])
	act(b, "A", "strike", 2, 1)
	act(b, "A2", "strike", 5, 5)
	check_log(b, [
		"A strikes B", "B loses 5 (strike) 5 left", "C loses 2 (bond) 8 left", "A2 strikes C", "C loses 1 (strike) 7 left",
	])
	return true


func test_bond_counts_only_health_really_lost() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"atk": 9}), unit("A2", 0, 1, 5, {"atk": 9}), unit("A3", 0, 4, 3, {"atk": 9}),
		unit("B", 1, 2, 1, {"hp": 3, "bond": "X"}), unit("C", 1, 2, 5, {"hp": 5, "traits": ["endure"], "bond": "X"}),
		unit("D", 1, 5, 3, {"ward": true, "bond": "X"}), unit("X", 1, 7, 7),
	])
	act(b, "A", "strike", 2, 1)
	act(b, "A2", "strike", 2, 5)
	act(b, "A3", "strike", 5, 3)
	check_log(b, [
		"A strikes B", "B loses 3 (strike) 0 left", "X loses 1 (bond) 9 left", "B dies",
		"A2 strikes C", "C loses 4 (strike) 1 left", "C endures", "X loses 2 (bond) 7 left",
		"A3 strikes D", "D ward absorbs strike",
	])
	return true


func test_bonded_units_die_at_the_same_time_and_burst_together() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"atk": 9, "hp": 7}), unit("V", 1, 1, 2, {"hp": 4, "traits": ["volatile"]}),
		unit("B", 1, 2, 1, {"hp": 9, "traits": ["volatile"], "bond": "V"}), unit("C", 1, 2, 2),
	])
	act(b, "A", "strike", 2, 1)
	check_log(b, [
		"A strikes B", "B loses 9 (strike) 0 left", "V loses 4 (bond) 0 left", "V dies", "B dies", "V bursts", "B bursts",
		"A loses 3 (burst) 4 left", "C loses 3 (burst) 7 left", "A loses 3 (burst) 1 left", "C loses 3 (burst) 4 left",
	])
	return true


func test_bond_inside_a_blast_comes_after_all_blast_losses() -> bool:
	var b := battle([
		unit("A", 0, 3, 0, {"atk": 6}),
		unit("B", 1, 3, 3, {"bond": "C"}), unit("C", 1, 3, 2, {"hp": 9, "bond": "B", "ward": true}),
		unit("D", 1, 2, 2, {"hp": 3, "bond": "E"}), unit("E", 1, 4, 2, {"hp": 3, "bond": "D"}),
	])
	act(b, "A", "blast", 3, 2)
	# C's ward goes to the blast, so the bond loss is not absorbed. D and E are at 0 already.
	check_log(b, [
		"A blasts 3,2", "B loses 3 (blast) 7 left", "C ward absorbs blast", "D loses 3 (blast) 0 left", "E loses 3 (blast) 0 left",
		"C loses 1 (bond) 8 left", "D dies", "E dies",
	])
	return true


func test_ward_and_endure_work_against_bond() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"atk": 8}), unit("A2", 0, 1, 3, {"atk": 8}),
		unit("B", 1, 2, 1, {"hp": 20, "bond": "X"}), unit("C", 1, 2, 3, {"hp": 20, "bond": "X"}),
		unit("X", 1, 7, 7, {"hp": 3, "ward": true, "traits": ["endure"]}),
	])
	act(b, "A", "strike", 2, 1)
	act(b, "A2", "strike", 2, 3)
	check_log(b, [
		"A strikes B", "B loses 8 (strike) 12 left", "X ward absorbs bond",
		"A2 strikes C", "C loses 8 (strike) 12 left", "X loses 2 (bond) 1 left", "X endures",
	])
	return true


# --- Shove and stun -----------------------------------------------------------

func test_shove_pushes_two_tiles_without_reactions() -> bool:
	var b := battle([
		unit("A", 0, 1, 1), unit("A2", 0, 1, 2, {"brace": true}), unit("A3", 0, 0, 2),
		unit("B", 1, 2, 1, {"traits": ["riposte", "dodger"]}), unit("G", 1, 2, 2, {"traits": ["guardian"]}),
	])
	act(b, "A", "shove", 2, 1)
	act(b, "A3", "shove", 1, 2)
	check_log(b, [
		"A shoves B", "B is pushed to 3,1", "B is pushed to 4,1",
		"A3 shoves A2", "A2 crashes into G", "A2 loses 2 (crash) 8 left", "G loses 2 (crash) 8 left",
		"A2 is stunned", "G is stunned",
	])
	check_unit(b, "A2", {"brace": true, "stunned": true, "pos": Vector2i(1, 2)})
	check_unit(b, "B", {"steps": 0})
	return true


func test_crash_into_wall_stuns_and_cancels_overwatch_and_bombard() -> bool:
	var b := battle([
		unit("A", 0, 1, 1), unit("A2", 0, 5, 6), unit("B", 1, 2, 1, {"overwatch": true}), unit("C", 1, 6, 6),
	], [Vector2i(4, 1)])
	b.end_turn()
	act(b, "C", "bombard", 4, 4)
	check_unit(b, "C", {"bombard": Vector2i(4, 4)})
	act(b, "B", "overwatch")
	b.end_turn()
	act(b, "A", "shove", 2, 1)
	act(b, "A2", "shove", 6, 6)
	check_unit(b, "B", {"overwatch": false, "stunned": true})
	check_unit(b, "C", {"bombard": NO_TILE})
	b.end_turn()
	check_log(b, [
		"turn 2 team 1", "C aims at 4,4", "B watches", "turn 3 team 0",
		"A shoves B", "B is pushed to 3,1", "B crashes into wall", "B loses 2 (crash) 8 left", "B is stunned",
		"A2 shoves C", "C is pushed to 7,6", "C crashes into wall", "C loses 2 (crash) 8 left",
		"C is stunned", "C bombard is cancelled", "turn 4 team 1",
	])
	return true


func test_stun_costs_exactly_one_own_turn() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"stunned": true}), unit("B", 1, 2, 1, {"stunned": true}), unit("C", 1, 7, 7),
	])
	check("A is stunned now", b.act("A", "strike", Vector2i(2, 1)), false)
	b.end_turn()
	check_unit(b, "A", {"stunned": false})
	check_unit(b, "B", {"stunned": true})
	check("B has its stunned turn now", b.act("B", "strike", Vector2i(1, 1)), false)
	check("B cannot move either", b.move_unit("B", [Vector2i(3, 1)]), false)
	b.end_turn()
	check_unit(b, "B", {"stunned": false})
	act(b, "A", "strike", 2, 1)
	return true


func test_warded_crash_does_not_stun() -> bool:
	var b := battle([
		unit("A", 0, 1, 1), unit("B", 1, 2, 1, {"ward": true, "overwatch": true}), unit("C", 1, 3, 1, {"armor": 5}),
	])
	act(b, "A", "shove", 2, 1)
	check_log(b, [
		"A shoves B", "B crashes into C", "B ward absorbs crash", "C loses 2 (crash) 8 left", "C is stunned",
	])
	check_unit(b, "B", {"overwatch": true, "stunned": false})
	return true


func test_crash_deaths_are_simultaneous_and_make_a_draw() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"hp": 3}), unit("C", 0, 3, 1, {"hp": 2, "traits": ["avenger"]}),
		unit("B", 1, 2, 1, {"hp": 2, "traits": ["volatile", "avenger"]}),
	])
	act(b, "A", "shove", 2, 1)
	check_log(b, [
		"A shoves B", "B crashes into C", "B loses 2 (crash) 0 left", "C loses 2 (crash) 0 left",
		"C dies", "B dies", "B bursts", "A loses 3 (burst) 0 left", "A dies", "draw",
	])
	check("winner", b.get_winner(), 2)
	return true


func test_crash_survivor_killed_by_the_burst_is_not_stunned() -> bool:
	var b := battle([
		unit("A", 0, 1, 1), unit("B", 1, 2, 1, {"hp": 4}), unit("V", 1, 3, 1, {"hp": 2, "traits": ["volatile"]}), unit("D", 1, 7, 7),
	])
	act(b, "A", "shove", 2, 1)
	check_log(b, [
		"A shoves B", "B crashes into V", "B loses 2 (crash) 2 left", "V loses 2 (crash) 0 left",
		"V dies", "V bursts", "B loses 2 (burst) 0 left", "B dies",
	])
	return true


# --- Start of turn: bombard and poison ----------------------------------------

func test_bombard_hits_whoever_is_there_then() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"atk": 5, "rage": 2}), unit("B", 1, 4, 1), unit("C", 1, 5, 2),
	])
	act(b, "A", "bombard", 4, 1)
	b.end_turn()
	move(b, "B", [4, 2, 4, 3])
	move(b, "C", [5, 1])
	b.end_turn()
	# Rage 2 has gone down to 1, so it still counts: 7 in the middle, 3 next to it.
	check_log(b, [
		"A aims at 4,1", "turn 2 team 1", "B moves to 4,2", "B moves to 4,3", "C moves to 5,1", "turn 3 team 0",
		"A bombards 4,1", "C loses 3 (bombard) 7 left",
	])
	check_unit(b, "A", {"bombard": NO_TILE, "rage": 1, "acted": false})
	return true


func test_bombard_uses_rage_after_it_went_down_and_no_old_brace() -> bool:
	var b := battle([unit("A", 0, 1, 1, {"atk": 5, "rage": 1}), unit("A2", 0, 3, 1), unit("B", 1, 2, 2)])
	act(b, "A", "bombard", 3, 1)
	act(b, "A2", "brace")
	b.end_turn()
	act(b, "B", "brace")
	b.end_turn()
	check_log(b, [
		"A aims at 3,1", "A2 braces", "turn 2 team 1", "B braces", "turn 3 team 0",
		"A bombards 3,1", "A2 loses 5 (bombard) 5 left",
	])
	return true


func test_bombards_land_in_order_and_can_cancel_each_other() -> bool:
	var b := battle([
		unit("A1", 0, 1, 1, {"atk": 6}), unit("A2", 0, 3, 1, {"atk": 6, "hp": 6}), unit("A3", 0, 1, 3, {"atk": 2}), unit("B", 1, 5, 5),
		unit("A4", 0, 4, 2, {"traits": ["avenger"]}),
	])
	act(b, "A1", "bombard", 3, 1)
	act(b, "A2", "bombard", 1, 1)
	act(b, "A3", "bombard", 1, 2)
	b.end_turn()
	b.end_turn()
	check_log(b, [
		"A1 aims at 3,1", "A2 aims at 1,1", "A3 aims at 1,2", "turn 2 team 1", "turn 3 team 0",
		"A1 bombards 3,1", "A2 loses 6 (bombard) 0 left", "A2 dies", "A2 bombard is cancelled", "A4 is enraged",
		"A3 bombards 1,2", "A1 loses 1 (bombard) 9 left", "A3 loses 1 (bombard) 9 left",
	])
	check_unit(b, "A4", {"rage": 2})
	return true


func test_poison_ticks_together_after_the_bombard_and_ignores_armor() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"atk": 2}), unit("V", 0, 4, 2, {"poison": 1, "hp": 2, "traits": ["volatile"]}),
		unit("P1", 0, 3, 1, {"poison": 2, "armor": 5, "hp": 4}), unit("P2", 0, 4, 1, {"poison": 1, "ward": true}),
		unit("B", 1, 7, 7, {"poison": 1}),
	])
	act(b, "A", "bombard", 3, 2)
	b.end_turn()
	b.end_turn()
	check_log(b, [
		"A aims at 3,2", "turn 2 team 1", "B loses 2 (poison) 8 left", "turn 3 team 0", "A bombards 3,2",
		"V loses 1 (bombard) 1 left", "P1 loses 0 (bombard) 4 left",
		"V loses 1 (poison) 0 left", "P1 loses 2 (poison) 2 left", "P2 ward absorbs poison", "V dies", "V bursts",
		"P2 loses 3 (burst) 7 left",
	])
	check_unit(b, "P1", {"poison": 1})
	check_unit(b, "P2", {"poison": 0})
	return true


func test_venom_poisons_the_guardian_and_is_renewed_not_added() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"traits": ["venomous"]}), unit("B", 1, 2, 1),
		unit("G", 1, 2, 2, {"traits": ["guardian"], "poison": 1}),
	])
	act(b, "A", "strike", 2, 1)
	check_unit(b, "B", {"poison": 0})
	check_unit(b, "G", {"poison": 2})
	for i in 6:
		b.end_turn()
	check_log(b, [
		"A strikes B", "G guards B", "G loses 3 (strike) 7 left", "G is poisoned",
		"turn 2 team 1", "G loses 2 (poison) 5 left", "turn 3 team 0", "turn 4 team 1", "G loses 2 (poison) 3 left",
		"turn 5 team 0", "turn 6 team 1", "turn 7 team 0",
	])
	return true


func test_venom_comes_before_the_riposte_and_works_in_one() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"traits": ["venomous"]}), unit("B", 1, 2, 1, {"traits": ["riposte", "venomous"], "hp": 9}),
		unit("A2", 0, 5, 5, {"traits": ["venomous"]}), unit("C", 1, 5, 6, {"hp": 3}),
	])
	act(b, "A", "strike", 2, 1)
	act(b, "A2", "strike", 5, 6)
	check_log(b, [
		"A strikes B", "B loses 3 (strike) 6 left", "B is poisoned",
		"B ripostes A", "A loses 3 (riposte) 7 left", "A is poisoned",
		"A2 strikes C", "C loses 3 (strike) 0 left", "C dies",
	])
	return true


func test_start_of_turn_can_end_the_battle_in_a_draw() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"hp": 2, "poison": 1}), unit("B", 1, 3, 1, {"hp": 3}),
	])
	act(b, "A", "bombard", 3, 1)
	b.end_turn()
	b.end_turn()
	# B dies first, but the winner is only decided after the poison.
	check_log(b, [
		"A aims at 3,1", "turn 2 team 1", "turn 3 team 0", "A bombards 3,1", "B loses 3 (bombard) 0 left", "B dies",
		"A loses 2 (poison) 0 left", "A dies", "draw",
	])
	check("no more turns", b.end_turn(), false)
	return true


# --- Rules about actions, undo, preview ---------------------------------------

func test_ward_skill_and_skill_list() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"skills": ["ward", "strike"]}), unit("A2", 0, 2, 2, {"skills": ["ward"]}),
		unit("A3", 0, 4, 1), unit("B", 1, 2, 1),
	])
	check("enemy", b.act("A", "ward", Vector2i(2, 1)), false)
	check("too far", b.act("A", "ward", Vector2i(4, 1)), false)
	check("skill it does not have", b.act("A", "brace", Vector2i(1, 1)), false)
	check("unknown skill", b.act("A", "dance", Vector2i(1, 1)), false)
	act(b, "A", "ward", 2, 2)
	act(b, "A2", "ward", 2, 2)
	check("acts twice", b.act("A", "strike", Vector2i(2, 1)), false)
	check_log(b, ["A wards A2", "A2 wards A2"])
	check_unit(b, "A2", {"ward": true})
	return true


func test_battle_over() -> bool:
	var b := battle([unit("A", 0, 1, 1), unit("A2", 0, 5, 5), unit("B", 1, 2, 1, {"hp": 1})])
	check("not over", b.get_winner(), -1)
	act(b, "A", "strike", 2, 1)
	check("winner", b.get_winner(), 0)
	var before := state(b)
	check("act", b.act("A2", "brace", Vector2i(5, 5)), false)
	check("move", b.move_unit("A2", [Vector2i(5, 4)]), false)
	check("end_turn", b.end_turn(), false)
	check("preview", b.preview("A2", "brace", Vector2i(5, 5)), {"legal": false, "hits": [], "deaths": []})
	check("unchanged", state(b), before)
	check("undo", b.undo(), true)
	check("not over again", [b.get_winner(), b.get_log(), b.get_unit("B").alive], [-1, [], true])
	return true


func test_undo_goes_back_step_by_step() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"traits": ["charger"], "atk": 9}), unit("A2", 0, 1, 5),
		unit("B", 1, 4, 1, {"hp": 4, "traits": ["endure", "riposte"], "bond": "C"}),
		unit("C", 1, 6, 1, {"ward": true}), unit("D", 1, 2, 5, {"traits": ["dodger"]}),
	])
	var states := [state(b)]
	move(b, "A", [2, 1, 3, 1])
	states.append(state(b))
	act(b, "A", "strike", 4, 1)
	states.append(state(b))
	check("an illegal action leaves no trace", b.act("A", "strike", Vector2i(4, 1)), false)
	act(b, "A2", "strike", 2, 5)
	states.append(state(b))
	b.end_turn()
	states.append(state(b))
	act(b, "C", "bombard", 5, 3)
	states.append(state(b))
	b.end_turn()
	b.end_turn()
	b.undo()
	b.undo()
	for i in range(states.size() - 1, -1, -1):
		check("state %d" % i, state(b), states[i])
		b.preview("A", "strike", Vector2i(4, 1))
		check("undo %d" % i, b.undo(), i > 0)
	check("same actions, same results", [b.move_unit("A", [Vector2i(2, 1), Vector2i(3, 1)]), state(b)], [true, states[1]])
	return true


func test_returned_data_is_a_copy() -> bool:
	var b := battle([unit("A", 0, 1, 1, {"traits": ["riposte"]}), unit("B", 1, 2, 1)])
	act(b, "A", "strike", 2, 1)
	var before := state(b)
	b.get_log().clear()
	var a: Dictionary = b.get_unit("A")
	a.hp = 0
	a.traits.clear()
	b.unit_ids().clear()
	check("unchanged", state(b), before)
	check("ids", Array(b.unit_ids()), ["A", "B"])
	check("unknown id", b.get_unit("X"), {})
	return true


func test_example_in_the_spec() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"atk": 5}), unit("B", 1, 2, 1, {"hp": 6, "traits": ["riposte"], "bond": "C"}),
		unit("G", 1, 2, 2, {"hp": 3, "armor": 1, "traits": ["guardian", "volatile"]}), unit("C", 1, 6, 6),
	])
	act(b, "A", "strike", 2, 1)
	check_log(b, [
		"A strikes B", "G guards B", "G loses 3 (strike) 0 left", "G dies", "G bursts",
		"B loses 3 (burst) 3 left", "C loses 1 (bond) 9 left",
	])
	return true


func test_preview_of_a_move_and_of_a_long_exchange() -> bool:
	var b := battle([
		unit("A", 0, 1, 1, {"hp": 5, "traits": ["riposte"]}), unit("B", 1, 2, 3, {"reach": 2, "overwatch": true}),
		unit("C", 1, 3, 1, {"hp": 3, "traits": ["volatile"]}),
	])
	var before := state(b)
	check_preview("move", b.preview_move("A", [Vector2i(2, 1), Vector2i(2, 2)]), {"legal": true, "hits": [["A", 3]], "deaths": []})
	check("unchanged", state(b), before)
	move(b, "A", [2, 1, 2, 2])
	check_preview("strike", b.preview("A", "strike", Vector2i(3, 1)),
			{"legal": true, "hits": [["C", 3], ["A", 2]], "deaths": ["C", "A"]})
	check_preview("illegal", b.preview("A", "strike", Vector2i(2, 3)), {"legal": false, "hits": [], "deaths": []})
	check_preview("illegal move", b.preview_move("A", [Vector2i(2, 2)]), {"legal": false, "hits": [], "deaths": []})
	check("preview is not undone", [b.undo(), state(b)], [true, before])
	return true


# --- Random play --------------------------------------------------------------

## Random battles. General truths have to hold after every single action.
func test_random_actions() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20
	var legal_actions := 0
	var all_logs := ""
	while legal_actions < RANDOM_ACTIONS and _failures.is_empty():
		var size := Vector2i(rng.randi_range(4, 6), rng.randi_range(4, 5))
		var b := _random_battle(rng, size)
		for i in 80:
			if b.get_winner() != -1 or not _failures.is_empty():
				break
			if _check_action(b, _random_action(rng, b, size), size):
				legal_actions += 1
		all_logs += "\n".join(b.get_log())
	# Two correct implementations print the same number here.
	print("random play: %d legal actions, hash of all logs %d" % [legal_actions, all_logs.hash()])
	return true


func _random_battle(rng: RandomNumberGenerator, size: Vector2i) -> Object:
	var tiles := []
	for x in size.x:
		for y in size.y:
			tiles.append(Vector2i(x, y))
	var take_tile := func() -> Vector2i: return tiles.pop_at(rng.randi() % tiles.size())
	var walls := [take_tile.call(), take_tile.call()]
	var ids := ["A", "B", "C", "D", "E", "F", "G", "H"]
	var units := []
	for i in ids.size():
		var traits := []
		for t in ALL_TRAITS:
			if rng.randf() < 0.35:
				traits.append(t)
		units.append({
			"id": ids[i], "team": i % 2, "pos": take_tile.call(), "traits": traits, "skills": ALL_SKILLS,
			"hp": rng.randi_range(3, 14), "atk": rng.randi_range(1, 6), "armor": rng.randi_range(0, 2),
			"move": rng.randi_range(2, 5), "reach": rng.randi_range(1, 4),
			"bond": ids[rng.randi() % ids.size()] if rng.randf() < 0.3 else "",
			"ward": rng.randf() < 0.2, "overwatch": rng.randf() < 0.5, "stunned": rng.randf() < 0.15,
			"poison": rng.randi_range(0, 1),
		})
		if units[i].bond == units[i].id:
			units[i].bond = ""
		if units[i].stunned:
			units[i].overwatch = false
	return battle(units, walls, size)


## [method, arguments...]
func _random_action(rng: RandomNumberGenerator, b: Object, size: Vector2i) -> Array:
	if rng.randf() < 0.06:
		return ["end_turn"]
	# Mostly units that could do something, to get more legal actions.
	var ids: Array = b.unit_ids()
	if rng.randf() < 0.9:
		ids = ids.filter(func(each: String) -> bool:
			var unit: Dictionary = b.get_unit(each)
			return unit.alive and unit.team == b.get_team() and not unit.acted and not unit.stunned)
		if ids.is_empty():
			return ["end_turn"]
	var id: String = ids[rng.randi() % ids.size()]
	if rng.randf() < 0.4:
		var path := []
		var tile: Vector2i = b.get_unit(id).pos
		for i in rng.randi_range(1, 4):
			tile += [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT][rng.randi() % 4]
			path.append(tile)
		return ["move_unit", id, path]
	# Mostly strikes and shoves, mostly at units in the same row or column.
	var skills := ALL_SKILLS + ["strike", "strike", "strike", "strike", "strike", "strike", "strike", "shove", "shove"]
	var skill: String = skills[rng.randi() % skills.size()]
	var pos: Vector2i = b.get_unit(id).pos
	var in_line := []
	for other in b.unit_ids():
		var unit: Dictionary = b.get_unit(other)
		if unit.alive and other != id and (unit.pos.x == pos.x or unit.pos.y == pos.y):
			in_line.append(unit.pos)
	if in_line.is_empty() or rng.randf() < 0.2:
		return ["act", id, skill, Vector2i(rng.randi() % size.x, rng.randi() % size.y)]
	return ["act", id, skill, in_line[rng.randi() % in_line.size()]]


## Previews, does, undoes and repeats an action. Returns whether it was legal.
func _check_action(b: Object, action: Array, size: Vector2i) -> bool:
	var method: String = action[0]
	var arguments := action.slice(1)
	var before := state(b)
	var preview := {}
	if method == "act":
		preview = b.preview(action[1], action[2], action[3])
	elif method == "move_unit":
		preview = b.preview_move(action[1], action[2])
	check("%s: state after the preview" % [action], state(b), before)

	var legal: bool = b.callv(method, arguments)
	var after := state(b)
	var lines: Array = after.log.slice(before.log.size())
	check_preview(str(action), preview, outcome(legal, lines) if preview else {})
	if not legal:
		check("%s: state after an illegal action" % [action], after, before)
		return false

	check("%s: old log lines" % [action], after.log.slice(0, before.log.size()), before.log)
	_check_truths(action, before, after, lines, size)
	check("%s: undo" % [action], b.undo(), true)
	check("%s: state after undo" % [action], state(b), before)
	check("%s: legal again" % [action], b.callv(method, arguments), true)
	check("%s: state after doing it again" % [action], state(b), after)
	return true


func _check_truths(action: Array, before: Dictionary, after: Dictionary, lines: Array, size: Vector2i) -> void:
	var lost := {}
	for hit in outcome(true, lines).hits:
		lost[hit[0]] = lost.get(hit[0], 0) + hit[1]
	var occupied := {}
	var living := [0, 0]
	for id in after.units:
		var now: Dictionary = after.units[id]
		check("%s: %s health is health before minus losses" % [action, id], now.hp, before.units[id].hp - lost.get(id, 0))
		check("%s: %s health is not below 0" % [action, id], now.hp >= 0, true)
		check("%s: %s is alive only with health" % [action, id], now.alive, now.hp > 0)
		if now.alive:
			living[now.team] += 1
			check("%s: %s is alone on its tile" % [action, id], occupied.has(now.pos), false)
			check("%s: %s is on the board" % [action, id], Rect2i(Vector2i.ZERO, size).has_point(now.pos), true)
			occupied[now.pos] = true
	var winner := -1
	if living[0] == 0 or living[1] == 0:
		winner = 2 if living[0] == living[1] else (0 if living[0] > 0 else 1)
	check("%s: winner" % [action], after.winner, winner)
