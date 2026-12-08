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
        return { { icon = 132355 }, { icon = 132347, label = "Fury" }, { icon = 132349, label = "Protection" } }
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
expect(icons[1].upgrade:GetTexture() == 132355, "guaranteed main icon")
expect(icons[2].upgrade:GetTexture() == 132349, "strongest off-spec choice icon")
expect(icons[2].bestUpgrade:GetText() == "Best", "best choice labelled")
expect(icons[3].upgrade:GetTexture() == 132347, "other choice uses its own spec icon")
expect(addon.RewardUpgrades.get(837).items["choice:1"].label == "Protection", "strongest off-spec label retained")
expect(icons[2].upgradeLabel == "Protection", "strongest off-spec name reaches the reward icon")

choices[2] = nil
changed()
addon.LogQuestPage.setPageRewards(837)
expect(icons[2].upgrade:GetTexture() == 132349, "single choice keeps upgrade icon")
expect(icons[2].bestUpgrade:GetText() == "", "single choice is not labelled best")
expect(not icons[3]:IsShown(), "unused choice icon is hidden")

addon.QuestState.getRewards = savedRewards
G.GetNumQuestLogRewards, G.GetNumQuestLogChoices, G.GetQuestLogItemLink = savedRewardCount, savedChoiceCount, savedLink
G.ForeverLevelingBiS_API = savedAPI
