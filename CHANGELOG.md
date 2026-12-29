# Changelog

## 1.2.3

- Fixed: the snapshot at a logout or reload was missing.

## 1.2.2

- An item you pointed at is left out until the game has loaded it, so that no program takes it for one your character can use.

## 1.2.1

- Fixed: an item you pointed at could be stored with "Retrieving item information" as its tooltip, and as if your character could not use it.

## 1.2.0

- Stores soon after a quest giver shows a quest, and after you point at an item you do not have.
- Stores once more at a logout or reload, and tells when you logged in.
- Quests now say how far each goal is in numbers, where they are on the map, how many players they suggest, and what kind they are.
- New: the quest a quest giver offers, the price a vendor asks, free places in the bags, and the number of arrows or bullets.
- Items have a key that stays the same when your level changes.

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
