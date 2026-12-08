-- Tests: what the quest window tells under each Spoilers choice (its tabs, a quest's page, "Need a hint?").

---Opens the quest window docked beside the map, and catches what its page draws.
---@return function draw Draws the page of a quest of the log (or the window as it is, without one) and returns its text
local function openWindow(ns)
    ns.Spoilers.create()
    ns.Tracker.create()
    ns.Log.create()
    ns.MapDock.create()
    ns.MapDock.apply()
    ns.Log.toggle()
    local canvas = ns.Log.getPageCanvas()
    local texts = {}
    local addText = canvas.addText
    canvas.addText = function(self, text, ...)
        texts[#texts + 1] = tostring(text)
        return addText(self, text, ...)
    end
    return function(questId)
        texts = {}
        if questId then
            ns.Log.selectQuest(questId)
        end
        ns.Log.refresh()
        return table.concat(texts, "\n")
    end
end

local function has(text, part)
    return text:find(part, 1, true) ~= nil
end

---@return table[] rows The data of every button the list drew
local function getListData(ns)
    local canvas, data = ns.Log.getListCanvas(), {}
    for index = 1, canvas.pools.buttons.usedCount or 0 do
        data[#data + 1] = canvas.pools.buttons[index].data
    end
    return data
end

local function isListed(ns, value)
    for _, data in ipairs(getListData(ns)) do
        if data == value then
            return true
        end
    end
    return false
end

test(
    "in Guide the quest window draws exactly as before, and a choice changed and taken back leaves no trace",
    function()
        local ns, state = createAddon()
        setQuest(state, 301, false, { killObjective(2, 12), itemObjective(0, 4) })
        local draw = openWindow(ns)
        local before = draw(301)
        expectEqual(ns.Spoilers.isActive(), false, "nothing held back")
        expectEqual(has(before, "Need a hint?"), false, "no hint offered in Guide")
        expectEqual(has(before, "Turn in to"), true, "the turn-in")
        ns.Spoilers.setPreset("explorer")
        draw(301)
        ns.Spoilers.setPreset("guide")
        expectEqual(draw(301), before, "the same page again")
    end
)

test("objectives: exact as before, rough the zone alone, found the places found, hidden nothing", function()
    local ns, state = createAddon()
    setQuest(state, 201, false, { killObjective(2, 12) })
    local draw = openWindow(ns)
    local exact = draw(201)
    local zoneName = ns.Database.getZoneName(TIRISFAL)
    ns.Spoilers.setChoice("objectives", "rough")
    local rough = draw(201)
    expectEqual(has(rough, zoneName), true, "rough: the zone")
    expectEqual(rough:find(zoneName .. " %d+, %d+") == nil, true, "rough: no spot in it")
    expectEqual(exact:find("%d+, %d+") ~= nil, true, "exact: the spot")
    ns.Spoilers.setChoice("objectives", "found")
    local found = draw(201)
    expectEqual(has(found, "You have not found any yet"), true, "found: nothing yet")
    local memory = ns.Spoilers.getMemory()
    memory.found[201] = { [1] = { { zoneId = TIRISFAL, x = 44.2, y = 31.6 } } }
    found = draw(201)
    expectEqual(has(found, "found by you"), true, "found: the place found")
    expectEqual(has(found, "44, 32"), true, "where")
    ns.Spoilers.setChoice("objectives", "hidden")
    ns.Spoilers.setChoice("turnIn", "hidden") -- (the turn-in's own place aside)
    local hidden = draw(201)
    expectEqual(hidden:find(" %d+, %d+") == nil, true, "hidden: no place")
    expectEqual(has(hidden, "You have not found"), false, "hidden: nothing about finding")
end)

test("drops: names lose their chances, found keeps only creatures that dropped it, hidden names none", function()
    local ns, state = createAddon()
    setQuest(state, 606, false, { itemObjective(0, 4) })
    local draw = openWindow(ns)
    local creature = ns.Database.getNpcField(5002, "name")
    local guide = draw(606)
    expectEqual(has(guide, creature), true, "Guide names the creature")
    ns.Spoilers.setChoice("drops", "names")
    local names = draw(606)
    expectEqual(has(names, creature), true, "names: the creature")
    expectEqual(has(names, "%"), false, "names: no chance")
    ns.Spoilers.setChoice("drops", "found")
    expectEqual(has(draw(606), creature), false, "found: not before it dropped")
    ns.Spoilers.getMemory().drops[7001] = { [5002] = true }
    expectEqual(has(draw(606), creature), true, "found: once it dropped")
    ns.Spoilers.setChoice("drops", "hidden")
    expectEqual(has(draw(606), creature), false, "hidden: none")
end)

test("turn-in: shown as before, met once the finisher was met, hidden the name alone", function()
    local ns, state = createAddon()
    setQuest(state, 201, false, { killObjective(2, 12) })
    local draw = openWindow(ns)
    ns.Spoilers.setChoice("turnIn", "met")
    local page = draw(201)
    expectEqual(has(page, "Not met yet"), true, "not met yet")
    ns.Spoilers.getMemory().met[9002] = true
    page = draw(201)
    expectEqual(has(page, "Not met yet"), false, "met")
    ns.Spoilers.setChoice("turnIn", "hidden")
    page = draw(201)
    expectEqual(has(page, "Turn in to"), true, "the name stays")
    expectEqual(has(page, "Not met yet"), false, "nothing about meeting")
end)

test("chains: count names the steps done and this one, then how many more; hidden has no chain at all", function()
    local ns, state = createAddon()
    state.turnedIn = state.turnedIn or {}
    setQuest(state, 101, false)
    local draw = openWindow(ns)
    local guide = draw(101)
    local nextName = ns.QuestText.getQuestName(102)
    expectEqual(has(guide, nextName), true, "Guide names the next step")
    ns.Spoilers.setChoice("chains", "count")
    local count = draw(101)
    expectEqual(has(count, nextName), false, "count: the next step unnamed")
    expectEqual(has(count, "2 more steps"), true, "count: how many more")
    expectEqual(has(count, "A reward waits at the end of the chain."), true, "count: a reward waits")
    expectEqual(has(count, "Left in the chain:"), false, "count: no prize panel")
    ns.Spoilers.setChoice("chains", "hidden")
    local hidden = draw(101)
    expectEqual(has(hidden, "more steps"), false, "hidden: no count")
    expectEqual(has(hidden, nextName), false, "hidden: no names")
end)

test("rewards: this quest only drops the chain's prize and the experience; hidden drops the rewards block", function()
    local ns, state = createAddon()
    setQuest(state, 101, false)
    local draw = openWindow(ns)
    local getRewards = ns.QuestState.getRewards
    ns.QuestState.getRewards = function()
        return { experience = 450, money = 120, items = {}, choices = {} }
    end
    local block = ns.LogState.rewardsBlock
    local guide = draw(101)
    expectEqual(has(guide, "Left in the chain:"), true, "Guide: the prize panel")
    local guideHeight = block.fullHeight
    expectEqual(guideHeight > 0, true, "Guide: the rewards block")
    ns.Spoilers.setChoice("rewards", "quest")
    expectEqual(has(draw(101), "Left in the chain:"), false, "this quest only: no chain totals")
    expectEqual(block.fullHeight > 0, true, "this quest only: its own rewards")
    ns.Spoilers.setChoice("rewards", "hidden")
    draw(101)
    expectEqual(block.fullHeight, 0, "hidden: no rewards block")
    ns.QuestState.getRewards = getRewards
end)

test("chain prize draws the final quest's upgrade marks and clears them on reuse", function()
    local ns, state = createAddon()
    setQuest(state, 101, false)
    local draw = openWindow(ns)
    local choices = {
        { name = "First", itemId = 41, questId = 103, rewardType = "choice", index = 1 },
        { name = "Second", itemId = 42, questId = 103, rewardType = "choice", index = 2 },
    }
    ns.QuestState.getRewards = function(id)
        return { experience = 0, money = 0, items = {}, choices = id == 103 and choices or {} }
    end
    local calls, pending = {}, false
    ns.RewardUpgrades.get = function(id)
        calls[#calls + 1] = id
        if id == 103 then
            return {
                items = {
                    ["choice:1"] = { gain = 0.1, line = 1, icon = "chain-spec" },
                    ["choice:2"] = { gain = 0.2, line = 2 },
                },
                best = not pending and "choice:2" or nil,
            }
        end
    end
    local canvas, icons, texts = ns.Log.getPageCanvas(), {}, {}
    local addIcon, addText = canvas.addIcon, canvas.addText
    canvas.addIcon = function(self, x, y, size, texture, ...)
        icons[#icons + 1] = tostring(texture)
        return addIcon(self, x, y, size, texture, ...)
    end
    canvas.addText = function(self, text, ...)
        texts[#texts + 1] = tostring(text)
        return addText(self, text, ...)
    end
    local function redraw()
        icons, texts, calls = {}, {}, {}
        draw(101)
        return table.concat(icons, ","), table.concat(texts, ","), table.concat(calls, ",")
    end
    local drawnIcons, drawnText, drawnCalls = redraw()
    expectEqual(has(drawnIcons, "chain-spec"), true, "final choice shows its spec")
    expectEqual(has(drawnText, "+"), true, "missing spec icon has fallback")
    expectEqual(has(drawnText, "Best"), true, "final choice shows best")
    expectEqual(has(drawnCalls, "103"), true, "final quest is scored")
    local button
    for index = 1, canvas.pools.buttons.usedCount do
        local candidate = canvas.pools.buttons[index]
        if type(candidate.data) == "table" and candidate.data.item == choices[2] then
            button = candidate
        end
    end
    expectEqual(button ~= nil, true, "final choice has a button")
    local lines, addLine = {}, rawget(GameTooltip, "AddLine")
    GameTooltip.AddLine = function(_, text)
        lines[#lines + 1] = text
    end
    button.handleEnter(button, button.data)
    expectEqual(has(table.concat(lines, ","), "Off-spec score: +0.2"), true, "tooltip shows off-spec score")
    expectEqual(has(table.concat(lines, ","), "Best upgrade choice"), true, "tooltip shows best choice")
    pending = true
    _, drawnText = redraw()
    expectEqual(has(drawnText, "Best"), false, "pending winner is not shown")
    expectEqual(button.data.isBestUpgrade, false, "pooled button clears prior best")
    choices[2].questId = 102
    pending = false
    _, drawnText = redraw()
    expectEqual(has(drawnText, "Best"), false, "another quest's item never receives the mark")
    expectEqual(button.data.item, choices[2], "same button reused for unmarked item")
    expectEqual(not button.data.upgrade, true, "pooled button clears prior upgrade")
    expectEqual(button.data.isBestUpgrade, false, "pooled button clears best for unmarked item")
    lines = {}
    button.handleEnter(button, button.data)
    expectEqual(has(table.concat(lines, ","), "score:"), false, "unmarked tooltip has no stale score")
    expectEqual(has(table.concat(lines, ","), "Best upgrade choice"), false, "unmarked tooltip has no stale best")
    GameTooltip.AddLine = addLine
    ns.Spoilers.setChoice("rewards", "quest")
    drawnIcons, drawnText, drawnCalls = redraw()
    expectEqual(has(drawnIcons, "chain-spec"), false, "quest-only spoilers hide chain marks")
    expectEqual(has(drawnText, "Best"), false, "reused canvas does not show prior best")
    expectEqual(has(drawnCalls, "103"), false, "hidden chain is not scored")
end)

test("loaded non-active chain rewards refresh their upgrade marks on the quest data event", function()
    local ns, state = createAddon()
    setQuest(state, 101, false)
    local oldHaveRewards, oldLink = HaveQuestRewardData, GetQuestLogItemLink
    local oldRewardCount, oldChoiceCount = GetNumQuestLogRewards, GetNumQuestLogChoices
    local oldChoiceInfo, oldItem = GetQuestLogChoiceInfo, C_Item
    local oldRequest, oldAPI = C_QuestLog.RequestLoadQuestByID, ForeverLevelingBiS_API
    local ready, requests, scores = false, {}, {}
    HaveQuestRewardData = function(id)
        return id ~= 103 or ready
    end
    C_QuestLog.RequestLoadQuestByID = function(id)
        requests[id] = true
    end
    GetNumQuestLogRewards = function()
        return 0
    end
    GetNumQuestLogChoices = function(id)
        return id == 103 and 1 or 0
    end
    GetQuestLogChoiceInfo = function(_, id)
        if id == 103 then
            return "Chain gear", "gear-icon", 1, 2, true, 42
        end
    end
    GetQuestLogItemLink = function()
        return nil
    end
    C_Item = {
        GetItemInfo = function(id)
            if id == 42 and ready then
                return "Chain gear", "item:42:base", 2
            end
        end,
    }
    ForeverLevelingBiS_API = {
        version = 5,
        UPGRADE_GAIN = 0.05,
        GetSpecLines = function()
            return { { icon = "loaded-spec" } }
        end,
        OnChanged = function() end,
        GetGain = function(link, line, opts)
            scores[#scores + 1] = link
            expectEqual(line, 1, "main spec scored")
            expectEqual(opts, nil, "public API receives no options")
            return 0.2
        end,
    }
    local draw = openWindow(ns)
    local canvas, icons = ns.Log.getPageCanvas(), {}
    local addIcon = canvas.addIcon
    canvas.addIcon = function(self, x, y, size, texture, ...)
        icons[#icons + 1] = tostring(texture)
        return addIcon(self, x, y, size, texture, ...)
    end
    draw(101)
    expectEqual(ns.QuestState.isInLog(103), false, "final quest is not active")
    expectEqual(requests[103], true, "unloaded final quest requested")
    expectEqual(#scores, 0, "unloaded reward is not scored")
    expectEqual(has(table.concat(icons, ","), "loaded-spec"), false, "no mark before data arrives")
    icons, ready = {}, true
    ns.handleEvent(nil, "QUEST_DATA_LOAD_RESULT", 103, true)
    expectEqual(scores[#scores], "item:42:base", "event scores the loaded base hyperlink")
    expectEqual(has(table.concat(icons, ","), "loaded-spec"), true, "event redraws chain prize with spec mark")
    HaveQuestRewardData, GetQuestLogItemLink = oldHaveRewards, oldLink
    GetNumQuestLogRewards, GetNumQuestLogChoices = oldRewardCount, oldChoiceCount
    GetQuestLogChoiceInfo, C_Item = oldChoiceInfo, oldItem
    C_QuestLog.RequestLoadQuestByID, ForeverLevelingBiS_API = oldRequest, oldAPI
end)

test("reward upgrade marks follow icons and clear on reuse and hidden rewards", function()
    local ns, state = createAddon()
    setQuest(state, 101, false)
    local draw = openWindow(ns)
    local rewards = {
        experience = 0,
        money = 0,
        items = { { name = "Gear", itemId = 41, questId = 101, rewardType = "reward", index = 1 } },
        choices = { { name = "Choice", itemId = 42, questId = 101, rewardType = "choice", index = 1 } },
    }
    ns.QuestState.getRewards = function()
        return rewards
    end
    ns.RewardUpgrades.get = function()
        return {
            items = {
                ["reward:1"] = { gain = 0.1, line = 1, icon = 123 },
                ["choice:1"] = { gain = 0.2, line = 2, icon = "off-spec" },
            },
            row = { gain = 0.1, line = 1, icon = 123 },
            best = "choice:1",
        }
    end
    draw(101)
    local block = ns.LogState.rewardsBlock
    local first, second = block.icons[1], block.icons[2]
    second.bestUpgrade.GetStringWidth = function()
        return 80
    end
    local firstTexture, secondTexture, firstFallback, secondFallback, bestText
    local firstIconShown, firstEdgeShown, secondIconShown, secondEdgeShown
    first.upgrade.SetShown = function(_, shown)
        firstIconShown = shown
    end
    first.upgradeEdge.SetShown = function(_, shown)
        firstEdgeShown = shown
    end
    second.upgrade.SetShown = function(_, shown)
        secondIconShown = shown
    end
    second.upgradeEdge.SetShown = function(_, shown)
        secondEdgeShown = shown
    end
    first.upgrade.SetTexture = function(_, texture)
        firstTexture = texture
    end
    second.upgrade.SetTexture = function(_, texture)
        secondTexture = texture
    end
    first.upgradeFallback.SetText = function(_, text)
        firstFallback = text
    end
    second.upgradeFallback.SetText = function(_, text)
        secondFallback = text
    end
    second.bestUpgrade.SetText = function(_, text)
        bestText = text
    end
    draw(101)
    expectEqual(firstTexture, 123, "guaranteed upgrade shows its main icon")
    expectEqual(secondTexture, "off-spec", "choice shows its own spec icon")
    expectEqual(firstFallback, "", "icon replaces guaranteed fallback")
    expectEqual(secondFallback, "", "icon replaces best fallback")
    expectEqual(bestText, "Best", "best choice visibly labelled")
    local point, relative, relativePoint = second.bestUpgrade:GetPoint(1)
    expectEqual(point, "TOPLEFT", "best label starts below the reward")
    expectEqual(relative, second, "best label anchored to button")
    expectEqual(relativePoint, "BOTTOMLEFT", "best label does not overlap preceding row")
    local _, _, _, firstX, firstY = first:GetPoint(1)
    local _, _, _, secondX, secondY = second:GetPoint(1)
    expectEqual(secondX > firstX, true, "choice follows guaranteed reward")
    local thirdReward = { name = "Third", itemId = 43, questId = 101, rewardType = "choice", index = 2 }
    rewards.choices[2] = thirdReward
    draw(101)
    local _, _, _, thirdX, thirdY = block.icons[3]:GetPoint(1)
    expectEqual(
        (thirdY == secondY and thirdX >= secondX + 80) or thirdY <= secondY - 50,
        true,
        "long best label reserves space beside or above the next reward"
    )
    expectEqual(firstY >= secondY, true, "wrapped choice does not overlap preceding row")
    rewards.choices[2] = nil
    expectEqual(
        firstIconShown and firstEdgeShown and secondIconShown and secondEdgeShown,
        true,
        "icons and edges shown"
    )
    expectEqual(second.upgradeLine, 2, "choice keeps its spec line")
    ns.RewardUpgrades.get = function()
        return {
            items = { ["reward:1"] = { gain = 0.1, line = 1 }, ["choice:1"] = { gain = 0.2, line = 2 } },
            row = { gain = 0.1, line = 1 },
            best = "choice:1",
        }
    end
    draw(101)
    expectEqual(firstFallback, "+", "missing icon uses old upgrade mark")
    expectEqual(secondFallback, "*", "missing icon uses old best mark")
    expectEqual(bestText, "", "fallback clears icon best label")
    expectEqual(
        firstIconShown or firstEdgeShown or secondIconShown or secondEdgeShown,
        false,
        "fallback hides icons and edges"
    )
    ns.RewardUpgrades.get = function()
        return { items = { ["reward:1"] = { gain = 0.1, line = 1, icon = 123 } } }
    end
    draw(101)
    expectEqual(firstIconShown and firstEdgeShown, true, "icon and edge shown again before money reuse")
    rewards.items, rewards.choices, rewards.money = {}, {}, 100
    draw(101)
    expectEqual(block.icons[1], first, "money reuses first icon")
    expectEqual(firstFallback, "", "reused icon clears mark")
    expectEqual(firstIconShown or firstEdgeShown, false, "money reuse hides icon and edge")
    expectEqual(rawget(first, "upgradeGain"), nil, "reused icon clears tooltip gain")
    expectEqual(rawget(first, "upgradeLine"), nil, "reused icon clears tooltip line")
    expectEqual(first.isBestUpgrade, false, "reused icon clears best choice")
    ns.Spoilers.setChoice("rewards", "hidden")
    draw(101)
    expectEqual(block.fullHeight, 0, "hidden rewards have no strip")
end)

test("pooled best label is measured after clearing its previous width", function()
    local ns, state = createAddon()
    setQuest(state, 101, false)
    local draw = openWindow(ns)
    local reward = { name = "Choice", itemId = 42, questId = 101, rewardType = "choice", index = 1 }
    ns.QuestState.getRewards = function()
        return { experience = 0, money = 0, items = {}, choices = { reward } }
    end
    local best = false
    ns.RewardUpgrades.get = function()
        return { items = { ["choice:1"] = { gain = 0.2, line = 2, icon = 123 } }, best = best and "choice:1" or nil }
    end
    local translate = ns.L
    ns.L = function(key, ...)
        return key == "Best" and "Nejlepší" or translate(key, ...)
    end
    draw(101)
    local button = ns.LogState.rewardsBlock.icons[1]
    local text, width = "", 0
    button.bestUpgrade.SetText = function(_, value)
        text = value
    end
    button.bestUpgrade.SetWidth = function(_, value)
        width = value
    end
    button.bestUpgrade.GetStringWidth = function()
        local natural = text == "Nejlepší" and 80 or 0
        return width == 0 and natural or math.min(width, natural)
    end
    draw(101)
    expectEqual(width, 30, "non-best button constrains its pooled label")
    best = true
    draw(101)
    expectEqual(text, "Nejlepší", "reused button displays localized best label")
    expectEqual(width, 80, "full best label width allocated after reuse")
end)

test("quest row puts its winning profile and upgrade mark beside the title without crowding other marks", function()
    local ns, state = createAddon()
    setQuest(state, 101, false)
    openWindow(ns)
    local canvas = ns.Log.getListCanvas()
    local icons, texts, buttons = {}, {}, {}
    local place = ns.Widgets.place
    ns.Widgets.place = function(region, point, relativeTo, relativePoint, x, y)
        for _, entry in ipairs(texts) do
            if entry.fontString == region then
                entry.x = x
            end
        end
        return place(region, point, relativeTo, relativePoint, x, y)
    end
    local addIcon, addText, addButton, addFramedIcon =
        canvas.addIcon, canvas.addText, canvas.addButton, canvas.addFramedIcon
    canvas.addIcon = function(self, x, y, size, texture, color, level, coords)
        icons[#icons + 1] = { x = x, size = size, texture = texture, coords = coords }
        return addIcon(self, x, y, size, texture, color, level, coords)
    end
    canvas.addText = function(self, text, x, y, options)
        local height, width, fontString = addText(self, text, x, y, options)
        local visible =
            tostring(text):gsub("|T.-|t", "XX"):gsub("|A.-|a", "XX"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        width = #visible * 6
        local entry = { text = text, x = x, width = options.width, drawnWidth = width, fontString = fontString }
        texts[#texts + 1] = entry
        return height, width, fontString
    end
    canvas.addButton = function(self, ...)
        local button = addButton(self, ...)
        buttons[#buttons + 1] = button
        return button
    end
    canvas.addFramedIcon = function()
        error("quest upgrade must not have an item frame")
    end
    local line = {
        title = "Quest",
        level = 10,
        itemTexture = "quest-item",
        chainText = "2/3",
        partyCount = 2,
        rewardUpgrade = { row = { icon = "winning-spec" } },
    }
    local function draw()
        canvas:clear()
        icons, texts, buttons = {}, {}, {}
        ns.LogList.addListQuest(0, 101, line)
        canvas:finish(50)
    end
    local function findIcon(texture)
        for _, icon in ipairs(icons) do
            if icon.texture == texture then
                return icon
            end
        end
    end
    local function findText(text)
        for _, entry in ipairs(texts) do
            if entry.text == text then
                return entry
            end
        end
    end
    draw()
    local title, profile = texts[#texts], findIcon("winning-spec")
    local chevron = findIcon(ns.LogStyle.MEDIA .. "ChevronDown")
    expectEqual(profile.size, 12, "profile keeps its size")
    expectEqual(profile.x, title.x + math.min(title.drawnWidth, title.width) + 4, "profile follows the short title")
    expectEqual(chevron.x, profile.x + 14, "chevron follows the profile")
    expectEqual(chevron.coords[3], 1, "chevron points up")
    expectEqual(findIcon("quest-item") ~= nil, true, "item mark remains")
    expectEqual(findText("2/3") ~= nil, true, "chain mark remains")
    expectEqual(findText("2") ~= nil, true, "party count remains")
    expectEqual(buttons[#buttons].data, 101, "row remains clickable")
    expectEqual(buttons[#buttons].isQuestRow, true, "row remains available to gamepad")
    line.title = string.rep("Long quest title ", 30)
    draw()
    title, profile = texts[#texts], findIcon("winning-spec")
    expectEqual(profile.x, title.x + math.min(title.drawnWidth, title.width) + 4, "profile follows truncated title")
    expectEqual(
        profile.x + 22 <= findIcon(ns.LogStyle.MEDIA .. "GlyphPlayers").x,
        true,
        "long title clears closest party mark"
    )
    line.rewardUpgrade.row.icon = nil
    draw()
    expectEqual(findText("+") ~= nil, true, "missing profile icon keeps legacy plus")
    expectEqual(findIcon(ns.LogStyle.MEDIA .. "ChevronDown"), nil, "fallback has no chevron")
    line.rewardUpgrade.row = nil
    draw()
    expectEqual(findText("+"), nil, "pending winner clears fallback")
    expectEqual(findIcon("winning-spec"), nil, "pending winner clears profile")
    line.rewardUpgrade = nil
    draw()
    expectEqual(findText("+"), nil, "disabled or hidden upgrades draw no marker")
    expectEqual(findIcon(ns.LogStyle.MEDIA .. "ChevronDown"), nil, "pooled chevron is not redrawn")
    local groupInfo, voiceState = ns.QuestState.getGroupInfo, ns.QuestText.getVoiceState
    ns.QuestState.getGroupInfo = function()
        return { size = 3 }
    end
    ns.QuestText.getVoiceState = function()
        return "playing"
    end
    line.title = "Short"
    line.titleMark = ns.Widgets.getDungeonMarkup()
    line.rewardUpgrade = { row = { icon = "winning-spec" } }
    line.canShareWithParty = true
    draw()
    title, profile = findText("[10+] Short"), findIcon("winning-spec")
    local suffix
    for _, entry in ipairs(texts) do
        if entry.text:find("GlyphPlayers", 1, true) then
            suffix = entry
        end
    end
    expectEqual(profile.x, title.x + title.drawnWidth + 4, "profile immediately follows group quest title")
    expectEqual(
        suffix ~= nil and suffix.text:find(line.titleMark, 1, true) ~= nil,
        true,
        "group and dungeon marks remain"
    )
    expectEqual(suffix.x, profile.x + 26, "group and dungeon marks follow upgrade")
    line.title = string.rep("Long quest title ", 30)
    draw()
    profile = findIcon("winning-spec")
    for _, entry in ipairs(texts) do
        if entry.text:find("GlyphPlayers", 1, true) then
            suffix = entry
        end
    end
    expectEqual(suffix.x, profile.x + 26, "long title keeps marks after upgrade")
    expectEqual(
        suffix.x + suffix.drawnWidth <= findIcon(ns.QuestText.VOICE_ICON).x,
        true,
        "marks clear closest voice control"
    )
    line.rewardUpgrade.row.icon = nil
    draw()
    expectEqual(findText("+") ~= nil, true, "group quest retains iconless fallback")
    line.rewardUpgrade = nil
    draw()
    expectEqual(findIcon("winning-spec"), nil, "pooled profile clears on group quest")
    expectEqual(findIcon(ns.LogStyle.MEDIA .. "ChevronDown"), nil, "pooled chevron clears on group quest")
    expectEqual(
        findText(ns.Widgets.formatQuestTitle(10, line.title, { size = 3 }) .. " " .. line.titleMark) ~= nil,
        true,
        "no-upgrade group formatting is unchanged"
    )
    local listWidth = canvas.width
    canvas.width = 150
    line.rewardUpgrade = { row = { icon = "winning-spec" } }
    draw()
    expectEqual(findIcon("winning-spec"), nil, "no upgrade icon overlaps controls when the row is too narrow")
    expectEqual(
        findText(ns.Widgets.formatQuestTitle(10, line.title, { size = 3 }) .. " " .. line.titleMark) ~= nil,
        true,
        "narrow fallback restores the original combined title"
    )
    line.title = ""
    line.itemTexture, line.chainText, line.partyCount, line.canShareWithParty = nil, nil, nil, false
    ns.QuestText.getVoiceState = function()
        return "idle"
    end
    local bothMarks = line.titleMark
    local function assertNarrowFallback(group, dungeon, label)
        ns.QuestState.getGroupInfo = function()
            return group
        end
        line.titleMark = dungeon and bothMarks or nil
        local original = ns.Widgets.formatQuestTitle(10, line.title, group)
        if line.titleMark then
            original = original .. " " .. line.titleMark
        end
        local visible = original:gsub("|T.-|t", "XX"):gsub("|A.-|a", "XX"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        canvas.width = 10 + #visible * 6 + 4 + 10
        draw()
        title = findText(original)
        if title then
            expectEqual(title.drawnWidth <= title.width, true, label .. " fits in restored title")
            expectEqual(findIcon("winning-spec"), nil, label .. " restored without upgrade")
        else
            local mark =
                findText(group and ns.Widgets.formatGroup(group) .. (dungeon and " " .. bothMarks or "") or bothMarks)
            expectEqual(mark ~= nil, true, label .. " stays in a separate suffix")
            expectEqual(findIcon("winning-spec") ~= nil, true, label .. " stays after upgrade")
        end
    end
    assertNarrowFallback({ size = 3 }, false, "group mark")
    assertNarrowFallback(nil, true, "dungeon mark")
    assertNarrowFallback({ size = 3 }, true, "combined marks")
    ns.QuestState.getGroupInfo = function()
        return { size = 3 }
    end
    canvas.width = listWidth
    draw()
    expectEqual(findIcon("winning-spec") ~= nil, true, "pooled icon returns after a narrow row")
    ns.QuestState.getGroupInfo, ns.QuestText.getVoiceState = groupInfo, voiceState
    ns.Widgets.place = place
    canvas.addIcon, canvas.addText, canvas.addButton, canvas.addFramedIcon = addIcon, addText, addButton, addFramedIcon
end)

test("quest row upgrade tooltip follows visible marks and safe ownership through redraws", function()
    local ns, state = createAddon()
    setQuest(state, 101, false)
    local draw = openWindow(ns)
    local upgrade = { row = { icon = "winning-spec" } }
    ns.RewardUpgrades.get = function(id)
        if id == 101 then
            return upgrade
        end
    end
    local canvas = ns.Log.getListCanvas()
    draw(101)
    local function questRow(id)
        for index = 1, canvas.pools.buttons.usedCount do
            local button = canvas.pools.buttons[index]
            if button.isQuestRow and button.data == id then
                return button
            end
        end
    end
    canvas:clear()
    canvas.width = 300
    ns.LogList.addListQuest(0, 101, { title = "Quest", level = 1, rewardUpgrade = upgrade })
    local button = questRow(101)
    expectEqual(button ~= nil, true, "quest row is drawn")
    expectEqual(button.handleEnter == ns.LogActions.handleUpgradeQuestEnter, true, "upgrade handler is installed")

    local lines, owner, focus = {}, nil, button
    local oldFoci = GetMouseFoci
    GetMouseFoci = function()
        return { focus }
    end
    local addLine, setOwner, getOwner, hide =
        rawget(GameTooltip, "AddLine"),
        rawget(GameTooltip, "SetOwner"),
        rawget(GameTooltip, "GetOwner"),
        rawget(GameTooltip, "Hide")
    local isShown, numLines, oldText, oldText2 =
        rawget(GameTooltip, "IsShown"), rawget(GameTooltip, "NumLines"), GameTooltipTextLeft1, GameTooltipTextLeft2
    GameTooltipTextLeft1 = {
        GetText = function()
            return lines[1]
        end,
    }
    GameTooltip.AddLine = function(_, text)
        lines[#lines + 1] = text
    end
    GameTooltip.SetOwner = function(_, value)
        owner, lines = value, {}
    end
    GameTooltip.GetOwner = function()
        return owner
    end
    GameTooltip.Hide = function()
        owner = nil
    end
    GameTooltip.IsShown = function()
        return owner ~= nil
    end
    GameTooltip.NumLines = function()
        return #lines
    end
    GameTooltipTextLeft2 = {
        GetText = function()
            return lines[2]
        end,
    }
    local refreshes = 0
    ns.MapPins.queueHoverRefresh = function()
        refreshes = refreshes + 1
    end
    button.IsVisible = function()
        return true
    end
    button.IsMouseOver = function()
        return true
    end
    button:GetScript("OnEnter")(button)
    expectEqual(lines[#lines], "Quest reward upgrade", "upgrade mark explained")
    expectEqual(owner, button, "tooltip belongs to the row")
    local queued = refreshes
    ns.LogActions.hideUpgradeQuestTooltip()
    canvas:clear()
    ns.LogList.addListQuest(0, 101, { title = "Quest", level = 1, rewardUpgrade = upgrade })
    ns.LogActions.restoreUpgradeQuestTooltip(canvas)
    expectEqual(owner, button, "redraw restores the hovered row's tooltip")
    expectEqual(refreshes, queued, "redraw does not queue an unchanged map hover")

    lines = { "Another addon's tooltip" }
    ns.LogActions.hideUpgradeQuestTooltip()
    ns.LogActions.restoreUpgradeQuestTooltip(canvas)
    expectEqual(owner, button, "another tooltip anchored to the row is not hidden")
    expectEqual(lines[1], "Another addon's tooltip", "another tooltip is not replaced")
    lines = { "Quest reward upgrade", "Another addon's line" }
    ns.LogActions.hideUpgradeQuestTooltip()
    expectEqual(owner, nil, "an augmented upgrade tooltip is hidden")
    owner, lines = button, { "Another addon's line", "Quest reward upgrade" }
    ns.LogActions.hideUpgradeQuestTooltip()
    expectEqual(owner, nil, "a prepended line does not hide the stale upgrade tooltip")
    owner, lines = button, { "Quest reward upgrade" }
    owner, GameTooltipTextLeft1 = button, nil
    ns.LogActions.hideUpgradeQuestTooltip()
    expectEqual(owner, nil, "missing tooltip text is hidden rather than leaked")
    owner = button
    GameTooltipTextLeft1 = {
        GetText = function()
            error("tooltip text is inaccessible")
        end,
    }
    ns.LogActions.hideUpgradeQuestTooltip()
    expectEqual(owner, nil, "inaccessible tooltip text is hidden rather than leaked")
    GameTooltipTextLeft1 = {
        GetText = function()
            return lines[1]
        end,
    }
    button.IsMouseOver = function()
        return false
    end
    ns.LogActions.restoreUpgradeQuestTooltip(canvas)
    expectEqual(owner, nil, "moving away prevents restoration")
    expectEqual(ns.LogState.hoveredQuestIds[ns.LogState.selectedTab], nil, "moving away clears the map hover")
    button.IsMouseOver = function()
        return true
    end
    ns.LogActions.restoreUpgradeQuestTooltip(canvas)
    expectEqual(owner, button, "mouse focus restores the tooltip")

    local control = {}
    focus, owner = control, control
    ns.LogActions.restoreUpgradeQuestTooltip(canvas)
    expectEqual(owner, control, "another control's tooltip is not replaced")
    expectEqual(ns.LogState.hoveredQuestIds[ns.LogState.selectedTab], nil, "another control clears the map hover")
    focus = button
    ns.LogActions.restoreUpgradeQuestTooltip(canvas)
    expectEqual(owner, control, "another visible tooltip is not replaced over a marked row")
    button:GetScript("OnEnter")(button)
    expectEqual(owner, control, "entering a marked row does not replace another tooltip")
    button:GetScript("OnLeave")(button)
    expectEqual(owner, control, "leaving a marked row preserves another control's tooltip")
    expectEqual(ns.LogState.hoveredQuestIds[ns.LogState.selectedTab], nil, "leaving clears the map hover")
    owner, lines = button, { "Another addon's tooltip" }
    button:GetScript("OnLeave")(button)
    expectEqual(owner, button, "leaving preserves a foreign tooltip anchored to the row")
    owner, lines = button, { "Quest reward upgrade" }
    button:GetScript("OnLeave")(button)
    expectEqual(owner, nil, "leaving hides the row's own upgrade tooltip")
    local otherRow = { handleEnter = ns.LogActions.handleUpgradeQuestEnter }
    owner, lines = otherRow, { "Quest reward upgrade" }
    button:GetScript("OnLeave")(button)
    expectEqual(owner, otherRow, "leaving does not hide another row's upgrade tooltip")

    owner, lines, upgrade = nil, {}, nil
    button:GetScript("OnEnter")(button)
    expectEqual(#lines, 0, "a score disappearing before redraw has no tooltip")
    upgrade = { row = {} }
    button:GetScript("OnEnter")(button)
    expectEqual(lines[#lines], "Quest reward upgrade", "fallback mark has a tooltip")
    ns.Spoilers.setChoice("rewards", "hidden")
    lines = {}
    button:GetScript("OnEnter")(button)
    expectEqual(#lines, 0, "hidden rewards are not revealed before redraw")
    ns.LogActions.hideUpgradeQuestTooltip()
    expectEqual(owner, nil, "hiding rewards clears the tooltip on redraw")
    ns.Spoilers.setChoice("rewards", "shown")

    local width = canvas.width
    local markerVisible = false
    local addIcon, addText = canvas.addIcon, canvas.addText
    canvas.addIcon = function(self, x, y, size, texture, ...)
        markerVisible = markerVisible or texture == "winning-spec"
        return addIcon(self, x, y, size, texture, ...)
    end
    canvas.addText = function(self, text, ...)
        markerVisible = markerVisible or text == "+"
        return addText(self, text, ...)
    end
    local function checkRow(line, rowWidth, marked, label)
        canvas:clear()
        canvas.width = rowWidth
        markerVisible = false
        ns.LogList.addListQuest(0, 101, line)
        local row = questRow(101)
        expectEqual(markerVisible, marked, label .. " marker visibility")
        expectEqual(row.handleEnter == ns.LogActions.handleUpgradeQuestEnter, marked, label)
    end
    checkRow({ title = "Quest", level = 1 }, width, false, "unmarked row has no upgrade handler")
    checkRow({ title = "Quest", level = 1, rewardUpgrade = {} }, width, false, "pending upgrade has no handler")
    checkRow({ title = "Quest", level = 1, rewardUpgrade = upgrade }, width, true, "fallback has a handler")
    checkRow({ title = "Quest", level = 1, rewardUpgrade = upgrade }, 35, false, "clipped fallback has no handler")
    checkRow({ title = "Quest", level = 1, rewardUpgrade = upgrade }, 41, false, "fallback below boundary")
    checkRow({ title = "Quest", level = 1, rewardUpgrade = upgrade }, 42, true, "fallback above boundary")
    upgrade.row.icon = "winning-spec"
    checkRow({ title = "Quest", level = 1, rewardUpgrade = upgrade }, 35, false, "clipped icon has no handler")
    checkRow({ title = "Quest", level = 1, rewardUpgrade = upgrade }, 50, false, "icon below boundary")
    checkRow({ title = "Quest", level = 1, rewardUpgrade = upgrade }, 51, true, "icon above boundary")
    local reused = questRow(101)
    canvas:clear()
    local left = false
    local controlButton = canvas:addButton(0, 0, 20, 20, nil, nil, nil, nil, function()
        left = true
    end)
    expectEqual(controlButton, reused, "quest row button is reused by another control")
    owner = control
    controlButton:GetScript("OnLeave")(controlButton)
    expectEqual(owner, nil, "reused control retains the normal tooltip behavior")
    expectEqual(left, true, "reused control invokes its leave handler")
    canvas.width = width
    canvas.addIcon, canvas.addText = addIcon, addText
    GameTooltip.AddLine, GameTooltip.SetOwner, GameTooltip.GetOwner, GameTooltip.Hide =
        addLine, setOwner, getOwner, hide
    GameTooltip.IsShown, GameTooltip.NumLines = isShown, numLines
    GameTooltipTextLeft1, GameTooltipTextLeft2 = oldText, oldText2
    GetMouseFoci = oldFoci
end)

test("crowded quest rows keep the upgrade mark clear of their other controls", function()
    local ns, state = createAddon()
    setQuest(state, 101, false)
    openWindow(ns)
    local canvas = ns.Log.getListCanvas()
    canvas:clear()
    canvas.width = 300
    local icons, controls = {}, {}
    local addIcon, addButton = canvas.addIcon, canvas.addButton
    canvas.addIcon = function(self, x, y, size, texture, ...)
        icons[texture] = { left = x, right = x + size }
        return addIcon(self, x, y, size, texture, ...)
    end
    canvas.addButton = function(self, x, y, width, height, ...)
        controls[#controls + 1] = { left = x, right = x + width }
        return addButton(self, x, y, width, height, ...)
    end
    ns.QuestText.getVoiceState = function()
        return "queued", 1
    end
    ns.LogList.addListQuest(0, 101, {
        title = "A crowded quest",
        level = 1,
        isTracked = true,
        itemTexture = "item",
        chainText = "2/5",
        partyCount = 2,
        canShareWithParty = true,
        rewardUpgrade = { row = { icon = "winning-spec" } },
    })
    local profile, chevron = icons["winning-spec"], icons[ns.LogStyle.MEDIA .. "ChevronDown"]
    expectEqual(profile ~= nil, true, "crowded row draws its upgrade icon")
    expectEqual(chevron ~= nil, true, "crowded row draws its upgrade chevron")
    expectEqual(profile.right <= chevron.left, true, "chevron clears the profile")
    expectEqual(#controls, 4, "tracking, sharing, voice, and row buttons are drawn")
    expectEqual(controls[1].right <= profile.left, true, "tracking clears the profile")
    expectEqual(chevron.right <= controls[2].left, true, "chevron clears sharing")
    expectEqual(chevron.right <= controls[3].left, true, "chevron clears voice")
    local row = canvas.pools.buttons[canvas.pools.buttons.usedCount]
    expectEqual(controls[4].left <= profile.left and controls[4].right >= chevron.right, true, "row covers both marks")
    expectEqual(controls[4].left, 2, "row hover starts at the left edge")
    expectEqual(controls[4].right, canvas.width - 2, "row hover reaches the right edge")
    expectEqual(row.handleEnter == ns.LogActions.handleUpgradeQuestEnter, true, "crowded row has the upgrade handler")
    canvas.addIcon, canvas.addButton = addIcon, addButton
end)

test("reward tooltip shows raw main and off-spec score differences", function()
    local ns, state = createAddon()
    setQuest(state, 101, false)
    local draw = openWindow(ns)
    ns.QuestState.getRewards = function()
        return { experience = 0, money = 0, items = {}, choices = { { name = "Reward", itemId = 42 } } }
    end
    draw(101)
    local button = ns.LogState.rewardsBlock.icons[1]
    local lines = {}
    local addLine = rawget(GameTooltip, "AddLine")
    GameTooltip.AddLine = function(_, text)
        lines[#lines + 1] = text
    end
    button.item = { questId = 101, rewardType = "choice", index = 1, itemId = 42 }
    button.upgradeGain, button.upgradeLine = 0.5, 1
    button:GetScript("OnEnter")(button)
    expectEqual(lines[#lines], "Main spec score: +0.5", "main spec uses the raw score")
    button.upgradeLine = 2
    button:GetScript("OnEnter")(button)
    expectEqual(lines[#lines], "Off-spec score: +0.5", "off-spec uses the raw score")
    GameTooltip.AddLine = addLine
end)

test("rewards to choose from: headed Choose one after the experience, each rimmed in its quality's colour", function()
    local ns, state = createAddon()
    setQuest(state, 101, false)
    local draw = openWindow(ns)
    local getRewards = ns.QuestState.getRewards
    local qualityColors, cItem = ITEM_QUALITY_COLORS, C_Item
    ITEM_QUALITY_COLORS =
        { [1] = { r = 1, g = 1, b = 1 }, [2] = { r = 0.1, g = 1, b = 0 }, [3] = { r = 0, g = 0.4, b = 1 } }
    C_Item = {
        GetItemInfo = function(itemId)
            return "Item " .. itemId, nil, itemId == 9003 and 3 or nil -- (the game knows this one's quality)
        end,
    }
    ns.QuestState.getRewards = function()
        return {
            experience = 3150,
            money = 0,
            items = {},
            choices = {
                { name = "Green", texture = 1, itemId = 9001, quality = 2 },
                { name = "White", texture = 2, itemId = 9002, quality = 1 },
                { name = "Blue", texture = 3, itemId = 9003 }, -- (no quality from the reward: the item's own)
            },
        }
    end
    -- The block's pieces, once drawn, record what the next drawing does with them
    draw(101)
    local block = ns.LogState.rewardsBlock
    local labels = {}
    for _, text in ipairs(block.texts) do
        text.SetText = function(_, value)
            labels[#labels + 1] = value
        end
    end
    local borders = {}
    for index, button in ipairs(block.icons) do
        borders[index] = {}
        button.border.SetShown = function(_, isShown)
            borders[index].isShown = isShown
        end
        button.border.SetVertexColor = function(_, r, g, b)
            borders[index].color = { r, g, b }
        end
    end
    draw(101)
    -- (the strip may be drawn more than once a refresh: its first drawing's two texts)
    expectEqual(labels[2], "Choose one", "the experience's amount, then Choose one (never 'or one of')")
    expectEqual(borders[1].isShown, false, "the experience's icon has no rim")
    expectEqual(borders[2].isShown and borders[2].color[2], 1, "an Uncommon item: the green rim")
    expectEqual(borders[3].isShown, false, "a common item: none, as the game rims none")
    expectEqual(borders[4].isShown and borders[4].color[3], 1, "the item's own quality where the reward has none")
    ns.QuestState.getRewards = getRewards
    ITEM_QUALITY_COLORS, C_Item = qualityColors, cItem
end)

test("Need a hint? is on the page while a hint can help, and its ladder gives one step at a time", function()
    local ns, state = createAddon()
    setQuest(state, 201, false, { killObjective(2, 12) })
    local draw = openWindow(ns)
    ns.Spoilers.setPreset("purist")
    expectEqual(has(draw(201), "Need a hint?"), true, "offered on the page")
    ns.Log.showHintLadder(201, nil)
    local ladder = ns.Log.getHintLadder()
    expectEqual(type(ladder) == "table" and ladder:IsShown() == true, true, "the ladder is open")
    expectEqual(ladder.rows[1].isNext, true, "the first step is next")
    expectEqual(ladder.rows[2].isNext, false, "the second waits")
    ladder.rows[2]:GetScript("OnClick")(ladder.rows[2])
    expectEqual(ns.Spoilers.getHint(201), 0, "a later step cannot be skipped to")
    ladder.rows[1]:GetScript("OnClick")(ladder.rows[1])
    expectEqual(ns.Spoilers.getHint(201), 1, "the zone given")
    expectEqual(ladder.rows[2].isNext, true, "the next step moves on")
    ladder.rows[2]:GetScript("OnClick")(ladder.rows[2])
    ladder.rows[3]:GetScript("OnClick")(ladder.rows[3])
    expectEqual(ns.Spoilers.getHint(201), 3, "all three")
    expectEqual(has(draw(201), "Need a hint?"), false, "nothing more to show: the button goes")
    ns.Spoilers.setChoice("hints", "off")
    expectEqual(has(draw(201), "Need a hint?"), false, "off: never offered")
end)

test("pickup: met lists only quests whose giver was met; none takes the Available tab away", function()
    local ns = createAddon()
    ns.Spoilers.create()
    local quests = getAvailableQuests(ns, TIRISFAL)
    expectEqual(getQuest(quests, 501) ~= nil, true, "a quest to pick up")
    expectEqual(#ns.LogList.keepToPickUp(quests, "all"), #quests, "all: every one")
    expectEqual(getQuest(ns.LogList.keepToPickUp(quests, "met"), 501), nil, "met: not before its giver was met")
    ns.Spoilers.setPreset("explorer")
    ns.Spoilers.getMemory().met[9003] = true
    expectEqual(getQuest(ns.LogList.keepToPickUp(quests, "met"), 501) ~= nil, true, "met: once met")
    expectEqual(#ns.LogList.keepToPickUp(quests, "none"), 0, "none: no quest")
    local draw = openWindow(ns)
    ns.Spoilers.setPreset("explorer")
    ns.Log.showAvailable()
    expectEqual(ns.Log.isShowingAvailable(), true, "met: the tab is there")
    ns.Spoilers.setChoice("pickup", "none")
    draw()
    expectEqual(ns.Log.isShowingAvailable(), false, "none: the window goes back to the log")
    ns.Log.showAvailable()
    expectEqual(ns.Log.isShowingAvailable(), false, "and cannot open on it")
end)

test("a reason naming an earlier quest says only later in the story while chains are held back", function()
    local ns = createAddon()
    ns.Spoilers.create()
    local blocker = { kind = "quest", text = "After Fresh Start", questId = 501 }
    expectEqual(ns.Availability.getShownReason(blocker), "After Fresh Start", "Guide: the quest named")
    ns.Spoilers.setPreset("explorer")
    expectEqual(ns.Availability.getShownReason(blocker), "Later in the story", "Explorer: later in the story")
    expectEqual(
        ns.Availability.getShownReason({ kind = "level", text = "Needs level 30" }),
        "Needs level 30",
        "a level is no spoiler"
    )
    blocker.level = 30
    expectEqual(has(ns.Availability.getShownReason(blocker), "30"), true, "the level still to reach is said")
end)

test("warnings name no lead-in or other choice where the Spoilers choice keeps them back", function()
    local ns = createAddon()
    ns.Spoilers.create()
    ns.Availability.prepare()
    local guideWarnings, guideLinks = ns.Warnings.getQuestWarnings(509)
    expectEqual(next(guideLinks) ~= nil, true, "Guide links the lead-in")
    ns.Spoilers.setPreset("explorer")
    local warnings, links = ns.Warnings.getQuestWarnings(509)
    expectEqual(#warnings, #guideWarnings, "still warned")
    expectEqual(next(links), nil, "no quest to link")
    expectEqual(has(table.concat(warnings, " "), "Lead-in"), false, "the lead-in unnamed")
    local leadInWarnings = ns.Warnings.getQuestWarnings(510)
    expectEqual(has(table.concat(leadInWarnings, " "), "Main Quest"), false, "what a lead-in leads to unnamed")
    local choiceWarnings = ns.Warnings.getQuestWarnings(507)
    expectEqual(has(table.concat(choiceWarnings, " "), "1 other quest"), true, "a choice says how many it locks out")
end)

test("dungeons: entered lists only those entered or with the player's own quests; hidden takes the tab away", function()
    local ns = createAddon()
    addDungeon()
    local draw = openWindow(ns)
    ns.Availability.prepare()
    ns.Log.showDungeon(209)
    expectEqual(isListed(ns, -209), true, "Guide: the keep is listed")
    ns.Spoilers.setChoice("dungeons", "entered")
    draw()
    expectEqual(isListed(ns, -209), false, "entered: not before going in")
    ns.Spoilers.getMemory().entered[209] = true
    draw()
    expectEqual(isListed(ns, -209), true, "entered: once inside")
    ns.Spoilers.setChoice("dungeons", "hidden")
    draw()
    expectEqual(ns.Log.getShownDungeonId(), nil, "hidden: the window goes back to the log")
    ns.Log.showDungeon(209)
    expectEqual(ns.Log.getShownDungeonId(), nil, "and cannot open on it")
end)

test("the missed-quests report keeps quiet while quests to pick up are held back", function()
    local ns = createAddon()
    ns.Spoilers.create()
    ns.Spoilers.setPreset("explorer")
    local printed = {}
    local savedPrint = ns.print
    ns.print = function(text)
        printed[#printed + 1] = text
    end
    ns.MissedReport.printMissed()
    ns.print = savedPrint
    expectEqual(#printed, 1, "one line")
    expectEqual(has(printed[1], "waits"), true, "saying it waits")
end)

test("Purist: the window is still a log of the player's own quests", function()
    local ns, state = createAddon()
    setQuest(state, 201, false, { killObjective(2, 12) })
    setQuest(state, 301, false, { killObjective(2, 12), itemObjective(0, 4) })
    local draw = openWindow(ns)
    ns.Spoilers.setPreset("purist")
    local page = draw(301)
    expectEqual(ns.Log.getSelectedQuestId(), 301, "its page is open")
    expectEqual(has(page, "To do"), true, "with what is left to do")
    expectEqual(page:find(" %d+, %d+") == nil, true, "and no place")
    expectEqual(isListed(ns, 201), true, "the other quest listed")
end)

test("a quest's page says what it asks, in the game's own words, whatever the Spoilers choice", function()
    local ns, state = createAddon()
    setQuest(state, 201, false, { killObjective(2, 12) })
    setQuest(state, 605, false, {})
    local asked = "Slay 12 Roadside Bandits for the watch."
    -- The game's quest log: the story, then what the quest asks (nothing but spaces for the other quest)
    GetQuestLogQuestText = function(logIndex)
        return "A story.", logIndex == C_QuestLog.GetLogIndexForQuestID(201) and ("  " .. asked .. "\n") or "  "
    end
    local draw = openWindow(ns)
    local page = draw(201)
    expectEqual(has(page, "What it asks\n" .. asked .. "\n"), true, "the game's words, the spaces round them cut")
    expectEqual(
        page:find(asked, 1, true) < page:find("To do", 1, true),
        true,
        "over the objectives, as the game's log has them"
    )
    ns.Spoilers.setPreset("purist")
    expectEqual(has(draw(201), asked), true, "Purist: the quest's own text is not held back")
    ns.Spoilers.setPreset("guide")
    expectEqual(
        has(draw(605), "What it asks\nWait for the envoy to finish.\n"),
        true,
        "the database's words where the game gives none"
    )
    GetQuestLogQuestText = nil
    expectEqual(has(draw(201), "What it asks"), false, "no heading for a quest that says nothing")
end)
