# Trade Names

A party game for iPhone and iPad about naming colors. You secretly get a real color with a real name, such as Prussian Blue, and give it a new trade name from two of your word tiles. The first word shows the color, and the second hints at the real name. Then everyone matches the new names to the colors and to the real names.

Three to eight players share one device, or two to five play far apart through Game Center. Bots can fill empty seats, and a new player's first game is a guided lesson. The names and colors come from Robert Ridgway's 1912 book of 1,117 named colors, which is in the public domain in the United States.

- [Rules](docs/RULES.md)
- [Status](STATUS.md)
- [Decisions](docs/DECISIONS.md)
- [The Slot for a Licensed Name Book](docs/LICENSED_BOOK.md)

## Layout

| Folder | What It Holds |
| --- | --- |
| `Sources/TradeNamesCore` | The rules, in whole numbers and seeded randomness only |
| `Sources/TradeNamesBots` | The bots, which see only what a player in their seat would see |
| `Sources/TradeNamesTable` | Passing one device round a table, games with people far away, the lesson, and saving |
| `Sources/trade-names-sim` | Plays many bot games and prints how they went |
| `App` | The SwiftUI app; XcodeGen makes the Xcode project |
| `Packages/ColorBook` | Named colors and color math, a copy of a package shared with other games; never edit it here |
| `Tools/content` | The hand-written word tiles and descriptions; `Tools/build-words.py` turns them into `words.json` |

## Building

- **Rules and bots, on Linux or a Mac:** `sh scripts/check.sh` runs every check that does not need Xcode.
- **App, on a Mac:** `bash scripts/test-app.sh iPhone` (or `iPad`) needs Xcode 26.5 or later and XcodeGen. It builds the app, plays it in a simulator, and saves a picture of each screen.
- **Bot games:** `swift run -c release trade-names-sim`.

## Web Pages

This game has no public web page yet. When it gets one, list its address here (one line for each site that has a page). Update every page on the list whenever a release or another change that visitors can see goes public. That includes its release notes.
