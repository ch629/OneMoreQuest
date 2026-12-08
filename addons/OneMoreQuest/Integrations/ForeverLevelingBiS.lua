local _, ns = ...

local RewardUpgrades = {}
ns.RewardUpgrades = RewardUpgrades

local function specIcon(line)
    local icon = type(line) == "table" and line.icon or nil
    if (type(icon) == "string" and icon:match("%S")) or (type(icon) == "number" and icon > 0 and icon < math.huge) then
        return icon
    end
end

local cache = {}
local function invalidate()
    cache = {}
end

local function rewardsShown(questId)
    return type(questId) == "number"
        and questId > 0
        and (not ns.Spoilers.isActive() or ns.Spoilers.get("rewards", questId) == "shown")
end

ns.Integrations.defineKind("rewardUpgrades", {
    policy = "pick",
    label = "Reward upgrades",
    required = { "get" },
    onChange = invalidate,
    inside = {
        get = {
            value = function(value)
                return type(value) == "function" and value or nil
            end,
            isRequired = true,
        },
    },
})

local subscribed = {}
local queueRecheck, evaluate
local function activeProvider()
    local provider = ns.Integrations.getActive("rewardUpgrades")[1]
    return provider and provider.get == evaluate and provider or nil
end

local function getAPI()
    local api = rawget(_G, "ForeverLevelingBiS_API")
    if
        type(api) == "table"
        and type(api.version) == "number"
        and api.version >= 4
        and type(api.GetGain) == "function"
        and type(api.GetSpecLines) == "function"
        and type(api.OnChanged) == "function"
        and type(api.UPGRADE_GAIN) == "number"
    then
        return api
    end
end

local function changed(api)
    if api == getAPI() and activeProvider() then
        for _, saved in pairs(cache) do
            saved.dirty = true
        end
        if ns.isLoggedIn and ns.queueRefresh then
            queueRecheck(true)
        end
    end
end

