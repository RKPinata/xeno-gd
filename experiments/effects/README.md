# A resolver for effects

Would a library for effects be worth more than xeno? One that runs what happens in a turn-based game in the right order, lets buffs and relics change or cancel it, and shows the right numbers beforehand.

**It works, but plain code is as good.** One small resolver ran two very different games without a change. But neither game got simpler, and both needed more code than in plain GDScript.

```sh
GODOT=/path/to/godot experiments/effects/run.sh   # takes about a minute
```

## What we built

- [`resolver.gd`](resolver.gd): a queue of events, with rules that change an event before it happens or react to it afterwards
- [A card fight](cards/SPEC.md) with 18 cards and a relic that interact in awkward ways, such as "the next card is played twice" and "when you get hurt, draw a card"
- [A tactics battle](tactics/SPEC.md) with 17 effects, such as shots that stop a move halfway, guards that take a hit for another unit, and damage that happens at the same time

Each game is there in plain GDScript and on the resolver, and both versions have to pass the same tests. To keep it fair:

- The rules and tests of the card fight were written before the resolver. One test was added later.
- The plain versions were written by AI agents that had not seen the resolver. One of them also made up the tactics game, its rules and its tests.
- The resolver did not change between the two games.

## Results

Lines are without blank lines and comments. The versions on the resolver have longer lines, so the characters say more.

| | Plain | On the resolver | The resolver itself |
| --- | --- | --- | --- |
| Card fight | 235 lines, 6,700 characters | 231 lines, 8,800 characters | 63 lines, 1,700 characters |
| With five more effects | 283 lines, 8,000 characters | 276 lines, 10,800 characters | 84 lines, 2,100 characters |
| Tactics | 437 lines, 13,500 characters | 358 lines, 15,800 characters | 63 lines, 1,700 characters |

All versions pass all tests. The card fights did the same in 28,163 random steps, and in 25,839 with the five effects. The tactics battles wrote the same log in 5,014 random actions.

## What we learned

- **The order comes for free.** "What an event causes happens right after it" is what a function call does. The plain card fight has no queue at all.
- **Plain code reads like the rules.** A strike in the tactics battle is one function from top to bottom. On the resolver, it is spread over events and rules, and you have to know in which order they were added.
- **We chose [five effects](cards/round2/SPEC.md) to hurt plain code,** and they did not. One stops in the middle to let the player choose a card, which took a few lines with `await`. The resolver had to change for it.
- **Rules written as lambdas leaked memory.** A lambda that uses the fight keeps it alive, so every rule had to be a method. Users of a library would run into this too.

## What to copy instead

**To preview an action, play it on a copy of the game and look at the result.** Doing it for real and then undoing it is as good. All versions do one of the two, and no preview was wrong in any random step. It also prevents the bug where a number on the screen is worked out in one place and the damage in another.

1. Keep everything that changes in plain data that can be copied.
2. Keep the rules free of nodes and animations. Write down what happened, and let the screen play it afterwards.
3. Use one function for the number of a hit, for the card, the enemy's plan and the hit itself.

With the same copies, undo is a few lines.

## What this does not show

- Both games are small. With hundreds of cards, the long functions of the plain versions may become a problem, and rules next to each other may win.
- Saving in the middle of an effect should be easier with a queue, because what is waiting is data. We did not try it.
- Nobody tried it with cards made by players or designers who do not write code.
- Both versions on the resolver were written by the one who wrote the resolver, and so were the five effects that were added to both card fights.
