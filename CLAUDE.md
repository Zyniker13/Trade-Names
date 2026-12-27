# Working in This Repository

- Read `README.md`, `STATUS.md`, `docs/RULES.md`, and `docs/DECISIONS.md` first.
- Change this repository by pull request, never by a push to `main`.
- The rules use whole numbers and `SeededRNG` only: no clock, no floating point, and no other randomness. The same seed must give the same game everywhere.
- Screens and bots read the game only through `SeatView`, so neither can show a secret.
- A change to the deal, the word tiles, the bots' names, or the rules must raise `FarParcel.version`: far games are dealt again from their seed on every device. It also changes what the lesson says, so read every card in `Lesson.swift` again.
- Every change in behavior comes with a test. Never skip a test to get a green run.
- Edit words in `Tools/content`, then run `python3 Tools/build-words.py`. Descriptions never name a color.
- Never edit `Packages/ColorBook` here. It is a copy of a shared package.
- Never add a licensed name, number, or color value. See `docs/LICENSED_BOOK.md`.
- Never commit secrets, signing files, email addresses, or the names of people or machines.
- Write in American English, with a comma before the final "and" or "or" of a list.
