# Texts for CurseForge

**Name:** Character Snapshot

**Summary:** Stores your gear, bags, bank, talents, quests, and auction prices in a file that programs outside the game can read.

**Main category:** Data Export, if the form has it, and otherwise Miscellaneous. **License:** MIT. **Logo:** `logo.png`. **Source:** https://github.com/arthef/character-snapshot

**File:** `CharacterSnapshot-1.2.2.zip`, type Release, game version WoW Forever. **Changelog:** the part for 1.2.2 in `CHANGELOG.md`.

## Description

Character Snapshot writes what your character has and does into a file on your computer, as plain JSON. Spreadsheets, scripts, gear planners, and other tools can then read it while you play, without a logout.

**What it stores**

- Gear and bags, with stats, item levels, the text of the tooltips, and how many you have
- Your bank, as it was when you last opened it
- Talents, skills, and quests with their progress and rewards
- Stats, gold, and where you are
- Vendor prices, and prices you have seen in the auction house. Prices from Auctionator are used too, if you have it

**How it works**

- It stores your character by itself: shortly after you enter a new place, and at most once a minute when something changed. Never in combat.
- Or press the button **Store character**, set a key, or type `/snapshot`.
- `/snapshot auto` turns storing by itself off or on. `/snapshot button` hides or shows the button. Drag the button to move it.
- The work is spread over many frames, about 2 milliseconds in each, so that the game stays smooth.

**Good to know**

- The addon only reads. It never buys, sells, posts, or searches in the auction house, and never acts for you.
- Everything stays on your computer. The file holds the name of your character and what it owns, so look at it before you share it.
- By itself it shows nothing new in the game. It is useful together with a program that reads the file. The format, an example, and a small reader in Python are in the source repository.
- Each snapshot adds about 200 KB to the log, or up to 300 KB with a full bank, of the game, `Logs/General.log`. The game empties it at each start.
