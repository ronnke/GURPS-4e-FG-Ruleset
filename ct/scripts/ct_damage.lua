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
local _sCalculation;

local _tDamageTypes = {
	imp = "ct_damage_type_imp", cut = "ct_damage_type_cut", cr = "ct_damage_type_cr",
	burn = "ct_damage_type_burn", cor = "ct_damage_type_cor", pi = "ct_damage_type_pi",
	["pi-"] = "ct_damage_type_pi_small", ["pi+"] = "ct_damage_type_pi_large", ["pi++"] = "ct_damage_type_pi_huge",
	fat = "ct_damage_type_fat", aff = "ct_damage_type_aff", tox = "ct_damage_type_tox",
	con = "ct_damage_type_con", rad = "ct_damage_type_rad",
};

function onInit()
	local node = getDatabaseNode();
	header_rule.setBackColor("50644A30");
	breakdown.setBackColor("180B5C67");
	meter.setBackColor("3040301E");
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
end

local function updateModifierLabel()
	local sKey = "ct_damage_modifiers";
	if not _bModifiers and (hardened.getValue() ~= "None" or injurytolerance.getValue() ~= "None") then
		sKey = "ct_damage_modifiers_active";
	end
	modifiers.setCaption(Interface.getString(sKey));
end

function toggleModifiers()
	_bModifiers = not _bModifiers;
	local sIcon = _bModifiers and "button_action_modifiers_open" or "button_action_modifiers";
	modifiers.setIcons(sIcon, sIcon .. "_down");
	for _,c in ipairs({ armordivisortext, label_armordivisor, hardened, label_hardened, injurytolerance, label_injurytolerance }) do
		c.setVisible(_bModifiers);
	end
	-- A pending roll may have timed out while Apply was disabled.
	if _tResult and _tResult.bDicePending then
		updateInjury();
	else
		updateModifierLabel();
	end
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

function onModifierChanged(sField, sValue)
	if not _bReady or windowlist.isRestoring() then
		return;
	end
	-- An older pending hit can have different defaults for the other modifier.
	local nodeCT = windowlist.window.getDatabaseNode();
	local sDefault = "damage_" .. sField;
	if nodeCT and DB.getValue(nodeCT, sDefault) ~= sValue then
		DB.setValue(nodeCT, sDefault, "string", sValue);
	end
	updateInjury();
end

local function showMeter(v)
	local bVisible = v ~= nil and (v.nMax or 0) > 0 and v.nBefore > 0;
	meter.setVisible(bVisible);
	lost.setVisible(bVisible and v.nBefore > v.nAfter);
	remaining.setVisible(bVisible and v.nAfter > 0);
	if bVisible then
		-- Pale fill is the part of the current pool this hit would remove.
		local bHP = v.sPool == "HP";
		lost.setBackColor(bHP and "DFA79B" or "94C6CE");
		remaining.setBackColor(bHP and "982D3A" or "116571");
		lost.setAnchoredWidth(math.max(1, math.floor(90 * v.nBefore / v.nMax)));
		remaining.setAnchoredWidth(math.max(1, math.floor(90 * v.nAfter / v.nMax)));
	end
end

-- The sheetlabel arrow sits two pixels below the centre of the digits.
local _tProjectionWidgets = {};
local function drawProjection(sText, sColor)
	projection.setTooltipText(sText);
	local x, n = 0, 0;
	local function draw(sPart, y)
		n = n + 1;
		local widget = _tProjectionWidgets[n];
		if not widget then
			widget = projection.addTextWidget({ font = "sheetlabel", text = sPart });
			_tProjectionWidgets[n] = widget;
		else
			widget.setText(sPart);
		end
		widget.setColor("FF" .. sColor);
		local width = widget.getSize();
		widget.setPosition("left", x + math.floor(width / 2), y);
		x = x + width + 4;
	end
	if sText ~= "" then
		for part in (sText .. " → "):gmatch("(.-) → ") do
			if n > 0 then
				draw("→", -2);
			end
			draw(part, 0);
		end
	end
	for i = #_tProjectionWidgets, n + 1, -1 do
		table.remove(_tProjectionWidgets).destroy();
	end
end

