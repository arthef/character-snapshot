# Character Snapshot

A small addon for World of Warcraft Forever. It stores your character in a file, so that programs outside the game can read it: gear, bags, bank,
talents, skills, quests, stats, and where you are. It works for any program, needs no other addon, and sends nothing anywhere.
It also remembers prices you see in the auction house. It only listens there: it never searches, buys, or sells.

## Install

1. Download this repository, or a zip file from its releases.
2. Copy the folder `CharacterSnapshot` into `World of Warcraft/_forever_/Interface/AddOns`.
3. Start the game, or type `/reload` if it is running.

It is made for and tested with WoW Forever 1.60.1 (interface 16001).

## Use

- It stores your character by itself: a few seconds after you enter a new place, and at most once a minute when your gear, bags, talents, or quests change (arrows and bullets don't count), you open the bank, or something you wear falls below 50% or 20%
  durability, breaks, or is repaired after that. Never in
  combat. `/snapshot auto` turns this off or on.
- Also about 3 seconds after a quest giver shows a quest or you point at an item you do not have, at most every 15 seconds, and once more at a logout or reload.
- Or press **Store character** on the screen. No reload is needed. Drag the button to move it.
- A key can be set under Key Bindings, AddOns.
- `/snapshot` does the same as the button, and `/snapshot button` hides or shows it.
- The bank can only be read while it is open. The addon remembers it from your last visit.
- The last eight items you pointed at are stored too, such as a quest reward or an item of a vendor.

The work is split into steps of about 2 milliseconds in each frame, so that the game does not stutter. One snapshot adds about 200 KB
to the log, and up to about 300 KB with a full bank, so an hour of play adds 18 MB at most, or more while you point at many new items. The game empties the log when it starts.

## Privacy

Everything stays on your computer. An addon can't use the internet, and this one only writes to two files of the game. They hold the name of your character and what it owns, so look
at them before you give them to somebody. Other programs on your computer can read them, which is what this addon is for.

## Programs that can read the file

| Name | Description |
| --- | --- |
| [Sorami](https://diligiteiustitiam.world/sorami) | Reads the saved file and gives spoken tips about gear and zones. Made by the author of this addon. |

_Any program can use the file. To add yours, [open an issue](https://github.com/arthef/character-snapshot/issues)._

## For programs

[`examples/read_snapshot.py`](examples/read_snapshot.py) prints the newest snapshot, and [`examples/snapshot.json`](examples/snapshot.json) shows what one looks like.

A snapshot is one JSON text in UTF-8. It is in two places. Take the one with the highest `at`.

1. `_forever_/Logs/General.log`, at once. The text is cut into lines. Put the pieces together when all are there:

       12/27 13:42:13.336  [N][Lua] CHARACTERSNAPSHOT <at> <part>/<parts> <piece>

   Lines with `CHARACTERSNAPSHOT filler` can be skipped. The game keeps new lines in memory until there are 150 KB, and the filler pushes them out.
   The game empties the log when it starts.
2. `_forever_/WTF/Account/<account>/SavedVariables/CharacterSnapshot.lua`, after a logout, a reload, or the end of the game. The last snapshot of each
   character is a text in `CharacterSnapshotDB.snapshots`.

| Field | What |
| --- | --- |
| `format` | 1. It grows when a program would have to change |
| `at` | Time of the snapshot, in seconds since 1970 |
| `game`, `language`, `inCombat` | Version of the game, language of all texts, and whether some values may be missing |
| `character` | Name, class, race (`classId` and `raceId` are the same in every language), level, experience, money in copper |
| `place` | Zone, part of the zone, map, and position in percent. In a dungeon or raid also `instance`, and `kind` is `party` or `raid` |
| `stats` | Numbers of the character with its gear and buffs. The game may hide them in combat |
| `gear` | Items by place: `head`, `finger1`, `main hand`, … |
| `bags` | Items with `count`, `bag`, `bound`, and `prices` in copper for one piece: `vendor`, and `auction` with the time `at` when it was seen, and sometimes how many were `forSale`. A price from the addon Auctionator is taken when it is newer. Then `from` is `Auctionator`, and its time is only right to the day |
| `bagSpace` | `free` and `total` places in the bags, without quivers and other special bags, and `ammo`, the number of arrows and bullets |
| `offeredQuest` | Only there while the window of a quest giver was open: `id`, `name`, `rewards` like in `quests`, and `handIn`, which is true when the player gets the rewards now |
| `bank`, `accountBank` | Only there after the player opened the bank. `at` is when it was last read, and `items` are like those in `bags`. `accountBank` is shared by the characters of an account, so another one may have changed it since |
| `sets` | The sets the player wears, each with `id`, `name`, `worn` pieces, `size`, and `bonuses` with `text` and `active`. `pieces` says how many a bonus needs, but the game tells that only for bonuses that are not active |
| `lookedAt` | The last items the player pointed at, the newest first. `asked` is what an open vendor wants for it: `price` in copper for `count` pieces, and `otherCost` if money is not enough |
| `talents`, `skills` | Lists. The `spell` of a talent and the `id` of a skill are the same in every language |
| `quests` | A list. `rewards` has `choices`, items of which the player takes one, `items`, which come all, `money` in copper, and `xp`. The items are like those in `bags`. Without `rewards` the game had not loaded them yet. Each of the `goals` has `have` and `need`. `place` has `mapId`, `x`, and `y` in percent: the goal, or where to hand it in when it is done, if the game shows it. `tag` is the number the game has for the kind, such as group or dungeon, and `suggestedGroup` the number of players |
| `loginAt`, `atLogout` | When the player logged in, and whether this is the last snapshot before a logout or reload. That one is only in the saved variables |
| `automatic`, `lastWork` | Whether it was stored without the button, and how many milliseconds the last one took: the longest frame and all together |
| `problems` | Only there when a part could not be read |
| `watch` | What storing by itself did since the last login or reload, to find mistakes |

An item has `id`, `key` (the `id` and the number of a random part such as "of the Bear", which do not change with the level), `item` (the item string of the game), `name`, `quality`, `level`, `type`, and `subtype`. The numbers `typeId` and `subtypeId` say the same in every
language. `setId`, `setName`, and `spell`, the number of the spell it casts when used, are there if it has them. One that can be worn also has `slot`, `stats`, the lines of its
`tooltip`, and `lacks`, the lines in red: what this character lacks to use it. An empty list and an empty object are both written as `[]`.

## License

MIT, see [LICENSE](LICENSE). World of Warcraft belongs to Blizzard Entertainment, which has nothing to do with this addon.
