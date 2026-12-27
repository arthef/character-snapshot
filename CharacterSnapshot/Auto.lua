-- Stores the character by itself when something changed: soon after a new place, and otherwise at most once a minute. Never in combat.
local _, ns = ...

local GAP = 60
local SOON = 5
-- What does not change the signature, such as the progress of a quest, is stored after this.
local LONG = 300

local last, stored, due = -GAP, nil, nil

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
  if CharacterSnapshotDB.manual then return end
  -- The end of the fight brings it back.
  if InCombatLockdown() then return end
  if ns.busy() then return plan(SOON) end
  local ok, now = pcall(ns.signature)
  if not ok or (now == stored and GetTime() - last < LONG) then return end
  ns.load()
  last, stored = GetTime(), now
  -- Items that were just asked for need a moment.
  C_Timer.After(1, function() ns.store(true) end)
end

local PLACES = { PLAYER_ENTERING_WORLD = true, ZONE_CHANGED_NEW_AREA = true }
local events = CreateFrame("Frame")
for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP", "QUEST_LOG_UPDATE",
  "TRAIT_CONFIG_UPDATED", "PLAYER_REGEN_ENABLED" }) do
  pcall(events.RegisterEvent, events, event)
end
events:SetScript("OnEvent", function(_, event)
  plan(PLACES[event] and SOON or math.max(SOON, GAP - (GetTime() - last)))
end)
