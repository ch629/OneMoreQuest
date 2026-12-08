--@login race=Orc,class=WARRIOR,level=8
-- The preview keeps the original icon rows, and reserves space only for a visible Best label.
setProfile({ level = 8 })
accept(837)
wait(1.5)
key("M")
wait(0.8)
local addon = require("addons").byName["onemorequest"].private
addon.Log.selectQuest(837)
wait(0.5)

local choices = {}
for index = 1, 20 do
    choices[index] = {
        itemId = index,
        questId = 837,
        rewardType = "choice",
        index = index,
        quality = 2,
        texture = "Interface\\Icons\\INV_Misc_QuestionMark",
    }
end
local rewards = { experience = 2300, money = 36000, items = {}, choices = choices }
addon.QuestState.getRewards = function()
    return rewards
end
local winner, markIcon
addon.RewardUpgrades.get = function(id)
    if id ~= 837 or not winner then
        return nil
    end
    local key = "choice:" .. winner
    return { items = { [key] = { gain = 0.2, line = 1, icon = markIcon } }, best = key }
end
local state = addon.LogState
local block, canvas = state.rewardsBlock, state.detail
local function close(a, b)
    return math.abs(a - b) < 0.05
end
local function layout(label, redraw)
    canvas:setScroll(0)
    local refresh = redraw or addon.Log.refresh
    refresh()
    canvas:setScroll(0)
    expect(block.fullHeight > block.peekHeight, label .. ": wraps")
    local hidden = block.fullHeight - block.peekHeight
    local initialReveal = math.max(0, hidden - canvas.maxScroll)
    expect(close(block:GetHeight(), block.peekHeight + initialReveal), label .. ": initial preview")
    expect(block.strip:DoesClipChildren(), label .. ": strip clips its children")
    expect(close(block.strip:GetBottom(), block:GetBottom() + 3), label .. ": preview clips above bottom padding")
    expect(
        close(block:GetBottom(), block:GetParent():GetBottom() + addon.LogStyle.BAR_HEIGHT),
        label .. ": above action bar"
    )
    local firstTop = block.icons[1]:GetTop()
    local rows, last = {}, nil
    for _, button in ipairs(block.icons) do
        if button:IsShown() then
            last = button
            expect(button:GetParent() == block.strip, label .. ": icon is clipped by strip")
            local top = button:GetTop()
            local row = rows[#rows]
            if not row or not close(top, row.top) then
                row = { top = top, labelHeight = 0 }
                rows[#rows + 1] = row
            end
            expect(close(button:GetWidth(), 30) and close(button:GetHeight(), 30), label .. ": original 30-unit icon")
            expect(
                close(button.border:GetTop(), top) and close(button.border:GetBottom(), button:GetBottom()),
                label .. ": quality rim fits icon"
            )
            if button.bestUpgrade:GetText() ~= "" then
                local text = button.bestUpgrade
                local height = text:GetStringHeight()
                expect(height > 0 and close(text:GetHeight(), height), label .. ": measurable single-line label")
                expect(text:GetBottom() >= block.strip:GetBottom() or row ~= rows[1], label .. ": first Best fits")
                expect(text:GetTop() <= button:GetBottom(), label .. ": Best below icon")
                row.labelHeight = math.max(15, height + 1)
                row.best = button
            end
        end
    end
    expect(#rows >= 3, label .. ": several rows")
    for index = 1, #rows - 1 do
        local row, nextRow = rows[index], rows[index + 1]
        expect(close(row.top - nextRow.top, 35 + row.labelHeight), label .. ": row-aware pitch")
        if row.best then
            expect(row.best.bestUpgrade:GetBottom() >= nextRow.top + 5, label .. ": Best clears next row")
        end
    end
    expect(close(block.peekHeight, block.topHeight + 6 + 30 + rows[1].labelHeight + 8), label .. ": preview height")
    expect(
        close(block.fullHeight, block.topHeight + 6 + firstTop - rows[#rows].top + 30 + rows[#rows].labelHeight + 8),
        label .. ": full height"
    )
    if initialReveal == 0 then
        expect(rows[2].top <= block.strip:GetBottom() + 0.05, label .. ": next row wholly outside preview")
    end
    local halfwayScroll = canvas.maxScroll / 2
    canvas:setScroll(halfwayScroll)
    expect(
        close(block:GetHeight(), block.peekHeight + math.max(0, halfwayScroll - (canvas.maxScroll - hidden))),
        label .. ": smooth halfway reveal"
    )
    canvas:setScroll(canvas.maxScroll)
    expect(close(block:GetHeight(), block.fullHeight), label .. ": full reveal")
    expect(last:GetBottom() >= block.strip:GetBottom(), label .. ": last border fully visible")
    if rows[#rows].best then
        expect(
            rows[#rows].best.bestUpgrade:GetBottom() >= block.strip:GetBottom(),
            label .. ": last Best fully visible"
        )
    end
    return rows
end
local function usePage(nextBlock, nextCanvas)
    block, canvas = nextBlock, nextCanvas
end

local rows = layout("no FLB")
expect(close(rows[1].top - rows[2].top, 35), "no FLB keeps original row pitch")
expect(rows[2].top <= block.strip:GetBottom() + 0.05, "long page is completely collapsed")
expect(
    block.icons[1].tooltipText == "Experience" and block.icons[2].tooltipText == "Money",
    "XP and money remain first"
)
winner, markIcon = 1, "Interface\\Icons\\INV_Misc_QuestionMark"
layout("first Best")
winner = 10
layout("middle Best")
winner = 20
layout("last Best")
addon.RewardUpgrades.get = function(id)
    if id ~= 837 then
        return nil
    end
    return { items = { ["choice:1"] = { gain = 0.2, line = 1, icon = markIcon } } }
end
layout("FLB icon only")
addon.RewardUpgrades.get = function(id)
    if id ~= 837 or not winner then
        return nil
    end
    local key = "choice:" .. winner
    return { items = { [key] = { gain = 0.2, line = 1, icon = markIcon } }, best = key }
end
markIcon = nil
layout("fallback star")
expect(block.icons[22].upgradeFallback:GetText() == "*", "best without icon uses star")
addon.RewardUpgrades.get = function(id)
    return id == 837 and { items = { ["choice:1"] = { gain = 0.2, line = 1 } } } or nil
end
layout("fallback plus")
expect(block.icons[3].upgradeFallback:GetText() == "+", "upgrade without icon uses plus")
winner = nil
addon.RewardUpgrades.get = function()
    return nil
end
layout("pooled no FLB")

local translate = addon.L
addon.L = function(key, ...)
    return key == "Best" and "Exceptionally long translated Best" or translate(key, ...)
end
addon.RewardUpgrades.get = function(id)
    if id ~= 837 or not winner then
        return nil
    end
    local key = "choice:" .. winner
    return { items = { [key] = { gain = 0.2, line = 1, icon = markIcon } }, best = key }
end
winner, markIcon = 1, "Interface\\Icons\\INV_Misc_QuestionMark"
rows = layout("long translation")
local best = rows[1].best
if best then
    expect(best.bestUpgrade:GetStringWidth() > 30, "long translation is wider than the icon")
    for _, button in ipairs(block.icons) do
        if
            button ~= best
            and button:IsShown()
            and close(button:GetTop(), best:GetTop())
            and button:GetLeft() > best:GetLeft()
        then
            expect(button:GetLeft() >= best.bestUpgrade:GetRight(), "long translation clears the next icon")
        end
    end
end
addon.L = translate
for _, scale in ipairs({ 0.7, 1, 1.6 }) do
    state.frame:SetScale(scale)
    layout("scale " .. scale)
end
state.frame:SetScale(1)
addon.settings.pageStretch = 200
layout("resized wide")
expect(state.frame.pageStretch == 200, "wide page stretch applied")
addon.settings.pageStretch = 0
layout("resized back")

winner, markIcon = 1, "Interface\\Icons\\INV_Misc_QuestionMark"
addon.LogDiagram.show(844, true)
wait(0.3)
local diagram = addon.LogDiagram.getWindow()
usePage(diagram.page.rewards, diagram.page.canvas)
layout("diagram", function()
    addon.LogDiagram.show(844, true)
end)
diagram:Hide()

usePage(state.rewardsBlock, state.detail)
addon.Log.showAvailable(891)
wait(0.3)
winner = nil
layout("available")

addon.Log.showDungeon(1337)
wait(0.3)
addon.DungeonRuns.composeRewards = function()
    return { experience = 2300, money = 36000, groups = { { isChoice = true, items = choices } } }
end
layout("dungeon")
