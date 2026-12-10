test("Forever Leveling BiS reward upgrades follow readiness, choices, specs and the switch", function()
    local ns = createAddon()
    local rewards = {
        items = { { itemId = 10, rewardType = "reward", index = 1 } },
        choices = {
            { itemId = 11, rewardType = "choice", index = 1 },
            { itemId = 12, rewardType = "choice", index = 2 },
        },
        isInLog = true,
    }
    ns.QuestState.isInLog = function(id)
        return id == 201
    end
    local rewardReads, specReads, linkReads = 0, 0, 0
    ns.QuestState.getRewards = function()
        rewardReads = rewardReads + 1
        return rewards
    end
    ns.Spoilers.isActive = function()
        return false
    end
    GetNumQuestLogRewards = function()
        return 1
    end
    GetNumQuestLogChoices = function()
        return 2
    end
    local suffix = "suffix"
    GetQuestLogItemLink = function(kind, index, questId)
        linkReads = linkReads + 1
        expectEqual(questId, 201, "links belong to the active quest")
        return kind .. ":" .. index .. ":" .. suffix
    end
    local links, callback, subscriptions, calls = {}, nil, 0, 0
    local lines, pending, pendingLink =
        { { icon = 123 }, { icon = "spec-two", label = "Fury" }, { icon = "spec-three", label = "Protection" } },
        false,
        nil
    local scores = {
        [1] = { ["reward:1:suffix"] = 0.5, ["choice:1:suffix"] = 0.1, ["choice:2:suffix"] = 0.2 },
        [2] = { ["choice:1:suffix"] = 0.1, ["choice:2:suffix"] = 0.3 },
        [3] = { ["choice:1:suffix"] = 0.9 },
    }
    expectEqual(ns.RewardUpgrades.get(201), nil, "absent API")
    ForeverLevelingBiS_API = {
        version = 3,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            specReads = specReads + 1
            return lines
        end,
        OnChanged = function(fn)
            callback, subscriptions = fn, subscriptions + 1
        end,
        GetGain = function(link, line, opts)
            calls = calls + 1
            links[link] = opts == nil
            if pending or pendingLink == link .. ":" .. line then
                return nil, true
            end
            return scores[line][link]
        end,
    }
    expectEqual(ns.RewardUpgrades.get(201), nil, "old API")
    ForeverLevelingBiS_API.version = 5
    lines = nil
    expectEqual(ns.RewardUpgrades.get(201), nil, "login not ready")
    lines = { { icon = 123 }, { icon = "spec-two", label = "Fury" }, { icon = "spec-three", label = "Protection" } }
    local result = ns.RewardUpgrades.get(201)
    expectEqual(result.best, "choice:2", "choice ranked apart from bigger guaranteed reward")
    expectEqual(result.items["reward:1"].gain, 0.5, "guaranteed upgrade")
    expectEqual(result.items["reward:1"].icon, 123, "file ID used for main spec")
    expectEqual(result.row.icon, 123, "row uses main over another group's offspec")
    expectEqual(links["choice:2:suffix"], true, "actual link and no carried options")
    local redraws = 0
    ns.registerModule({
        name = "RewardRedrawCounter",
        refresh = function()
            redraws = redraws + 1
        end,
    })
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    ns.RewardUpgrades.get(201)
    local warm = calls
    local warmRewards, warmSpecs, warmLinks = rewardReads, specReads, linkReads
    ns.RewardUpgrades.get(201)
    expectEqual(calls, warm, "settled result shared without rescoring")
    expectEqual(rewardReads, warmRewards, "warm row and selected page do not reread rewards")
    expectEqual(specReads, warmSpecs, "warm row and selected page do not reread specs")
    expectEqual(linkReads, warmLinks, "warm row and selected page do not reread links")
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    ns.RewardUpgrades.get(201)
    expectEqual(calls, warm, "unchanged quest event preserves cache")
    suffix = "new"
    scores[1]["choice:1:new"] = 0.3
    local beforeRedraw = redraws
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    expectEqual(redraws, beforeRedraw + 1, "changed reward link redraws even when quest log is otherwise unchanged")
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.best, "choice:1", "quest log update rereads selected quest reward links")
    suffix = "suffix"
    ns.handleEvent(nil, "QUEST_DATA_LOAD_RESULT", 201, true)
    expectEqual(ns.RewardUpgrades.get(201).best, "choice:2", "quest data event invalidates selected quest")
    warm = calls
    ns.handleEvent(nil, "GET_ITEM_INFO_RECEIVED", 999, true)
    ns.RewardUpgrades.get(201)
    expectEqual(calls, warm, "unrelated item event leaves cached quest alone")
    ns.handleEvent(nil, "GET_ITEM_INFO_RECEIVED", 11, true)
    ns.RewardUpgrades.get(201)
    expectEqual(calls > warm, true, "relevant item event invalidates cached quest")
    pendingLink = "reward:1:suffix:1"
    callback()
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.best, "choice:2", "pending guaranteed reward leaves choice best")
    expectEqual(result.items["choice:1"].gain, 0.1, "confirmed choice remains")
    pendingLink = "choice:1:suffix:1"
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.best, nil, "pending choice withholds best")
    expectEqual(result.items["reward:1"].gain, 0.5, "confirmed guaranteed remains")
    pendingLink = nil
    scores[1]["choice:1:suffix"] = 0.05
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.items["choice:1"].gain, 0.05, "threshold inclusive")
    scores[1] = {}
    callback()
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.best, "choice:1", "largest upgrade across offspecs")
    expectEqual(result.items["choice:2"].line, 2, "offspec line")
    expectEqual(result.items["choice:1"].line, 3, "strongest offspec line for each item")
    expectEqual(result.items["choice:1"].label, "Protection", "strongest offspec label")
    pendingLink = "choice:1:suffix:3"
    callback()
    expectEqual(ns.RewardUpgrades.get(201).best, nil, "later pending offspec withholds best")
    pendingLink = nil
    scores[2], scores[3] = scores[3], scores[2]
    callback()
    expectEqual(ns.RewardUpgrades.get(201).best, "choice:1", "reordered specs invalidate rankings")
    scores[2], scores[3] = scores[3], scores[2]
    callback()
    pending = true
    callback()
    expectEqual(ns.RewardUpgrades.get(201), nil, "loading is unknown")
    pending = false
    expectEqual(ns.RewardUpgrades.get(201).best, "choice:1", "loading not cached")
    rewards.choices[2] = { rewardType = "choice", index = 2 }
    ns.handleEvent(nil, "QUEST_DATA_LOAD_RESULT", 201, true)
    expectEqual(ns.RewardUpgrades.get(201), nil, "missing main choice prevents offspec precedence")
    rewards.choices[2] = { itemId = 12, rewardType = "choice", index = 2 }
    scores[2], scores[3] = {}, {}
    callback()
    expectEqual(ns.RewardUpgrades.get(201), nil, "no upgrades")
    warm = calls
    warmRewards, warmSpecs, warmLinks = rewardReads, specReads, linkReads
    expectEqual(ns.RewardUpgrades.get(201), nil, "negative result remains empty")
    expectEqual(calls, warm, "negative result cached")
    expectEqual(rewardReads, warmRewards, "negative cache avoids reward reads")
    expectEqual(specReads, warmSpecs, "negative cache avoids spec reads")
    expectEqual(linkReads, warmLinks, "negative cache avoids link reads")
    scores[2] = { ["choice:1:suffix"] = 0.1, ["choice:2:suffix"] = 0.3 }
    ns.handleEvent(nil, "QUEST_DATA_LOAD_RESULT", 201, true)
    expectEqual(ns.RewardUpgrades.get(201).best, "choice:2", "quest event invalidates a negative result")
    callback()
    ns.Spoilers.isActive = function()
        return true
    end
    ns.Spoilers.get = function()
        return "hidden"
    end
    warm = calls
    expectEqual(ns.RewardUpgrades.get(201), nil, "hidden rewards do not leak")
    expectEqual(calls, warm, "spoiler guard does not score")
    ns.Spoilers.isActive = function()
        return false
    end
    expectEqual(ns.RewardUpgrades.get(-201), nil, "not an active quest")
    local refreshes = 0
    ns.isLoggedIn = true
    ns.queueRefresh = function()
        refreshes = refreshes + 1
    end
    callback()
    expectEqual(refreshes, 0, "unchanged callback does not redraw")
    lines[2].icon = "changed-spec"
    callback()
    expectEqual(refreshes, 1, "icon-only callback redraws")
    expectEqual(ns.RewardUpgrades.get(201).items["choice:2"].icon, "changed-spec", "new icon reaches reward")
    pendingLink = "choice:1:suffix:3"
    callback()
    expectEqual(ns.RewardUpgrades.get(201).row, nil, "pending offspec withholds provisional row")
    pendingLink = nil
    scores[3]["choice:1:suffix"] = 0.9
    local beforePendingRedraw = refreshes
    ns.handleEvent(nil, "GET_ITEM_INFO_RECEIVED", 999, true)
    expectEqual(refreshes, beforePendingRedraw + 1, "resolved offspec event redraws row")
    expectEqual(ns.RewardUpgrades.get(201).row.icon, "spec-three", "resolved stronger offspec wins row")
    scores[3]["choice:1:suffix"] = nil
    scores[2]["choice:2:suffix"] = 0.4
    local beforeScoreRedraw = refreshes
    callback()
    expectEqual(refreshes, beforeScoreRedraw + 1, "changed gear score redraws")
    lines[2].label = "|cffff0000Fury|r"
    local beforeLabelRedraw = refreshes
    callback()
    expectEqual(refreshes, beforeLabelRedraw + 1, "label-only change redraws")
    expectEqual(ns.RewardUpgrades.get(201).items["choice:2"].label, "|cffff0000Fury|r", "updated label retained")
    lines[2].label = {}
    callback()
    expectEqual(refreshes, beforeLabelRedraw + 2, "missing label change redraws")
    expectEqual(ns.RewardUpgrades.get(201).items["choice:2"].label, nil, "malformed label uses generic text")
    ns.Integrations.setEnabled("ForeverLevelingBiS", false)
    local before = refreshes
    callback()
    expectEqual(refreshes, before, "disabled callback inert")
    expectEqual(ns.RewardUpgrades.get(201), nil, "disabled integration")
    ns.Integrations.setEnabled("ForeverLevelingBiS", true)
    expectEqual(ns.RewardUpgrades.get(201).best, "choice:2", "re-enabled")
    expectEqual(subscriptions, 1, "subscribed once")
    local stale = callback
    local api = ForeverLevelingBiS_API
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = api.GetSpecLines,
        GetGain = api.GetGain,
        OnChanged = api.OnChanged,
    }
    before = refreshes
    stale()
    expectEqual(refreshes, before, "stale API callback inert")
    ns.RewardUpgrades.get(201)
    expectEqual(subscriptions, 2, "replacement subscribed once")
    ForeverLevelingBiS_API.GetGain = function()
        error("scoring failure")
    end
    callback()
    for _ = 1, 5 do
        ns.RewardUpgrades.get(201)
    end
    expectEqual(ns.Integrations.getState(ns.Integrations.get("ForeverLevelingBiS")), "stopped", "provider stopped")
    before = refreshes
    callback()
    expectEqual(refreshes, before, "stopped callback inert")
    ForeverLevelingBiS_API, GetNumQuestLogRewards, GetNumQuestLogChoices, GetQuestLogItemLink = nil, nil, nil, nil
