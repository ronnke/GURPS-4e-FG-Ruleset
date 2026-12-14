local function noop() end
Session = {IsHost=true}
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
	ActionDamage, ActionHeal, ActionReaction, ActionInitiative, ActionInjuryRoll, ResistanceManagerGURPS4e}) do
	manager.onInit()
end
local types = {
	dice=ActionGeneral, ability=ActionAbility, melee=ActionMelee, ranged=ActionRanged,
	dodge=ActionDefense, parry=ActionDefense, block=ActionDefense, damage=ActionDamage,
	heal=ActionHeal, reaction=ActionReaction, initiative=ActionInitiative,
	injuryroll=ActionInjuryRoll, injuryrollmanual=ActionInjuryRoll, resistance=ResistanceManagerGURPS4e,
}
for kind in pairs(GameSystem.actions) do
	-- Core owns table and effect. Effect dice only register a result callback.
	if kind == "effectdice" then
		assert(ActionsManager.getResultHandler(kind) == EffectManagerGURPS4e.onEffectDiceRoll)
	elseif kind == "effect" then
		assert(ActionsManager.getResultHandler(kind) == ActionEffect.onEffect)
	elseif kind ~= "table" then
		local m = assert(types[kind], kind)
		local mod = kind == "resistance" and ActionAbility.modRoll or (m.modRoll or m.modHeal)
		assert(mod and ActionsManager.getModHandler(kind) == mod, kind)
		assert(m.onRoll and ActionsManager.getResultHandler(kind) == m.onRoll, kind)
		if m == ActionDefense then assert(ActionsManager.getTargetingHandler(kind) == m.getTargeting) end
	end
end
assert(ActionsManager.getPostRollHandler("ranged") == ActionRanged.onRangedRoll)
print("PASS native action handlers, targeting and post-roll bindings")

local order = {}
local function record(label) table.insert(order, label) end
actions.createActionMessage = function() return {text="test"} end
actions.total = function() return 10 end
actions.outputRollMessage = function(_,msg)
	assert(not msg.text:find("hidden") and msg.text:find("Success"))
	record("chat")
end
DefenseQueueManagerGURPS4e.onDefenseResult = function() record("defense") end
DefenseQueueManagerGURPS4e.outputAttackResult = function(msg, _, _, roll, total, target, hits)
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
OptionsManager = {getOption=function() return "d4x" end}
actions.applyPreviewEffects = function(_,roll) roll.nMod = 2 return true end
assert(ActionInitiative.getPreviewText(actor):find("1d4"))
assert(ActionReaction.getPreviewText(actor):find("3d"))
assert(ActionInitiative.getInitBonus(4, 2, {}) == 3)
print("PASS apply entry points, client guards, reaction and scaled initiative previews")
