--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _bReady = false;
local _bModifiers = false;
local _bUpdating = false;
local _bUpdateAgain = false;
local _sEffectDicePath;
local _tResult;
local _sPreview;

local _tDamageTypes = {
	imp = "ct_damage_type_imp", cut = "ct_damage_type_cut", cr = "ct_damage_type_cr",
	burn = "ct_damage_type_burn", cor = "ct_damage_type_cor", pi = "ct_damage_type_pi",
	["pi-"] = "ct_damage_type_pi_small", ["pi+"] = "ct_damage_type_pi_large", ["pi++"] = "ct_damage_type_pi_huge",
	fat = "ct_damage_type_fat", aff = "ct_damage_type_aff", tox = "ct_damage_type_tox",
	con = "ct_damage_type_con", rad = "ct_damage_type_rad",
};
local _sCalculation;

function onInit()
	local node = getDatabaseNode();
	header_rule.setBackColor("50644A30");
	breakdown.setBackColor("180B5C67");
	_sEffectDicePath = DB.getPath(node, "effectdice.*.key");
	DB.addHandler(_sEffectDicePath, "onUpdate", updateInjury);
	_bReady = true;
	updateInjury();
end

function onClose()
	_bReady = false;
	if _sEffectDicePath then
		DB.removeHandler(_sEffectDicePath, "onUpdate", updateInjury);
	end
end

function updatePosition(nCurrent, nCount)
	local bMultiple = nCount > 1;
	prevhit.setVisible(bMultiple);
	nexthit.setVisible(bMultiple);
	hitcount.setVisible(bMultiple);
	hitcount.setValue(string.format(Interface.getString("ct_damage_position"), nCurrent, nCount));
	title.setAnchor("right", "anchor_section", "right", "absolute", bMultiple and -267 or -127);
end

local function divisorText(n)
	if n == 1 then
		return Interface.getString("ct_damage_divisor_none");
	end
	return n == 0 and "∞" or string.format("%g", n);
end