end)

test("reward upgrades redraw when spec lines become ready", function()
    local ns = createAddon()
    local lines, changed, retry, redraws = nil, nil, nil, 0
    ns.QuestState.isInLog = function()
        return true
    end
    ns.QuestState.getRewards = function()
        return { items = {}, choices = { { itemId = 42, rewardType = "choice", index = 1 } }, isInLog = true }
    end
    ns.Spoilers.isActive = function()
        return false
    end
    GetNumQuestLogRewards = function()
        return 0
    end
    GetNumQuestLogChoices = function()
        return 1
    end
    GetQuestLogItemLink = function()
        return "item:42"
    end
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return lines
        end,
        OnChanged = function(callback)
            changed = callback
        end,
        GetGain = function()
            return 0.2
        end,
    }
    ns.isLoggedIn = true
    ns.queueRefresh = function()
        redraws = redraws + 1
    end
    local after = C_Timer.After
    C_Timer.After = function(_, callback)
        retry = callback
    end
    expectEqual(ns.RewardUpgrades.get(201), nil, "specs not yet ready")
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    lines = { {} }
    changed()
    expectEqual(type(retry), "function", "spec readiness schedules a recheck")
    retry()
    expectEqual(redraws, 1, "spec readiness redraws without a manual read")
    expectEqual(ns.RewardUpgrades.get(201).items["choice:1"].gain, 0.2, "upgrade appears")
    lines = {}
    changed()
    retry()
    expectEqual(redraws, 2, "empty specs remove the displayed upgrade")
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    lines = { {} }
    changed()
    retry()
    expectEqual(redraws, 3, "restored specs redraw the upgrade again")
    lines = nil
    changed()
    retry()
    expectEqual(redraws, 4, "unavailable specs remove the displayed upgrade")
    lines = { {} }
    changed()
    retry()
    expectEqual(redraws, 5, "specs recover after becoming unavailable")
    C_Timer.After = after
    ForeverLevelingBiS_API, GetNumQuestLogRewards, GetNumQuestLogChoices, GetQuestLogItemLink = nil, nil, nil, nil
end)

