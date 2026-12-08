-- Tests: spec labels in reward strip tooltips.

test("reward strip tooltips name the off-spec and clear pooled labels", function()
    local ns, state = createAddon()
    setQuest(state, 101, false)
    ns.Spoilers.create()
    ns.Tracker.create()
    ns.Log.create()
    ns.MapDock.create()
    ns.MapDock.apply()
    ns.Log.toggle()
    local item = { name = "Choice", itemId = 42, questId = 101, rewardType = "choice", index = 1 }
    local rewards = { experience = 0, money = 0, items = {}, choices = { item } }
    local mark = { gain = 0.2, line = 2, label = "|cffff0000Fury|r" }
    ns.QuestState.getRewards = function()
        return rewards
    end
    ns.RewardUpgrades.get = function()
        return { items = { ["choice:1"] = mark }, best = "choice:1" }
    end
    ns.Log.selectQuest(101)
    ns.Log.refresh()
    local button = ns.LogState.rewardsBlock.icons[1]
    local lines, addLine = {}, rawget(GameTooltip, "AddLine")
    GameTooltip.AddLine = function(_, text)
        lines[#lines + 1] = text
    end
    local function tooltip()
        lines = {}
        button:GetScript("OnEnter")(button)
        return table.concat(lines, "\n")
    end
    local function has(text, part)
        return text:find(part, 1, true) ~= nil
    end
    local text = tooltip()
    expectEqual(has(text, "Off-spec |cffff0000Fury|r score: +0.2"), true, "named off-spec score")
    expectEqual(has(text, "Best upgrade choice"), true, "best choice remains marked")

    mark.label = ""
    ns.Log.refresh()
    text = tooltip()
    expectEqual(has(text, "Off-spec score: +0.2"), true, "empty label uses generic score")
    expectEqual(has(text, "Fury"), false, "old label is not retained")
    mark.label = nil
    ns.Log.refresh()
    expectEqual(has(tooltip(), "Off-spec score: +0.2"), true, "missing label uses generic score")
    mark.label = {}
    ns.Log.refresh()
    expectEqual(has(tooltip(), "Off-spec score: +0.2"), true, "malformed label uses generic score")

    mark.line, mark.label = 1, "Fury"
    ns.Log.refresh()
    text = tooltip()
    expectEqual(has(text, "Main spec score: +0.2"), true, "main spec uses its own score line")
    expectEqual(has(text, "Fury"), false, "main spec does not show off-spec name")

    rewards.choices, rewards.money = {}, 100
    ns.Log.refresh()
    expectEqual(ns.LogState.rewardsBlock.icons[1], button, "money reuses reward icon")
    expectEqual(rawget(button, "upgradeLabel"), nil, "money clears pooled label")
    expectEqual(rawget(button, "upgradeGain"), nil, "money clears pooled score")
    GameTooltip.AddLine = addLine
end)
