# Skirmish: rules and API

Two teams (0 and 1) fight on a small grid. No randomness. Everything below is
binding, including log lines and their order.

## 1. Words used

- **Tile**: `Vector2i`. Inside the board if `0 <= x < size.x` and `0 <= y < size.y`.
  A **floor** tile is inside the board and not a wall.
- **Free**: a floor tile with no living unit on it. Dead units do not occupy tiles.
- **Distance**: Manhattan, `|dx| + |dy|`. **Adjacent**: distance 1.
- **In line**: two different tiles in the same row or column with no wall strictly
  between them. Units never block a line.
- **In reach of U**: in line with U, at distance `<= U.reach`.
- **Direction** from tile P to tile Q (always in line): one of `(1,0) (-1,0) (0,1) (0,-1)`.
- **Unit order**: the order of the units in the array given to `setup`. Whenever several
  units are checked or handled, it is in unit order, and a condition is checked when that
  unit's turn in the order comes, not earlier.
- **Ally of U**: living unit of the same team, other than U. **Enemy**: living unit of the other team.
- `x / 2` **rounded down** or **rounded up**: every halving below says which.

## 2. Units

`setup` gets one Dictionary per unit:

| key | default | meaning |
|---|---|---|
| `id` | required | unique String without spaces |
| `team` | required | 0 or 1 |
| `pos` | required | tile, free at setup |
| `hp` | 10 | health, > 0 |
| `atk` | 3 | attack, >= 0 |
| `armor` | 0 | >= 0 |
| `move` | 4 | most steps in one move |
| `reach` | 1 | how far it strikes, in line |
| `traits` | `[]` | see section 7 |
| `skills` | `["strike"]` | the actions it may take, see section 5 |
| `bond` | `""` | id of another unit, see 6.2 step 2. One way only; for a mutual bond set it on both |
| `ward` `brace` `overwatch` `stunned` | `false` | starting statuses |
| `poison` `rage` | 0 | starting statuses |

A unit is never set up with both `overwatch` and `stunned`, nor with a bond to itself.

Statuses:

- **ward**: cancels the next loss of health (6.2). Lasts until used. Does not stack.
- **brace**: halves attack damage (6.1). Lasts until its team's next turn starts.
- **overwatch**: shoots at the next enemy that moves into reach (4). Lasts until it has
  shot, is stunned, or its team's next turn starts.
- **stunned**: cannot move, act, guard, dodge or riposte. It still counts for flanking, banner and
  avenger. Lasts until the end of its own team's turn (the current one or the next one).
- **poison** N: loses health at the start of its team's next N turns.
- **rage** N: +2 power. Goes down by 1 at each start of its team's turn; gone at 0.

## 3. Turns

Team 0 starts, turn number 1. In its team's turn every unit can move once and act once, in
that order: a unit that has acted cannot move any more.

`end_turn` does, in this order:

1. Units of the active team are no longer stunned.
2. The turn number goes up by 1, the other team is active. Log `turn <n> team <t>`.
3. Every living unit of the now active team: brace and overwatch end, its dodge is ready
   again, it may move and act again, its step count is 0, rage goes down by 1 (not below 0).
   Nothing is logged.
4. Bombards (5.4) of the now active team land, in unit order of the casters. Each one is completely
   resolved before the next one.
5. All living poisoned units of the now active team: poison goes down by 1, and they lose 2
   health each, kind `poison`, all in **one wave** (6.2).

**End of the battle** is checked only once, at the very end of each move, act or end_turn, after
everything is resolved. If only one team has living units, it wins: log `team <t> wins`.
If nobody is left: log `draw`. After that no action is legal any more (undo still works).

## 4. Moving

