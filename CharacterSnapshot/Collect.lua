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

local function worn(index)
  local link = call(GetInventoryItemLink, "player", index)
  return link and readItem(link, call(C_TooltipInfo.GetInventoryItem, "player", index))
end

-- Prices in copper for one item, seen while the player uses the auction house. This only listens: it never searches, buys, or sells.
-- They are kept for each realm and faction in CharacterSnapshotDB.prices: "<item>:<suffix>" = { price, time, how many were for sale }
local MOST_RESULTS = 500
local KEEP_PRICES = 21 * 86400

local function market()
  local db = CharacterSnapshotDB
  if type(db) ~= "table" then return nil end
  local name = (call(GetRealmName) or "") .. " " .. (call(UnitFactionGroup, "player") or "")
  db.prices = db.prices or {}
  if not db.prices[name] then db.prices[name] = {} end
  return db.prices[name]
end

local function sawPrice(id, suffix, price, count)
  if hidden(id) or hidden(suffix) or hidden(price) or hidden(count) then return end
  local all = market()
  if all and id and price and price > 0 then all[id .. ":" .. (suffix or 0)] = { price, GetServerTime(), count or 1 } end
end

local function sawResults(all)
  -- A longer list only repeats what came in pieces before.
  if type(all) ~= "table" or #all > MOST_RESULTS then return end
  for _, one in ipairs(all) do
    if one.itemKey then sawPrice(one.itemKey.itemID, one.itemKey.itemSuffix, one.minPrice, one.totalQuantity) end
  end
end

local LISTEN = {
  AUCTION_HOUSE_BROWSE_RESULTS_UPDATED = function() sawResults(call(C_AuctionHouse.GetBrowseResults)) end,
  AUCTION_HOUSE_BROWSE_RESULTS_ADDED = sawResults,
  COMMODITY_SEARCH_RESULTS_UPDATED = function(id)
    local first = call(C_AuctionHouse.GetCommoditySearchResultInfo, id, 1)
    if first then sawPrice(id, 0, first.unitPrice, first.quantity) end
  end,
  ITEM_SEARCH_RESULTS_UPDATED = function(key)
    local first = call(C_AuctionHouse.GetItemSearchResultInfo, key, 1)
    if first then sawPrice(key.itemID, key.itemSuffix, first.buyoutAmount, first.quantity) end
  end,
  -- Old prices only take up room.
  AUCTION_HOUSE_CLOSED = function()
    local all = market() or {}
    for key, seen in pairs(all) do
      if GetServerTime() - seen[2] > KEEP_PRICES then all[key] = nil end
    end
  end,
}
local listener = CreateFrame("Frame")
for event in pairs(LISTEN) do pcall(listener.RegisterEvent, listener, event) end
listener:SetScript("OnEvent", function(_, event, ...) pcall(LISTEN[event], ...) end)

-- What a vendor pays, and the lowest price in the auction house, both for one piece. The addon Auctionator knows more prices, if the player has it.
local function prices(id, link)
  local found = { vendor = (select(11, call(C_Item.GetItemInfo, link))) }
  local all = market()
  local seen = all and all[id .. ":" .. (link:match("item:%d*:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:(%-?%d+)") or 0)]
  if seen then found.auction, found.at, found.forSale = seen[1], seen[2], seen[3] end
  local other = Auctionator and Auctionator.API and Auctionator.API.v1
  if other then
    local price = call(other.GetAuctionPriceByItemLink, "CharacterSnapshot", link)
    local days = price and call(other.GetAuctionAgeByItemLink, "CharacterSnapshot", link)
    if price and days and (not found.at or found.at < GetServerTime() - days * 86400 - 86400) then
      found.auction, found.at, found.forSale, found.from = price, GetServerTime() - days * 86400, nil, "Auctionator"
    end
  end
  return found
end

local function carried(bag, slot)
  local info = call(C_Container.GetContainerItemInfo, bag, slot)
  local link = info and info.hyperlink
  local item = link and readItem(link, call(C_TooltipInfo.GetBagItem, bag, slot))
  if item then
    item.count = info.stackCount
    item.bound = info.isBound or false
    item.prices = prices(item.id, link)
    item.bag = bag
  end
  return item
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
  local realm = call(GetRealmName)
  return {
    name = call(UnitName, "player"), realm = realm ~= "" and realm or nil, class = class, classId = classId, race = race,
    faction = call(UnitFactionGroup, "player"), level = call(UnitLevel, "player"), xp = call(UnitXP, "player"), xpMax = call(UnitXPMax, "player"),
    money = call(GetMoney),
  }
end

