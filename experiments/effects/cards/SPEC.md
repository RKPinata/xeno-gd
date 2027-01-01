# Card fight: the rules

Logic only. One player, one or more enemies. Health is a whole number, and never below 0.

## Order

**What an event causes happens right after it, before anything that was already waiting.** If one event causes several things, they happen in the order in which this spec lists them.
When the player dies, the fight is over and nothing else happens, not even what was waiting. Enemies that die are skipped from then on. When the last enemy dies, what was already waiting still happens, including the rest of `end_turn()`.

## A hit

`hit(attacker, target, base)`:

1. number = base + the attacker's `muscle`
2. times 2 if the attacker has `double`. One stack of `double` is used up by this hit
3. times 0.75, rounded down, if the attacker has `weak`
4. times 1.5, rounded down, if the target has `exposed`
5. at most 1 if the target has `ghostly`. Never below 0
6. log `hit <target> <number>`, also if it is 0
7. the target's block takes as much as it can. The rest, if it is more than 0, is a **loss** of the target
8. if the target has `thorns` and still lives: the attacker has a loss of 3 for each stack. Also if block took all of it

Nothing happens, and nothing is logged or used up, if the attacker or the target is dead when the hit's turn comes.

## A loss

`loss(unit, amount)`. Block does not help against it. 0 or less is nothing.

1. If the unit has `buffer`: one stack is used up, log `buffer <unit>`, and nothing else happens
2. health goes down, not below 0. Log `lose <unit> <what it really lost>`
3. At 0 health: with `rebirth`, one stack is used up, its health becomes 10, and log `rebirth <unit>`. Otherwise it dies: log `die <unit>`
4. If it still lives (also after a rebirth) and has `rage`: it draws one card for each stack. Log `draw <card>` for each. With an empty draw pile, nothing is drawn or logged
5. If it was an enemy that died and the player has the relic `bomb`: every other living enemy has a loss of 3, in order. This can go on and on

## Buffs

Stacks add up. `buff(unit, name, stacks)` logs `buff <unit> <name> <stacks>`, where stacks is what was added.
`exposed`, `weak` and `poison` are bad. If a unit has `ward` and would get a bad one, one stack of `ward` is used up instead, and log `ward <unit> <name>`.

## Cards

`play(card, target)` logs `play <card>` and then does the following. "Target" is the enemy that was named.

| Card | What it does |
| --- | --- |
| `strike` | hit target 6 |
| `twin` | hit target 5, then hit target 5 |
| `cleave` | hit every enemy 8, in order |
| `bash` | hit target 8, then target gets 2 `exposed` |
| `slam` | hit target with base = the player's block at that moment |
| `leech` | hit target 4, then the player heals by what the target lost in that hit itself (the loss of step 7, after buffer, not what the hit caused further). Log `heal player <amount>`, if more than 0. Not above its maximum: the log has the real amount, and nothing if that is 0 |
| `trip` | target gets 2 `weak` |
| `toxin` | target gets 3 `poison` |
| `defend` | player gets 5 block. Log `block player 5` |
| `flex` | player gets 2 `muscle` |
| `windup` | player gets 1 `double` |
| `spikes` | player gets 1 `thorns` |
| `rage` | player gets 1 `rage` |
| `warding` | player gets 1 `ward` |
| `cushion` | player gets 1 `buffer` |
| `phoenix` | player gets 1 `rebirth` |
| `mist` | player gets 1 `ghostly` |
| `echo` | player gets 1 `echo`. The next card after it (also another `echo`) uses up one stack and is played twice: the second time begins when everything from the first is done. It logs `play <card>` both times |

Each part of a card, such as the second hit of `twin`, is an event that waits for its turn. Buffs are not given to a dead unit, and a dead target does not make a card stop: its other parts still happen.

## Turns

`end_turn()`:

1. The player's turn ends: `exposed` and `weak` of the player lose one stack
2. Each living enemy, in order: log `turn <enemy>`, **the turn starts**, if it still lives it hits the player `times` times with base `attack`, its turn ends: its `exposed` and `weak` lose one stack
3. Log `turn player`, and the player's turn starts

When a turn starts: the unit's block becomes 0, `ghostly` loses one stack, and then, with `poison`, it has a loss of as much as the stacks, and after everything that causes, `poison` loses one stack.

## API

A `RefCounted` without `class_name`:

- `setup(data: Dictionary)`. `data` has `hp` (player, also its maximum), `enemies`: an array of `{name, hp, attack, times}`, and, if wanted, `draw`: names of cards, the first is on top, `relics`: an array of names, `buffs`: `{unit: {buff: stacks}}`, `block`: `{unit: amount}`. Logs nothing
- `play(card: String, target := "")`, `end_turn()`. Nothing happens once the fight is over or for a target that is dead at the moment of playing
- `hp(unit) -> int`, `block(unit) -> int`, `stacks(unit, buff) -> int`. The player is called `player`
- `hand() -> Array`: the cards drawn so far. Cards that are played do not have to be in it, and do not leave it
- `is_over() -> bool`: the player or all enemies are dead
- What a dead unit's block and buffs are does not matter
- `events() -> Array`: the log, as strings
- `card_number(card, target) -> int`: the number on a card that hits: what step 5 gives for its **first** hit on that target right now. -1 for cards that do not hit. For `cleave`, the named target counts
- `intent(enemy) -> int`: the same for the first hit of that enemy on the player, if it attacked right now
- `preview(card, target) -> Dictionary`: health of every unit after the card would have been played, `{name: hp}`, with everything that it causes

`card_number`, `intent` and `preview` change nothing, and log nothing.
