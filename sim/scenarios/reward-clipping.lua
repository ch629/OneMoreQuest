--@login race=Orc,class=WARRIOR,level=8
-- Wrapped rewards stay inside the strip until scrolling reveals them.
setProfile({ level = 8 })
accept(837)
wait(1.5)
key("M")
wait(0.8)
local addon = require("addons").byName["onemorequest"].private
addon.Log.selectQuest(837)
wait(0.5)

local savedRewards = addon.QuestState.getRewards
local savedDescription = addon.QuestState.getDescription
local savedUpgrades = addon.RewardUpgrades.get
local winner
local choices = {}
for index = 1, 6 do
    choices[index] = {
        itemId = index,
        questId = 837,
        rewardType = "choice",
        index = index,
        texture = "Interface\\Icons\\INV_Misc_QuestionMark",
    }
end
addon.QuestState.getRewards = function()
    return { experience = 2300, money = 36000, items = {}, choices = choices }
end
addon.QuestState.getDescription = function()
    return string.rep("A long quest story provides room to scroll. ", 50)
end
addon.RewardUpgrades.get = function(questId)
    if questId ~= 837 or not winner then
        return nil
    end
    local key = "choice:" .. winner
    return { items = { [key] = { gain = 1, line = 1, icon = "Interface\\Icons\\INV_Misc_QuestionMark" } }, best = key }
end
addon.Log.refresh()

local block, canvas = addon.LogState.rewardsBlock, addon.LogState.detail
canvas:setScroll(0)
local initialReveal = math.max(0, block.fullHeight - block.peekHeight - canvas.maxScroll)
expect(initialReveal == 0, "the fixture starts with no rewards revealed")
expect(math.abs(block:GetHeight() - block.peekHeight) < 0.05, "only the first row shows in the preview")
expect(block.strip:DoesClipChildren(), "the reward strip clips its children")
expect(math.abs(block.strip:GetBottom() - block:GetBottom() - 3) < 0.05, "the strip is inset above the bottom")
for _, icon in ipairs(block.icons) do
    expect(icon:GetParent() == block.strip, "reward icons are parented to the clipping strip")
end
for _, text in ipairs(block.texts) do
    expect(text:GetParent() == block.strip, "reward text is parented to the clipping strip")
end
local firstTop, secondRow
local scene, widgets = require("scene"), require("widgets")
for _, icon in ipairs(block.icons) do
    if icon:IsShown() then
        firstTop = firstTop or icon:GetTop()
        if icon:GetTop() < firstTop - 0.05 then
            secondRow = icon
            break
        end
    end
end
expect(secondRow ~= nil, "rewards wrap to a second row")
if secondRow then
    expect(math.abs(firstTop - secondRow:GetTop() - 35) < 0.05, "the original row pitch is preserved")
    expect(secondRow:GetTop() <= block.strip:GetBottom() + 0.05, "the second row is hidden in the preview")
    local rect = widgets.computeRect(secondRow)
    expect(
        scene.findFrameAt((rect[1] + rect[3]) / 2, (rect[2] + rect[4]) / 2) ~= secondRow,
        "the hidden icon cannot be clicked"
    )
end
canvas:setScroll(canvas.maxScroll)
expect(math.abs(block:GetHeight() - block.fullHeight) < 0.05, "scrolling reveals the full block")
expect(block.icons[#block.icons]:GetBottom() >= block.strip:GetBottom(), "the last row fits in the strip")
if secondRow then
    local rect = widgets.computeRect(secondRow)
    expect(
        scene.findFrameAt((rect[1] + rect[3]) / 2, (rect[2] + rect[4]) / 2) == secondRow,
        "the revealed icon can be clicked"
    )
end
for index = 7, 20 do
    choices[index] = {
        itemId = index,
        questId = 837,
        rewardType = "choice",
        index = index,
        texture = "Interface\\Icons\\INV_Misc_QuestionMark",
    }
end
for _, index in ipairs({ 1, 10, 20 }) do
    winner = index
    addon.Log.refresh()
    canvas:setScroll(0)
    local rows = {}
    for _, icon in ipairs(block.icons) do
        if icon:IsShown() then
            local row = rows[#rows]
            if not row or math.abs(row.top - icon:GetTop()) > 0.05 then
                row = { top = icon:GetTop(), labelHeight = 0 }
                rows[#rows + 1] = row
            end
            if icon.bestUpgrade:GetText() ~= "" then
                row.labelHeight = math.max(15, (icon.bestUpgrade:GetStringHeight() or 0) + 1)
                row.best = icon
            end
        end
    end
    expect(#rows >= 3, "label fixture wraps into several rows")
    for rowIndex = 1, #rows - 1 do
        local row, nextRow = rows[rowIndex], rows[rowIndex + 1]
        expect(math.abs(row.top - nextRow.top - 35 - row.labelHeight) < 0.05, "only labeled rows grow")
        if row.best then
            expect(row.best.bestUpgrade:GetBottom() >= nextRow.top + 5, "the label clears the next row")
        end
    end
    expect(
        math.abs(block.peekHeight - block.topHeight - 6 - 30 - rows[1].labelHeight - block.bottomHeight) < 0.05,
        "the preview reserves only the first row's label"
    )
    canvas:setScroll(canvas.maxScroll)
    expect(math.abs(block:GetHeight() - block.fullHeight) < 0.05, "labeled rows fully reveal")
    local lastRow = rows[#rows]
    if lastRow.best then
        expect(lastRow.best.bestUpgrade:GetBottom() >= block.strip:GetBottom(), "the final label fits in the strip")
    end
end
addon.QuestState.getRewards = savedRewards
addon.QuestState.getDescription = savedDescription
addon.RewardUpgrades.get = savedUpgrades