test("available rewards use loaded base links and recheck without leaking spoilers", function()
    local ns = createAddon()
    local oldItem, oldHaveRewards = C_Item, HaveQuestRewardData
    C_Item = {}
    local oldLink, oldRewardCount, oldChoiceCount = GetQuestLogItemLink, GetNumQuestLogRewards, GetNumQuestLogChoices
    local inLog, ready, itemReady, questLink = false, false, false, nil
    local spoiler, reads, scores, changed = "shown", 0, {}, nil
    ns.QuestState.isInLog = function()
        return inLog
    end
    ns.QuestState.getRewards = function()
        reads = reads + 1
        return {
            items = {},
            choices = { { name = "Item", itemId = 42, rewardType = "choice", index = 1 } },
            isLoading = not ready,
            isInLog = inLog,
        }
    end
    ns.Spoilers.isActive = function()
        return true
    end
    ns.Spoilers.get = function()
        return spoiler
    end
    HaveQuestRewardData = function()
        return ready
    end
    C_Item.GetItemInfo = function(id)
        if itemReady then
            return "Item", "item:" .. id .. ":base"
        end
    end
    GetNumQuestLogRewards = function()
        return 0
    end
    GetNumQuestLogChoices = function()
        return 1
    end
    GetQuestLogItemLink = function()
        return questLink
    end
    local gain, waiting = 0.2, false
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return { { icon = "spec" } }
        end,
        OnChanged = function(callback)
            changed = callback
        end,
        GetGain = function(link)
            scores[#scores + 1] = link
            return gain, waiting
        end,
    }
    spoiler = "quest"
    expectEqual(ns.RewardUpgrades.get(201), nil, "quest-only rewards do not expose an available row")
    spoiler = "hidden"
    expectEqual(ns.RewardUpgrades.get(201), nil, "hidden rewards are not queried")
    expectEqual(reads, 0, "spoiler guard precedes reward requests")
    spoiler = "shown"
    expectEqual(ns.RewardUpgrades.get(201), nil, "unloaded item is not scored")
    expectEqual(#scores, 0, "GetGain never receives an item ID")
    ready, itemReady = true, true
    ns.handleEvent(nil, "QUEST_DATA_LOAD_RESULT", 201, true)
    local result = ns.RewardUpgrades.get(201)
    expectEqual(result.row.gain, 0.2, "available reward is marked")
    expectEqual(scores[#scores], "item:42:base", "loaded base hyperlink passed to public API")
    local warm = #scores
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    ns.RewardUpgrades.get(201)
    expectEqual(#scores, warm, "base link does not cause repeated quest log invalidation")

    local after, retry = C_Timer.After
    C_Timer.After = function(_, callback)
        retry = callback
    end
    local redraws = 0
    ns.isLoggedIn = true
    ns.queueRefresh = function()
        redraws = redraws + 1
    end
    gain = 0.3
    changed()
    spoiler = "hidden"
    retry()
    expectEqual(#scores, warm, "queued recheck obeys new spoiler choice")
    expectEqual(redraws, 0, "hidden recheck does not redraw")
    spoiler = "shown"
    changed()
    retry()
    expectEqual(redraws, 1, "available quest callback redraws changed score")
    expectEqual(ns.RewardUpgrades.get(201).row.gain, 0.3, "available score updated")

    waiting = true
    changed()
    retry()
    waiting, gain, retry = false, 0.4, nil
    ns.handleEvent(nil, "GET_ITEM_INFO_RECEIVED", 999, true)
    expectEqual(type(retry), "function", "comparison item schedules available quest retry")
    retry()
    expectEqual(ns.RewardUpgrades.get(201).row.gain, 0.4, "comparison item resolves available score")
    C_Timer.After = after

    inLog, questLink = true, "item:42:actual-random-suffix"
    ns.handleEvent(nil, "QUEST_ACCEPTED", 201)
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.row.gain, 0.4, "accepted quest still scores")
    expectEqual(scores[#scores], questLink, "actual active quest link replaces base link")
    C_Item, HaveQuestRewardData = oldItem, oldHaveRewards
    GetQuestLogItemLink, GetNumQuestLogRewards, GetNumQuestLogChoices = oldLink, oldRewardCount, oldChoiceCount
    ForeverLevelingBiS_API = nil
end)

test("failed available quest data stays unresolved until reward data exists", function()
    local ns = createAddon()
    local oldHaveRewards, oldLink = HaveQuestRewardData, GetQuestLogItemLink
    local ready, count = false, 0
    ns.QuestState.isInLog = function()
        return false
    end
    ns.QuestState.getRewards = function()
        return { items = {}, choices = {}, isLoading = false, isUnavailable = not ready }
    end
    ns.Spoilers.isActive = function()
        return false
    end
    HaveQuestRewardData = function()
        return ready
    end
    GetQuestLogItemLink = nil
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            count = count + 1
            return { {} }
        end,
        OnChanged = function() end,
        GetGain = function()
            error("no reward exists to score")
        end,
    }
    expectEqual(ns.RewardUpgrades.get(201), nil, "missing quest data has no result")
    ns.handleEvent(nil, "QUEST_DATA_LOAD_RESULT", 201, false)
    ns.RewardUpgrades.get(201)
    expectEqual(count, 2, "failed or phased data is not cached as an empty quest")
    ready = true
    ns.handleEvent(nil, "QUEST_DATA_LOAD_RESULT", 201, true)
    ns.RewardUpgrades.get(201)
    expectEqual(count, 3, "later quest data is read")
    ns.RewardUpgrades.get(201)
    expectEqual(count, 3, "loaded empty quest is cached")
    HaveQuestRewardData, GetQuestLogItemLink, ForeverLevelingBiS_API = oldHaveRewards, oldLink, nil
end)

test("item data completion retries active and available rewards without leaking spoilers", function()
    local ns = createAddon()
    local oldItem, oldAfter = C_Item, C_Timer.After
    local oldLink, oldRewardCount, oldChoiceCount = GetQuestLogItemLink, GetNumQuestLogRewards, GetNumQuestLogChoices
    local ready, spoiler, calls, timers, requested = {}, "shown", 0, {}, {}
    local realRequest = ns.Prices.requestItem
    local inLog = true
    C_Item = {
        GetItemInfo = function(id)
            if ready[id] then
                return "Item", "item:" .. id .. ":base"
            end
        end,
        RequestLoadItemDataByID = function(id)
            requested[id] = (requested[id] or 0) + 1
        end,
    }
    C_Timer.After = function(_, callback)
        timers[#timers + 1] = callback
    end
    ns.QuestState.isInLog = function(id)
        return id == 201 and inLog
    end
    ns.QuestState.getRewards = function(id)
        return {
            items = {},
            choices = { { name = "Item", itemId = id, rewardType = "choice", index = 1 } },
            isInLog = id == 201 and inLog,
        }
    end
    ns.Spoilers.isActive = function()
        return true
    end
    ns.Spoilers.get = function(_, id)
        return id == 202 and spoiler or "shown"
    end
    GetNumQuestLogRewards = function()
        return 0
    end
    GetNumQuestLogChoices = function()
        return 1
    end
    GetQuestLogItemLink = function(_, _, id)
        if id == 201 and ready[id] then
            return "item:201:actual"
        end
    end
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return { {} }
        end,
        OnChanged = function() end,
        GetGain = function(link)
            calls = calls + 1
            expectEqual(link == "item:201:actual" or link == "item:202:base", true, "actual or loaded base link")
            return 0.2
        end,
    }
    local redraws = 0
    ns.queueRefresh = function()
        redraws = redraws + 1
    end
    ns.Prices.requestItem = function(id)
        requested[id] = (requested[id] or 0) + 1
    end
    expectEqual(ns.RewardUpgrades.get(201), nil, "active item pending")
    expectEqual(ns.RewardUpgrades.get(202), nil, "available item pending")
    expectEqual(requested[201], 1, "active item requested")
    expectEqual(requested[202], 1, "available item requested")
    ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", 999, true)
    ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", 201, false)
    expectEqual(#timers, 0, "unrelated and failed events do not retry")
    inLog = false
    ns.handleEvent(nil, "QUEST_ACCEPTED", 201)
    timers = {}
    ns.RewardUpgrades.get(202)
    spoiler = "quest"
    ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", 202, true)
    expectEqual(#timers, 0, "quest-only spoiler suppresses retry")
    spoiler = "hidden"
    ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", 202, true)
    expectEqual(#timers, 0, "hidden spoiler suppresses retry")
    spoiler, ready[201], ready[202] = "shown", true, true
    ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", 202, true)
    expectEqual(#timers, 1, "successful burst coalesces")
    timers[1]()
    expectEqual(redraws, 1, "completion redraws available reward")
    inLog = true
    ns.handleEvent(nil, "QUEST_ACCEPTED", 201)
    timers = {}
    ns.RewardUpgrades.get(201)
    expectEqual(calls, 2, "both rewards scored after completion")
    expectEqual(ns.RewardUpgrades.get(201).row.gain, 0.2, "active reward marked")
    expectEqual(ns.RewardUpgrades.get(202).row.gain, 0.2, "available reward marked")
    ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", 201, true)
    expectEqual(#timers, 0, "duplicate completion does not retry")
    C_Item, C_Timer.After = oldItem, oldAfter
    ns.Prices.requestItem = realRequest
    GetQuestLogItemLink, GetNumQuestLogRewards, GetNumQuestLogChoices = oldLink, oldRewardCount, oldChoiceCount
    ForeverLevelingBiS_API = nil
end)

test("synchronous item data completion sees the pending reward snapshot", function()
    local ns = createAddon()
    local oldItem, oldAfter = C_Item, C_Timer.After
    local oldLink, oldRewardCount, oldChoiceCount = GetQuestLogItemLink, GetNumQuestLogRewards, GetNumQuestLogChoices
    local ready, timers, requests, redraws = false, {}, 0, 0
    local realRequest = ns.Prices.requestItem
    C_Timer.After = function(_, callback)
        timers[#timers + 1] = callback
    end
    C_Item = {}
    ns.QuestState.isInLog = function()
        return true
    end
    ns.QuestState.getRewards = function()
        return { items = {}, choices = { { itemId = 42, rewardType = "choice", index = 1 } }, isInLog = true }
    end
    ns.Spoilers.isActive = function()
        return false
    end
    GetNumQuestLogRewards = function()
        return 0
    end
    GetNumQuestLogChoices = function()
        return 1
    end
    GetQuestLogItemLink = function()
        return ready and "item:42:actual" or nil
    end
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return { {} }
        end,
        OnChanged = function() end,
        GetGain = function(link)
            expectEqual(link, "item:42:actual", "active actual link")
            return 0.2
        end,
    }
    ns.queueRefresh = function()
        redraws = redraws + 1
    end
    ns.Prices.requestItem = function(id)
        requests = requests + 1
        ready = true
        ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", id, true)
    end
    expectEqual(ns.RewardUpgrades.get(201), nil, "initial snapshot is unresolved")
    expectEqual(requests, 1, "item requested once")
    expectEqual(#timers, 1, "synchronous completion schedules deferred retry")
    timers[1]()
    expectEqual(redraws, 1, "deferred retry redraws")
    expectEqual(ns.RewardUpgrades.get(201).row.gain, 0.2, "completed reward is cached")
    C_Item, C_Timer.After = oldItem, oldAfter
    ns.Prices.requestItem = realRequest
    GetQuestLogItemLink, GetNumQuestLogRewards, GetNumQuestLogChoices = oldLink, oldRewardCount, oldChoiceCount
    ForeverLevelingBiS_API = nil
end)

test("synchronous reward completion does not retry while comparison gear is pending", function()
    local ns = createAddon()
    local oldItem, oldAfter = C_Item, C_Timer.After
    local oldLink, oldRewardCount, oldChoiceCount = GetQuestLogItemLink, GetNumQuestLogRewards, GetNumQuestLogChoices
    local ready, comparisonReady, timers, requests, scores, redraws = false, false, {}, 0, 0, 0
    C_Timer.After = function(_, callback)
        timers[#timers + 1] = callback
    end
    C_Item = {
        RequestLoadItemDataByID = function(id)
            requests = requests + 1
            ready = true
            ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", id, true)
        end,
    }
    ns.QuestState.isInLog = function()
        return true
    end
    ns.QuestState.getRewards = function()
        return { items = {}, choices = { { itemId = 42, rewardType = "choice", index = 1 } }, isInLog = true }
    end
    ns.Spoilers.isActive = function()
        return false
    end
    GetNumQuestLogRewards = function()
        return 0
    end
    GetNumQuestLogChoices = function()
        return 1
    end
    GetQuestLogItemLink = function()
        return ready and "item:42:actual" or nil
    end
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return { {} }
        end,
        OnChanged = function() end,
        GetGain = function()
            scores = scores + 1
            if not comparisonReady then
                return nil, true
            end
            return 0.2
        end,
    }
    ns.queueRefresh = function()
        redraws = redraws + 1
    end
    expectEqual(ns.RewardUpgrades.get(201), nil, "reward initially unresolved")
    expectEqual(requests, 1, "real loader requests missing reward")
    local processed = 0
    while processed < #timers and processed < 10 do
        processed = processed + 1
        timers[processed]()
    end
    expectEqual(processed, #timers, "synchronous completion settles within bounded timer cycles")
    expectEqual(requests, 1, "pending comparison does not request loaded reward again")
    expectEqual(scores, 1, "comparison scored once")
    local settledTimers = #timers
    comparisonReady = true
    ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", 999, true)
    expectEqual(#timers, settledTimers + 1, "comparison completion schedules recheck")
    timers[settledTimers + 1]()
    expectEqual(redraws, 1, "resolved comparison redraws")
    expectEqual(ns.RewardUpgrades.get(201).row.gain, 0.2, "resolved score is shown")
    expectEqual(requests, 1, "comparison completion did not request reward")
    C_Item, C_Timer.After = oldItem, oldAfter
    GetQuestLogItemLink, GetNumQuestLogRewards, GetNumQuestLogChoices = oldLink, oldRewardCount, oldChoiceCount
    ForeverLevelingBiS_API = nil
end)

test("item data completion retries a pending comparison score", function()
    local ns = createAddon()
    local oldAfter = C_Timer.After
    local realRequest = ns.Prices.requestItem
    local oldLink, oldRewardCount, oldChoiceCount = GetQuestLogItemLink, GetNumQuestLogRewards, GetNumQuestLogChoices
    local waiting, timers, redraws = true, {}, 0
    C_Timer.After = function(_, callback)
        timers[#timers + 1] = callback
    end
    ns.QuestState.isInLog = function()
        return true
    end
    ns.QuestState.getRewards = function()
        return { items = {}, choices = { { itemId = 42, rewardType = "choice", index = 1 } }, isInLog = true }
    end
    ns.Spoilers.isActive = function()
        return false
    end
    GetNumQuestLogRewards = function()
        return 0
    end
    GetNumQuestLogChoices = function()
        return 1
    end
    GetQuestLogItemLink = function()
        return "item:42:actual"
    end
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return { {} }
        end,
        OnChanged = function() end,
        GetGain = function()
            if waiting then
                return nil, true
            end
            return 0.2
        end,
    }
    ns.Prices.requestItem = function() end
    ns.queueRefresh = function()
        redraws = redraws + 1
    end
    expectEqual(ns.RewardUpgrades.get(201), nil, "comparison is pending")
    ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", 999, false)
    expectEqual(#timers, 0, "failed comparison does not retry")
    ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", 999, true)
    expectEqual(#timers, 1, "comparison completion schedules retry")
    waiting = false
    timers[1]()
    expectEqual(redraws, 1, "comparison completion redraws")
    expectEqual(ns.RewardUpgrades.get(201).row.gain, 0.2, "resolved score is shown")
    ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", 999, true)
    expectEqual(#timers, 1, "duplicate comparison completion does not retry")
    C_Timer.After = oldAfter
    ns.Prices.requestItem = realRequest
    GetQuestLogItemLink, GetNumQuestLogRewards, GetNumQuestLogChoices = oldLink, oldRewardCount, oldChoiceCount
    ForeverLevelingBiS_API = nil
end)

test("reward groups rank independently and defer unresolved choices", function()
    local ns = createAddon()
    local rewards = {
        items = { { itemId = 10, rewardType = "reward", index = 1 } },
        choices = {
            { itemId = 11, rewardType = "choice", index = 1 },
            { itemId = 12, rewardType = "choice", index = 2 },
        },
        isInLog = true,
    }
    local scores, waiting, missingLink, changed = {}, nil, nil, nil
    local lines = { { icon = "main" }, { icon = "off-two" }, { icon = "off-three" } }
    ns.QuestState.isInLog = function()
        return true
    end
    ns.QuestState.getRewards = function()
        return rewards
    end
    ns.Spoilers.isActive = function()
        return false
    end
    GetNumQuestLogRewards = function()
        return 1
    end
    GetNumQuestLogChoices = function()
        return 2
    end
    GetQuestLogItemLink = function(kind, index)
        local key = kind .. ":" .. index
        if key ~= missingLink then
            return key
        end
    end
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return lines
        end,
        OnChanged = function(callback)
            changed = callback
        end,
        GetGain = function(link, line)
            if waiting == link .. ":" .. line then
                return nil, true
            end
            return scores[line] and scores[line][link]
        end,
    }
    scores = {
        [1] = { ["reward:1"] = 0.2 },
        [2] = { ["reward:1"] = 0.9, ["choice:1"] = 0.3, ["choice:2"] = 0.4 },
        [3] = { ["choice:1"] = 0.6, ["choice:2"] = 0.4 },
    }
    local result = ns.RewardUpgrades.get(201)
    expectEqual(result.items["reward:1"].gain, 0.2, "guaranteed main ignores offspec")
    expectEqual(result.items["choice:1"].gain, 0.6, "choice uses largest offspec gain")
    expectEqual(result.items["choice:1"].line, 3, "strongest line retained")
    expectEqual(result.items["choice:2"].line, 2, "equal per-item gains retain earlier line")
    expectEqual(result.best, "choice:1", "choice winner is independent of guaranteed main")
    expectEqual(result.row.icon, "main", "row prefers guaranteed main over larger choice offspec")

    scores = {
        [1] = { ["choice:1"] = 0.1, ["choice:2"] = 0.2 },
        [2] = { ["reward:1"] = 0.5, ["choice:1"] = 0.9 },
    }
    changed()
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.items["reward:1"].gain, 0.5, "guaranteed offspec survives choice main")
    expectEqual(result.items["choice:1"].gain, 0.1, "choice main ignores offspec")
    expectEqual(result.best, "choice:2", "best main choice")
    expectEqual(result.row.icon, "main", "row prefers choice main over guaranteed offspec")

    waiting = "reward:1:1"
    changed()
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.best, "choice:2", "pending guaranteed main does not suppress choice")
    expectEqual(result.items["reward:1"], nil, "pending main defers guaranteed offspec")
    expectEqual(result.row, nil, "pending main withholds an uncertain row winner")
    waiting = "choice:1:1"
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.best, nil, "pending choice main withholds winner")
    expectEqual(result.items["reward:1"].gain, 0.5, "pending choice does not suppress guaranteed offspec")

    waiting = nil
    scores = {
        [1] = { ["reward:1"] = 0.1 },
        [2] = { ["choice:1"] = 0.4, ["choice:2"] = 0.4 },
        [3] = { ["choice:1"] = 0.4 },
    }
    changed()
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.best, "choice:1", "equal choice gains retain earliest choice")
    expectEqual(result.items["choice:1"].line, 2, "equal line gains retain earliest line")
    expectEqual(result.row.icon, "main", "main wins even when offspecs tie at a higher gain")
    scores[1] = {}
    changed()
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.row.icon, "off-two", "equal offspec gains retain earliest line")
    scores[3]["choice:1"] = 0.7
    changed()
    expectEqual(ns.RewardUpgrades.get(201).row.icon, "off-three", "largest offspec wins across rewards")
    scores[1], scores[3]["choice:1"] = { ["reward:1"] = 0.1 }, 0.4
    waiting = "choice:2:2"
    changed()
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.best, nil, "earlier pending offspec can change winner")
    expectEqual(result.row.icon, "main", "settled main row survives pending offspec")
    waiting = "choice:2:3"
    expectEqual(ns.RewardUpgrades.get(201).best, nil, "later pending offspec can change winner")
    scores[1] = {}
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.row, nil, "pending choice offspec withholds offspec row")
    waiting = "reward:1:3"
    expectEqual(ns.RewardUpgrades.get(201).row, nil, "pending guaranteed offspec withholds offspec row")
    scores[1] = { ["reward:1"] = 0.1 }

    waiting, missingLink = nil, "choice:2"
    changed()
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.best, nil, "missing choice link withholds winner")
    expectEqual(result.items["reward:1"].gain, 0.1, "missing choice link leaves guaranteed mark")
    missingLink = nil
    rewards.isLoading = true
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.best, nil, "incomplete reward list withholds winner")
    expectEqual(result.row, nil, "incomplete reward list withholds row winner")
    rewards.isLoading = false
    expectEqual(ns.RewardUpgrades.get(201).best, "choice:1", "winner returns when loading completes")

    rewards.choices = { { rewardType = "choice", index = 1 }, { itemId = 12, rewardType = "choice", index = 2 } }
    changed()
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.best, nil, "unreadable earlier slot withholds winner")
    rewards.choices = { { itemId = 11, rewardType = "choice", index = 1 } }
    GetNumQuestLogChoices = function()
        return 1
    end
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.best, nil, "single selectable upgrade has no best marker")
    expectEqual(result.items["choice:1"].gain, 0.4, "single selectable upgrade keeps its mark")
    ForeverLevelingBiS_API, GetNumQuestLogRewards, GetNumQuestLogChoices, GetQuestLogItemLink = nil, nil, nil, nil
end)

test("reward spec icons accept only texture IDs or paths and v4 does not parse labels", function()
    local ns = createAddon()
    ns.QuestState.isInLog = function()
        return true
    end
    ns.QuestState.getRewards = function()
        return { items = { { itemId = 10, rewardType = "reward", index = 1 } }, choices = {}, isInLog = true }
    end
    ns.Spoilers.isActive = function()
        return false
    end
    GetNumQuestLogRewards = function()
        return 1
    end
    GetNumQuestLogChoices = function()
        return 0
    end
    GetQuestLogItemLink = function()
        return "item:10"
    end
    local line, changed = { label = "|T123:16|t" }, nil
    ForeverLevelingBiS_API = {
        version = 4,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return { line }
        end,
        OnChanged = function(callback)
            changed = callback
        end,
        GetGain = function()
            return 0.2
        end,
    }
    local result = ns.RewardUpgrades.get(201)
    expectEqual(result.row.icon, nil, "v4 label is never parsed as a texture")
    for _, icon in ipairs({ false, {}, "", "  ", 0, -1, math.huge }) do
        line.icon = icon
        changed()
        expectEqual(ns.RewardUpgrades.get(201).row.icon, nil, "malformed icon falls back")
    end
    line.icon = "Interface\\Icons\\custom"
    changed()
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.row.icon, line.icon, "texture path accepted for guaranteed-only row")
    expectEqual(result.items["reward:1"].icon, line.icon, "texture path reaches reward")
    ForeverLevelingBiS_API, GetNumQuestLogRewards, GetNumQuestLogChoices, GetQuestLogItemLink = nil, nil, nil, nil
end)

test("built-in resumes callbacks and deferred retries after same-id takeover", function()
    local ns = createAddon()
    local waiting, gain, changed = false, 0.2, nil
    ns.QuestState.isInLog = function()
        return true
    end
    ns.QuestState.getRewards = function()
        return { items = {}, choices = { { itemId = 42, rewardType = "choice", index = 1 } }, isInLog = true }
    end
    ns.Spoilers.isActive = function()
        return false
    end
    GetNumQuestLogRewards = function()
        return 0
    end
    GetNumQuestLogChoices = function()
        return 1
    end
    GetQuestLogItemLink = function()
        return "item:42"
    end
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return { {} }
        end,
        OnChanged = function(callback)
            changed = callback
        end,
        GetGain = function()
            return gain, waiting
        end,
    }
    expectEqual(ns.RewardUpgrades.get(201).items["choice:1"].gain, 0.2, "built-in initially active")
    local registered = OneMoreQuestAPI.GetInterface(1).RegisterIntegration({
        id = "ForeverLevelingBiS",
        by = "ForeverLevelingBiS",
        providers = {
            prices = {
                getPrice = function()
                    return nil
                end,
            },
        },
    })
    expectEqual(registered, true, "same-id external integration registered")
    local own = ns.Integrations.get("OneMoreQuest:ForeverLevelingBiS")
    expectEqual(ns.Integrations.getState(own), "replaced", "built-in stands aside")
    ns.Integrations.setEnabled("ForeverLevelingBiS", false)
    expectEqual(ns.Integrations.getState(own), "active", "built-in resumes")
    ns.RewardUpgrades.get(201)
    local redraws, retry = 0, nil
    ns.isLoggedIn = true
    ns.queueRefresh = function()
        redraws = redraws + 1
    end
    local after = C_Timer.After
    C_Timer.After = function(_, callback)
        retry = callback
    end
    gain = 0.3
    changed()
    expectEqual(type(retry), "function", "resumed callback schedules recheck")
    retry()
    expectEqual(redraws, 1, "changed callback redraws")
    expectEqual(ns.RewardUpgrades.get(201).items["choice:1"].gain, 0.3, "updated score drawn")
    waiting = true
    changed()
    retry()
    redraws, retry = 0, nil
    ns.handleEvent(nil, "GET_ITEM_INFO_RECEIVED", 999, true)
    expectEqual(type(retry), "function", "comparison item schedules retry")
    waiting, gain = false, 0.4
    retry()
    expectEqual(redraws, 1, "comparison item completion redraws resumed built-in")
    expectEqual(ns.RewardUpgrades.get(201).items["choice:1"].gain, 0.4, "completed score drawn")
    C_Timer.After = after
    ForeverLevelingBiS_API, GetNumQuestLogRewards, GetNumQuestLogChoices, GetQuestLogItemLink = nil, nil, nil, nil
end)

test("deferred score retries guard errors and continue with other quests", function()
    local ns = createAddon()
    local waiting, failing, changed = true, false, nil
    ns.QuestState.isInLog = function(id)
        return id == 201 or id == 202
    end
    ns.QuestState.getRewards = function(id)
        return { items = {}, choices = { { itemId = id, rewardType = "choice", index = 1 } }, isInLog = true }
    end
    ns.Spoilers.isActive = function()
        return false
    end
    GetNumQuestLogRewards = function()
        return 0
    end
    GetNumQuestLogChoices = function()
        return 1
    end
    GetQuestLogItemLink = function(_, _, id)
        return "item:" .. id
    end
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return { {} }
        end,
        OnChanged = function(callback)
            changed = callback
        end,
        GetGain = function(link)
            if waiting then
                return nil, true
            end
            if failing and link == "item:201" then
                error("deferred scoring failure")
            end
            return 0.2
        end,
    }
    ns.RewardUpgrades.get(201)
    ns.RewardUpgrades.get(202)
    local after, retry = C_Timer.After
    C_Timer.After = function(_, callback)
        retry = callback
    end
    local redraws = 0
    ns.queueRefresh = function()
        redraws = redraws + 1
    end
    ns.handleEvent(nil, "GET_ITEM_INFO_RECEIVED", 999, true)
    waiting, failing = false, true
    C_Timer.After = after
    retry()
    expectEqual(ns.Integrations.getErrorCount("ForeverLevelingBiS"), 1, "failure counted by provider guard")
    expectEqual(redraws, 1, "other quest still triggers a redraw")
    expectEqual(ns.RewardUpgrades.get(202).items["choice:1"].gain, 0.2, "other quest completed")
    failing = false
    expectEqual(ns.RewardUpgrades.get(201).items["choice:1"].gain, 0.2, "failed snapshot remains retryable")
    ns.isLoggedIn = true
    failing = true
    changed()
    expectEqual(ns.Integrations.getErrorCount("ForeverLevelingBiS"), 2, "callback recheck also uses guard")
    expectEqual(redraws, 1, "error is not mistaken for a successful nil result")
    ForeverLevelingBiS_API, GetNumQuestLogRewards, GetNumQuestLogChoices, GetQuestLogItemLink = nil, nil, nil, nil
end)

test("scoring reads reward data once without reading amounts", function()
    local ns = createAddon()
    local oldHave, oldRewardCount, oldChoiceCount = HaveQuestRewardData, GetNumQuestLogRewards, GetNumQuestLogChoices
    local oldRewardInfo, oldChoiceInfo = GetQuestLogRewardInfo, GetQuestLogChoiceInfo
    local oldXP, oldMoney, oldLink = GetQuestLogRewardXP, GetQuestLogRewardMoney, GetQuestLogItemLink
    local reads = { log = 0, have = 0, rewardCount = 0, choiceCount = 0, rewardInfo = 0, choiceInfo = 0 }
    ns.QuestState.isInLog = function()
        reads.log = reads.log + 1
        return false
    end
    ns.Spoilers.isActive = function()
        return false
    end
    HaveQuestRewardData = function()
        reads.have = reads.have + 1
        return true
    end
    GetNumQuestLogRewards = function()
        reads.rewardCount = reads.rewardCount + 1
        return 1
    end
    GetNumQuestLogChoices = function()
        reads.choiceCount = reads.choiceCount + 1
        return 2
    end
    GetQuestLogRewardInfo = function()
        reads.rewardInfo = reads.rewardInfo + 1
        return "Reward", nil, 1, nil, nil, 10
    end
    GetQuestLogChoiceInfo = function(index)
        reads.choiceInfo = reads.choiceInfo + 1
        if index == 1 then
            return "Choice", nil, 1, nil, nil, 11
        end
        return nil, nil, nil, nil, nil, 12
    end
    GetQuestLogRewardXP = function()
        error("scoring must not read XP")
    end
    GetQuestLogRewardMoney = function()
        error("scoring must not read money")
    end
    GetQuestLogItemLink = function(kind, index)
        return kind .. ":" .. index .. ":actual"
    end
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return { {} }
        end,
        OnChanged = function() end,
        GetGain = function(link)
            return link == "choice:2:actual" and 0.3 or 0.2
        end,
    }
    local result = ns.RewardUpgrades.get(201)
    expectEqual(result.best, "choice:2", "unnamed slot uses its item ID and actual link")
    expectEqual(reads.log, 1, "log checked once")
    expectEqual(reads.have, 1, "availability checked once")
    expectEqual(reads.rewardCount, 1, "reward count checked once")
    expectEqual(reads.choiceCount, 1, "choice count checked once")
    expectEqual(reads.rewardInfo, 1, "reward info checked once")
    expectEqual(reads.choiceInfo, 2, "each choice info checked once")
    local oldItem = C_Item
    C_Item = {
        GetItemInfo = function()
            return "Base item", "item:12"
        end,
    }
    GetQuestLogItemLink = function(kind, index)
        if kind ~= "choice" or index ~= 2 then
            return kind .. ":" .. index .. ":actual"
        end
    end
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    result = ns.RewardUpgrades.get(201)
    expectEqual(result.best, nil, "unnamed slot without its actual link stays unresolved")
    C_Item = oldItem
    HaveQuestRewardData, GetNumQuestLogRewards, GetNumQuestLogChoices = oldHave, oldRewardCount, oldChoiceCount
    GetQuestLogRewardInfo, GetQuestLogChoiceInfo = oldRewardInfo, oldChoiceInfo
    GetQuestLogRewardXP, GetQuestLogRewardMoney, GetQuestLogItemLink = oldXP, oldMoney, oldLink
    ForeverLevelingBiS_API = nil
end)

