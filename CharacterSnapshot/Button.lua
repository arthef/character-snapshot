-- The button on the screen, the key, and the command /snapshot.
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
  if tries > 0 and ns.load() > 0 then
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
  GameTooltip:AddLine("Stores gear, bags, talents, quests, and your place for other programs. It also happens by itself when they change.", 1, 1, 1, true)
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
