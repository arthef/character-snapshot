# Character Snapshot

A small addon for World of Warcraft Forever. It stores your character in a file, so that programs outside the game can read it: gear, bags,
talents, skills, quests, stats, and the last items you pointed at. It works for any program, needs no other addon, and sends nothing anywhere.

## Use

Copy the folder `CharacterSnapshot` into `World of Warcraft/_forever_/Interface/AddOns`, and type `/reload`.

- Press **Store character** on the screen. No reload is needed. Drag the button to move it.
- Or set a key under Key Bindings, AddOns, so the mouse can stay on an item.
- `/snapshot` does the same as the button, and `/snapshot button` hides or shows it.
- To compare something you don't own, such as a quest reward, point at it first. The last eight items are stored.

## For programs

A snapshot is one JSON text in UTF-8. It is in two places. Take the one with the highest `at`.

1. `_forever_/Logs/General.log`, at once. The text is cut into lines. Put the pieces together when all are there:

       12/27 13:42:13.336  [N][Lua] CHARACTERSNAPSHOT <at> <part>/<parts> <piece>

   Lines with `CHARACTERSNAPSHOT filler` can be skipped. The game keeps new lines in memory until there are about 100 KB, and the filler pushes them out.
   The game empties the log when it starts.
2. `_forever_/WTF/Account/<account>/SavedVariables/CharacterSnapshot.lua`, after a logout, a reload, or the end of the game. The last snapshot of each
   character is a text in `CharacterSnapshotDB.snapshots`.

| Field | What |
| --- | --- |
| `format` | 1. It grows when a program would have to change |
| `at` | Time of the snapshot, in seconds since 1970 |
| `game`, `language`, `inCombat` | Version of the game, language of all texts, and whether some values may be missing |
| `character` | Name, class, race, level, experience, money in copper, zone |
| `stats` | Numbers of the character with its gear and buffs. The game may hide them in combat |
| `gear` | Items by place: `head`, `finger1`, `main hand`, … |
| `bags` | Items with `count` and `bag` |
| `lookedAt` | The last items the player pointed at, the newest first |
| `talents`, `skills`, `quests` | Lists |
| `problems` | Only there when a part could not be read |

An item has `id`, `item` (the item string of the game), `name`, `quality`, `level`, `type`, and `subtype`. One that can be worn also has `slot`, `stats`, the lines of its
`tooltip`, and `lacks`, the lines in red: what this character lacks to use it. An empty list and an empty object are both written as `[]`.
