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
  local id, kind, subkind, slot, _, typeId, subtypeId = call(C_Item.GetItemInfoInstant, link)
  if not id then return nil end
  local name, _, quality, _, needs, _, _, _, _, _, _, _, _, _, _, set = call(C_Item.GetItemInfo, link)
  local item = {
    id = id,
    item = link:match("|H(item:[^|]*)|h") or link:match("^item:.*"),
    name = name or link:match("%[(.-)%]"),
    quality = quality,
    level = call(C_Item.GetDetailedItemLevelInfo, link),
    needsLevel = needs,
    type = kind,
    subtype = subkind,
    typeId = typeId,
    subtypeId = subtypeId,
    setId = set,
    setName = set and call(C_Item.GetItemSetInfo, set),
    spell = (select(2, call(C_Item.GetItemSpell, link))),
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

-- Turns a text of the game such as "(%d) Set: %s" into a pattern that finds it, so that it works in every language.
local function pattern(format)
  if type(format) ~= "string" then return nil end
  format = format:gsub("%%%d%$", "%%"):gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
  return "^" .. format:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)") .. "$"
end
local SET_NAME, SET_BONUS, SET_BONUS_LATER = pattern(ITEM_SET_NAME), pattern(ITEM_SET_BONUS), pattern(ITEM_SET_BONUS_GRAY)

