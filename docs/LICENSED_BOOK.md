# The Slot for a Licensed Name Book

The game can use another company's color names, such as Pantone's, beside the public-domain book. **It does not have permission to use any today, so the slot is closed and this repository holds no licensed name, number, or color value.** Trade Names is not affiliated with or endorsed by Pantone.

## What Opens It

All of these must be true, or the game offers only the public-domain book:

1. The Xcode project is made from `App/project-licensed.yml`. The ordinary `App/project.yml` cannot open the slot.
2. The build machine has a folder, `App/LicensedBook`, which Git ignores. It holds `grant.json`, `book.json`, and `words.json`.
3. The three files agree with one another, and the book follows the marking rules below.
4. The permission's last day, if it has one, has not passed.

## The Files

- **`grant.json`** records the written permission: `owner`, `agreement`, `bookID`, `mark`, `lastDay` (`YYYY-MM-DD`, or left out), and `allowsShortNames`.
- **`book.json`** is a name book in the ColorBook format, with `terms.status` set to `licensed`, `terms.namePrefix` set to the mark, and `terms.notice` set to the owner's notice.
- **`words.json`** has the same form as `Sources/TradeNamesCore/Resources/words.json`, with a description for each name in the licensed book.

## Marking Rules

These follow Pantone's published trademark guidelines of January 2010. **A signed agreement overrides them.**

- The mark stands before every color name, at the same size or larger. The game adds it through `displayName(of:)`.
- The registered sign goes with the first use on each screen. The owner's notice carries it, and every screen that shows a name shows the notice.
- The notice says who owns the mark.
- The mark is never hyphenated, made possessive, or used as an ordinary word.
- Unless `allowsShortNames` is true, names are shown whole. The game then lists full names instead of leaving the color word off, which makes matching easier.

## Before a Licensed Build Ships

1. Have the agreement checked for apps, games, screenshots, the shared paint card, and names shown without their color word.
2. Check the notice on every screen, and in the shared picture.
3. Build it from a private machine. Never add the folder to this repository or upload it as a build artifact.

`scripts/check-licensed-data.sh` runs in CI. It fails if the folder, a licensed book, or a licensed color number is tracked, or if the slot is switched on.
