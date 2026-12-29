-- The button on the screen, the key, the command /snapshot, and storing by itself.
local _, ns = ...

local LABEL = "Store character"
local TRIES = 6

BINDING_NAME_CHARACTERSNAPSHOT_STORE = LABEL

local button = CreateFrame("Button", "CharacterSnapshotButton", UIParent, "UIPanelButtonTemplate")
button:SetSize(130, 22)
button:SetPoint("TOP", 0, -30)
button:SetText(LABEL)
button:SetMovable(true)
button:SetClampedToScreen(true)
button:RegisterForDrag("LeftButton")

local busy = false

local function store(tries)
  button:SetText("Reading...")
  if tries > 0 and (not ns.loaded() or ns.load() > 0) then
    C_Timer.After(0.4, function() store(tries - 1) end)
    return
  end
  if ns.busy() then
    -- It is just being stored by itself.
    C_Timer.After(0.4, function() store(tries) end)
    return
  end
  ns.store(false, function()
    if not ns.canLog then print("Character Snapshot: This version of the game has no log for addons. The data reaches the disk at the next logout or /reload.") end
    button:SetText("Stored " .. date("%H:%M:%S"))
    busy = false
  end)
end

function CharacterSnapshot_Store()
  if busy then return end
  busy = true
  store(TRIES)
end

button:SetScript("OnClick", CharacterSnapshot_Store)
button:SetScript("OnDragStart", button.StartMoving)
button:SetScript("OnDragStop", function(self)
  self:StopMovingOrSizing()
  local point, _, corner, x, y = self:GetPoint()
  CharacterSnapshotDB.button = { point = point, corner = corner, x = x, y = y, hidden = CharacterSnapshotDB.button and CharacterSnapshotDB.button.hidden }
end)
button:SetScript("OnEnter", function(self)
  GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
  GameTooltip:SetText(LABEL)
  GameTooltip:AddLine("Stores gear, bags, bank, talents, quests, and your place for other programs. It also happens by itself when they change.", 1, 1, 1, true)
  GameTooltip:AddLine("Drag to move. /snapshot button hides or shows it. /snapshot auto turns storing by itself off or on.", 0.7, 0.7, 0.7, true)
  GameTooltip:Show()
end)
button:SetScript("OnLeave", function() GameTooltip:Hide() end)

button:RegisterEvent("PLAYER_LOGIN")
button:SetScript("OnEvent", function(self)
  CharacterSnapshotDB = CharacterSnapshotDB or {}
  local saved = CharacterSnapshotDB.button
  if saved and saved.point then
    self:ClearAllPoints()
    self:SetPoint(saved.point, UIParent, saved.corner, saved.x, saved.y)
  end
  self:SetShown(not (saved and saved.hidden))
end)

SLASH_CHARACTERSNAPSHOT1 = "/snapshot"
SlashCmdList.CHARACTERSNAPSHOT = function(words)
  if words:lower():match("auto") then
    CharacterSnapshotDB.manual = not CharacterSnapshotDB.manual
    print("Character Snapshot: Storing by itself is " .. (CharacterSnapshotDB.manual and "off." or "on."))
    return
  end
  if words:lower():match("button") then
    CharacterSnapshotDB.button = CharacterSnapshotDB.button or {}
    CharacterSnapshotDB.button.hidden = button:IsShown()
    button:SetShown(not button:IsShown())
  else
    CharacterSnapshot_Store()
  end
end

-- Storing by itself when something changed: soon after a new place, and otherwise at most once a minute. Never in combat.
local GAP = 60
local SOON = 5
-- What does not change the signature, such as the progress of a quest, is stored after this.
local LONG = 300
-- After the player points at something new, or a quest giver offers something: a short pause, and more time between two of them.
local PAUSE = 3
local NEWS_GAP = 15

-- After a login it waits for the character to be loaded, but not longer than this: a new character really has nothing.
local WAIT = 30

local last, stored, due = -LONG, nil, nil
-- When the last loading screen ended. Before the first one there is no character.
local entered

-- What storing by itself did since the last login or reload. It is saved too, so that a failure can be found outside the game.
local watch = { checks = 0, stored = 0 }

local function failed(what, problem)
  problem = what .. ": " .. (ns.hidden(problem) and "hidden" or tostring(problem))
  if watch.problem ~= problem then print("Character Snapshot: " .. problem) end
  watch.problem = problem
end

local check

-- Looks again in so many seconds, unless that is planned already.
local function plan(seconds)
  local at = GetTime() + seconds
  if due and due <= at then return end
  due = at
  C_Timer.After(seconds, function()
    if due == at then
      due = nil
      check()
    end
  end)
end