local function getItems(questId)
    local rewards = ns.QuestState.getRewards(questId)
    local inLog = ns.QuestState.isInLog(questId)
    local items = {}
    for _, group in ipairs({ rewards.items, rewards.choices }) do
        for _, item in ipairs(group) do
            local link = GetQuestLogItemLink and GetQuestLogItemLink(item.rewardType, item.index, questId)
            local questLink = link
            if not inLog and not link and item.itemId and C_Item and C_Item.GetItemInfo then
                local _, itemLink = C_Item.GetItemInfo(item.itemId)
                link = itemLink
            end
            items[#items + 1] = { item = item, itemId = item.itemId, link = link, questLink = questLink }
        end
    end
    for _, pair in ipairs({
        { "reward", rewards.items, GetNumQuestLogRewards, GetQuestLogRewardInfo },
        { "choice", rewards.choices, GetNumQuestLogChoices, GetQuestLogChoiceInfo },
    }) do
        local count = pair[3] and pair[3](questId) or #pair[2]
        local present = {}
        for _, item in ipairs(pair[2]) do
            present[item.index] = true
        end
        for index = 1, count do
            if not present[index] then
                local itemId
                if pair[4] then
                    local _, _, _, _, _, id = pair[4](index, questId)
                    itemId = id
                end
                local link = GetQuestLogItemLink and GetQuestLogItemLink(pair[1], index, questId)
                items[#items + 1] = {
                    item = { rewardType = pair[1], index = index, itemId = itemId },
                    itemId = itemId,
                    link = link,
                    questLink = link,
                }
            end
        end
    end
    local loading = rewards.isLoading
    if not inLog and HaveQuestRewardData and not HaveQuestRewardData(questId) then
        loading = true
    end
    return items, loading
end

local function scoreLine(api, items, line, pendingItems, groups)
    for _, entry in ipairs(items) do
        local item = entry.item
        local group = groups[item.rewardType]
        if line == 1 or (not group.hasMain and not group.mainPending) then
            local gain, waiting
            if item.itemId and type(entry.link) == "string" and entry.link ~= "" then
                gain, waiting = api.GetGain(entry.link, line)
                pendingItems.score = pendingItems.score or waiting
            else
                waiting = true
                if item.itemId then
                    pendingItems[item.itemId] = true
                end
            end
            if waiting then
                group.pending = true
                group.mainPending = group.mainPending or line == 1
            elseif type(gain) == "number" and gain >= api.UPGRADE_GAIN then
                local key = item.rewardType .. ":" .. item.index
                local previous = group.items[key]
                if not previous or gain > previous.gain then
                    group.items[key] = { gain = gain, line = line }
                end
                group.hasMain = group.hasMain or line == 1
            end
        end
    end
end

local function isBetterRow(mark, row)
    if not row then
        return true
    end
    if mark.line == 1 or row.line == 1 then
        return mark.line == 1 and (row.line ~= 1 or mark.gain > row.gain)
    end
    return mark.gain > row.gain or (mark.gain == row.gain and mark.line < row.line)
end

local function rowPending(row, loading, groups)
    return loading
        or groups.reward.mainPending
        or groups.choice.mainPending
        or (row and row.line ~= 1 and (groups.reward.pending or groups.choice.pending))
end

local function betterChoice(mark, best, index)
    return mark and (not best or mark.gain > best.gain or (mark.gain == best.gain and index < best.index))
end

local function makeResult(items, groups, loading, lines)
    local result, best, choices = { items = {} }, nil, 0
    for _, entry in ipairs(items) do
        local item = entry.item
        local key = item.rewardType .. ":" .. item.index
        local mark = groups[item.rewardType].items[key]
        result.items[key] = mark
        if mark then
            local spec = lines[mark.line]
            mark.icon = specIcon(spec)
            if mark.line > 1 and type(spec) == "table" and type(spec.label) == "string" and spec.label ~= "" then
                mark.label = spec.label
            end
            if isBetterRow(mark, result.row) then
                result.row = mark
            end
        end
        if item.rewardType == "choice" then
            choices = choices + 1
            if betterChoice(mark, best, item.index) then
                best = { key = key, gain = mark.gain, index = item.index }
            end
        end
    end
    if choices > 1 and not loading and not groups.choice.pending and best then
        result.best = best.key
    end
    if rowPending(result.row, loading, groups) then
        result.row = nil
    end
    return next(result.items) and result or nil
end

evaluate = function(questId)
    local api = getAPI()
    if not api then
        return nil
    end
    local saved = cache[questId]
    if saved and saved.api == api and not saved.pending and not saved.dirty then
        return saved.result
    end
    if not subscribed[api] then
        api.OnChanged(function()
            changed(api)
        end)
        subscribed[api] = true
    end
    local lines = api.GetSpecLines()
    if type(lines) ~= "table" or #lines == 0 then
        cache[questId] = { api = api, items = getItems(questId), pending = true, pendingItems = {} }
        return nil
    end
    local items, loading = getItems(questId)
    local pendingItems = {}
    local groups = { reward = { items = {} }, choice = { items = {} } }
    for line = 1, #lines do
        scoreLine(api, items, line, pendingItems, groups)
    end
    local result = makeResult(items, groups, loading, lines)
    cache[questId] = {
        api = api,
        result = result,
        items = items,
        pending = loading or groups.reward.pending or groups.choice.pending,
        pendingItems = pendingItems,
    }
    for itemId in pairs(pendingItems) do
        if type(itemId) == "number" then
            ns.Prices.requestItem(itemId)
        end
    end
    return result
end

local itemChanged, retryQueued, recheckAll = false, false, false
local function sameResult(a, b)
    if not a or not b then
        return a == b
    end
    if a.best ~= b.best then
        return false
    end
    if (a.row == nil) ~= (b.row == nil) then
        return false
    end
    if a.row and (a.row.line ~= b.row.line or a.row.gain ~= b.row.gain or a.row.icon ~= b.row.icon) then
        return false
    end
    for key, mark in pairs(a.items) do
        local other = b.items[key]
        if
            not other
            or mark.gain ~= other.gain
            or mark.line ~= other.line
            or mark.icon ~= other.icon
            or mark.label ~= other.label
        then
            return false
        end
    end
    for key in pairs(b.items) do
        if not a.items[key] then
            return false
        end
    end
    return true
end

queueRecheck = function(all)
    recheckAll = recheckAll or all
    if retryQueued then
        return
    end
    retryQueued = true
    C_Timer.After(0, function()
        local checkAll = recheckAll
        retryQueued, recheckAll = false, false
        local redraw = false
        for questId, saved in pairs(cache) do
            if (checkAll or saved.pendingItems.score) and rewardsShown(questId) then
                local provider = activeProvider()
                if provider then
                    local ok, result = ns.Integrations.try(provider, "get", questId)
                    if ok and not sameResult(saved.result, result) then
                        redraw = true
                    end
                end
            end
        end
        if redraw then
            ns.queueRefresh()
        end
    end)
end

local function itemLoaded(itemId, isLoaded)
    itemChanged = false
    if isLoaded == false then
        return
    end
    local scorePending = false
    for _, saved in pairs(cache) do
        scorePending = scorePending or saved.pendingItems.score
        if saved.pendingItems[itemId] then
            itemChanged = true
        end
        for _, entry in ipairs(saved.items) do
            if entry.item.itemId == itemId then
                saved.dirty = true
                break
            end
        end
    end
    if scorePending then
        -- FLB may still be processing the event for the compared item, not the reward.
        queueRecheck(false)
    end
end

local function itemDataLoaded(itemId, isLoaded)
    if isLoaded == false then
        return
    end
    for questId, saved in pairs(cache) do
        if (saved.pendingItems[itemId] or saved.pendingItems.score) and rewardsShown(questId) then
            queueRecheck(true)
            return
        end
    end
end

local function rewardsChanged(questId, saved)
    local rewards, choices = 0, 0
    for _, entry in ipairs(saved.items) do
        local item = entry.item
        if item.rewardType == "reward" then
            rewards = rewards + 1
        else
            choices = choices + 1
        end
        if GetQuestLogItemLink and GetQuestLogItemLink(item.rewardType, item.index, questId) ~= entry.questLink then
            return true
        end
        local info
        if item.rewardType == "reward" then
            info = GetQuestLogRewardInfo
        else
            info = GetQuestLogChoiceInfo
        end
        if info then
            local _, _, _, _, _, itemId = info(item.index, questId)
            if itemId ~= entry.itemId then
                return true
            end
        end
    end
    return (GetNumQuestLogRewards and GetNumQuestLogRewards(questId) ~= rewards)
        or (GetNumQuestLogChoices and GetNumQuestLogChoices(questId) ~= choices)
end

local rewardChanged, questDataChanged = false, false
local function logUpdated()
    rewardChanged = false
    for questId, saved in pairs(cache) do
        if rewardsChanged(questId, saved) then
            cache[questId] = nil
            rewardChanged = true
        end
    end
end

local function questDataLoaded(questId, isLoaded)
    questDataChanged = false
    local saved = cache[questId]
    if isLoaded and saved then
        -- A pending score may resolve even when the reward links and counts did not change.
        questDataChanged = saved.pending or rewardsChanged(questId, saved)
        saved.dirty = true
    end
end

ns.registerModule({
    name = "RewardUpgrades",
    changes = {
        GET_ITEM_INFO_RECEIVED = function()
            return itemChanged
        end,
        QUEST_DATA_LOAD_RESULT = function()
            return questDataChanged
        end,
        QUEST_LOG_UPDATE = function()
            return rewardChanged
        end,
    },
    events = {
        GET_ITEM_INFO_RECEIVED = itemLoaded,
        ITEM_DATA_LOAD_RESULT = itemDataLoaded,
        QUEST_ACCEPTED = invalidate,
        QUEST_LOG_UPDATE = logUpdated,
        QUEST_REMOVED = invalidate,
        QUEST_TURNED_IN = invalidate,
        QUEST_DATA_LOAD_RESULT = questDataLoaded,
    },
})

ns.PublicAPI.getOwnInterface().RegisterIntegration({
    id = "ForeverLevelingBiS",
    by = ns.ADDON_FOLDER,
    addon = "ForeverLevelingBiS",
    label = "Forever Leveling BiS",
    about = "Marks quest reward upgrades using Forever Leveling BiS.",
    detect = function()
        return getAPI() ~= nil
    end,
    providers = { rewardUpgrades = { get = evaluate } },
})

function RewardUpgrades.get(questId)
    if not rewardsShown(questId) then
        return nil
    end
    return ns.Integrations.ask("rewardUpgrades", "get", questId)
end
