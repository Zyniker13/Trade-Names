# Decisions

## 1. In Teams, a Team Reads Its Own Namer

In the first design, both teams read each other's names, and each half read right gave a point to both sides. Two sides then always tie: 200 of 200 simulated games did. Now each team reads its own namer's names, and only that team scores.

## 2. No Typed Words Between Players

Trade names are built from tiles. Free text between devices would bring duties to filter, report, and block it, and tiles also give every player a fair start.

## 3. One Neutral Gray Board, with No Dark Mode

A color looks different against different surroundings. Every player sees the same colorless board, and the only hues on the screen are the ones in play.

## 4. Colors Measured from the Printed Book

Each color is the median of its paint chip in a scan of the 1912 plates. They show one aged copy, not the paint as it left the press.

## 5. Color Is Part of the Rules

Interfaces normally never rely on color alone. This game is about telling colors apart, so it cannot follow that fully. Every place on the shelf has a letter, VoiceOver describes each color in words, and a setting shows those words to everyone.

## 6. A Licensed Book Lives Outside the Repository

See [The Slot for a Licensed Name Book](LICENSED_BOOK.md).

## 7. A Far Game Travels as Its Seed and Its Turns

Devices send each other the seed of the deal and everything done since, and each device plays it again by the rules. A turn that breaks the rules is refused, and nothing needs a server. The seed also means that someone who takes the app apart could work out every secret. That is acceptable for a game among friends with no prizes and no leaderboard.

## 8. One Turn at a Time

Game Center gives the turn to one player at a time, so far players name and match one after another, although at one table all of them could think at once. The order in the rules keeps the number of hand-overs low.

## 9. Bots Play for Anyone Who Is Gone

A game for three or more would otherwise end when one person leaves or forgets it. The device that receives the turn plays the empty seat, so the game never waits for a device that nobody uses.

## 10. The Lesson Is Required Once

The game has an unusual pair of jobs for its two words, and reading about them teaches less than doing them. The lesson uses fixed rivals, so that every sentence in it is true, and tests check each of them.

## 11. The Age Check Changes Nothing in the Game

Some places require apps to ask Apple about a player's age range. The app asks at launch through the [bits-age-check](https://github.com/BITS-Freeware/bits-age-check) package, before the lesson and before Game Center. It never keeps or sends the age range, and the whole game stays open whatever the answer is.
