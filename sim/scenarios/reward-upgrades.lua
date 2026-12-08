--@login race=Orc,class=WARRIOR,level=8
-- Choice and guaranteed upgrades use independent main/off-spec rankings and the existing pooled marks.
setProfile({ level = 8 })
accept(837)
wait(1.5)
key("M")
wait(0.8)
local addon = require("addons").byName["onemorequest"].private
addon.Log.selectQuest(837)
wait(0.5)

local savedRewards = addon.QuestState.getRewards
local savedRewardCount, savedChoiceCount, savedLink =
    G.GetNumQuestLogRewards, G.GetNumQuestLogChoices, G.GetQuestLogItemLink
local savedAPI = G.ForeverLevelingBiS_API
local choices = {
    {
        itemId = 11,
        questId = 837,
        rewardType = "choice",
        index = 1,
        texture = "Interface\\Icons\\INV_Misc_QuestionMark",
    },
    {
        itemId = 12,
        questId = 837,
        rewardType = "choice",
        index = 2,
        texture = "Interface\\Icons\\INV_Misc_QuestionMark",
    },
}
addon.QuestState.getRewards = function()
    return {
        experience = 0,
        money = 0,
        items = {
            {
                itemId = 10,
                questId = 837,
                rewardType = "reward",
                index = 1,
                texture = "Interface\\Icons\\INV_Misc_QuestionMark",
            },
        },
        choices = choices,
    }
end
G.GetNumQuestLogRewards = function()
    return 1
end
G.GetNumQuestLogChoices = function()
    return #choices
end
G.GetQuestLogItemLink = function(kind, index)
    return kind .. ":" .. index
end
local changed
G.ForeverLevelingBiS_API = {
    version = 5,
    UPGRADE_GAIN = 0.05,
    OnChanged = function(callback)
        changed = callback
    end,
    GetSpecLines = function()
        return { {}, {}, {} }
    end,
    GetGain = function(link, line)
        local scores = {
            [1] = { ["reward:1"] = 0.2 },
            [2] = { ["choice:1"] = 0.3, ["choice:2"] = 0.4 },
            [3] = { ["choice:1"] = 0.6 },
        }
        return scores[line][link]
    end,
}
addon.LogQuestPage.setPageRewards(837)
local icons = addon.LogState.rewardsBlock.icons
expect(icons[1].upgrade:GetText() == "+", "guaranteed main upgrade marked")
expect(icons[2].upgrade:GetText() == "*", "strongest off-spec choice marked best")
expect(icons[3].upgrade:GetText() == "+", "other choice remains an upgrade")

choices[2] = nil
changed()
addon.LogQuestPage.setPageRewards(837)
expect(icons[2].upgrade:GetText() == "+", "single choice keeps upgrade mark without best")
expect(not icons[3]:IsShown(), "unused choice icon is hidden")

addon.QuestState.getRewards = savedRewards
G.GetNumQuestLogRewards, G.GetNumQuestLogChoices, G.GetQuestLogItemLink = savedRewardCount, savedChoiceCount, savedLink
G.ForeverLevelingBiS_API = savedAPI
