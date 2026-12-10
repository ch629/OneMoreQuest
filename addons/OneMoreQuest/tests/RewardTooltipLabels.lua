-- Tests: spec labels in reward strip and final chain prize tooltips.

local function openWindow(ns)
    ns.Spoilers.create()
    ns.Tracker.create()
    ns.Log.create()
    ns.MapDock.create()
    ns.MapDock.apply()
    ns.Log.toggle()
end

local function captureTooltip()
    local lines = {}
    local addLine = rawget(GameTooltip, "AddLine")
    GameTooltip.AddLine = function(_, text)
        lines[#lines + 1] = text
    end
    return function(button, isStrip)
        lines = {}
        if isStrip then
            button:GetScript("OnEnter")(button)
        else
            button.handleEnter(button, button.data)
        end
        return table.concat(lines, "\n")
    end, function()
        GameTooltip.AddLine = addLine
    end
end

local function has(text, part)
    return text:find(part, 1, true) ~= nil
end

test("reward strip tooltips name the off-spec and clear pooled labels", function()
    local ns, state = createAddon()
    setQuest(state, 101, false)
    openWindow(ns)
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
    local tooltip, restore = captureTooltip()
    local text = tooltip(button, true)
    expectEqual(has(text, "Off-spec |cffff0000Fury|r score: +0.2"), true, "named off-spec score")
    expectEqual(has(text, "Best upgrade choice"), true, "best choice remains marked")

    mark.label = ""
    ns.Log.refresh()
    text = tooltip(button, true)
    expectEqual(has(text, "Off-spec score: +0.2"), true, "empty label uses generic score")
    expectEqual(has(text, "Fury"), false, "old label is not retained")
    mark.label = nil
    ns.Log.refresh()
    expectEqual(has(tooltip(button, true), "Off-spec score: +0.2"), true, "missing label uses generic score")
    mark.label = {}
    ns.Log.refresh()
    expectEqual(has(tooltip(button, true), "Off-spec score: +0.2"), true, "malformed label uses generic score")

    mark.line, mark.label = 1, "Fury"
    ns.Log.refresh()
    text = tooltip(button, true)
    expectEqual(has(text, "Main spec score: +0.2"), true, "main spec uses its own score line")
    expectEqual(has(text, "Fury"), false, "main spec does not show off-spec name")

    rewards.choices, rewards.money = {}, 100
    ns.Log.refresh()
    expectEqual(ns.LogState.rewardsBlock.icons[1], button, "money reuses reward icon")
    expectEqual(rawget(button, "upgradeLabel"), nil, "money clears pooled label")
    expectEqual(rawget(button, "upgradeGain"), nil, "money clears pooled score")
    restore()
end)

test("final chain prize tooltips name the off-spec and clear pooled labels", function()
    local ns, state = createAddon()
    setQuest(state, 101, false)
    openWindow(ns)
    local item = { name = "Final choice", itemId = 42, questId = 103, rewardType = "choice", index = 1 }
    local mark = { gain = 0.3, line = 3, label = "Protection" }
    ns.QuestState.getRewards = function(id)
        return { experience = 0, money = 0, items = {}, choices = id == 103 and { item } or {} }
    end
    ns.RewardUpgrades.get = function(id)
        if id == 103 then
            return { items = { ["choice:1"] = mark }, best = "choice:1" }
        end
    end
    local canvas = ns.Log.getPageCanvas()
    local function redraw()
        ns.Log.selectQuest(101)
        ns.Log.refresh()
        for index = 1, canvas.pools.buttons.usedCount do
            local button = canvas.pools.buttons[index]
            if type(button.data) == "table" and button.data.item == item then
                return button
            end
        end
    end
    local button = redraw()
    expectEqual(button ~= nil, true, "final reward button exists")
    expectEqual(rawget(button, "upgradeGain"), nil, "canvas button has no gain field")
    expectEqual(rawget(button, "upgradeLine"), nil, "canvas button has no line field")
    expectEqual(rawget(button, "upgradeLabel"), nil, "canvas button has no label field")
    expectEqual(rawget(button, "isBestUpgrade"), nil, "canvas button has no best field")
    local tooltip, restore = captureTooltip()
    local text = tooltip(button, false)
    expectEqual(has(text, "Off-spec Protection score: +0.3"), true, "named final off-spec score")
    expectEqual(has(text, "Best upgrade choice"), true, "final choice remains marked best")

    mark.label = nil
    expectEqual(redraw(), button, "final prize reuses its button")
    text = tooltip(button, false)
    expectEqual(has(text, "Off-spec score: +0.3"), true, "missing final label uses generic score")
    expectEqual(has(text, "Protection"), false, "prior final label is not retained")

    mark.line, mark.label = 1, "Protection"
    redraw()
    text = tooltip(button, false)
    expectEqual(has(text, "Main spec score: +0.3"), true, "main final reward uses main score")
    expectEqual(has(text, "Protection"), false, "main final reward omits off-spec name")

    item.questId = 102
    expectEqual(redraw(), button, "unmarked final item reuses its button")
    expectEqual(rawget(button, "upgradeLabel"), nil, "unmarked final item clears pooled label")
    expectEqual(rawget(button, "upgradeGain"), nil, "unmarked final item clears pooled score")
    text = tooltip(button, false)
    expectEqual(has(text, "score:"), false, "unmarked final tooltip has no stale score")
    expectEqual(has(text, "Best upgrade choice"), false, "unmarked final tooltip has no stale best")
    restore()
end)

test("chain prize button data survives reuse across canvas button types", function()
    local ns, state = createAddon()
    setQuest(state, 101, false)
    openWindow(ns)
    local item = { name = "Final choice", itemId = 42, questId = 103, rewardType = "choice", index = 1 }
    local mark = { gain = 0.3, line = 2, label = "Protection", icon = "spec-icon" }
    local marked = true
    ns.QuestState.getRewards = function(id)
        return { experience = 0, money = 0, items = {}, choices = id == 103 and { item } or {} }
    end
    ns.RewardUpgrades.get = function(id)
        if id == 103 and marked then
            return { items = { ["choice:1"] = mark }, best = "choice:1" }
        end
    end
    local canvas = ns.Log.getPageCanvas()
    local function drawPrize()
        canvas:clear()
        ns.LogQuestPage.addChainPrize(0, { 101, 103 }, 1)
        return canvas.pools.buttons[1]
    end
    local clicked, oldClick, oldItem = nil, HandleModifiedItemClick, C_Item
    C_Item = {
        GetItemInfo = function()
            return "Final choice", "item:42"
        end,
    }
    HandleModifiedItemClick = function(link)
        clicked = link
    end
    local tooltip, restore = captureTooltip()
    local button = drawPrize()
    expectEqual(has(tooltip(button, false), "Off-spec Protection score: +0.3"), true, "marked tooltip")
    button:GetScript("OnClick")(button, "LeftButton")
    expectEqual(clicked, "item:42", "prize click passes the reward item")

    canvas:clear()
    local otherData, otherClicked = {}, nil
    local other = canvas:addButton(0, 0, 20, 20, function(data)
        otherClicked = data
    end, otherData, false)
    expectEqual(other, button, "another button type reuses prize button")
    other:GetScript("OnClick")(other, "LeftButton")
    expectEqual(otherClicked, otherData, "other button receives its own data")
    expectEqual(other.handleEnter, false, "other button does not retain prize tooltip")
    for _, key in ipairs({ "upgradeGain", "upgradeLine", "upgradeLabel", "isBestUpgrade" }) do
        expectEqual(rawget(other, key), nil, "other button has no reward field " .. key)
    end

    marked = false
    expectEqual(drawPrize(), button, "unmarked prize reuses other button")
    local text = tooltip(button, false)
    expectEqual(has(text, "score:"), false, "unmarked prize has no score")
    expectEqual(has(text, "Best upgrade choice"), false, "unmarked prize has no best mark")
    clicked = nil
    button:GetScript("OnClick")(button, "LeftButton")
    expectEqual(clicked, "item:42", "unmarked prize click passes the reward item")
    restore()
    HandleModifiedItemClick, C_Item = oldClick, oldItem
end)