check = function()
  CharacterSnapshotDB = CharacterSnapshotDB or {}
  CharacterSnapshotDB.watch = watch
  watch.checks = watch.checks + 1
  if CharacterSnapshotDB.manual then return end
  -- The end of the fight brings it back.
  if InCombatLockdown() then return end
  -- Events also come during a loading screen. The end of it brings it back.
  if not entered then return end
  local since = GetTime() - entered
  if since < SOON - 0.5 then return plan(SOON - since) end
  if since < WAIT then
    local fine, loaded = pcall(ns.loaded)
    if fine and not loaded then return plan(2) end
  end
  if ns.busy() then return plan(SOON) end
  local ok, now = pcall(ns.signature)
  if not ok then
    -- Without it, nobody knows whether something changed, so it is stored now and then.
    failed("signature", now)
    now = nil
  end
  if now == stored and GetTime() - last < LONG then return end
  local missing
  ok, missing = pcall(ns.load)
  if not ok then failed("load", missing) end
  last, stored = GetTime(), now
  -- Items and rewards that were just asked for need a moment.
  local function store(tries)
    if InCombatLockdown() then
      -- The end of the fight brings it back.
      stored = nil
      return
    end
    local fine, wrong = pcall(ns.load)
    if fine and wrong > 0 and tries > 0 then return C_Timer.After(1, function() store(tries - 1) end) end
    fine, wrong = pcall(ns.store, true, function() watch.stored = watch.stored + 1 end)
    if not fine then failed("store", wrong) end
  end
  C_Timer.After(1, function() store(2) end)
end

function ns.soon() plan(math.max(PAUSE, NEWS_GAP - (GetTime() - last))) end

-- The last snapshot, at a logout, the end of the game, or a reload. When the game says that it ends, it has already forgotten the character. So the
-- character is read when the player asks for the end, and that is kept until the game writes the saved variables.
local farewell
-- The game waits up to 20 seconds before a logout. What is much older was meant for a logout that did not happen.
local OLD = 60

-- Reads the character, or says why not.
local function readLast()
  if CharacterSnapshotDB.manual then return nil, "off" end
  if InCombatLockdown() then return nil, "combat" end
  if not ns.loaded() then return nil, "not loaded" end
  local worn = 0
  for index = 1, 19 do
    if GetInventoryItemLink("player", index) then worn = worn + 1 end
  end
  if worn == 0 then return nil, "no gear" end
  if (C_Container.GetContainerNumSlots(0) or 0) == 0 then return nil, "no bags" end
  local name, text, at = ns.readNow()
  if not text or name:sub(1, 1) == "?" then return nil, "no name" end
  return { name = name, text = text, at = at }, "read"
end

local function tryLast()
  local ok, one, why = pcall(readLast)
  if ok then return one, why end
  return nil, ns.hidden(one) and "hidden" or tostring(one)
end

local function endAsked()
  -- One logout says so more than once.
  if farewell and GetTime() - farewell.time < 1 then return end
  CharacterSnapshotDB = CharacterSnapshotDB or {}
  local one, why = tryLast()
  farewell = { one = one, why = why, time = GetTime() }
end

-- This only listens: the game's own function runs first, and nothing about it changes.
for _, name in ipairs({ "Logout", "Quit", "ForceLogout", "ForceQuit", "ReloadUI" }) do
  if type(_G[name]) == "function" then pcall(hooksecurefunc, name, endAsked) end
end
if C_UI and C_UI.Reload then pcall(hooksecurefunc, C_UI, "Reload", endAsked) end

local function theEnd()
  CharacterSnapshotDB = CharacterSnapshotDB or {}
  local db = CharacterSnapshotDB
  local first = farewell or { why = "not asked" }
  if first.time and GetTime() - first.time > OLD then first = { why = "too old" } end
  local late, why = tryLast()
  local best = first.one or late
  if best and ns.storedAt and ns.storedAt > best.at then best, why = nil, "newer one stored" end
  -- To find mistakes: what happened at the last end.
  db.ending = { at = GetServerTime(), asked = first.why, logout = why }
  if best then
    db.snapshots = db.snapshots or {}
    db.snapshots[best.name] = best.text
  end
end

local ENDING = {
  PLAYER_CAMPING = endAsked,
  PLAYER_QUITING = endAsked,
  LOGOUT_CANCEL = function() farewell = nil end,
  PLAYER_LOGOUT = theEnd,
  PLAYER_ENTERING_WORLD = function(isLogin)
    farewell = nil
    CharacterSnapshotDB = CharacterSnapshotDB or {}
    if isLogin then CharacterSnapshotDB.loginAt = GetServerTime() end
  end,
}
local ending = CreateFrame("Frame")
for event in pairs(ENDING) do pcall(ending.RegisterEvent, ending, event) end
ending:SetScript("OnEvent", function(_, event, ...) ENDING[event](...) end)

local PLACES = { PLAYER_ENTERING_WORLD = true, ZONE_CHANGED_NEW_AREA = true }
local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP", "QUEST_LOG_UPDATE",
  "TRAIT_CONFIG_UPDATED", "PLAYER_REGEN_ENABLED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "UPDATE_INVENTORY_DURABILITY" }) do
  pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_ENTERING_WORLD" then entered = GetTime() end
  plan(PLACES[event] and SOON or math.max(SOON, GAP - (GetTime() - last)))
end)
