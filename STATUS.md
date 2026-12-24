# Status

**Version 0.1.0: the first playable build.**

| Part | State |
| --- | --- |
| Rules, bots, and saved games | Done and tested on Linux |
| Words: 241 real names with descriptions, and 227 tiles | Done; no person has tested them yet |
| iPhone and iPad app: setup, hand-off, naming, matching, reveal, paint card, How to Play, and settings | Written; CI builds it and plays it in simulators |
| Slot for a licensed name book | Done and tested with a made-up book; closed in every build |

## Next

1. Play it with real people, then change the words that nobody can read.
2. An interactive tutorial for the first game.
3. Turn-by-turn play between devices through Game Center.
4. TestFlight builds, then App Store preparation.

## Known Limits

- Bots read clues with the same hand-written word tags that deal the tiles, so their scores do not show how people will do.
- The game asks players to compare colors by eye. Settings can describe each color in words, but the game is still harder for a color-blind player.
