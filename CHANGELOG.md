# Changelog

## 1.1.0

- Quests now have their rewards: the items to choose from, those you always get, money, and experience.
- Remembers what is in your bank, and in the bank shared by your characters, from the last time you opened it.
- Items have numbers for their type, subtype, set, and spell, and skills and races have codes, so that programs can work in every language.
- Lists the sets you wear, with the number of pieces and the bonuses.
- Stores by itself when something you wear gets badly damaged (below half, below a fifth, or broken) or is repaired after that.
- Fixed: the first snapshot after a login could say 0 for money, experience, and the level of quests. It now waits until the character is loaded.

Everything that was in the file before is still there.

## 1.0.0

First public version, for World of Warcraft Forever.

- Stores gear, bags, talents, skills, quests, stats, and the place of your character in a file that other programs can read.
- Does so by itself when something changes, at most once a minute and never in combat, or with a button, a key, or `/snapshot`.
- Remembers prices you see in the auction house, and takes those of Auctionator if you have it.
