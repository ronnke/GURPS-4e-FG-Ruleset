--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _tKinds = { skilllist = "SKILL", spelllist = "SPELL", powerlist = "POWER", otherlist = "OTHER" };
local _tIcons = { heal = "button_action_heal", damage = "button_action_damage", effect = "button_action_effect" };

-- These are action records under gurpsactions. Core's global power handlers
-- also control unrelated records and default use, which must stay independent.
function getActionTypes()
	return { "heal", "damage", "effect" };
end

function onInit()
	for _,sType in ipairs(AbilityActionsGURPS4e.getActionTypes()) do
		local fnRegister = PowerActionManagerCore.registerActionType;
		if PowerActionManagerCore.isActionType(sType) then
			fnRegister = PowerActionManagerCore.overrideActionType;
		end
		fnRegister(sType, {
			fnGetButtonIcons = AbilityActionsGURPS4e.getIcons,
			fnGetText = AbilityActionsGURPS4e.getText,
			fnGetTooltip = AbilityActionsGURPS4e.getTooltip,
			fnPerform = AbilityActionsGURPS4e.perform,
			fnGetGurpsRolls = AbilityActionsGURPS4e.buildLinkedRolls,
		});
	end
end

function getKind(nodeAbility)
	return _tKinds[DB.getName(DB.getParent(nodeAbility))];
end

function getCheck(nodeAbility)
	local sKind = AbilityActionsGURPS4e.getKind(nodeAbility);
	if sKind then
		return ActionAbility.getNodeRoll(sKind, nodeAbility);
	end
end

function addAction(nodeAbility, sType)
	if not _tIcons[sType] or not nodeAbility or DB.isReadOnly(nodeAbility) then
		return;
	end
	local nodeList = DB.createChild(nodeAbility, "gurpsactions");
	local nodeAction = nodeList and DB.createChild(nodeList);
	if nodeAction then
		DB.setValue(nodeAction, "type", "string", sType);
		DB.setValue(nodeAbility, "actionready", "number", 1);
	end
	return nodeAction;
end

function getIcons(_, tData)
	local sIcon = _tIcons[tData.sType];
	return sIcon, sIcon .. "_down";
end

function getText(nodeAction)
	return StringManager.trim(DB.getValue(nodeAction, "expression", ""));
end

local function getContext(nodeAction)
	local nodeAbility = DB.getChild(nodeAction, "...");
	return ActorManagerGURPS4e.resolveActor(nodeAbility), DB.getValue(nodeAbility, "name", ""),
			PowerActionManagerCore.getActionText(nodeAction);
end

function getTooltip(nodeAction, tData)
	local rActor, sName, sText = getContext(nodeAction);
	local sHint = Interface.getString("gurps_action_hint_" .. tData.sType);
	if sText == "" then
		return sHint;
	end
	local sPreview;
	if tData.sType == "heal" then
		sPreview = ActionHeal.getPreviewText(rActor, ActionHeal.getRoll(sName, "", sText));
	elseif tData.sType == "damage" then
		sPreview = ActionDamage.getPreviewText(rActor, ActionDamage.getRolls(rActor, sName, "", sText));
	end
	return sPreview or (sName .. " - " .. sText);
end

local function getEffect(nodeAction, sText)
	local rEffect = EffectManager.decodeEffectFromText(sText);
	if rEffect then
		rEffect.nDuration = math.max(0, DB.getValue(nodeAction, "duration", 0));
	end
	return rEffect;
end

-- Queue entries need individual rolls, including each part of a damage expression.
function getLinkedRolls(nodeAction, rActor, sName)
	local tData = PowerActionManagerCore.resolveActionTypeData(nodeAction, { rActor = rActor, sName = sName });
	if not _tIcons[tData.sType] then
		return {};
	end
	return PowerActionManagerCore.callActionTypeFunction("fnGetGurpsRolls", nodeAction, tData) or {};
end

function buildLinkedRolls(nodeAction, tData)
	local sType, rActor, sName = tData.sType, tData.rActor, tData.sName;
	local sText = PowerActionManagerCore.getActionText(nodeAction);
	if sText == "" then
		return {};
	elseif sType == "heal" then
		return { ActionHeal.getRoll(sName, "", sText) };
	elseif sType == "damage" then
		return ActionDamage.getRolls(rActor, sName, "", sText);
	elseif sType == "effect" then
		local rEffect = getEffect(nodeAction, sText);
		if rEffect then
			-- Never read the live selection for a linked roll. Core supplies
			-- the surviving filter targets at queue dispatch.
			return { ActionEffect.getRoll(rActor, rEffect, {}) };
		end
	end
	return {};
end

function perform(nodeAction, tData)
	local rActor, sName, sText = getContext(nodeAction);
	if not rActor then
		return;
	end
	if sText == "" then
		ChatManager.SystemMessage(Interface.getString("gurps_action_hint_" .. tData.sType));
		return;
	end
	if tData.sType == "heal" then
		ActionHeal.performRoll(tData.draginfo, rActor, sName, "", sText);
	elseif tData.sType == "damage" then
		ActionDamage.performRoll(tData.draginfo, rActor, sName, "", sText);
	elseif tData.sType == "effect" then
		local rEffect = getEffect(nodeAction, sText);
		if rEffect then
			ActionEffect.performRoll(tData.draginfo, rActor, rEffect);
		end
	end
end
