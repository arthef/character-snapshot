-- Writes a snapshot as JSON to the log of the game, Logs/General.log, where other programs can read it at once.
-- The same text is a saved variable, which the game writes at the next logout or reload. The log is emptied at each start of the game.
--
-- The character is read and written in small steps over several frames, so that the game does not stutter.
-- One snapshot is several lines: CHARACTERSNAPSHOT <time> <part>/<parts> <text>
local _, ns = ...

local MARK = "CHARACTERSNAPSHOT"
local PART = 900
-- The game keeps lines in memory until there are 150 KB. So after a snapshot as many bytes of filler lines push it out to the disk.
local FILLER = MARK .. " filler " .. string.rep(".", 3900)
local FILLERS = 40
-- Milliseconds of work in one frame.
local BUDGET = 1.5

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

local steps, longest, total, running = {}, 0, 0, nil

-- Does a few steps in each frame.
local worker = CreateFrame("Frame")
worker:Hide()
worker:SetScript("OnUpdate", function(self)
  local began = debugprofilestop()
  local took
  repeat
    local step = table.remove(steps, 1)
    if step then
      local ok, problem = pcall(step)
      if not ok then print("Character Snapshot: " .. tostring(problem)) end
    end
    took = debugprofilestop() - began
  until #steps == 0 or took > BUDGET
  longest, total = math.max(longest, took), total + took
  if #steps == 0 then
    self:Hide()
    local finished = running
    running = nil
    CharacterSnapshotDB.work = { longest = longest, total = total }
    if finished then finished() end
  end
end)

function ns.busy() return running ~= nil end

-- Stores the character within a second or so, and then calls `finished`.
function ns.store(automatic, finished)
  if running then return end
  running, longest, total = finished or function() end, 0, 0
  local add = function(step) steps[#steps + 1] = step end
  local ok, problem = pcall(ns.collect, add, function(name, at, text)
    CharacterSnapshotDB.snapshots = CharacterSnapshotDB.snapshots or {}
    CharacterSnapshotDB.snapshots[name] = text
    if not (C_Log and C_Log.LogMessage) then return end
    local all = parts(text)
    for i, part in ipairs(all) do
      add(function() C_Log.LogMessage(string.format("%s %d %d/%d %s", MARK, at, i, #all, part)) end)
    end
    for _ = 1, FILLERS do add(function() C_Log.LogMessage(FILLER) end) end
  end, { automatic = automatic, lastWork = CharacterSnapshotDB.work, loginAt = CharacterSnapshotDB.loginAt, watch = CharacterSnapshotDB.watch })
  if not ok then
    -- Or nothing would ever be stored again.
    steps, running = {}, nil
    error(problem, 0)
  end
  worker:Show()
end

-- Stores the character at once, only as a saved variable, because the game is about to write those and then ends or reloads.
function ns.storeNow()
  steps, running = {}, nil
  local work = {}
  ns.collect(function(step) work[#work + 1] = step end, function(name, _, text)
    -- While the game shuts down it may have forgotten the character already. Then the last snapshot is the better one.
    if name:sub(1, 1) == "?" then return end
    CharacterSnapshotDB.snapshots = CharacterSnapshotDB.snapshots or {}
    CharacterSnapshotDB.snapshots[name] = text
  end, { automatic = true, atLogout = true, loginAt = CharacterSnapshotDB.loginAt, watch = CharacterSnapshotDB.watch })
  for _, step in ipairs(work) do pcall(step) end
end

ns.canLog = C_Log ~= nil and C_Log.LogMessage ~= nil
