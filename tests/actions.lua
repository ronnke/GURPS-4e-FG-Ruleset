local function noop() end
Session = {IsHost=true}
OptionsManager = {isOption=function() return false end}
Interface = {addKeyedEventHandler=noop, getString=function(k) return k end}
OOBManager = {registerOOBMsgHandler=noop}
Comm = {registerSlashHandler=noop}
CombatManager.isCTHidden = function(a) return a and a.hidden end
ActorManager = {getCTNode=function(a) return a end}
local actions = ActionsManagerGURPS4e
EffectQueryManager.onInit()
EffectManagerGURPS4e.onInit()
ActionEffect.onTabletopInit()
for _,manager in ipairs({ActionGeneral, ActionAbility, ActionMelee, ActionRanged, ActionDefense,
	ActionDamage, ActionHeal, ActionReaction, ActionInitiative, ActionInjury}) do
	manager.onInit()
end
local types = {
	dice=ActionGeneral, ability=ActionAbility, melee=ActionMelee, ranged=ActionRanged,
	dodge=ActionDefense, parry=ActionDefense, block=ActionDefense, damage=ActionDamage,
	heal=ActionHeal, reaction=ActionReaction, initiative=ActionInitiative,
	injuryroll=ActionInjury, injuryrollmanual=ActionInjury,
}
assert(not GameSystem.actions.resistance and not GameSystem.actions.gurpsresistrequest)
for kind in pairs(GameSystem.actions) do
	-- Core owns table and effect. Effect dice only register a result callback.
	if kind == "effectdice" then
		assert(ActionsManager.getResultHandler(kind) == EffectManagerGURPS4e.onEffectDiceRoll)
	elseif kind == "effect" then
		assert(ActionsManager.getResultHandler(kind) == ActionEffect.onEffect)
	elseif kind ~= "table" then
		local m = assert(types[kind], kind)
		assert(m.modRoll and ActionsManager.getModHandler(kind) == m.modRoll, kind)
		assert(m.onRoll and ActionsManager.getResultHandler(kind) == m.onRoll, kind)
		if m == ActionDefense then assert(ActionsManager.getTargetingHandler(kind) == m.getTargeting) end
	end
end
assert(ActionsManager.getPostRollHandler("ranged") == ActionRanged.onPostRoll)
print("PASS native action handlers, targeting and post-roll bindings")

do
	local function check(total, target, success, critical, margin, text)
		local result = actions.getRollResult(total, target)
		assert(result.nTotal == total and result.nTarget == target)
		assert(result.bSuccess == success and result.nMargin == margin)
		assert(result.nMOS == math.max(0, margin) and result.nMOF == math.max(0, -margin))
		assert(result.bCriticalSuccess == (critical and success))
		assert(result.bCriticalFailure == (critical and not success))
		assert(actions.getRollResultText(total, target) == text)
	end
	check(10, 13, true, false, 3, "[ Success! ] by 3")
	check(13, 13, true, false, 0, "[ Success! ] by 0")
	check(14, 12, false, false, -2, "[ Failure! ] by 2")
	check(3, 11, true, true, 8, "[ Critical Success! ] by 8")
	check(5, 15, true, true, 10, "[ Margin Critical! ] by 10")
	check(6, 15, true, false, 9, "[ Success! ] by 9")
	check(6, 16, true, true, 10, "[ Margin Critical! ] by 10")
	check(16, 6, false, true, -10, "[ Critical Failure! ] by 10")
	check(17, 15, false, true, -2, "[ Critical Failure! ] by 2")
	check(17, 16, false, false, -1, "[ Failure! ] by 1")
	-- Automatic outcomes can run counter to the numerical difference.
	check(4, 2, true, true, 0, "[ Critical Success! ]")
	check(17, 20, false, false, 0, "[ Failure! ]")
	check(18, 20, false, true, 0, "[ Critical Failure! ]")
	print("PASS success and failure margins, critical thresholds, automatic outcomes and unchanged chat text")
end

local order = {}
local function record(label) table.insert(order, label) end
actions.createActionMessage = function() return {text="test"} end
actions.total = function() return 10 end
actions.outputRollMessage = function(_,msg)
	assert(not msg.text:find("hidden") and msg.text:find("Success"))
	record("chat")
end
DefenseQueueManager.onDefenseResult = function() record("defense") end
DefenseQueueManager.outputAttackResult = function(msg, _, _, roll, total, target, hits)
	assert(total == 10 and target == 12 and not msg.text:find("hidden"))
	if roll.sType == "melee" then assert(hits == nil) else assert(hits == 0) end
	record(roll.sType)
end
actions.applyAttackEffects = function() record("effects") end
actions.applyAttackSizeModifier = function() record("size") end
ActionRanged.applyRangeModifier = function() record("range") end
local actor, hidden = {}, {hidden=true, sName="hidden"}
for _,kind in ipairs({"melee","ranged","dodge","parry","block","ability"}) do
	local roll = actions.build3d6Roll(kind, nil, "test", 12)
	if kind=="melee" or kind=="ranged" then ActionsManager.getModHandler(kind)(actor, hidden, roll) end
	ActionsManager.getResultHandler(kind)(actor, hidden, roll)
end
assert(table.concat(order,",") == "effects,size,melee,effects,size,range,ranged,chat,defense,chat,defense,chat,defense,chat")
print("PASS check and attack chat, hidden targets and defense timing")

for _,m in ipairs({ActionDamage, ActionHeal, ActionInitiative}) do
	assert(m.notifyApply and m.handleApply)
	Session.IsHost = false
	m.handleApply({sSourceNode="pc",sTargetNode="ct"})
end
Session.IsHost = true
Interface.getString = function() return "%s (%s)" end
OptionsManager.getOption = function() return "d4x" end
actions.applyPreviewEffects = function(_,roll) roll.nMod = 2 return true end
assert(ActionInitiative.getPreviewText(actor):find("1d4"))
assert(ActionReaction.getPreviewText(actor):find("3d"))
assert(ActionInitiative.getInitBonus(4, 2, {}) == 3)
print("PASS apply entry points, client guards, reaction and scaled initiative previews")