local function showProjection(tPreview)
	local tText = {};
	for _,tPool in ipairs(tPreview) do
		table.insert(tText, InjuryManagerGURPS4e.formatDamageProjection(tPool));
	end
	local sText = table.concat(tText, "   ");
	local v = tPreview[1];
	drawProjection(sText, v and v.sPool == "HP" and v.nAfter <= 0 and "990F22" or "075864");
	showMeter(#tPreview == 1 and #sText < 17 and v or nil);
	return sText, #tPreview == 1 and v.sPool;
end

local function getPreviewNotes(tResult, nInjury)
	local sExtra;
	if tResult.bCapped then
		sExtra = string.format(Interface.getString("ct_damage_capped"), tResult.nInjury);
	elseif tResult.nPenetrating == 0 and nInjury == 0 then
		sExtra = Interface.getString("ct_damage_stopped");
	end
	if not sExtra then
		return tResult.sNotes;
	end
	return tResult.sNotes == "" and sExtra or (tResult.sNotes .. "; " .. sExtra);
end

local function getApplyCaption(nInjury, sProjection, sPool)
	if nInjury == 0 or sProjection == "" then
		return Interface.getString("ct_damage_resolve");
	end
	if sPool == "FP" or sPool == "CP" then
		return string.format(Interface.getString("ct_damage_apply_pool"), nInjury, sPool);
	end
	return string.format(Interface.getString("ct_damage_apply_amount"), nInjury);
end

function updateInjuryMessage(tEntry)
	if not _bReady or not _tResult or _bUpdating or windowlist.isRestoring() then
		return;
	end
	local node = getDatabaseNode();
	local rActor = InjuryManagerGURPS4e.getDamageTarget(node);
	if not rActor then
		return;
	end
	local bPending = _tResult.bDicePending;
	local nOverride = InjuryManagerGURPS4e.getInjuryOverride(node);
	local bOverride = not bPending and nOverride ~= nil;
	restore.setVisible(bOverride);
	if bOverride then
		local sRestore = string.format(Interface.getString("ct_damage_restore"), _tResult.nInjury);
		restore.setCaption(sRestore);
		restore.setTooltipText(sRestore);
	end

	local sMessage, sApply, sProjection, tPreview;
	if bPending then
		sMessage = _tResult.sNotes;
		sApply = Interface.getString("button_apply");
		sProjection = showProjection({});
	else
		local tHit = tEntry and tEntry.tHit or {
			sHitLocation = hitlocation.getValue(),
			sInjuryTolerance = injurytolerance.getValue(),
			sDamageType = DB.getValue(node, "damagetype", ""),
			nHP = ActorManagerGURPS4e.getHitPoints(rActor),
		};
		tHit.nInjury = nOverride or _tResult.nInjury;
		tHit.nKnockback = _tResult.nKnockback;
		tHit.tPools = tHit.tPools or InjuryManagerGURPS4e.getInjuryPools(tHit.sDamageType);
		sMessage = InjuryManagerGURPS4e.getInjuryMessage(tHit, getPreviewNotes(_tResult, tHit.nInjury), true);
		tPreview = InjuryManagerGURPS4e.getDamagePreview(rActor, tHit.sDamageType, tHit.nInjury, tHit.tPools);
		local sPool;
		sProjection, sPool = showProjection(tPreview);
		sApply = getApplyCaption(tHit.nInjury, sProjection, sPool);
	end
	apply.setEnabled(not bPending);
	apply.setCaption(sApply);
	injury.setReadOnly(bPending);
	messagetext.setValue(sMessage);
	messagetext.setVisible(sMessage ~= "");
	_sPreview = table.concat({ sProjection, sMessage, sApply, _sCalculation }, "|");
	return tPreview;
end

function restoreInjury()
	if _tResult and not _tResult.bDicePending then
		DB.setValue(getDatabaseNode(), "injuryoverride", "number", 0);
		if injury.getValue() == _tResult.nInjury then
			updateInjuryMessage();
		else
			injury.setValue(_tResult.nInjury);
		end
	end
end

local function updatePreview(bApplying)
	local node = getDatabaseNode();
	local rActor = InjuryManagerGURPS4e.getDamageTarget(node);
	if not rActor then
		return;
	end

	local tChoices;
	if not bApplying then
		tChoices = {
			sHitLocation = hitlocation.getValue(),
			sHardened = hardened.getValue(),
			sInjuryTolerance = injurytolerance.getValue(),
		};
	end
	local tEntry = InjuryManagerGURPS4e.prepareDamageEntry(node, rActor, tChoices);
	local tResult = tEntry.tResult;
	_tResult = tResult;
	updateHeader(node, tEntry.rSource, tEntry.tHit);
	updateModifierLabel();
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
	InjuryManagerGURPS4e.updateCalculatedInjury(node, tResult.nInjury);
	EffectManagerGURPS4e.requestHitEffectDice(node, rActor, tResult.tMissingEffectDice);
	return tEntry;
end

local function refreshInjury(bApplying)
	if not _bReady or windowlist.isRestoring() then
		return;
	end
	if _bUpdating then
		_bUpdateAgain = true;
		return;
	end
	_bUpdating = true;
	local bOK, tEntry;
	repeat
		_bUpdateAgain = false;
		bOK, tEntry = pcall(updatePreview, bApplying);
	until not bOK or not _bUpdateAgain;
	_bUpdating = false;
	if not bOK then
		error(tEntry, 0);
	end
	if tEntry then
		tEntry.tPreview = updateInjuryMessage(tEntry);
		return tEntry;
	end
end

function updateInjury()
	refreshInjury(false);
end

function applyDamage()
	local node = getDatabaseNode();
	if not node or not _tResult then
		return;
	end
	local sDisplayed = _sPreview;
	-- Use only the fresh calculation from this click, never the previous preview.
	local tEntry = refreshInjury(true);
	if not tEntry then
		return;
	elseif tEntry.tResult.bDicePending then
		ChatManager.SystemMessage(Interface.getString("ct_damage_message_dicepending"));
	elseif not tEntry.tPreview or sDisplayed ~= _sPreview then
		ChatManager.SystemMessage(Interface.getString("ct_damage_changed"));
	else
		windowlist.resolveHit(node, tEntry);
	end
end

function removeEntry()
	windowlist.resolveHit(getDatabaseNode(), nil, _tResult and _tResult.bDicePending);
end