-- Counts a worn item for its set, and reads from the first one what the set gives. The game says how many pieces
-- a bonus needs only while it is not active.
local function countSet(sets, item)
  if not item.setId then return end
  local set = sets[item.setId]
  if set then
    set.worn = set.worn + 1
    return
  end
  set = { id = item.setId, name = item.setName, worn = 1, bonuses = {} }
  sets[item.setId] = set
  for _, line in ipairs(item.tooltip or {}) do
    local pieces, later = line:match(SET_BONUS_LATER or "^$")
    local now = not later and line:match(SET_BONUS or "^$")
    local name, _, size = line:match(SET_NAME or "^$")
    if later then
      set.bonuses[#set.bonuses + 1] = { active = false, pieces = tonumber(pieces), text = later }
    elseif now then
      set.bonuses[#set.bonuses + 1] = { active = true, text = now }
    elseif name and name == set.name then
      set.size = tonumber(size)
    end
  end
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
      all[#all + 1] = { id = line.skillID, name = line.name, group = group, rank = line.rank, max = line.maxRank }
    end
  end
  return all
end

-- What a quest gives: `choices`, of which the player takes one, and `items`, which come all. Nothing changes in the quest log of the player.
local function rewards(id)
  local all = { choices = {}, items = {}, money = call(GetQuestLogRewardMoney, id), xp = (call(GetQuestLogRewardXP, id)) }
  local function read(list, kind, count, info)
    for index = 1, count or 0 do
      local name, _, many, _, _, item = call(info, index, id)
      if item and item > 0 then
        local data = call(C_TooltipInfo.GetQuestLogItem, kind, index, id)
        -- The link knows more than the number, such as "of the Bear", but it has to be the same item.
        local link = type(data) == "table" and not hidden(data.hyperlink) and data.hyperlink or nil
        if not link or call(C_Item.GetItemInfoInstant, link) ~= item then link = "item:" .. item end
        local one = readItem(link, data) or { id = item }
        one.name = one.name or name
        one.count = many
        one.prices = prices(item, link)
        list[#list + 1] = one
      end
    end
  end
  read(all.choices, "choice", call(GetNumQuestLogChoices, id), GetQuestLogChoiceInfo)
  read(all.items, "reward", call(GetNumQuestLogRewards, id), GetQuestLogRewardInfo)
  -- Before the game has loaded them, there seem to be none. Then they are left out, which means unknown.
  local none = #all.choices + #all.items + (all.money or 0) + (all.xp or 0) == 0
  if none and call(HaveQuestRewardData, id) == false then return nil end
  return all
end

local function quest(info, zone)
  local goals = {}
  for _, goal in ipairs(call(C_QuestLog.GetQuestObjectives, info.questID) or {}) do
    goals[#goals + 1] = { text = plain(goal.text), done = goal.finished }
  end
  return {
    id = info.questID, name = info.title, level = info.level, zone = zone, done = call(C_QuestLog.IsComplete, info.questID) or false, goals = goals,
    rewards = rewards(info.questID),
  }
end

-- Calls `fn` with each quest in the log and the zone it is listed under.
local function eachQuest(fn)
  local zone
  for index = 1, call(C_QuestLog.GetNumQuestLogEntries) or 0 do
    local info = call(C_QuestLog.GetInfo, index)
    if info and info.isHeader then
      zone = info.title
    elseif info and not info.isHidden and not hidden(info.questID) then
      fn(info, zone)
    end
  end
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
  local race, raceId = call(UnitRace, "player")
  local realm = call(GetRealmName)
  return {
    name = call(UnitName, "player"), realm = realm ~= "" and realm or nil, class = class, classId = classId, race = race, raceId = raceId,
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

-- The bank can only be read while it is open. So what is in it is kept for each character, in CharacterSnapshotDB.banks:
-- "<name>-<realm>" = { character = { at = time, tabs = { [bag] = { { link, count, bound }, ... } } }, account = the same }
local function characterKey()
  local realm = call(GetRealmName)
  return (call(UnitName, "player") or "?") .. "-" .. (realm ~= "" and realm or "?")
end

local function banks()
  local db = CharacterSnapshotDB
  return type(db) == "table" and db.banks and db.banks[characterKey()] or {}
end

local BANKS = {}
if C_Bank and Enum.BankType then BANKS = { character = Enum.BankType.Character, account = Enum.BankType.Account } end
local bankOpen, toRead = false, {}

local function readTab(kind, bag)
  local slots = call(C_Container.GetContainerNumSlots, bag) or 0
  if slots == 0 then return end
  local items = {}
  for slot = 1, slots do
    local info = call(C_Container.GetContainerItemInfo, bag, slot)
    if info and not hidden(info.itemID) and info.itemID then
      local link = not hidden(info.hyperlink) and info.hyperlink or "item:" .. info.itemID
      items[#items + 1] = { link, info.stackCount or 1, info.isBound or false }
    end
  end
  local db, name = CharacterSnapshotDB, characterKey()
  db.banks = db.banks or {}
  db.banks[name] = db.banks[name] or {}
  local bank = db.banks[name][kind] or { tabs = {} }
  db.banks[name][kind] = bank
  bank.at, bank.tabs[bag] = GetServerTime(), items
end

-- One part of the bank in each frame, so that the game does not stutter.
local reading = false
local function readBank()
  reading = false
  if not bankOpen or type(CharacterSnapshotDB) ~= "table" then return end
  local bag, kind = next(toRead)
  if not bag then return end
  toRead[bag] = nil
  pcall(readTab, kind, bag)
  if next(toRead) then
    reading = true
    C_Timer.After(0, readBank)
  end
end

-- Notes which parts of the bank to read: all of them, or only `changed`.
local function noteBank(changed)
  for kind, id in pairs(BANKS) do
    for _, bag in ipairs(call(C_Bank.FetchPurchasedBankTabIDs, id) or {}) do
      if not changed or changed == bag then toRead[bag] = kind end
    end
  end
end

local BANK_EVENTS = {
  BANKFRAME_OPENED = function()
    bankOpen = true
    noteBank()
    readBank()
  end,
  BANK_TABS_CHANGED = function() if bankOpen then noteBank() end end,
  BAG_UPDATE = function(bag) if bankOpen then noteBank(bag) end end,
  BAG_UPDATE_DELAYED = function() if bankOpen and not reading then readBank() end end,
  -- A closed bank looks empty.
  BANKFRAME_CLOSED = function() bankOpen, toRead = false, {} end,
}
local bankListener = CreateFrame("Frame")
for event in pairs(BANK_EVENTS) do pcall(bankListener.RegisterEvent, bankListener, event) end
bankListener:SetScript("OnEvent", function(_, event, ...) pcall(BANK_EVENTS[event], ...) end)

local function eachInBank(bank, fn)
  for bag, items in pairs(bank.tabs) do
    for _, one in ipairs(items) do fn(one, bag) end
  end
end

local function banked(one, bag)
  local link = one[1]
  local item = readItem(link, call(C_TooltipInfo.GetHyperlink, link))
  if item then
    item.count, item.bound, item.bag, item.prices = one[2], one[3], bag, prices(item.id, link)
  end
  return item
end

-- Quests whose rewards were asked for. Once is enough, also when the game never answers.
local askedQuests = {}

-- Asks for items and rewards the game has not loaded yet, and says how many are missing.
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
  for _, bank in pairs(banks()) do
    eachInBank(bank, function(one) check((call(C_Item.GetItemInfoInstant, one[1]))) end)
  end
  eachQuest(function(info)
    local id = info.questID
    if call(HaveQuestRewardData, id) == false and not askedQuests[id] then
      askedQuests[id] = true
      missing = missing + 1
      call(C_QuestLog.RequestLoadQuestByID, id)
    end
    for index = 1, call(GetNumQuestLogChoices, id) or 0 do check((select(6, call(GetQuestLogChoiceInfo, index, id)))) end
    for index = 1, call(GetNumQuestLogRewards, id) or 0 do check((select(6, call(GetQuestLogRewardInfo, index, id)))) end
  end)
  return missing
end

-- Right after a login the game says 0 for much that it has not loaded yet: money and experience, or the level of every quest.
function ns.loaded()
  if call(UnitLevel, "player") == 0 or call(GetMoney) == 0 and call(UnitXP, "player") == 0 then return false end
  local some, all = false, true
  eachQuest(function(info)
    some = true
    if info.level ~= 0 then all = false end
  end)
  return not (some and all)
end

-- Like tostring, which fails when a function of the game gives nothing at all instead of nil.
local function text(value) return tostring(value) end

-- How damaged a worn item is, in steps, because every fight changes the exact number: 0 is broken, 1 below 20%, 2 below 50%, and 3 better.
local function damage(index)
  local now, most = call(GetInventoryItemDurability, index)
  if not now or not most or most == 0 then return 3 end
  return now == 0 and 0 or now / most < 0.2 and 1 or now / most < 0.5 and 2 or 3
end

-- A short text that changes when something worth storing changed. Stacks count too, but not arrows and bullets.
function ns.signature()
  local all, ids, counts = {}, {}, {}
  for index = 0, 19 do all[#all + 1] = text(call(GetInventoryItemLink, "player", index)) .. damage(index) end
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
  local bank = banks()
  all[#all + 1] = text(bank.character and bank.character.at)
  all[#all + 1] = text(bank.account and bank.account.at)
  all[#all + 1] = text(call(UnitLevel, "player"))
  all[#all + 1] = text(call(GetRealZoneText))
  all[#all + 1] = text((call(GetInstanceInfo)))
  return table.concat(all, " ")
end

-- Gives the work to `add` in small steps, so that the game never waits for all of it. `done` gets the name of the character and the JSON.
function ns.collect(add, done, extra)
  local version, build = call(GetBuildInfo)
  local gear, bags, quests, parts, problems, name = {}, {}, {}, {}, {}, nil
  local stored, sets = {}, {}
  local function step(what, fn)
    add(function()
      local ok, problem = pcall(fn)
      if not ok then problems[#problems + 1] = what .. ": " .. (hidden(problem) and "hidden" or tostring(problem)) end
    end)
  end
  for index = 0, 19 do
    step("gear", function()
      local item = worn(index)
      if not item then return end
      gear[#gear + 1] = ns.json(SLOTS[index]) .. ":" .. ns.json(item)
      countSet(sets, item)
    end)
  end
  eachPlace(function(bag, slot)
    step("bags", function()
      local item = carried(bag, slot)
      if item then bags[#bags + 1] = ns.json(item) end
    end)
  end)
  for kind, bank in pairs(banks()) do
    local items = {}
    stored[kind == "account" and "accountBank" or "bank"] = { at = bank.at, items = items }
    eachInBank(bank, function(one, bag)
      step("bank", function()
        local item = banked(one, bag)
        if item then items[#items + 1] = ns.json(item) end
      end)
    end)
  end
  eachQuest(function(info, zone)
    step("quests", function() quests[#quests + 1] = ns.json(quest(info, zone)) end)
  end)
  for what, read in pairs({ character = who, place = place, stats = stats, talents = talents, skills = skills, lookedAt = lookedAt }) do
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
    local list = {}
    for _, set in pairs(sets) do list[#list + 1] = set end
    parts[#parts + 1] = '"sets":' .. ns.json(list)
    parts[#parts + 1] = '"quests":[' .. table.concat(quests, ",") .. "]"
    for key, bank in pairs(stored) do
      parts[#parts + 1] = string.format('"%s":{"at":%s,"items":[', key, ns.json(bank.at)) .. table.concat(bank.items, ",") .. "]}"
    end
    done(name or "?", first.at, ns.json(first):sub(1, -2) .. "," .. table.concat(parts, ",") .. "}")
  end)
end