test("failed reward load stays unavailable to scoring until the game has data", function()
    local ns = createAddon()
    local oldHave, oldRequest = HaveQuestRewardData, C_QuestLog.RequestLoadQuestByID
    local ready, requests = false, 0
    ns.QuestState.isInLog = function()
        return false
    end
    HaveQuestRewardData = function()
        return ready
    end
    C_QuestLog.RequestLoadQuestByID = function()
        requests = requests + 1
    end
    local rewards = ns.QuestState.getRewards(201, { forScoring = true })
    expectEqual(rewards.isLoading, true, "request is pending")
    expectEqual(rewards.isUnavailable, true, "rewards are unavailable")
    ns.handleEvent(nil, "QUEST_DATA_LOAD_RESULT", 201, false)
    rewards = ns.QuestState.getRewards(201, { forScoring = true })
    expectEqual(rewards.isLoading, false, "failed request is no longer pending")
    expectEqual(rewards.isUnavailable, true, "failed or phased quest is still unavailable")
    expectEqual(requests, 1, "failed request is not repeated")
    ready = true
    rewards = ns.QuestState.getRewards(201, { forScoring = true })
    expectEqual(rewards.isUnavailable, false, "later reward data clears unavailable state")
    HaveQuestRewardData, C_QuestLog.RequestLoadQuestByID = oldHave, oldRequest
end)

