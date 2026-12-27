-- Reads the character. Every part is read on its own, so that one that fails does not take the others with it.
local _, ns = ...

local SLOTS = {
  [0] = "ammo", "head", "neck", "shoulder", "shirt", "chest", "waist", "legs", "feet", "wrist", "hands",
  "finger1", "finger2", "trinket1", "trinket2", "back", "main hand", "off hand", "ranged", "tabard",
}
local MOST_LOOKED = 8

-- In combat the game hides some values from addons. Such a value may be passed on, but not compared or joined.
local function hidden(value)
  return issecretvalue ~= nil and issecretvalue(value)
end
ns.hidden = hidden

local function results(ok, ...)
  if not ok then return nil end
  for i = 1, select("#", ...) do
    if hidden((select(i, ...))) then return nil end
  end
  return ...
end

-- Calls a function that may be missing in this version of the game. Nothing comes back when a result is hidden.
local function call(fn, ...)
  if type(fn) ~= "function" then return nil end
  return results(pcall(fn, ...))
end

-- Text without colors, pictures, and links.
local function plain(text)
  if hidden(text) or type(text) ~= "string" then return nil end
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", "")
  text = text:gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|n", " "):gsub("[\r\n]+", " ")
  text = text:gsub("^%s+", ""):gsub("%s+$", "")
  return text ~= "" and text or nil
end

local function isRed(color)
  if hidden(color) or type(color) ~= "table" then return false end
  local r, g, b = color.r, color.g, color.b
  if hidden(r) or hidden(g) or hidden(b) or not (r and g and b) then return false end
  return r > 0.9 and g < 0.2 and b < 0.2
end