-- `kind` is "none" outside, and "party", "raid", "pvp", or "arena" inside.
local function place()
  local name, kind, _, difficulty, _, _, _, id = call(GetInstanceInfo)
  local map = call(C_Map.GetBestMapForUnit, "player")
  local info = map and call(C_Map.GetMapInfo, map)
  local at = map and call(C_Map.GetPlayerMapPosition, map, "player")
  local x, y
  if at then x, y = call(at.GetXY, at) end
  return {
    zone = call(GetRealZoneText), part = plain(call(GetSubZoneText)), map = info and info.name, mapId = map, x = x and x * 100, y = y and y * 100,
    kind = kind, instance = kind ~= "none" and name or nil, instanceId = kind ~= "none" and id or nil, difficulty = kind ~= "none" and plain(difficulty) or nil,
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

local LAST_BAG = NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4

-- Calls `fn` with each place in the bags.
local function eachPlace(fn)
  for bag = 0, LAST_BAG do
    for slot = 1, call(C_Container.GetContainerNumSlots, bag) or 0 do fn(bag, slot) end
  end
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
  eachPlace(function(bag, slot) check(call(C_Container.GetContainerItemID, bag, slot)) end)
  return missing
end

-- Like tostring, which fails when a function of the game gives nothing at all instead of nil.
local function text(value) return tostring(value) end

-- A short text that changes when something worth storing changed. Stacks count too, but not arrows and bullets.
function ns.signature()
  local all, ids, counts = {}, {}, {}
  for index = 0, 19 do all[#all + 1] = text(call(GetInventoryItemLink, "player", index)) end
  eachPlace(function(bag, slot)
    local info = call(C_Container.GetContainerItemInfo, bag, slot)
    local id = info and info.itemID
    if not id or hidden(id) then return end
    if not counts[id] then ids[#ids + 1] = id end
    -- Every shot changes how many arrows there are.
    local isAmmo = select(6, call(C_Item.GetItemInfoInstant, id)) == Enum.ItemClass.Projectile
    counts[id] = isAmmo and 1 or (counts[id] or 0) + (info.stackCount or 1)
  end)
  table.sort(ids)
  for _, id in ipairs(ids) do all[#all + 1] = id .. "x" .. counts[id] end
  for index = 1, call(C_QuestLog.GetNumQuestLogEntries) or 0 do
    local info = call(C_QuestLog.GetInfo, index)
    if info and not info.isHeader then all[#all + 1] = info.questID .. text(call(C_QuestLog.IsComplete, info.questID)) end
  end
  all[#all + 1] = text(call(UnitLevel, "player"))
  all[#all + 1] = text(call(GetRealZoneText))
  all[#all + 1] = text((call(GetInstanceInfo)))
  return table.concat(all, " ")
end

-- Gives the work to `add` in small steps, so that the game never waits for all of it. `done` gets the name of the character and the JSON.
function ns.collect(add, done, extra)
  local version, build = call(GetBuildInfo)
  local gear, bags, parts, problems, name = {}, {}, {}, {}, nil
  local function step(what, fn)
    add(function()
      local ok, problem = pcall(fn)
      if not ok then problems[#problems + 1] = what .. ": " .. (hidden(problem) and "hidden" or tostring(problem)) end
    end)
  end
  for index = 0, 19 do
    step("gear", function()
      local item = worn(index)
      if item then gear[#gear + 1] = ns.json(SLOTS[index]) .. ":" .. ns.json(item) end
    end)
  end
  eachPlace(function(bag, slot)
    step("bags", function()
      local item = carried(bag, slot)
      if item then bags[#bags + 1] = ns.json(item) end
    end)
  end)
  for what, read in pairs({ character = who, place = place, stats = stats, talents = talents, skills = skills, quests = quests, lookedAt = lookedAt }) do
    step(what, function()
      local result = read()
      if what == "character" then name = (result.name or "?") .. "-" .. (result.realm or "?") end
      parts[#parts + 1] = ns.json(what) .. ":" .. ns.json(result)
    end)
  end
  add(function()
    local first = { format = 1, at = GetServerTime(), game = version and (version .. "." .. build), language = GetLocale(), inCombat = call(InCombatLockdown) or false }
    for key, value in pairs(extra) do first[key] = value end
    if #problems > 0 then first.problems = problems end
    parts[#parts + 1] = '"gear":{' .. table.concat(gear, ",") .. "}"
    parts[#parts + 1] = '"bags":[' .. table.concat(bags, ",") .. "]"
    done(name or "?", first.at, ns.json(first):sub(1, -2) .. "," .. table.concat(parts, ",") .. "}")
  end)
end
