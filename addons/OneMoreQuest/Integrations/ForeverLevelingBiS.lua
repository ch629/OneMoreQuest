local _, ns = ...

local RewardUpgrades = {}
ns.RewardUpgrades = RewardUpgrades

local cache = {}
local function invalidate()
    cache = {}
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
    local items = {}
    for _, group in ipairs({ rewards.items, rewards.choices }) do
        for _, item in ipairs(group) do
            local link = GetQuestLogItemLink and GetQuestLogItemLink(item.rewardType, item.index, questId)
            items[#items + 1] = { item = item, itemId = item.itemId, link = link }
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
                items[#items + 1] =
                    { item = { rewardType = pair[1], index = index, itemId = itemId }, itemId = itemId, link = link }
            end
        end
    end
    return items, rewards.isLoading
end

local function mergeOffspec(offspec, result, best)
    offspec = offspec or { items = {} }
    for key, value in pairs(result.items) do
        offspec.items[key] = offspec.items[key] or value
    end
    if best and not offspec.best then
        offspec.best = best.key
        for key, value in pairs(result.items) do
            if key:match("^choice:") then
                offspec.items[key] = value
            end
        end
    end
    return offspec
end

local function scoreLine(api, items, line, pendingItems)
    local result, best, pending, choicePending = { items = {} }, nil, false, false
    for _, entry in ipairs(items) do
        local item = entry.item
        local gain, waiting
        if item.itemId and type(entry.link) == "string" and entry.link ~= "" then
            gain, waiting = api.GetGain(entry.link, line)
            pendingItems.score = pendingItems.score or waiting
        else
            waiting = true
        end
        if waiting then
            pending = true
            choicePending = choicePending or item.rewardType == "choice"
            if item.itemId then
                pendingItems[item.itemId] = true
            end
            ns.Prices.requestItem(item.itemId)
        elseif type(gain) == "number" and gain >= api.UPGRADE_GAIN then
            local key = item.rewardType .. ":" .. item.index
            result.items[key] = { gain = gain, line = line }
            if item.rewardType == "choice" and (not best or gain > best.gain) then
                best = { key = key, gain = gain }
            end
        end
    end
    return result, not choicePending and best or nil, pending, choicePending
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
        return nil
    end
    local items, loading = getItems(questId)
    local pendingItems = {}
    local offspec, anyPending, earlierChoicePending = nil, loading, false
    for line = 1, #lines do
        local result, best, pending, choicePending = scoreLine(api, items, line, pendingItems)
        anyPending = anyPending or pending
        if line == 1 and next(result.items) then
            if not loading and best then
                result.best = best.key
            end
            cache[questId] =
                { api = api, result = result, items = items, pending = anyPending, pendingItems = pendingItems }
            return result
        end
        if line == 1 and anyPending then
            cache[questId] = { api = api, items = items, pending = true, pendingItems = pendingItems }
            return nil
        end
        if line > 1 then
            offspec = mergeOffspec(offspec, result, not earlierChoicePending and best or nil)
            earlierChoicePending = earlierChoicePending or choicePending
        end
    end
    local result = offspec and next(offspec.items) and offspec or nil
    cache[questId] = { api = api, result = result, items = items, pending = anyPending, pendingItems = pendingItems }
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
    for key, mark in pairs(a.items) do
        local other = b.items[key]
        if not other or mark.gain ~= other.gain or mark.line ~= other.line then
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
            if
                (checkAll or saved.pendingItems.score)
                and ns.QuestState.isInLog(questId)
                and (not ns.Spoilers.isActive() or ns.Spoilers.get("rewards", questId) == "shown")
            then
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
    if scorePending and not itemChanged then
        -- FLB may still be processing the event for the compared item, not the reward.
        queueRecheck(false)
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
        if GetQuestLogItemLink and GetQuestLogItemLink(item.rewardType, item.index, questId) ~= entry.link then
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
    if
        not ns.QuestState.isInLog(questId)
        or (ns.Spoilers.isActive() and ns.Spoilers.get("rewards", questId) ~= "shown")
    then
        return nil
    end
    return ns.Integrations.ask("rewardUpgrades", "get", questId)
end
