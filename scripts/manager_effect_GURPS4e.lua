-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- Effect timing uses CoreRPG's effect system:
--   * Durations are in seconds. One combat turn is one second, so CoreRPG's "round" unit is
--     shown as SEC, and minutes, hours and days convert to seconds when an effect is added.
--   * Counting down (start of turn, end of turn, end of next turn) is CoreRPG's own countdown,
--     lined up with GURPS turn order by CombatManagerGURPS4e.syncTurnOrder.
--   * GURPS adds two expiration options that count up instead and never expire:
--     "incstart" (start of turn) and "incend" (end of turn), on the bearer's turn, or for a
--     global effect on its source's turn (once per round with no source).
--   * Hour and day effects keep their number and never count down. They are stored with the
--     GURPS expiration "hour" or "day", which CoreRPG's countdown ignores. An effect added with
--     CoreRPG's "hour" or "day" unit (library effects) is given that expiration instead of being
--     converted to seconds (see onEffectAddSetupDuration).
--   * Permanent effects use the GURPS expiration "perm": duration 0, never counted or expired.
--   * All hooks are CoreRPG's GameManager hooks, chained to any handler set before them.
--
-- Effect modifiers on rolls (see "Effect modifiers on rolls" below) use CoreRPG's effect queries.

-- CoreRPG's own values for counting down; CoreRPG's countdown only recognises these.
EXPIRATION_DECSTART = "";
EXPIRATION_DECEND = "end";
EXPIRATION_DECENDNEXT = "endnext";
EXPIRATION_INCSTART = "incstart";
EXPIRATION_INCEND = "incend";
EXPIRATION_HOUR = "hour";
EXPIRATION_DAY = "day";
EXPIRATION_PERM = "perm";

-- CoreRPG's parser of an effect part, kept when onInit puts parseEffectCompSimple in its place.
local _fnParseEffectCompSimple = nil;

function onInit()
	EffectVarManager.setUnitDurationMult("minute", 60);

	-- GURPS dice in effects: "DMG: 1d" and "INJ: 4d+2" are read as 1d6 and 4d6+2.
	_fnParseEffectCompSimple = EffectManager.parseEffectCompSimple;
	EffectManager.parseEffectCompSimple = EffectManagerGURPS4e.parseEffectCompSimple;

	-- CoreRPG converts every unit to rounds when an effect is added. Hours and days must not tick,
	-- so they keep their number under the GURPS hour or day expiration.
	local fnPrevSetupDuration = EffectVarManager.onEffectAddSetupDuration;
	EffectVarManager.onEffectAddSetupDuration = function(rActor, rEffect)
		if EffectManagerGURPS4e.setupNoTickUnits(rEffect) then
			return;
		end
		fnPrevSetupDuration(rActor, rEffect);
	end;

	EffectManagerGURPS4e.registerEffectQueries();

	-- Show GURPS expirations in effect summaries, next to CoreRPG's own.
	local tExpirationVar = EffectVarManager.getEffectVar("sExpiration");
	if tExpirationVar then
		tExpirationVar.fDisplay = EffectManagerGURPS4e.getExpirationSummary;
	end

	local fnPrevStartTurn = GameManager.getFunction("onActorStartTurn");
	GameManager.setFunction("onActorStartTurn", function(rActor)
		if fnPrevStartTurn then
			fnPrevStartTurn(rActor);
		end
		EffectManagerGURPS4e.onActorStartTurn(rActor);
	end);

	local fnPrevEndTurn = GameManager.getFunction("onActorEndTurn");
	GameManager.setFunction("onActorEndTurn", function(rActor)
		if fnPrevEndTurn then
			fnPrevEndTurn(rActor);
		end
		EffectManagerGURPS4e.onActorEndTurn(rActor);
	end);

	local fnPrevPreAdd = GameManager.getFunction("onEffectPreAdd");
	GameManager.setFunction("onEffectPreAdd", function(rActor, rEffect)
		if not EffectManagerGURPS4e.onEffectPreAdd(rActor, rEffect) then
			return false;
		end
		if fnPrevPreAdd then
			return fnPrevPreAdd(rActor, rEffect);
		end
		return true;
	end);

	local fnPrevTextEncode = GameManager.getFunction("onEffectTextEncode");
	GameManager.setFunction("onEffectTextEncode", function(rEffect)
		local tOutput = {};
		if fnPrevTextEncode then
			local sPrev = fnPrevTextEncode(rEffect);
			if (sPrev or "") ~= "" then
				table.insert(tOutput, sPrev);
			end
		end
		local sGURPS = EffectManagerGURPS4e.onEffectTextEncode(rEffect);
		if (sGURPS or "") ~= "" then
			table.insert(tOutput, sGURPS);
		end
		return table.concat(tOutput, " ");
	end);

	local fnPrevTextDecode = GameManager.getFunction("onEffectTextDecode");
	GameManager.setFunction("onEffectTextDecode", function(sEffect, rEffect)
		local s = sEffect;
		if fnPrevTextDecode then
			s = fnPrevTextDecode(s, rEffect) or s;
		end
		return EffectManagerGURPS4e.onEffectTextDecode(s, rEffect);
	end);
end

function isCounterExpiration(sExpiration)
	return (sExpiration == EXPIRATION_INCSTART) or (sExpiration == EXPIRATION_INCEND);
