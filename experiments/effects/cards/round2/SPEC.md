# Round 2: five effects that should hurt plain code

Everything in ../SPEC.md still holds.

- Relic `anvil`: the player's first hit in each of the player's turns has +3, before `double`. A hit that does nothing because someone is dead does not count
- Relic `vulture`: the player's hits on a target with `poison` have +2, before `double`
- Buff `parry`: after a hit of a card on a unit with `parry`, one stack is used up, log `parry <unit>`, and all further hits of that playing of the card on that unit do nothing. An echoed card is played a second time, so that is a new playing. It comes after thorns
- Buff `doom`: when nothing is waiting any more, every unit with at least as much `doom` as health dies, in order (the player last): log `doom <unit>`, its health becomes 0, then as any other death (rebirth, bomb). After what that causes, look again. Also at the end of `end_turn()`, not between its turns
- Card `gamble`: the player chooses a card in the hand, which is thrown away: log `discard <card>`. Then hit target with base 2 for each letter in the name of that card, then draw one card. With an empty hand, the base is 0 and nothing is thrown away. While the player has to choose, everything waits: `play` and `end_turn` do nothing

API: `is_choosing() -> bool`, `choose(card)`. The card has to be in the hand, otherwise nothing happens. `card_number("gamble", x)` is -1. `preview` of a gamble shows the health at the moment of the choice
