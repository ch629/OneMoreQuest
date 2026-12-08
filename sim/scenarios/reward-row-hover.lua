--@login race=Orc,class=WARRIOR,level=8
--@addons QuestieDB, OneMoreQuest
-- Upgrade tooltips cover the quest row without taking the share and narration controls.
setProfile({ level = 8 })
accept(837)
wait(1.5)
key("M")
wait(0.8)
local addon = require("addons").byName["onemorequest"].private
local widgets, sim = require("widgets"), require("sim")
local savedRewards, savedShare, savedVoice =
    addon.QuestState.getRewards, addon.Log.canShareWithParty, addon.QuestText.getVoiceState
local savedLink, savedAPI = G.GetQuestLogItemLink, G.ForeverLevelingBiS_API
addon.QuestState.getRewards = function(questId, ...)
    if questId ~= 837 then
        return savedRewards(questId, ...)
    end
    return {
        isInLog = true,
        experience = 0,
        money = 0,
        items = {},
        choices = { { itemId = 11, questId = 837, rewardType = "choice", index = 1 } },
    }
end
G.GetQuestLogItemLink = function(kind, index)
    return kind .. ":" .. index
end
G.ForeverLevelingBiS_API = {
    version = 5,
    UPGRADE_GAIN = 0.05,
    OnChanged = function() end,
    GetSpecLines = function()
        return { { icon = 132355 } }
    end,
    GetGain = function(link)
        return link == "choice:1" and 0.2 or nil
    end,
}
addon.Log.canShareWithParty = function(questId)
    return questId == 837
end
addon.QuestText.getVoiceState = function(questId)
    return questId == 837 and "queued" or nil, 1
end
addon.Log.selectQuest(837)
addon.Log.refresh()
local canvas = addon.Log.getListCanvas()
local row, share, voice
for index = 1, canvas.pools.buttons.usedCount do
    local button = canvas.pools.buttons[index]
    if button:IsVisible() and button.data == 837 then
        if button.isQuestRow then
            row = button
        elseif button.handleClick == addon.QuestText.toggleVoice then
            voice = button
        elseif button.handleEnter and button.padSkip then
            share = button
        end
    end
end
expect(row and share and voice, "rendered quest row has share and voice controls")
local upgrade = addon.RewardUpgrades.get(837)
expect(upgrade and upgrade.row, "the FLB integration scores the fake quest reward")
local function point(frame, fraction, yFraction)
    local rect = widgets.computeRect(frame)
    return {
        x = rect[1] + (rect[3] - rect[1]) * fraction,
        y = sim.screenHeight - (rect[2] + (rect[4] - rect[2]) * yFraction),
    }
end
local function tooltip(owner, text, label)
    local first = G.GameTooltipTextLeft1
    expect(G.GameTooltip:IsShown() and G.GameTooltip:GetOwner() == owner, label .. ": tooltip owner")
    expect(first and first:GetText() == text, label .. ": tooltip text")
end
expect(
    share:GetFrameLevel() > row:GetFrameLevel() and voice:GetFrameLevel() > row:GetFrameLevel(),
    "share and voice are layered over the row"
)
for _, control in ipairs({ share, voice }) do
    local rowRect, controlRect = widgets.computeRect(row), widgets.computeRect(control)
    expect(
        controlRect[1] >= rowRect[1]
            and controlRect[3] <= rowRect[3]
            and controlRect[2] >= rowRect[2]
            and controlRect[4] <= rowRect[4],
        "control overlaps the row"
    )
end
for _, fraction in ipairs({ 0.15, 0.5, 0.95 }) do
    hover({ x = 5, y = 5 })
    hover(point(row, fraction, 0.3))
    tooltip(row, "Quest reward upgrade", "row at " .. fraction)
end
hover(share)
tooltip(share, "Share with your party", "share")
addon.Log.refresh()
tooltip(share, "Share with your party", "share after redraw")
hover(voice)
tooltip(voice, "Narration by ?", "voice")
addon.Log.refresh()
tooltip(voice, "Narration by ?", "voice after redraw")
hover(point(row, 0.5, 0.3))
tooltip(row, "Quest reward upgrade", "row after controls")
addon.Log.refresh()
tooltip(row, "Quest reward upgrade", "row after redraw")
addon.Spoilers.setChoice("rewards", "hidden")
addon.Log.refresh()
expect(not G.GameTooltip:IsShown(), "hiding rewards removes the upgrade tooltip")
hover({ x = 5, y = 5 })
hover(point(row, 0.5, 0.3))
expect(not G.GameTooltip:IsShown(), "hidden rewards have no row tooltip")
addon.Spoilers.setChoice("rewards", "shown")
addon.Log.refresh()
tooltip(row, "Quest reward upgrade", "shown rewards restore the tooltip")
G.ForeverLevelingBiS_API = nil
addon.Log.refresh()
expect(not G.GameTooltip:IsShown(), "removing the upgrade hides the tooltip")
hover({ x = 5, y = 5 })
hover(point(row, 0.5, 0.3))
expect(not G.GameTooltip:IsShown(), "an unmarked row has no upgrade tooltip")
addon.QuestState.getRewards, addon.Log.canShareWithParty, addon.QuestText.getVoiceState =
    savedRewards, savedShare, savedVoice
G.GetQuestLogItemLink, G.ForeverLevelingBiS_API = savedLink, savedAPI