test("missing reward APIs leave actual reward reader and event comparisons safe", function()
    local ns = createAddon()
    local oldRewardInfo, oldChoiceInfo = GetQuestLogRewardInfo, GetQuestLogChoiceInfo
    local oldRewardCount, oldChoiceCount = GetNumQuestLogRewards, GetNumQuestLogChoices
    local oldLink, oldXP = GetQuestLogItemLink, GetQuestLogRewardXP
    local count, link = 1, "item:42"
    ns.QuestState.isInLog = function()
        return true
    end
    ns.Spoilers.isActive = function()
        return false
    end
    GetNumQuestLogRewards = function()
        return count
    end
    GetNumQuestLogChoices = function()
        return 1
    end
    GetQuestLogRewardInfo, GetQuestLogChoiceInfo = nil, nil
    GetQuestLogItemLink = function()
        return link
    end
    GetQuestLogRewardXP = function()
        return 1
    end
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return { {} }
        end,
        OnChanged = function() end,
        GetGain = function()
            return 0.2
        end,
    }
    local rewards = ns.QuestState.getRewards(201)
    expectEqual(#rewards.items, 0, "missing reward getter returns no readable items")
    expectEqual(#rewards.choices, 0, "missing choice getter returns no readable items")
    expectEqual(ns.RewardUpgrades.get(201), nil, "unreadable slots remain pending")
    local redraws = 0
    ns.registerModule({
        name = "MissingRewardAPIRedrawCounter",
        refresh = function()
            redraws = redraws + 1
            ns.RewardUpgrades.get(201)
        end,
    })
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    local before = redraws
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    expectEqual(redraws, before, "unreadable slots with stable links do not redraw")
    GetQuestLogItemLink = nil
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    expectEqual(redraws, before, "missing link getter does not redraw")
    GetQuestLogItemLink = function()
        return link
    end
    link = "item:43"
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    expectEqual(redraws, before + 1, "available link getter still detects changes")
    before = redraws
    GetNumQuestLogRewards, GetNumQuestLogChoices = nil, nil
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    expectEqual(redraws, before, "missing count getters do not redraw")
    GetNumQuestLogRewards = function()
        return count
    end
    count = 2
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    expectEqual(redraws, before + 1, "available count getter still detects changes")
    GetQuestLogRewardInfo, GetQuestLogChoiceInfo = oldRewardInfo, oldChoiceInfo
    GetNumQuestLogRewards, GetNumQuestLogChoices = oldRewardCount, oldChoiceCount
    GetQuestLogItemLink, GetQuestLogRewardXP, ForeverLevelingBiS_API = oldLink, oldXP, nil
end)

test("quest log update redraws when a reward item id arrives", function()
    local ns = createAddon()
    local itemId, rewardId
    ns.QuestState.isInLog = function()
        return true
    end
    ns.QuestState.getRewards = function()
        return {
            items = { { itemId = rewardId, rewardType = "reward", index = 1 } },
            choices = { { itemId = itemId, rewardType = "choice", index = 1 } },
            isInLog = true,
        }
    end
    ns.Spoilers.isActive = function()
        return false
    end
    GetNumQuestLogRewards = function()
        return 1
    end
    GetNumQuestLogChoices = function()
        return 1
    end
    GetQuestLogItemLink = function()
        return "item:42"
    end
    GetQuestLogChoiceInfo = function()
        return nil, nil, nil, nil, nil, itemId
    end
    GetQuestLogRewardInfo = function()
        return nil, nil, nil, nil, nil, rewardId
    end
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return { {} }
        end,
        OnChanged = function() end,
        GetGain = function()
            return 0.2, false
        end,
    }
    local redraws, drawn = 0, nil
    ns.registerModule({
        name = "ItemIdRewardRedrawCounter",
        refresh = function()
            redraws = redraws + 1
            drawn = ns.RewardUpgrades.get(201)
        end,
    })
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    ns.RewardUpgrades.get(201)
    local before = redraws
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    expectEqual(redraws, before, "unchanged pending reward does not redraw")
    rewardId = 43
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    expectEqual(redraws, before + 1, "guaranteed reward id arrival redraws")
    before = redraws
    itemId = 42
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    expectEqual(redraws, before + 1, "item id arrival redraws with unchanged link and count")
    expectEqual(drawn and drawn.items["choice:1"].gain, 0.2, "redraw shows the upgrade")
    before = redraws
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    expectEqual(redraws, before, "unchanged settled reward does not redraw")
    GetQuestLogRewardInfo = nil
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    expectEqual(redraws, before, "missing reward info does not use choice info")
    GetQuestLogChoiceInfo = nil
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    expectEqual(redraws, before, "missing optional item info functions do not redraw")
    ForeverLevelingBiS_API, GetNumQuestLogRewards, GetNumQuestLogChoices, GetQuestLogItemLink = nil, nil, nil, nil
end)