end
function isCounterEffect(nodeEffect)
	return EffectManagerGURPS4e.isCounterExpiration(EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", ""));
end
-- CoreRPG's count-down expirations: start of turn ("") and end of turn.
function isCountDownExpiration(sExpiration)
	return ((sExpiration or "") == EXPIRATION_DECSTART) or (sExpiration == EXPIRATION_DECEND);
end
-- Hour, day and permanent effects never count down in combat.
function isNoTickExpiration(sExpiration)
	return (sExpiration == EXPIRATION_HOUR) or (sExpiration == EXPIRATION_DAY) or (sExpiration == EXPIRATION_PERM);
end
function isNoTickEffect(nodeEffect)
	return EffectManagerGURPS4e.isNoTickExpiration(EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", ""));
end

-- Effect windows (CT and effect list): a permanent effect hides its duration controls, and
-- any duration left in the field is cleared.
function updatePermControls(w)
	if not w or not w.expiration or (w.expiration.getValue() ~= EXPIRATION_PERM) then
		return;
	end
	for _,sControl in ipairs({ "duration", "unit", "initsource", "init" }) do
		if w[sControl] then
			w[sControl].setVisible(false);
		end
	end
	local nodeEffect = w.getDatabaseNode();
	if nodeEffect and DB.isOwner(nodeEffect) and not DB.isReadOnly(nodeEffect) and (DB.getValue(nodeEffect, "duration", 0) ~= 0) then
		DB.setValue(nodeEffect, "duration", "number", 0);
	end
end

function onActorStartTurn(rActor)
	EffectManagerGURPS4e.incrementCounters(rActor, EXPIRATION_INCSTART);
	EffectManagerGURPS4e.applyOngoingEffects(rActor);
end
function onActorEndTurn(rActor)
	EffectManagerGURPS4e.incrementCounters(rActor, EXPIRATION_INCEND);
end

-- Counts up the counters that belong to this turn: the actor's own CT effects, and global effects
-- whose source is the actor (or applied on its turn). Global counters with no source count once
-- per round: +STA on the first turn, +END on the last.
function incrementCounters(rActor, sExpiration)
	local nodeCT = ActorManager.getCTNode(rActor);
	if not nodeCT then
		return;
	end

	for _,nodeEffect in ipairs(ActorEffectManager.getCombatantEffectNodes(rActor)) do
		if EffectManagerGURPS4e.isActiveCounter(nodeEffect, sExpiration) then
			EffectManagerGURPS4e.incrementCounter(nodeEffect);
		end
	end

	local nPosition = DB.getValue(nodeCT, "initresult", 0);
	local sPathCT = DB.getPath(nodeCT);
	local bRoundTurn = nil;
	local function isRoundTurn()
		if bRoundTurn == nil then
			if sExpiration == EXPIRATION_INCSTART then
				bRoundTurn = (nPosition == 1);
			else
				local nLast = 0;
				for _,v in pairs(CombatManager.getCombatantNodes()) do
					nLast = math.max(nLast, DB.getValue(v, "initresult", 0));
				end
				bRoundTurn = (nPosition == nLast);
			end
		end
		return bRoundTurn;
	end
	CombatManager.callForEachGlobalEffect(function(nodeEffect)
		if EffectManagerGURPS4e.isActiveCounter(nodeEffect, sExpiration) and
				EffectManagerGURPS4e.isGlobalCounterTurn(nodeEffect, sPathCT, nPosition, isRoundTurn) then
			EffectManagerGURPS4e.incrementCounter(nodeEffect);
		end
	end);
end
function isGlobalCounterTurn(nodeEffect, sPathCT, nPosition, fnIsRoundTurn)
	if EffectVarManager.getEffectVarFromNode(nodeEffect, "sInitSource", "") == "turn" then
		return (EffectVarManager.getEffectVarFromNode(nodeEffect, "nInit", 0) == nPosition);
	end
	local rSource = EffectManager.getSourceActor(nodeEffect);
	local nodeSourceCT = rSource and ActorManager.getCTNode(rSource);
	if nodeSourceCT then
		return (DB.getPath(nodeSourceCT) == sPathCT);
	end
	return fnIsRoundTurn();
end

function isActiveCounter(nodeEffect, sExpiration)
	return (DB.getValue(nodeEffect, "isactive", 0) ~= 0) and
			(EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", "") == sExpiration);
end
function incrementCounter(nodeEffect)
	local nCount = EffectVarManager.getEffectVarFromNode(nodeEffect, "nDuration", 0);
	EffectVarManager.setEffectVarToNode(nodeEffect, "nDuration", nCount + 1);
end

-- CoreRPG's "hour" and "day" units: the effect keeps its number and gets the matching GURPS
-- expiration, which never counts down. Returns true when it handled the effect.
local _tNoTickUnits = { ["hour"] = EXPIRATION_HOUR, ["day"] = EXPIRATION_DAY };
function setupNoTickUnits(rEffect)
	if not rEffect then
		return false;
	end
	local sExpiration = _tNoTickUnits[rEffect.sUnits or ""];
	if not sExpiration then
		return false;
	end
	if EffectManagerGURPS4e.isCounterExpiration(rEffect.sExpiration) or (rEffect.sExpiration == EXPIRATION_PERM) then
		-- Counters and permanent effects ignore units.
		rEffect.sUnits = "";
		return false;
	end
	rEffect.nDuration = rEffect.nDuration or 0;
	rEffect.sExpiration = sExpiration;
	rEffect.sUnits = "";
	return true;
end

-- The nGMOnly value for an effect the ruleset adds by itself (Shock, Low FP). On a combatant that is
-- not friendly these are for the GM only, unless the AUTOEFFVIS option shows them to all. A friendly
-- combatant's are always shown.
function getAutoEffectGMOnly(rActor)
	if OptionsManager.isOption("AUTOEFFVIS", "all") or ActorManager.isFaction(rActor, "friend") then
		return 0;
	end
	return 1;
end
-- Adds an effect the ruleset applies by itself, with no duration of its own.
function addAutoEffect(rActor, sEffect, sExpiration)
	EffectManager.addEffectByTable(rActor, {
		sName = sEffect,
		nDuration = 0,
		sExpiration = sExpiration,
		nGMOnly = EffectManagerGURPS4e.getAutoEffectGMOnly(rActor),
	});
end
-- The effects on rActor's CT entry whose name, the first part of the label, is sName ("Shock").
function getEffectNodesByName(rActor, sName)
	local tNodes = {};
	local nodeCT = ActorManager.getCTNode(rActor);
	if nodeCT then
		for _,nodeEffect in ipairs(DB.getChildList(nodeCT, "effects")) do
			if EffectManager.parseEffect(DB.getValue(nodeEffect, "label", ""))[1] == sName then
				table.insert(tNodes, nodeEffect);
			end
		end
	end
	return tNodes;
end

-- Says in chat why an effect was not added, worded as CoreRPG words its own.
local function announceNotAdded(rActor, rEffect, sStatusRes)
	if rEffect.bSkipAnnounce then
		return;
	end
	local sMsg = string.format("%s ['%s'] -> [%s]", Interface.getString("effect_label"), rEffect.sName or "", Interface.getString(sStatusRes));
	EffectManager.message(sMsg, rActor, ((rEffect.nGMOnly or 0) == 1));
end

function onEffectPreAdd(rActor, rEffect)
	if EffectManagerGURPS4e.isImmuneToEffect(rActor, rEffect) then
		announceNotAdded(rActor, rEffect, "effect_status_targetimmune");
		return false;
	end

	if rEffect.sExpiration == EXPIRATION_PERM then
		rEffect.nDuration = 0;
	elseif EffectManagerGURPS4e.isCountDownExpiration(rEffect.sExpiration) and ((rEffect.nDuration or 0) <= 0) then
		rEffect.sExpiration = EXPIRATION_PERM;
		rEffect.nDuration = 0;
	end

	-- No source on the CT (none, or a sheet that isn't in combat): count on the bearer's turn.
	if (rEffect.sInitSource or "") == "" then
		local rSource = ((rEffect.sSource or "") ~= "") and EffectManager.getSourceActor(rEffect);
		if not (rSource and ActorManager.getCTNode(rSource)) then
			local nodeCT = ActorManager.getCTNode(rActor);
			if nodeCT then
				rEffect.nInit = DB.getValue(nodeCT, "initresult", 0);
			end
		end
	end

	-- A counter is not added twice: one of the same name already counts.
	if not EffectManagerGURPS4e.isCounterExpiration(rEffect.sExpiration) then
		return true;
	end
	for _,nodeEffect in ipairs(ActorEffectManager.getCombatantEffectNodes(rActor)) do
		if (EffectVarManager.getEffectVarFromNode(nodeEffect, "sName", "") == (rEffect.sName or "")) and
				EffectManagerGURPS4e.isCounterEffect(nodeEffect) then
			announceNotAdded(rActor, rEffect, "effect_status_exists");
			return false;
		end
	end
	return true;
end

local _tLegacyUnitTags = {
	["sec"] = "[UNITS SEC]",
	["sec+"] = "[UNITS SEC+]",
	["min"] = "[UNITS MIN]",
	["hr"] = "[UNITS HR]",
};

function onEffectTextEncode(rEffect)
	local tOutput = {};
	local sExpiration = EffectManagerGURPS4e.getExpirationTag(rEffect);
	if sExpiration ~= "" then
		table.insert(tOutput, sExpiration);
	end
	local sLegacyUnits = _tLegacyUnitTags[rEffect.sUnits or ""];
	if sLegacyUnits then
		table.insert(tOutput, sLegacyUnits);
	end
	return table.concat(tOutput, " ");
end
function getExpirationSummary(nodeEffect)
	local s = EffectVarManager.getEffectVarExpirationSummary(nodeEffect);
	if (s or "") ~= "" then
		return s;
	end
	return EffectManagerGURPS4e.getExpirationTag({ sExpiration = EffectVarManager.getEffectVarFromNode(nodeEffect, "sExpiration", "") });
end
-- How the GURPS expirations are written in effect text and summaries. CoreRPG writes its own.
local _tExpirationTags = {
	[EXPIRATION_INCSTART] = "[INCSTART]",
	[EXPIRATION_INCEND] = "[INCEND]",
	[EXPIRATION_HOUR] = "[UNITS HR]",
	[EXPIRATION_DAY] = "[UNITS DAY]",
	[EXPIRATION_PERM] = "[PERM]",
};
function getExpirationTag(rEffect)
	return _tExpirationTags[rEffect.sExpiration or ""] or "";
end

local function removeTag(s, sTag)
	local nCount;
	s, nCount = s:gsub("%s*%[" .. sTag .. "%]", "");
	return s, (nCount > 0);
end

function onEffectTextDecode(sEffect, rEffect)
	local s, bFound = removeTag(sEffect, "PERM");
	if bFound then
		s = removeTag(s, "UNITS [^%]]*");
		for _,sTag in ipairs({ "ENDTURN", "ENDNEXT", "INCSTART", "INCEND" }) do
			s = removeTag(s, sTag);
		end
		rEffect.sExpiration = EXPIRATION_PERM;
		return s;
	end

	if s:match("%[ENDNEXT%]") then
		return (removeTag(s, "UNITS [^%]]*"));
	end

	local bHour, bDay;
	s, bHour = removeTag(s, "UNITS HR");
	s, bDay = removeTag(s, "UNITS DAY");
	if bHour or bDay then
		for _,sTag in ipairs({ "ENDTURN", "INCSTART", "INCEND" }) do
			s = removeTag(s, sTag);
		end
		rEffect.sExpiration = bHour and EXPIRATION_HOUR or EXPIRATION_DAY;
		return s;
	end

	s, bFound = removeTag(s, "INCEND");
	if bFound then
		rEffect.sExpiration = EXPIRATION_INCEND;
	end
	s, bFound = removeTag(s, "INCSTART");
	if bFound then
		rEffect.sExpiration = EXPIRATION_INCSTART;
	end
	s, bFound = removeTag(s, "UNITS SEC");
	if bFound then
		rEffect.sExpiration = EXPIRATION_DECEND;
	end
	s, bFound = removeTag(s, "UNITS SEC%+");
	if bFound then
		rEffect.sExpiration = EXPIRATION_INCEND;
	end

	return s;
end

-- Effect parsing and IF:/IFT: conditionals are CoreRPG's (EffectManager and EffectQueryManager).
-- registerEffectQueries below adds the GURPS conditions and filter words to them, and
-- parseEffectCompSimple the GURPS dice.

--
-- Effect modifiers on rolls
--
-- Rolls read effect tags through CoreRPG's effect queries (EffectManager.getBonusMod), so IF:/IFT:
-- conditionals, targeted effects and expiration on use work as in other rulesets. All matching
-- effects stack. Numbers are modifiers to the roll (to effective skill for success rolls).
--
-- Words or names after the number, separated by commas, limit which rolls a tag applies to,
-- matched without regard to case (e.g. "SKILL: +2 Stealth, Climbing"):
--   SKILL: +2 Stealth       only Stealth rolls ("Guns (Pistol)" is also matched by "Guns")
--   ATK: +4 melee           only melee attacks
--   DEF: +3 dodge           only dodge rolls
--   DX: -2 !attack          DX-based rolls except attacks ("!" excludes)
-- A tag with no words applies to every roll that reads it.
--
-- Tags and the rolls that read them:
--   ST, DX, IQ, HT, WILL, PER   rolls against that attribute only. They don't reach skills, attacks
--                               or Will and Per from IQ: chain tags in one effect for that, such as
--                               "DX: -2; ATK: -2".
--   CHECK                       attribute, skill, spell, power, attack and defense rolls. Words filter
--                               as for the roll's own tag, so "CHECK: -2 dx" skips attacks and defenses.
--   SKILL                       skill rolls (and NPC ability rolls), by name
--   SPELL                       spell rolls, by name
--   POWER                       power and other ability rolls, by name
--   ATK                         melee and ranged attack rolls ("melee", "ranged", weapon or mode name)
--   @ATK                        on the target: attacks made against it
--   DEF                         dodge, parry and block rolls ("dodge", "parry", "block", weapon name)
--   @DEF                        on the attacker (when the defender targets it): defenses against it
--   REACT                       reaction rolls
--   INIT                        initiative rolls
--   DMG                         damage rolls: dice and modifier join the roll's formula ("DMG: 1d+1",
--                               "DMG: +2 cut", "DMG: +1 melee"; weapon, mode and damage types filter)
--
-- Damage taken, read by the CT damage window (words filter by hit location, damage type, weapon and
-- mode name, and "melee" or "ranged"):
--   @DMG                        on the target: adds to the damage of hits on it, before DR
--                               ("@DMG: +2", "@DMG: 1d burn"); dice are rolled once for a hit
--   DR                          adds to DR ("DR: 3", "DR: 2 skull", "DR: 5 burn")
--   VULN                        multiplies injury; the highest counts ("VULN: 2 burn")
--   DMGRED                      divides injury, minimum 1; the highest counts ("DMGRED: 2")
--   IMMUNE                      no injury from matching damage; words filter by damage type only,
--                               not hit location ("IMMUNE: tox")
--
-- Injury, read by the CT damage window too. The number is added to the injury itself, after DR, the
-- wound modifier, VULN and DMGRED, and only when the hit does injury. Dice are rolled once for a hit:
--   INJ                         on the attacker: injury its hits do ("INJ: +1", "INJ: 1d cut")
--   @INJ                        on the target: injury done to it ("@INJ: -1")
--
-- IMMUNE also blocks effects by name: an effect is not added to a bearer of "IMMUNE: <name>" when one
-- of its untagged parts matches, without regard to case ("IMMUNE: stunned" blocks "Stunned" and
-- "Stunned; DEF: -4"; "IMMUNE: shock" blocks Shock). Only named immunities block effects.
--
-- Ongoing, at the start of the bearer's turn:
--   DMGO                        rolls damage onto the bearer, which lands in the CT damage list like a
--                               hit ("DMGO: 1d-1 burn")
--   FATO                        fatigue the same way ("FATO: 1")
--   HEALO                       heals HP, or FP with the word "FP" ("HEALO: 1", "HEALO: 1 FP")

TAG_CHECK = "CHECK";
TAG_SKILL = "SKILL";
TAG_SPELL = "SPELL";
TAG_POWER = "POWER";
TAG_ATTACK = "ATK";
TAG_ATTACK_AGAINST = "@ATK";
TAG_DEFENSE = "DEF";
TAG_DEFENSE_AGAINST = "@DEF";
TAG_REACTION = "REACT";
TAG_INIT = "INIT";
TAG_DAMAGE = "DMG";
TAG_DAMAGE_AGAINST = "@DMG";
TAG_DR = "DR";
TAG_VULN = "VULN";
TAG_DMGRED = "DMGRED";
TAG_IMMUNE = "IMMUNE";
TAG_INJURY = "INJ";
TAG_INJURY_AGAINST = "@INJ";
TAG_DAMAGE_ONGOING = "DMGO";
TAG_FATIGUE_ONGOING = "FATO";
TAG_HEAL_ONGOING = "HEALO";

-- Attribute effect tags, by attribute name or abbreviation in lower case.
local _tAttributeTags = {
	["st"] = "ST", ["strength"] = "ST",
	["dx"] = "DX", ["dexterity"] = "DX",
	["iq"] = "IQ", ["intelligence"] = "IQ",
	["ht"] = "HT", ["health"] = "HT",
	["will"] = "WILL",
	["per"] = "PER", ["perception"] = "PER",
};
-- Key under which GURPS roll descriptors travel in CoreRPG's effect query filter data.
local FILTER_KEY = "gurps";

function registerEffectQueries()
	-- IF:/IFT: conditionals (CONDITION, FACTION, RANGE, STATUS, NAME, TAG, CUSTOM), with GURPS conditions
	-- recognised by name, as in "IF: Prone".
	EffectManager.registerBasicConditionals();
	local tConditions = {};
	for _,s in ipairs(DataCommon.conditions or {}) do
		table.insert(tConditions, s:lower());
	end
	-- Conditions added under another name by a preset button, such as "All Out Defense".
	local tAdded = {};
	for _,tPreset in pairs(DataCommon.conditionpresets or {}) do
		local s = (tPreset.sEffectName or ""):lower();
		if (s ~= "") and not tAdded[s] then
			tAdded[s] = true;
			table.insert(tConditions, s);
		end
	end
	EffectQueryManager.setConditionalCheckDescriptors("CONDITION", tConditions);

	-- STATUS uses the GURPS health statuses ("IF: Serious"), not CoreRPG's percentage bands.
	local tStatus = {};
	for _,s in ipairs(EffectManagerGURPS4e.getHealthStatusNames()) do
		table.insert(tStatus, s:lower());
	end
	table.insert(tStatus, "wounded");
	EffectManager.setConditionalCheck("STATUS", EffectManagerGURPS4e.onStatusCheck, tStatus);

	-- Queries made with GURPS roll descriptors filter effect components by those descriptors; all other
	-- queries keep the filter set before this one.
	local fnPrevCompFilter = GameManager.getFunction("onEffectCheckCompFilter");
	GameManager.setFunction("onEffectCheckCompFilter", function(tCompData, tCheckData)
		local tDescriptors = tCheckData and tCheckData.tFilters and tCheckData.tFilters[FILTER_KEY];
		if tDescriptors then
			return EffectManagerGURPS4e.checkCompDescriptors(tCompData, tCheckData, tDescriptors);
		end
		if fnPrevCompFilter then
			return fnPrevCompFilter(tCompData, tCheckData);
		end
		return true;
	end);
end

-- An effect part with GURPS dice written out for CoreRPG: a "d" with no number of sides is a d6, so
-- "DMG: 1d burn" is "DMG: 1d6 burn" and "INJ: 4d+2" is "INJ: 4d6+2". Dice with their sides ("1d4+2")
-- and parts with no dice are returned unchanged. Only the dice right after the tag are read, as CoreRPG
-- reads them, so filter words are never changed.
function normalizeEffectDice(s)
	local sHead, sDice, sTail = (s or ""):match("^(%s*@?%w+:%s*)([%.%w%+%-]+)(.*)$");
	if not sDice or not sDice:match("[dD]") then
		return s;
	end
	local sNew = sDice:gsub("%f[%w](%d*)[dD]%f[^%w]", "%1d6");
	if (sNew == sDice) or not DiceManager.isDiceString(sNew) then
		return s;
	end
	return sHead .. sNew .. sTail;
end

-- The amount tags: the damage and injury tags, which can multiply and say how they round.
--   "DMG: x2.5" multiplies and "DMG: /5" divides, in place of the number.
--   The halving words are not read in these tags: "DMG: /2 [up]" is written in place of "DMG: half-up".
--   "[up]", "[down]" or "[nearest]" rounds a fraction that way, as in "DMG: +2.4 [up]". Down when not given.
local _tAmountTags = { ["DMG"] = true, ["@DMG"] = true, ["INJ"] = true, ["@INJ"] = true, ["VULN"] = true, ["DMGRED"] = true };
local _tRoundingWords = { ["up"] = "up", ["down"] = "down", ["nearest"] = "nearest" };
-- When parts round differently, the first of these that any of them asks for is used.
local _tRoundingOrder = { "up", "nearest", "down" };

-- An effect part of an amount tag, with its multiplier and rounding taken out for CoreRPG's parser
-- ("DMG: x2.5 [up] melee" gives "DMG: melee"), and what was taken out: nMult (the multiplier), sMultOp
-- ("x" or "/") and nMultValue (the number written), and sRound. Any other part is returned unchanged,
-- with nil.
function splitEffectAmount(s)
	local sTag, sBody = (s or ""):match("^%s*(@?%w+):%s*(.*)$");
	if not sTag or not _tAmountTags[sTag:upper()] then
		return s, nil;
	end

	local tAmount = {};
	sBody = sBody:gsub("%[%s*(%a+)%s*%]", function(sWord)
		local sRound = _tRoundingWords[sWord:lower()];
		if sRound and not tAmount.sRound then
			tAmount.sRound = sRound;
			return " ";
		end
	end);
	sBody = StringManager.trim(sBody);

	local sOp, sNumber, sRest = sBody:match("^([xX%*/])%s*(%d*%.?%d+)(.*)$");
	local nValue = tonumber(sNumber or "") or 0;
	if sOp and (nValue > 0) and ((sRest == "") or sRest:match("^[%s,]")) then
		tAmount.sMultOp = (sOp == "/") and "/" or "x";
		tAmount.nMultValue = nValue;
		tAmount.nMult = (sOp == "/") and (1 / nValue) or nValue;
		sBody = sRest;
	end
	return sTag .. ": " .. StringManager.trim(sBody), tAmount;
end

-- CoreRPG's parser of an effect part, reading GURPS dice, and the multiplier and rounding of an amount
-- tag. The part's text ("original") stays as written.
function parseEffectCompSimple(s)
	local sParse, tAmount = EffectManagerGURPS4e.splitEffectAmount(s);
	local tCompData = _fnParseEffectCompSimple(EffectManagerGURPS4e.normalizeEffectDice(sParse));
	if s and tCompData then
		tCompData.original = StringManager.trim(s) or "";
		for k,v in pairs(tAmount or {}) do
			tCompData[k] = v;
		end
	end
	return tCompData;
end

-- n rounded to a whole number: "up", "nearest" (a half goes up) or down.
function roundValue(n, sRound)
	-- 2.4 x 5 is not exactly 12 in floating point.
	n = math.floor((n or 0) * 1000000 + 0.5) / 1000000;
	if sRound == "up" then
		return math.ceil(n);
	elseif sRound == "nearest" then
		return math.floor(n + 0.5);
	end
	return math.floor(n);
end
-- Which of two ways to round is used (either may be nil).
function pickRounding(sRound1, sRound2)
	for _,sRound in ipairs(_tRoundingOrder) do
		if (sRound1 == sRound) or (sRound2 == sRound) then
			return sRound;
		end
	end
	return nil;
end

function getHealthStatusNames()
	return {
		ActorManagerGURPS4e.STATUS_HEALTH_HEALTHY, ActorManagerGURPS4e.STATUS_HEALTH_GOOD,
		ActorManagerGURPS4e.STATUS_HEALTH_FAIR, ActorManagerGURPS4e.STATUS_HEALTH_SERIOUS,
		ActorManagerGURPS4e.STATUS_HEALTH_CRITICAL, ActorManagerGURPS4e.STATUS_HEALTH_DEAD,
		ActorManagerGURPS4e.STATUS_HEALTH_DESTROYED,
	};
end
-- IF: STATUS check: true when the actor's GURPS health status is the one named ("Serious"), or for
-- "Wounded" when it has any injury.
function onStatusCheck(rActor, sCheck)
	local sCheckLower = StringManager.trim(sCheck or ""):lower();
	if sCheckLower == "" then
		return false;
	end
	local nPercent, sStatus = ActorManagerGURPS4e.getInjuryPercent(rActor);
	if sCheckLower == "wounded" then
		return (nPercent > 0);
	end
	return (sCheckLower == (sStatus or ""):lower());
end

-- The effect tag for an attribute roll against sAttribute ("DX", "Will", "Perception"), as a list.
function getAttributeTags(sAttribute)
	local tTags = {};
	local sTag = _tAttributeTags[StringManager.trim(sAttribute or ""):lower()];
	if sTag then
		table.insert(tTags, sTag);
	end
	return tTags;
end

-- A set of lower-case words describing a roll. A name with a specialization, such as "Guns (Pistol)",
-- also adds the name without it ("guns"). The list is read with pairs, so a word that is missing (nil)
-- doesn't hide the words after it.
function buildDescriptorSet(tDescriptors)
	local tSet = {};
	for _,v in pairs(tDescriptors or {}) do
		local sWord = StringManager.trim(tostring(v or "")):lower();
		if sWord ~= "" then
			tSet[sWord] = true;
			local sBase = StringManager.trim(sWord:match("^([^%(]+)%(") or "");
			if sBase ~= "" then
				tSet[sBase] = true;
			end
		end
	end
	return tSet;
end

-- Whether an effect component applies to a roll with these descriptors. Words after the number must
-- include one of the roll's descriptors; "!word" excludes rolls with that descriptor; "self" and
-- "!self" work as in CoreRPG. CoreRPG splits the words after the number at commas only, so a halving
-- word (see HALVING_WORDS) comes with its filter ("half-up dodge"): such a part applies only to a
-- halving query (one that has the halving words among its descriptors), and its filter is checked as
-- any other.
function checkCompDescriptors(tCompData, tCheckData, tDescriptors)
	local bRequired = false;
	local bMatched = false;
	for _,s in ipairs(tCompData and tCompData.remainder or {}) do
		local sWord = StringManager.trim(s or ""):lower();
		local sHalf, sRest = EffectManagerGURPS4e.splitHalving(sWord, tCompData);
		if sHalf then
			if not tDescriptors[sHalf] then
				return false;
			end
			sWord = sRest;
		end
		local bNegated = StringManager.startsWith(sWord, "!");
		if bNegated then
			sWord = StringManager.trim(sWord:sub(2));
		end
		if sWord == "self" then
			if ActorManager.isEqual(tCheckData.rActor, tCheckData.rTarget) == bNegated then
				return false;
			end
		elseif sWord ~= "" then
			if bNegated then
				if tDescriptors[sWord] then
					return false;
				end
			else
				bRequired = true;
				if tDescriptors[sWord] then
					bMatched = true;
				end
			end
		end
	end
	return (not bRequired) or bMatched;
end

-- The halving words, written in place of a number in a roll modifier tag, and how each one rounds
-- (see Halving in ActionsManagerGURPS4e).
HALVING_WORDS = { ["half-up"] = "up", ["half"] = "nearest", ["half-down"] = "down" };
-- "half" is an ordinary word too ("Half Sword"), so it has a rule of its own in splitHalving.
local HALVING_PLAIN = "half";

-- A part after the number that starts with a halving word: that word and the rest of the part
-- ("half-up dodge" gives "half-up", "dodge"). nil for any other part. "half" only counts when its
-- component tCompData has no number or dice: "ATK: half Rapier" halves, and "ATK: +1 Half Sword" is a
-- +1 with the filter "Half Sword".
function splitHalving(sPart, tCompData)
	local sFirst, sRest = StringManager.trim(sPart or ""):lower():match("^(%S+)%s*(.-)%s*$");
	if not sFirst or not HALVING_WORDS[sFirst] then
		return nil, nil;
	end
	if (sFirst == HALVING_PLAIN) and not (tCompData and ((tCompData.mod or 0) == 0) and (#(tCompData.dice or {}) == 0)) then
		return nil, nil;
	end
	return sFirst, sRest;
end

-- Effect query data for a roll with these descriptors. rTarget is the other party of the roll, for IFT:
-- and targeted effects. tExtra adds CoreRPG query options, such as bIgnoreExpire.
function buildQueryData(tDescriptors, rTarget, tExtra)
	local tData = {
		rTarget = rTarget,
		tFilter = { [FILTER_KEY] = EffectManagerGURPS4e.buildDescriptorSet(tDescriptors) },
	};
	for k,v in pairs(tExtra or {}) do
		tData[k] = v;
	end
	return tData;
end

-- The total modifier of rActor's sTag effects that apply to a roll with these descriptors, and the
-- number of effects counted.
function getEffectModifier(rActor, sTag, tDescriptors, rTarget, tExtra)
	if not rActor or ((sTag or "") == "") then
		return 0, 0;
	end
	return EffectManager.getBonusMod(rActor, sTag, EffectManagerGURPS4e.buildQueryData(tDescriptors, rTarget, tExtra));
end

-- The effect components of rActor's sTag effects that apply to a roll with these descriptors.
function getEffectComps(rActor, sTag, tDescriptors, rTarget, tExtra)
	if not rActor or ((sTag or "") == "") then
		return {};
	end
	return EffectManager.getCompsDataByTag(rActor, sTag, EffectManagerGURPS4e.buildQueryData(tDescriptors, rTarget, tExtra));
end

-- What rActor's effects of an amount tag come to, for a roll or hit with these descriptors. Each step
-- of the damage sequence adds first and then multiplies:
--   tAdd    the parts that add a number or dice; nAdd is their numbers added up, before rounding, and
--           sAddRound how the sum is rounded
--   tMult   the parts that multiply; nMult is their multipliers multiplied together, and sMultRound how
--           the result is rounded
--   nCount  how many parts counted
-- tAmounts continues an earlier call, for a step that reads two tags (INJ and @INJ). fnSkip(tComp)
-- leaves a part out.
function getEffectAmounts(rActor, sTag, tDescriptors, rTarget, tExtra, tAmounts, fnSkip)
	tAmounts = tAmounts or { tAdd = {}, nAdd = 0, tMult = {}, nMult = 1, nCount = 0 };
	for _,tComp in ipairs(EffectManagerGURPS4e.getEffectComps(rActor, sTag, tDescriptors, rTarget, tExtra)) do
		if not (fnSkip and fnSkip(tComp)) then
			tAmounts.nCount = tAmounts.nCount + 1;
			if tComp.nMult then
				table.insert(tAmounts.tMult, tComp);
				tAmounts.nMult = tAmounts.nMult * tComp.nMult;
				tAmounts.sMultRound = EffectManagerGURPS4e.pickRounding(tAmounts.sMultRound, tComp.sRound);
			else
				table.insert(tAmounts.tAdd, tComp);
				tAmounts.nAdd = tAmounts.nAdd + (tComp.mod or 0);
				tAmounts.sAddRound = EffectManagerGURPS4e.pickRounding(tAmounts.sAddRound, tComp.sRound);
			end
		end
	end
	return tAmounts;
end
-- The multipliers of tAmounts as written in notes and chat: "x2.5", or "x2 /5 up" for two that round up.
function getAmountsMultiplierText(tAmounts)
	local tText = {};
	for _,tComp in ipairs(tAmounts.tMult or {}) do
		table.insert(tText, string.format("%s%s", tComp.sMultOp, tostring(tComp.nMultValue)));
	end
	local sText = table.concat(tText, " ");
	if tAmounts.sMultRound and (tAmounts.sMultRound ~= "down") then
		sText = string.format("%s %s", sText, tAmounts.sMultRound);
	end
	return sText;
end

-- The names in an effect: its untagged parts, in lower case ("prone" in "Prone; ATK: -4 melee").
function getEffectNames(sEffect)
	local tNames = {};
	for _,sComp in ipairs(EffectManager.parseEffect(sEffect or "")) do
		local tCompData = EffectManager.parseEffectCompSimple(sComp);
		if (tCompData.type or "") == "" then
			local sName = StringManager.trim(sComp):lower();
			if sName ~= "" then
				table.insert(tNames, sName);
			end
		end
	end
	return tNames;
end

-- Whether rActor has an IMMUNE effect naming one of the effect's names. An IMMUNE without words (immune
-- to all damage) doesn't block effects.
function isImmuneToEffect(rActor, rEffect)
	if not rActor or not rEffect then
		return false;
	end
	local tNames = EffectManagerGURPS4e.getEffectNames(rEffect.sName);
	if #tNames == 0 then
		return false;
	end
	local tNameSet = EffectManagerGURPS4e.buildDescriptorSet(tNames);
	local rSource = ((rEffect.sSource or "") ~= "") and EffectManager.getSourceActor(rEffect) or nil;
	for _,tCompData in ipairs(EffectManagerGURPS4e.getEffectComps(rActor, TAG_IMMUNE, tNames, rSource, { bIgnoreExpire = true })) do
		for _,s in ipairs(tCompData.remainder or {}) do
			if tNameSet[StringManager.trim(s):lower()] then
				return true;
			end
		end
	end
	return false;
end

--
-- Ongoing effects (start of the bearer's turn)
--

function applyOngoingEffects(rActor)
	if not Session.IsHost then
		return;
	end
	EffectManager.applyTurnChangeEffect(rActor, TAG_DAMAGE_ONGOING, EffectManagerGURPS4e.applyOngoingDamage);
	EffectManager.applyTurnChangeEffect(rActor, TAG_FATIGUE_ONGOING, EffectManagerGURPS4e.applyOngoingFatigue);
	EffectManager.applyTurnChangeEffect(rActor, TAG_HEAL_ONGOING, EffectManagerGURPS4e.applyOngoingHealing);
end

-- The text after a component's tag ("1d-1 burn" in "DMGO: 1d-1 burn"), and the effect's name (the
-- label's first part) to show as the source.
local function getOngoingText(tCompData)
	local sText = StringManager.trim((tCompData.original or ""):match("^@?%w+:%s*(.*)$") or "");
	local sName = EffectManager.parseEffect(EffectVarManager.getEffectVarFromNode(tCompData.node, "sName", ""))[1] or "";
	return sText, sName;
end

-- Whether the dice of an effect part are rolled in secret: the effect is for the GM only, or its bearer
-- is hidden on the CT.
function isEffectCompSecret(tCompData)
	local nodeEffect = tCompData and tCompData.node;
	if not nodeEffect then
		return false;
	end
	if EffectVarManager.getEffectVarFromNode(nodeEffect, "nGMOnly", 0) == 1 then
		return true;
	end
	return CombatManager.isCTHidden(DB.getChild(nodeEffect, "..."));
end

function applyOngoingDamage(rActor, tCompData)
	local sDamage, sName = getOngoingText(tCompData);
	if sDamage ~= "" then
		ActionDamage.performOngoingRoll(rActor, sDamage, sName, EffectManagerGURPS4e.isEffectCompSecret(tCompData));
	end
end
function applyOngoingFatigue(rActor, tCompData)
	local sDamage, sName = getOngoingText(tCompData);
	if sDamage == "" then
		return;
	end
	if not sDamage:lower():match("%f[%w]fat%f[%W]") then
		sDamage = sDamage .. " fat";
	end
	ActionDamage.performOngoingRoll(rActor, sDamage, sName, EffectManagerGURPS4e.isEffectCompSecret(tCompData));
end
function applyOngoingHealing(rActor, tCompData)
	local sPool = "HP";
	for _,s in ipairs(tCompData.remainder or {}) do
		local sLower = s:lower();
		if (sLower == "fp") or (sLower == "fat") then
			sPool = "FP";
		end
	end
	local _, sName = getOngoingText(tCompData);
	ActionDamage.performOngoingHealing(rActor, sPool, tCompData, sName);
end
