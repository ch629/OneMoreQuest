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
addon.QuestState.getRewards = savedRewards
