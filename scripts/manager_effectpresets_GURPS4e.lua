--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local EFFECT_LIST = "effects";
local FIELD_KEY = "gurps_builtin";
local FIELD_SIGNATURE = "gurps_builtin_sig";

local _tEffectVars = { "sName", "nDuration", "sUnits", "sExpiration", "sInitSource", "sApply", "nGMOnly" };

function onTabletopInit()
	if Session.IsHost then
		EffectPresetManagerGURPS4e.refreshEffects();
	end
end

--
-- Built-in effects
--

local function getSignature(nodeEffect)
	local rEffect = EffectManager.getEffect(nodeEffect);
	local tValues = {};
	for _,sVar in ipairs(_tEffectVars) do
		table.insert(tValues, tostring(rEffect[sVar]));
	end
	return table.concat(tValues, "|");
end

local function releaseEffect(nodeEffect)
	DB.deleteChild(nodeEffect, FIELD_KEY);
	DB.deleteChild(nodeEffect, FIELD_SIGNATURE);
end

local function clearEffect(nodeEffect)
	for _,sVar in ipairs(_tEffectVars) do
		DB.deleteChild(nodeEffect, EffectVarManager.getEffectVar(sVar).sDBField);
	end
end

local function writeEffect(nodeEffect, sKey, tPreset)
	clearEffect(nodeEffect);
	EffectManager.setEffect(nodeEffect, {
		sName = tPreset.sName,
		nDuration = tPreset.nDuration,
		sExpiration = tPreset.sExpiration,
		sApply = tPreset.sApply,
		sInitSource = "target",
	});
	DB.setValue(nodeEffect, FIELD_KEY, "string", sKey);
	DB.setValue(nodeEffect, FIELD_SIGNATURE, "string", getSignature(nodeEffect));
end

local function releaseChangedEffects()
	local tUnchanged = {};
	for _,nodeEffect in ipairs(DB.getChildList(EFFECT_LIST)) do
		local sKey = DB.getValue(nodeEffect, FIELD_KEY, "");
		if sKey ~= "" then
			if tUnchanged[sKey] or (getSignature(nodeEffect) ~= DB.getValue(nodeEffect, FIELD_SIGNATURE, "")) then
				releaseEffect(nodeEffect);
			else
				tUnchanged[sKey] = nodeEffect;
			end
		end
	end
	return tUnchanged;
end

function refreshEffects()
	local tPresets = DataCommon.effectpresets or {};
	local tUnchanged = releaseChangedEffects();
	for sKey,nodeEffect in pairs(tUnchanged) do
		if not tPresets[sKey] then
			DB.deleteNode(nodeEffect);
		end
	end
	for sKey,tPreset in pairs(tPresets) do
		writeEffect(tUnchanged[sKey] or DB.createChild(EFFECT_LIST), sKey, tPreset);
	end
end