test("quest data events refresh only the affected reward snapshot", function()
    local ns = createAddon()
    local itemId, link, waiting = nil, "item:42", true
    ns.QuestState.isInLog = function(id)
        return id == 201
    end
    ns.QuestState.getRewards = function()
        return { items = {}, choices = { { itemId = itemId, rewardType = "choice", index = 1 } }, isInLog = true }
    end
    ns.Spoilers.isActive = function()
        return false
    end
    GetNumQuestLogRewards = function()
        return 0
    end
    GetNumQuestLogChoices = function()
        return 1
    end
    GetQuestLogItemLink = function()
        return link
    end
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return { {} }
        end,
        OnChanged = function() end,
        GetGain = function()
            return 0.2, waiting
        end,
    }
    local redraws, drawn = 0, nil
    ns.registerModule({
        name = "QuestDataRewardRedrawCounter",
        refresh = function()
            redraws = redraws + 1
            drawn = ns.RewardUpgrades.get(201)
        end,
    })
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    ns.RewardUpgrades.get(201)
    local before = redraws
    ns.handleEvent(nil, "QUEST_DATA_LOAD_RESULT", 999, true)
    ns.handleEvent(nil, "QUEST_DATA_LOAD_RESULT", 201, false)
    expectEqual(redraws, before, "unrelated and failed quest data do not redraw")
    itemId, waiting = 42, false
    ns.handleEvent(nil, "QUEST_DATA_LOAD_RESULT", 201, true)
    expectEqual(redraws, before + 1, "item id arrival redraws despite unchanged link and count")
    expectEqual(drawn and drawn.items["choice:1"].gain, 0.2, "redraw shows the completed reward")
    before = redraws
    ns.handleEvent(nil, "QUEST_DATA_LOAD_RESULT", 201, true)
    expectEqual(redraws, before, "unchanged settled quest data does not redraw")
    ns.handleEvent(nil, "GET_ITEM_INFO_RECEIVED", 42, true)
    expectEqual(redraws, before, "settled item arrival does not redraw")
    link = "item:42:changed"
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    expectEqual(redraws, before + 1, "settled item arrival preserves snapshot for later log update")

    waiting = true
    link = "item:42:pending"
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    ns.handleEvent(nil, "QUEST_DATA_LOAD_RESULT", 999, true)
    before = redraws
    ns.handleEvent(nil, "GET_ITEM_INFO_RECEIVED", 42, false)
    expectEqual(redraws, before, "failed item arrival does not redraw")
    before = redraws
    link = "item:42:new"
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    expectEqual(redraws, before + 1, "failed item arrival preserves pending snapshot for later log update")
    before = redraws
    waiting = false
    ns.handleEvent(nil, "QUEST_DATA_LOAD_RESULT", 201, true)
    expectEqual(redraws, before + 1, "pending score completion redraws with unchanged item data")
    expectEqual(drawn and drawn.items["choice:1"].gain, 0.2, "redraw shows resolved score")
    ForeverLevelingBiS_API, GetNumQuestLogRewards, GetNumQuestLogChoices, GetQuestLogItemLink = nil, nil, nil, nil
