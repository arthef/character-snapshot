-- Writes a snapshot as JSON to the log of the game, Logs/General.log, where other programs can read it at once.
-- The same text is a saved variable, which the game writes at the next logout or reload. The log is emptied at each start of the game.
--
-- One snapshot is several lines: CHARACTERSNAPSHOT <time> <part>/<parts> <text>
local _, ns = ...

local MARK = "CHARACTERSNAPSHOT"
local PART = 900
-- The game keeps lines in memory until there are many. Filler lines push a snapshot out to the disk.
local FILLER = MARK .. " filler " .. string.rep(".", 3900)
local FILLERS = 32
local AT_ONCE = 8

local ESCAPES = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function json(value)
  if ns.hidden(value) or value == nil then return "null" end
  local kind = type(value)
  if kind == "string" then
    return '"' .. value:gsub('[%c"\\]', function(c) return ESCAPES[c] or string.format("\\u%04x", c:byte()) end) .. '"'
  elseif kind == "number" then
    if value ~= value or value == math.huge or value == -math.huge then return "null" end
    return value % 1 == 0 and string.format("%.0f", value) or string.format("%.3f", value)
  elseif kind == "boolean" then
    return tostring(value)
  elseif kind ~= "table" then
    return "null"
  end
  local out = {}
  if #value > 0 or next(value) == nil then
    for i = 1, #value do out[i] = json(value[i]) end
    return "[" .. table.concat(out, ",") .. "]"
  end
  for key, one in pairs(value) do out[#out + 1] = json(tostring(key)) .. ":" .. json(one) end
  return "{" .. table.concat(out, ",") .. "}"
end
ns.json = json

-- Cuts the text without breaking a letter of several bytes.
local function parts(text)
  local all, from = {}, 1
  while from <= #text do
    local to = math.min(from + PART - 1, #text)
    while to < #text and to > from do
      local after = text:byte(to + 1)
      if after < 128 or after >= 192 then break end
      to = to - 1
    end
    all[#all + 1] = text:sub(from, to)
    from = to + 1
  end
  return all
end

local function fill(left)
  for _ = 1, math.min(left, AT_ONCE) do C_Log.LogMessage(FILLER) end
  if left > AT_ONCE then C_Timer.After(0, function() fill(left - AT_ONCE) end) end
end

-- Returns whether the log could be written.
function ns.store()
  local snapshot = ns.collect()
  local text = json(snapshot)
  local who = snapshot.character or {}
  CharacterSnapshotDB = CharacterSnapshotDB or {}
  CharacterSnapshotDB.snapshots = CharacterSnapshotDB.snapshots or {}
  CharacterSnapshotDB.snapshots[(who.name or "?") .. "-" .. (who.realm or "?")] = text
  if not (C_Log and C_Log.LogMessage) then return false end
  local all = parts(text)
  for i, part in ipairs(all) do C_Log.LogMessage(string.format("%s %d %d/%d %s", MARK, snapshot.at, i, #all, part)) end
  fill(FILLERS)
  return true
end
