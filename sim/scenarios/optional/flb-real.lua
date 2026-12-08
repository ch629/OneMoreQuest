--@addons QuestieDB, OneMoreQuest, ForeverLevelingBiS
--@login race=Dwarf,class=WARRIOR,level=8
-- The simulator supplies no quest reward items, so provide two choices while using FLB's real scoring.
local api = G.ForeverLevelingBiS_API
assert(api and api.version == 5, "ForeverLevelingBiS API v5 is required; install v1.14.0 in AddonSim's AddOns folder")

setProfile({ level = 8 })
accept(183)
wait(2)
local addon = require("addons").byName["onemorequest"].private
local choiceIds = { 61, 79 }
local originalCount, originalInfo, originalLink =
    G.GetNumQuestLogChoices, G.GetQuestLogChoiceInfo, G.GetQuestLogItemLink
G.GetNumQuestLogChoices = function(questId)
    if questId == 183 then
        return #choiceIds
    end
    return originalCount(questId)
end
G.GetQuestLogChoiceInfo = function(index, questId)
    if questId == 183 and choiceIds[index] then
        local itemId = choiceIds[index]
        local name, _, quality, _, _, _, _, _, _, texture = G.C_Item.GetItemInfo(itemId)
        return name, texture, 1, quality, true, itemId
    end
    return originalInfo(index, questId)
end
G.GetQuestLogItemLink = function(kind, index, questId)
    if questId == 183 and kind == "choice" and choiceIds[index] then
        local _, link = G.C_Item.GetItemInfo(choiceIds[index])
        return link
    end
    return originalLink(kind, index, questId)
end

key("M")
wait(0.8)
addon.Log.selectQuest(183)
wait(0.5)
local rewards = addon.QuestState.getRewards(183)
local result = addon.RewardUpgrades.get(183)
expect(addon.QuestState.isInLog(183), "quest accepted")
expect(
    #rewards.choices == 2 and rewards.choices[1].itemId == 61 and rewards.choices[2].itemId == 79,
    "quest reward fixture reaches OMQ"
)
expect(result and result.items["choice:1"] and result.items["choice:2"], "real FLB marks both choices as upgrades")
expect(
    result and result.items["choice:1"] and math.abs(result.items["choice:1"].gain - 0.29) < 0.001,
    "leather pants scored by FLB"
)
expect(
    result and result.items["choice:2"] and math.abs(result.items["choice:2"].gain - 0.09) < 0.001,
    "cloth pants scored by FLB"
)
expect(result and result.best == "choice:1", "higher-scoring leather pants selected as best")
local icons = addon.LogState.rewardsBlock.icons
local specIcon = api.GetSpecLines()[1].icon
expect(
    icons[3]:IsVisible()
        and icons[3].icon:IsVisible()
        and icons[3].upgrade:IsVisible()
        and icons[3].upgrade:GetTexture() == specIcon
        and icons[4]:IsVisible()
        and icons[4].icon:IsVisible()
        and icons[4].upgrade:IsVisible()
        and icons[4].upgrade:GetTexture() == specIcon,
    "automatically drawn reward icons display FLB spec icons"
)
expect(icons[3].bestUpgrade:GetText() == addon.L("Best"), "actual reward UI labels the best upgrade")
equip(61)
wait(1)
expect(G.GetInventoryItemID("player", 7) == 61, "leather pants equipped")
expect(
    icons[3]:IsVisible()
        and icons[4]:IsVisible()
        and not icons[3].upgrade:IsShown()
        and not icons[4].upgrade:IsShown()
        and icons[3].bestUpgrade:GetText() == ""
        and icons[4].bestUpgrade:GetText() == "",
    "equipment change automatically removes both upgrade marks and best labels"
)
result = addon.RewardUpgrades.get(183)
expect(result == nil, "equipment change invalidates upgrades")
expect(#require("sim").errors == 0, "no simulator Lua errors")
G.GetNumQuestLogChoices, G.GetQuestLogChoiceInfo, G.GetQuestLogItemLink = originalCount, originalInfo, originalLink