end)

test("pending reward completion redraws through quest and item events", function()
    local ns = createAddon()
    local link, pending = nil, true
    ns.QuestState.isInLog = function()
        return true
    end
    ns.QuestState.getRewards = function()
        return { items = {}, choices = { { itemId = 42, rewardType = "choice", index = 1 } }, isInLog = true }
    end
    ns.Spoilers.isActive = function()
        return false
    end
    GetNumQuestLogRewards = function()
        return 0
    end
    GetNumQuestLogChoices = function()
        return 1
    end
    GetQuestLogItemLink = function()
        return link
    end
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return { {} }
        end,
        OnChanged = function() end,
        GetGain = function()
            return pending and nil or 0.2, pending
        end,
    }
    local redraws = 0
    ns.registerModule({
        name = "PendingRewardRedrawCounter",
        refresh = function()
            redraws = redraws + 1
            ns.RewardUpgrades.get(201)
        end,
    })
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    ns.RewardUpgrades.get(201)
    local before = redraws
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    expectEqual(redraws, before, "unchanged pending reward does not redraw")
    link = "item:42"
    ns.handleEvent(nil, "QUEST_LOG_UPDATE")
    expectEqual(redraws, before + 1, "pending reward link arrival redraws")
    before = redraws
    local after, retry, scheduled = C_Timer.After, nil, 0
    C_Timer.After = function(_, callback)
        retry = callback
        scheduled = scheduled + 1
    end
    ns.handleEvent(nil, "GET_ITEM_INFO_RECEIVED", 999, false)
    expectEqual(scheduled, 0, "failed item event does not retry")
    ns.handleEvent(nil, "GET_ITEM_INFO_RECEIVED", 999, true)
    ns.handleEvent(nil, "GET_ITEM_INFO_RECEIVED", 998, true)
    expectEqual(scheduled, 1, "a burst coalesces into one retry")
    expectEqual(type(retry), "function", "successful item event defers the score retry")
    C_Timer.After = after
    retry()
    expectEqual(redraws, before, "unrelated item with unchanged pending score does not redraw")
    retry = nil
    C_Timer.After = function(_, callback)
        retry = callback
    end
    ns.handleEvent(nil, "GET_ITEM_INFO_RECEIVED", 999, true)
    expectEqual(redraws, before, "no redraw before FLB can process the event")
    pending = false
    C_Timer.After = after
    retry()
    expectEqual(redraws, before + 1, "compared item completion redraws without an FLB callback")
    expectEqual(ns.RewardUpgrades.get(201).items["choice:1"].gain, 0.2, "completed reward is shown")
    before = redraws
    ns.handleEvent(nil, "GET_ITEM_INFO_RECEIVED", 42, true)
    expectEqual(redraws, before, "settled legacy event does not redraw")
    ns.handleEvent(nil, "GET_ITEM_INFO_RECEIVED", 42, true)
    expectEqual(redraws, before, "repeated item event does not redraw")
    pending = true
    ns.handleEvent(nil, "QUEST_DATA_LOAD_RESULT", 201, true)
    ns.RewardUpgrades.get(201)
    before = redraws
    local delay, slow
    C_Timer.After = function(seconds, callback)
        delay, slow = seconds, callback
    end
    ns.handleEvent(nil, "GET_ITEM_INFO_RECEIVED", 42, true)
    expectEqual(delay, 0, "overlapping reward and compared item defers the comparison retry")
    pending = false
    C_Timer.After = after
    slow()
    expectEqual(redraws, before + 1, "deferred retry sees the completed comparison")
    ForeverLevelingBiS_API, GetNumQuestLogRewards, GetNumQuestLogChoices, GetQuestLogItemLink = nil, nil, nil, nil