-- The lines of a tooltip, and those in red: what this character lacks to use the item.
local function readTooltip(data)
  if type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
  local lines, lacks = {}, {}
  for _, line in ipairs(data.lines) do
    local left, right = plain(line.leftText), plain(line.rightText)
    if left or right then
      lines[#lines + 1] = left and right and (left .. "  " .. right) or left or right
    end
    if left and isRed(line.leftColor) then lacks[#lacks + 1] = left end
    if right and isRed(line.rightColor) then lacks[#lacks + 1] = right end
  end
  return lines, #lacks > 0 and lacks or nil
end

-- `data` is what the game shows in the tooltip of the item.
local function readItem(link, data)
  if hidden(link) or type(link) ~= "string" then return nil end
  local id, kind, subkind, slot = call(C_Item.GetItemInfoInstant, link)
  if not id then return nil end
  local name, _, quality, _, needs = call(C_Item.GetItemInfo, link)
  local item = {
    id = id,
    item = link:match("|H(item:[^|]*)|h") or link:match("^item:.*"),
    name = name or link:match("%[(.-)%]"),
    quality = quality,
    level = call(C_Item.GetDetailedItemLevelInfo, link),
    needsLevel = needs,
    type = kind,
    subtype = subkind,
  }
  if slot and slot ~= "" and slot ~= "INVTYPE_NON_EQUIP_IGNORE" and slot ~= "INVTYPE_BAG" then
    item.slot = slot
    item.stats = call(C_Item.GetItemStats, link)
    item.tooltip, item.lacks = readTooltip(data)
  end
  return item
end

local function gear()
  local all = {}
  for index = 0, 19 do
    local link = call(GetInventoryItemLink, "player", index)
    local item = link and readItem(link, call(C_TooltipInfo.GetInventoryItem, "player", index))
    if item then all[SLOTS[index]] = item end
  end
  return all
end

local function bags()
  local all = {}
  for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
    for slot = 1, call(C_Container.GetContainerNumSlots, bag) or 0 do
      local info = call(C_Container.GetContainerItemInfo, bag, slot)
      local link = info and info.hyperlink
      local item = link and readItem(link, call(C_TooltipInfo.GetBagItem, bag, slot))
      if item then
        item.count = info.stackCount
        item.bag = bag
        all[#all + 1] = item
      end
    end
  end
  return all
end

local function talents()
  local config = call(C_ClassTalents and C_ClassTalents.GetActiveConfigID)
  local info = config and call(C_Traits.GetConfigInfo, config)
  if not info then return nil end
  local all = {}
  for _, tree in ipairs(info.treeIDs or {}) do
    for _, id in ipairs(call(C_Traits.GetTreeNodes, tree) or {}) do
      local node = call(C_Traits.GetNodeInfo, config, id)
      local rank = node and node.activeRank or 0
      local entry = rank > 0 and node.activeEntry and call(C_Traits.GetEntryInfo, config, node.activeEntry.entryID)
      local talent = entry and entry.definitionID and call(C_Traits.GetDefinitionInfo, entry.definitionID)
      if talent then
        local spell = talent.spellID or talent.overriddenSpellID
        all[#all + 1] = { name = talent.overrideName or spell and call(C_Spell.GetSpellName, spell), spell = spell, rank = rank, max = node.maxRanks }
      end
    end
  end
  return all
end

local function skills()
  -- The game lists some skills twice.
  local all, group, seen = {}, nil, {}
  for index = 1, call(C_SkillInfo and C_SkillInfo.GetNumSkillLines) or 0 do
    local line = call(C_SkillInfo.GetSkillLineInfo, index)
    if line and line.isHeader then
      group = line.name
    elseif line and not seen[line.name] then
      seen[line.name] = true
      all[#all + 1] = { name = line.name, group = group, rank = line.rank, max = line.maxRank }
    end
  end
  return all
end

local function quests()
  local all, zone = {}, nil
  for index = 1, call(C_QuestLog.GetNumQuestLogEntries) or 0 do
    local info = call(C_QuestLog.GetInfo, index)
    if info and info.isHeader then
      zone = info.title
    elseif info and not info.isHidden then
      local goals = {}
      for _, goal in ipairs(call(C_QuestLog.GetQuestObjectives, info.questID) or {}) do
        goals[#goals + 1] = { text = plain(goal.text), done = goal.finished }
      end
      all[#all + 1] = { id = info.questID, name = info.title, level = info.level, zone = zone, done = call(C_QuestLog.IsComplete, info.questID) or false, goals = goals }
    end
  end
  return all
end

local function stats()
  local all = {}
  for index, name in ipairs({ "strength", "agility", "stamina", "intellect", "spirit" }) do
    local _, now = call(UnitStat, "player", index)
    all[name] = now
  end
  local function power(fn)
    local base, plus, minus = call(fn, "player")
    return base and base + (plus or 0) + (minus or 0)
  end
  all.attackPower, all.rangedAttackPower = power(UnitAttackPower), power(UnitRangedAttackPower)
  local _, armor = call(UnitArmor, "player")
  all.armor = armor
  all.health, all.power = call(UnitHealthMax, "player"), call(UnitPowerMax, "player")
  all.crit, all.rangedCrit = call(GetCritChance), call(GetRangedCritChance)
  all.hit, all.spellHit = call(GetHitModifier), call(GetSpellHitModifier)
  all.dodge, all.parry, all.block = call(GetDodgeChance), call(GetParryChance), call(GetBlockChance)
  all.healing = call(GetSpellBonusHealing)
  for school = 2, 7 do
    local damage, crit = call(GetSpellBonusDamage, school), call(GetSpellCritChance, school)
    if damage then all.spellDamage = math.max(all.spellDamage or 0, damage) end
    if crit then all.spellCrit = math.max(all.spellCrit or 0, crit) end
  end
  return all
end

local function who()
  local class, classId = call(UnitClass, "player")
  local race = call(UnitRace, "player")
  return {
    name = call(UnitName, "player"), realm = call(GetRealmName), class = class, classId = classId, race = race,
    faction = call(UnitFactionGroup, "player"), level = call(UnitLevel, "player"), xp = call(UnitXP, "player"), xpMax = call(UnitXPMax, "player"),
    money = call(GetMoney), zone = call(GetRealZoneText), place = call(GetSubZoneText),
  }
end

-- What the player pointed at, the newest first. So a quest reward or an item of a vendor can be compared too.
local looked = {}

local function look(tooltip, data)
  if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
  local _, link = call(TooltipUtil and TooltipUtil.GetDisplayedItem, tooltip)
  if not link and type(data) == "table" then
    link = not hidden(data.hyperlink) and data.hyperlink or nil
    if not link and data.id and not hidden(data.id) then link = "item:" .. data.id end
  end
  if type(link) ~= "string" then return end
  -- The game builds a tooltip again and again while it is open.
  if looked[1] and looked[1].link == link then
    looked[1].at = GetServerTime()
    return
  end
  for index = #looked, 1, -1 do
    if looked[index].link == link then table.remove(looked, index) end
  end
  table.insert(looked, 1, { link = link, data = data, at = GetServerTime() })
  looked[MOST_LOOKED + 1] = nil
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(...) pcall(look, ...) end)
end

local function lookedAt()
  local all = {}
  for _, seen in ipairs(looked) do
    local item = readItem(seen.link, seen.data)
    if item then
      item.at = seen.at
      all[#all + 1] = item
    end
  end
  return all
end

-- Asks for items the game has not loaded yet, and says how many are missing.
function ns.load()
  local missing = 0
  local function check(id)
    if id and not call(C_Item.IsItemDataCachedByID, id) then
      missing = missing + 1
      call(C_Item.RequestLoadItemDataByID, id)
    end
  end
  for index = 0, 19 do check(call(GetInventoryItemID, "player", index)) end
  for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
    for slot = 1, call(C_Container.GetContainerNumSlots, bag) or 0 do check(call(C_Container.GetContainerItemID, bag, slot)) end
  end
  return missing
end

function ns.collect()
  local version, build = call(GetBuildInfo)
  local all = { format = 1, at = GetServerTime(), game = version and (version .. "." .. build), language = GetLocale(), inCombat = call(InCombatLockdown) or false }
  local problems = {}
  local parts = { character = who, stats = stats, gear = gear, bags = bags, talents = talents, skills = skills, quests = quests, lookedAt = lookedAt }
  for name, read in pairs(parts) do
    local ok, result = pcall(read)
    if ok then
      all[name] = result
    else
      problems[#problems + 1] = name .. ": " .. (hidden(result) and "hidden" or tostring(result))
    end
  end
  if #problems > 0 then all.problems = problems end
  return all
end