local function updateHeader(node, rSource, tHit)
	local tParts = {};
	local function add(s)
		if (s or "") ~= "" then
			table.insert(tParts, s);
		end
	end
	if rSource then
		add(ActorManager.resolveDisplayName(rSource));
	end
	add(DB.getValue(node, "weapon", ""));
	add(DB.getValue(node, "mode", ""));
	local sType = tHit.sDamageType;
	-- Preserve compound types and tags exactly as rolled.
	local sLabelType = _tDamageTypes[sType] and Interface.getString(_tDamageTypes[sType]) or sType;
	if tHit.nDivisor ~= 1 then
		local sDivisor = " (" .. divisorText(tHit.nDivisor) .. ")";
		sType = sType .. sDivisor;
		sLabelType = sLabelType .. sDivisor;
	end
	-- Keep the original notation visible when the expanded name would clip.
	type_display.setValue(#sLabelType <= 16 and sLabelType or sType);
	type_display.setTooltipText(sLabelType == sType and sType or (sLabelType .. "  ·  " .. sType));
	local sTitle = #tParts > 0 and table.concat(tParts, "  ·  ") or Interface.getString("ct_damage_label_damage");
	title.setValue(sTitle);
	title.setTooltipText(sTitle);

	local sLabel = Interface.getString("ct_damage_modifiers");
	if _bModifiers then
		sLabel = Interface.getString("ct_damage_modifiers_hide");
	elseif tHit.sHardened ~= "None" or tHit.sInjuryTolerance ~= "None" then
		sLabel = Interface.getString("ct_damage_modifiers_active");
	end
	modifiers.setText(sLabel, sLabel);
end

function toggleModifiers()
	_bModifiers = not _bModifiers;
	for _,c in ipairs({ armordivisortext, label_armordivisor, hardened, label_hardened, injurytolerance, label_injurytolerance }) do
		c.setVisible(_bModifiers);
	end
	updateInjury();
end

function onHitLocationChanged()
	if not _bReady or windowlist.isRestoring() then
		return;
	end
	local node = getDatabaseNode();
	local rActor = InjuryManagerGURPS4e.getDamageTarget(node);
	if rActor then
		local nDR = InjuryManagerGURPS4e.getLocationDR(rActor, hitlocation.getValue());
		if DB.getValue(node, "dr", 0) ~= nDR then
			DB.setValue(node, "dr", "number", nDR);
			return;
		end
	end
	updateInjury();
end

function saveTargetDefaults()
	if not _bReady or windowlist.isRestoring() then
		return;
	end
	local node = getDatabaseNode();
	local nodeCT = node and DB.getChild(node, "...");
	if nodeCT then
		DB.setValue(nodeCT, "damage_injurytolerance", "string", injurytolerance.getValue());
		DB.setValue(nodeCT, "damage_hardened", "string", hardened.getValue());
	end
end

local function showMeter(v)
	local bVisible = v ~= nil and (v.nMax or 0) > 0 and v.nBefore > 0;
	meter.setVisible(bVisible);
	lost.setVisible(bVisible and v.nBefore > v.nAfter);
	remaining.setVisible(bVisible and v.nAfter > 0);
	if bVisible then
		-- Pale fill is the part of the current pool this hit would remove.
		local bHP = v.sPool == "HP";
		meter.setBackColor("3040301E");
		lost.setBackColor(bHP and "DFA79B" or "94C6CE");
		remaining.setBackColor(bHP and "982D3A" or "116571");
		lost.setAnchoredWidth(math.max(1, math.floor(90 * v.nBefore / v.nMax)));
		remaining.setAnchoredWidth(math.max(1, math.floor(90 * v.nAfter / v.nMax)));
	end
end

local function showProjection(rActor, tHit)
	local tPreview = InjuryManagerGURPS4e.getDamagePreview(rActor, tHit.sDamageType, tHit.nInjury);
	local tText = {};
	for _,v in ipairs(tPreview) do
		table.insert(tText, string.format(Interface.getString("ct_damage_projection"), v.sPool, v.nBefore, v.nAfter));
	end
	local sText = table.concat(tText, "   ");
	projection.setValue(sText);
	projection.setTooltipText(sText);

	local v = tPreview[1];
	projection.setColor(v and v.sPool == "HP" and v.nAfter <= 0 and "990F22" or "075864");
	showMeter(#tPreview == 1 and #sText < 17 and v or nil);
	return sText, #tPreview == 1 and v.sPool;
end

function updateInjuryMessage()
	if not _bReady or not _tResult or _bUpdating then
		return;
	end
	local node = getDatabaseNode();
	local rActor = InjuryManagerGURPS4e.getDamageTarget(node);
	if not rActor then
		return;
	end
	local tHit = {
		sHitLocation = hitlocation.getValue(),
		sInjuryTolerance = injurytolerance.getValue(),
		sDamageType = DB.getValue(node, "damagetype", ""),
		nInjury = DB.getValue(node, "injury", _tResult.nInjury),
		nKnockback = _tResult.nKnockback,
		nHP = ActorManagerGURPS4e.getHitPoints(rActor),
	};
	local bPending = _tResult.bDicePending;
	local bOverride = not bPending and InjuryManagerGURPS4e.getInjuryOverride(node) ~= nil;
	restore.setVisible(bOverride);
	if bOverride then
		local sRestore = string.format(Interface.getString("ct_damage_restore"), _tResult.nInjury);
		restore.setText(sRestore, sRestore);
	end

	local sMessage, sApply, sProjection;
	if bPending then
		sMessage = _tResult.sNotes;
		sApply = Interface.getString("button_apply");
		projection.setValue("");
		projection.setTooltipText("");
		showMeter(nil);
		sProjection = "";
	else
		local sNotes = _tResult.sNotes;
		local sExtra;
		if _tResult.bCapped then
			sExtra = string.format(Interface.getString("ct_damage_capped"), _tResult.nInjury);
		elseif _tResult.nPenetrating == 0 and tHit.nInjury == 0 then
			sExtra = Interface.getString("ct_damage_stopped");
		end
		if sExtra then
			sNotes = sNotes == "" and sExtra or (sNotes .. "; " .. sExtra);
		end
		sMessage = InjuryManagerGURPS4e.getInjuryMessage(tHit, sNotes, true);
		local sPool;
		sProjection, sPool = showProjection(rActor, tHit);
		if tHit.nInjury == 0 or sProjection == "" then
			sApply = Interface.getString("ct_damage_resolve");
		elseif sPool == "FP" or sPool == "CP" then
			sApply = string.format(Interface.getString("ct_damage_apply_pool"), tHit.nInjury, sPool);
		else
			sApply = string.format(Interface.getString("ct_damage_apply_amount"), tHit.nInjury);
		end
	end
	apply.setEnabled(not bPending);
	apply.setCaption(sApply);
	injury.setReadOnly(bPending);
	messagetext.setValue(sMessage);
	messagetext.setVisible(sMessage ~= "");
	_sPreview = table.concat({ sProjection, sMessage, sApply, _sCalculation }, "|");
end

function restoreInjury()
	if _tResult and not _tResult.bDicePending then
		DB.setValue(getDatabaseNode(), "injuryoverride", "number", 0);
		injury.setValue(_tResult.nInjury);
		updateInjuryMessage();
	end
end

local function updatePreview()
	local node = getDatabaseNode();
	local rActor = InjuryManagerGURPS4e.getDamageTarget(node);
	if not rActor then
		return;
	end

	local tResult, tHit, _, rSource = InjuryManagerGURPS4e.calculateHit(node, rActor, {
		sHitLocation = hitlocation.getValue(),
		sHardened = hardened.getValue(),
		sInjuryTolerance = injurytolerance.getValue(),
	}, false);
	_tResult = tResult;
	updateHeader(node, rSource, tHit);
	armordivisortext.setValue(divisorText(tResult.nDivisor));
	if tResult.bDicePending then
		_sCalculation = "";
		for _,c in ipairs({ adjusted, effective_dr, penetrating, wounding }) do
			c.setValue("…");
		end
	else
		adjusted.setValue(tostring(tResult.nDamage));
		effective_dr.setValue(tostring(tResult.nEffectiveDR));
		penetrating.setValue(tostring(tResult.nPenetrating));
		wounding.setValue(string.format("×%g", tResult.nWounding));
		_sCalculation = string.format(Interface.getString("ct_damage_calculation"),
			tResult.nDamage, tResult.nEffectiveDR, tResult.nPenetrating, tResult.nWounding, tResult.nInjury);
	end
	for _,c in ipairs({ adjusted, effective_dr, penetrating, wounding }) do
		c.setTooltipText(_sCalculation);
	end
	if DB.getValue(node, "calculatedinjury") ~= tResult.nInjury then
		local nOverride = InjuryManagerGURPS4e.getInjuryOverride(node);
		-- Remember a manual value even if a temporary effect makes the calculation match it.
		if nOverride == tResult.nInjury then
			DB.setValue(node, "injuryoverride", "number", 1);
		end
		DB.setValue(node, "calculatedinjury", "number", tResult.nInjury);
		if nOverride == nil then
			DB.setValue(node, "injury", "number", tResult.nInjury);
		end
	end
	EffectManagerGURPS4e.requestHitEffectDice(node, rActor, tResult.tMissingEffectDice);
end

function updateInjury()
	if not _bReady or windowlist.isRestoring() then
		return;
	end
	if _bUpdating then
		_bUpdateAgain = true;
		return;
	end
	_bUpdating = true;
	local bOK, sError;
	repeat
		_bUpdateAgain = false;
		bOK, sError = pcall(updatePreview);
	until not bOK or not _bUpdateAgain;
	_bUpdating = false;
	if not bOK then
		error(sError, 0);
	end
	updateInjuryMessage();
end

function applyDamage()
	local node = getDatabaseNode();
	if not node or not _tResult then
		return;
	end
	local sDisplayed = _sPreview;
	updateInjury();
	if _tResult.bDicePending then
		ChatManager.SystemMessage(Interface.getString("ct_damage_message_dicepending"));
	elseif sDisplayed ~= _sPreview then
		ChatManager.SystemMessage(Interface.getString("ct_damage_changed"));
	else
		windowlist.resolveHit(node, true);
	end
end

function removeEntry()
	windowlist.resolveHit(getDatabaseNode(), false, _tResult and _tResult.bDicePending);
end