end)
test("item data completion retries pending rewards and comparison scores", function()
    local ns = createAddon()
    local link, waiting, requested, retry, redraws = nil, true, 0, nil, 0
    ns.QuestState.isInLog = function()
        return true
    end
    ns.QuestState.getRewards = function()
        return { items = {}, choices = { { itemId = 42, rewardType = "choice", index = 1 } }, isInLog = true }
    end
    ns.Spoilers.isActive = function()
        return false
    end
    GetNumQuestLogRewards = function()
        return 0
    end
    GetNumQuestLogChoices = function()
        return 1
    end
    GetQuestLogItemLink = function()
        return link
    end
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return { {} }
        end,
        OnChanged = function() end,
        GetGain = function()
            return waiting and nil or 0.2, waiting
        end,
    }
    ns.Prices.requestItem = function(itemId)
        expectEqual(itemId, 42, "request the missing reward")
        requested = requested + 1
    end
    ns.queueRefresh = function()
        redraws = redraws + 1
    end
    local after = C_Timer.After
    C_Timer.After = function(_, callback)
        retry = callback
    end
    expectEqual(ns.RewardUpgrades.get(201), nil, "missing reward starts pending")
    expectEqual(requested, 1, "missing reward requested once")
    ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", 42, false)
    expectEqual(retry, nil, "failed reward completion does not retry")
    link = "item:42"
    ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", 42, true)
    expectEqual(type(retry), "function", "reward completion schedules a retry")
    retry()
    expectEqual(redraws, 0, "comparison still pending")
    expectEqual(requested, 1, "comparison-only pending does not request the reward")
    retry = nil
    ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", 999, false)
    expectEqual(retry, nil, "failed comparison completion does not retry")
    ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", 999, true)
    expectEqual(type(retry), "function", "comparison completion schedules a retry")
    waiting = false
    retry()
    expectEqual(redraws, 1, "comparison completion redraws")
    expectEqual(ns.RewardUpgrades.get(201).items["choice:1"].gain, 0.2, "resolved upgrade appears")
    expectEqual(requested, 1, "loaded reward was not requested again")
    C_Timer.After = after
    ForeverLevelingBiS_API, GetNumQuestLogRewards, GetNumQuestLogChoices, GetQuestLogItemLink = nil, nil, nil, nil
end)

test("synchronous reward completion finds the pending snapshot", function()
    local ns = createAddon()
    local link, retry, requests, redraws = nil, nil, 0, 0
    ns.QuestState.isInLog = function()
        return true
    end
    ns.QuestState.getRewards = function()
        return { items = {}, choices = { { itemId = 42, rewardType = "choice", index = 1 } }, isInLog = true }
    end
    ns.Spoilers.isActive = function()
        return false
    end
    GetNumQuestLogRewards = function()
        return 0
    end
    GetNumQuestLogChoices = function()
        return 1
    end
    GetQuestLogItemLink = function()
        return link
    end
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return { {} }
        end,
        OnChanged = function() end,
        GetGain = function()
            return 0.2
        end,
    }
    ns.Prices.requestItem = function()
        requests = requests + 1
        link = "item:42"
        ns.handleEvent(nil, "ITEM_DATA_LOAD_RESULT", 42, true)
    end
    ns.queueRefresh = function()
        redraws = redraws + 1
    end
    local after = C_Timer.After
    C_Timer.After = function(_, callback)
        retry = callback
    end
    expectEqual(ns.RewardUpgrades.get(201), nil, "first evaluation is pending")
    expectEqual(requests, 1, "missing item requested")
    expectEqual(type(retry), "function", "synchronous completion sees the snapshot")
    retry()
    expectEqual(redraws, 1, "synchronous completion redraws")
    expectEqual(ns.RewardUpgrades.get(201).items["choice:1"].gain, 0.2, "completed reward is shown")
    C_Timer.After = after
    ForeverLevelingBiS_API, GetNumQuestLogRewards, GetNumQuestLogChoices, GetQuestLogItemLink = nil, nil, nil, nil
end)