`path` is the list of tiles to enter, one after another, without the start tile.
Legal if: the battle is not over, the unit exists, is alive, belongs to the active team, is not stunned,
has neither moved nor acted this turn; `1 <= path.size() <= move`; each tile is adjacent to the one before
(the first one to the unit's tile); and every tile of the path is free
right now (so it cannot lead back over the unit's own start tile).

For each tile of the path:

1. If the tile is no longer free, the move ends here (see "ending early").
2. The unit is on the tile. Its step count goes up by 1. Log `<id> moves to <x>,<y>`.
3. Overwatch: each enemy with overwatch that has the mover's **current** tile in reach
   loses its overwatch and shoots: a strike of kind `overwatch` (5.1), completely resolved
   before the next enemy is checked. If the mover dies, no further enemy is checked.
4. If the mover is dead, has less health than before step 2 (from whatever cause),
   or is not on that tile any more (it dodged), the move ends here.

**Ending early**: if the mover is alive and there are tiles of the path it did not enter,
log `<id> stops`. In any case the unit has used its move.

Only units moving by this action trigger overwatch. Units that are pushed or that dodge do not.

## 5. Acting

Legal if: the battle is not over, the unit exists, is alive, belongs to the active team, is not stunned, has
not acted this turn, has the skill in its `skills`, and the target fits:

| skill | legal target tile | 
|---|---|
| `strike` | has an enemy on it, in reach |
| `shove` | adjacent, has a living unit of either team on it |
| `blast` | floor, distance <= 3 (0 is allowed) |
| `bombard` | floor, distance <= 4 (0 is allowed) |
| `ward` | has an ally or the unit itself on it, distance <= 2 |
| `overwatch`, `brace` | target is ignored |

### 5.1 Strike

Three kinds: `strike` (the action), `overwatch` (4), `riposte` (step 7). All three follow
the same steps:

1. Log `<attacker> strikes <target>`, `<attacker> shoots <target>` or `<attacker> ripostes <target>`.
   The direction of the strike is the direction from attacker to target.
2. **Power** = `atk`
   - `+2` **flank**: an ally of the attacker is on the tile directly behind the target (target tile + direction)
   - `+ steps`, at most 3, if the attacker is a `charger` and the kind is `strike`
   - `+2` if the attacker has rage.
3. **Guard**: the first unit that is an ally of the target, a `guardian`, adjacent to the
   target and not stunned becomes the **victim**. Log `<guardian> guards <target>`. Otherwise the victim is the target.
   It is done once: a guardian is not guarded in turn. Power stays as computed in step 2.
4. **Dodge**: if the victim is a `dodger`, its dodge is ready, it is not stunned, and the
   tile `victim tile + direction of the strike` is free: its dodge is no longer ready, it is on that tile now,
   log `<victim> dodges to <x>,<y>`, and the strike is **over** (no steps 5 to 7).
5. Damage of this power against the victim (6.1, minimum 1). One wave (6.2) with this one loss, kind as above.
6. **Venom**: if the attacker is `venomous`, and the victim is alive and lost health
   through the loss of step 5 itself (not only through bond or burst): its poison becomes 2. Log
   `<victim> is poisoned`.
7. **Riposte**: if the victim has `riposte`, is alive, is not stunned, has not
   riposted during the current action, and the attacker is alive and in the victim's reach: the
   victim strikes the attacker, kind `riposte`, all steps from 1. This also happens when a
   ward cancelled the loss. Being a strike, a riposte can be guarded, dodged and answered
   by a riposte. "Current action" is the whole `move_unit` or `act` call.

### 5.2 Shove

Log `<unit> shoves <target>`. The target is pushed up to 2 tiles in the direction from unit to target. For each tile:

- next tile is not a floor tile: log `<target> crashes into wall` (also at the edge of the board).
  One wave with a loss of 2 for the target, kind `crash`.
- next tile has a living unit: log `<target> crashes into <other>`. One wave with two losses of
  2, first the target, then the other, kind `crash`.
- otherwise the target is on that tile, log `<target> is pushed to <x>,<y>`.

After a crash the push is over. When the wave is completely resolved (6.2, including
bursts), the units that lost health through their own crash loss and are alive are stunned,
first the target, then the other: log `<id> is stunned`. A unit that gets stunned loses its
overwatch and its bombard (5.4). A shove is not a strike: no guard, dodge or riposte.

### 5.3 Blast

Log `<unit> blasts <x>,<y>`. Everybody alive on the target tile or adjacent to it is hit, of both
teams, the caster too. Walls do not matter. Power = `atk`, `+2` with rage (no flank, no charge).
The unit on the target tile takes the full power, the adjacent ones half of it, **rounded down**. Damage by
6.1 with minimum 0. All amounts are computed first, then there is **one wave** with all losses in unit order, kind `blast`.

### 5.4 Bombard

Log `<unit> aims at <x>,<y>`. Nothing else happens now. At step 4 of the next start of a turn of
its team: log `<unit> bombards <x>,<y>` and the same as a blast there, kind `bombard`, with the
caster's power and everybody's position at that moment.

If the caster dies or is stunned before, the bombard is cancelled: log `<unit> bombard is cancelled`
directly after its `dies` or `is stunned` line.

### 5.5 Overwatch, brace, ward

Log `<unit> watches`, `<unit> braces`, `<unit> wards <target>` (a unit can ward itself: `A wards A`). The status is set.

## 6. Damage

### 6.1 Attack damage

For strikes (all kinds), blasts and bombards, with a given power and minimum:

1. Subtract the victim's `armor`, and 1 more if an ally of the victim with `banner` is at
   distance <= 2 of it. Several banners count once, a bearer does not get its own bonus.
2. At least the minimum (1 for strikes, 0 for blasts and bombards).
3. If the victim has brace: half of it, **rounded up**.

All other losses (`crash` 2, `burst` 3, `poison` 2, `bond`) are fixed: armor, banner and brace do not change them.

### 6.2 Waves

Losses in one wave happen at the same time. A wave is an ordered list of (unit, amount), with one kind.

1. **Losses**, in the order of the list. For each one:
   - If the unit already has 0 health, skip it (no log, no hit in the preview).
   - If it has a ward and the amount is > 0: the ward is used up, no health is lost. Log `<id> ward absorbs <kind>`.
   - Otherwise it loses the amount, but not more than its health. If that would leave it at 0
     and it is an `endure` unit which has not endured yet in this battle and has more than 1 health,
     it loses only `health - 1` and has now endured. Log `<id> loses <lost> (<kind>) <health now> left`,
     also if `<lost>` is 0, then, if it endured, `<id> endures`.
     `<lost>` is the health really lost.
2. **Bond**, after all losses of step 1, in the same order: for each loss of step 1 with `<lost>` >= 2
   whose unit has a bond: the bonded unit gets a loss of `<lost>` / 2, **rounded down**, kind
   `bond`, by the rules of step 1. This does not cause more bond losses.
3. **Deaths**: all units with 0 health die at the same time. Only when all of them are off the
   board, log `<id> dies` for each in unit order.
4. **Avengers**: for each unit that just died, in unit order, for each living `avenger` of the same
   team at distance <= 2 of it: rage becomes 2, log `<avenger> is enraged` (even if it already had rage).
5. **Bursts**: each `volatile` unit that just died, in unit order, logs `<id> bursts`. Then all of them burst at
   the same time, in one new wave: for each bursting unit, in unit order, each living unit adjacent to it, of
   both teams, in unit order, gets a loss of 3, kind `burst`. So a unit next to two bursts has two
   losses. That wave is resolved by the same five steps (and may cause further ones).

Whatever caused the wave goes on after all of this.

## 7. Traits

1. `guardian`: takes strikes aimed at adjacent allies (5.1 step 3).
2. `dodger`: dodges one strike, then not again until its team's next turn starts (5.1 step 4).
3. `riposte`: strikes back, once per action (5.1 step 7).
4. `charger`: more power for each step moved this turn, at most 3 (5.1 step 2).
5. `venomous`: its strikes poison (5.1 step 6).
6. `banner`: +1 armor for allies close by (6.1).
7. `endure`: survives one deadly loss with 1 health, once per battle (6.2 step 1).
8. `volatile`: bursts when it dies (6.2 step 5).
9. `avenger`: gets rage when an ally dies close by (6.2 step 4).

Bond is not a trait but the `bond` key (6.2 step 2).

## 8. API

An implementation is a script without `class_name`, `load(path).new()` gives a battle. `setup` is called once.

| method | returns |
|---|---|
| `setup(size: Vector2i, walls: Array, units: Array) -> void` | |
| `move_unit(id: String, path: Array) -> bool` | `false` if illegal; then nothing at all has changed |
| `act(id: String, skill: String, target: Vector2i) -> bool` | same. `target` is optional for `overwatch` and `brace` |
| `end_turn() -> bool` | `false` only if the battle is over |
| `undo() -> bool` | takes back the last legal `move_unit`, `act` or `end_turn` completely, including log, turn and winner. Can be repeated back to the setup. `false` if there is nothing to undo |
| `preview(id: String, skill: String, target: Vector2i) -> Dictionary` | see below |
| `preview_move(id: String, path: Array) -> Dictionary` | see below |
| `get_unit(id: String) -> Dictionary` | a copy, see below. `{}` for an unknown id |
| `unit_ids() -> Array` | all ids in unit order, also of dead units |
| `get_log() -> Array` | a copy of all log lines since the setup, oldest first. Empty after `setup` |
| `get_turn() -> int` | turn number |
| `get_team() -> int` | active team |
| `get_winner() -> int` | `-1` not over, `0` or `1` that team won, `2` draw |

**Previews** change nothing (also not what `undo` takes back) and return
`{"legal": bool, "hits": Array, "deaths": Array}`.

- `legal`: what the action would return. If `false`, both arrays are empty.
- `hits`: `[id, lost]` for each `loses` and each `ward absorbs` line that the
  action would log, in that order; `lost` is 0 for `ward absorbs`. This includes guards, ripostes, bond, bursts and so on.
- `deaths`: the id for each `dies` line, in that order.

**`get_unit`** has these keys: `id`, `team`, `pos`, `hp`, `atk`, `armor`, `move`, `reach`, `traits`, `skills`, `bond`,
`ward`, `brace`, `overwatch`, `stunned`, `poison`, `rage` as in the setup, plus

- `alive`: bool
- `moved`, `acted`: bool, has used its move / its action since its team's last start of turn
- `steps`: int, tiles entered by its own move since then (pushes and dodges do not count)
- `dodge_ready`, `endure_ready`: bool, `true` for units without the trait
- `bombard`: the target tile of a pending bombard, else `Vector2i(-1, -1)`

More keys are allowed. For dead units only `id`, `team`, `alive`, `hp` (0) and `pos` (where it died) are defined.

## 9. All log lines

`<x>,<y>` is without spaces, for example `A moves to 2,1`.

```
turn <n> team <t>
<id> moves to <x>,<y>
<id> stops
<id> strikes <id>
<id> shoots <id>
<id> ripostes <id>
<id> guards <id>
<id> dodges to <x>,<y>
<id> shoves <id>
<id> is pushed to <x>,<y>
<id> crashes into wall
<id> crashes into <id>
<id> blasts <x>,<y>
<id> aims at <x>,<y>
<id> bombards <x>,<y>
<id> bombard is cancelled
<id> watches
<id> braces
<id> wards <id>
<id> ward absorbs <kind>
<id> loses <n> (<kind>) <n> left
<id> endures
<id> dies
<id> bursts
<id> is enraged
<id> is poisoned
<id> is stunned
team <t> wins
draw
```

Kinds: `strike`, `overwatch`, `riposte`, `blast`, `bombard`, `crash`, `burst`, `poison`, `bond`.

## 10. Example

`A` (team 0, atk 5) at 1,1 strikes `B` (team 1, hp 6, `riposte`, bond to `C`) at 2,1. `G` (team 1, `guardian`,
armor 1, hp 3, `volatile`) is at 2,2, `C` at 6,6:

```
A strikes B
G guards B
G loses 3 (strike) 0 left
G dies
G bursts
B loses 3 (burst) 3 left
C loses 1 (bond) 9 left
```

B does not riposte: G was the victim of the strike.
