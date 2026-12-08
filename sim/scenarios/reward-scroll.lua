--@login race=Orc,class=WARRIOR,level=8
-- The pinned rewards must scroll their own page, including when the pointer is over an item.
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

local state = addon.LogState
local block, canvas = state.rewardsBlock, state.detail
expect(block.fullHeight > block.peekHeight, "the choice rewards wrap")
expect(math.abs(block:GetHeight() - block.peekHeight) < 0.5, "only the first row shows at the top")
wheel(block, -1)
expect(canvas:getScroll() > 0, "the wheel over rewards scrolls the quest page")
for _ = 1, 40 do
    wheel(block.icons[1], -1)
end
expect(math.abs(canvas:getScroll() - canvas.maxScroll) < 0.5, "the wheel over an icon reaches the end")
expect(math.abs(block:GetHeight() - block.fullHeight) < 0.5, "the entire rewards block is revealed")
expect(block.icons[8]:GetBottom() >= block:GetBottom(), "the last choice fits inside the block")
addon.Log.refresh()
expect(math.abs(block:GetHeight() - block.fullHeight) < 0.5, "redrawing at the end keeps rewards revealed")
for _ = 1, 40 do
    wheel(block, 1)
end
expect(canvas:getScroll() < 0.5, "the wheel over rewards returns to the top")
expect(math.abs(block:GetHeight() - block.peekHeight) < 0.5, "the rewards return to their first row")

local mode = "empty"
addon.QuestState.getRewards = function()
    if mode == "missing" then
        return nil
    end
    return { experience = 0, money = 0, items = {}, choices = {}, isLoading = mode == "loading" }
end
addon.Log.refresh()
expect(not block:IsShown(), "empty rewards hide the pooled block")
mode = "loading"
addon.Log.refresh()
expect(block:IsShown() and block.fullHeight == block.peekHeight, "loading rewards show without a second row")
mode = "missing"
addon.Log.refresh()
expect(not block:IsShown(), "missing rewards hide the pooled block")
addon.QuestState.getRewards = function()
    return { experience = 2300, money = 36000, items = {}, choices = choices }
end
addon.Log.refresh()
expect(block.fullHeight > block.peekHeight, "wrapped rewards return after loading")
wheel(block, -1)
expect(canvas:getScroll() > 0, "the reused block still scrolls its page")

addon.LogDiagram.show(844, true)
wait(0.3)
local diagram = addon.LogDiagram.getWindow()
local diagramBlock, diagramCanvas = diagram.page.rewards, diagram.page.canvas
expect(diagramBlock.fullHeight > diagramBlock.peekHeight, "diagram rewards wrap")
local mainScroll = canvas:getScroll()
wheel(diagramBlock, -1)
expect(diagramCanvas:getScroll() > 0, "the wheel over diagram rewards scrolls the diagram")
expect(canvas:getScroll() == mainScroll, "the diagram wheel leaves the main page alone")
diagram:Hide()

addon.QuestState.getRewards = savedRewards
