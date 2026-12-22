--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local function setHandlers(fn)
	local node = getDatabaseNode();
	CombatManagerGURPS4e.setHealthHandlers(fn, node, self.onInjuryChanged, self.onFatigueChanged);
	fn(DB.getPath(node, "status"), "onUpdate", self.onInjuryChanged);
	fn(DB.getPath(node, "initresult"), "onUpdate", self.onTurnOrderChanged);
end

function onInit()
	if super and super.onInit then
		super.onInit();
	end

	setHandlers(DB.addHandler);
	self.onInjuryChanged();
	self.onFatigueChanged();
	self.updateInjuryRolls();
end

function onClose()
	setHandlers(DB.removeHandler);
end

function onTurnOrderChanged()
	windowlist.applySort();
end

function onLinkChanged()
	if super and super.onLinkChanged then
		super.onLinkChanged();
	end
	self.updateInjuryRolls();
end

function updateInjuryRolls()
	local sClass, sRecord = link.getValue();
	sub_injuryrolls.setVisible((sClass == "charsheet") and ((sRecord or "") ~= "") and DB.isOwner(sRecord));
end

function onFactionChanged()
	super.onFactionChanged();
	self.updateHealthDisplay();
	self.updateShowOrder();
end

-- The linked sheet can arrive after the tracker fields on a player client.
local function getHealthActor()
	local rActor = ActorManager.resolveActor(getDatabaseNode());
	if rActor then
		rActor.bUseCTHealth = true;
	end
	return rActor;
end

function onInjuryChanged()
	local _, _, sColor = ActorManagerGURPS4e.getInjuryStatus(getHealthActor());
	hps.setColor(sColor);
	status.setColor(sColor);
end

function onFatigueChanged()
	local _, _, sColor = ActorManagerGURPS4e.getFatigueStatus(getHealthActor());
	fps.setColor(sColor);
end

function updateHealthDisplay()
	local sFaction = friendfoe.getValue();
	local sOption = (sFaction == "friend") and OptionsManager.getOption("SHPC") or OptionsManager.getOption("SHNPC");

	local bShowDetail = (sOption == "detailed");
	local bShowStatus = (sOption == "status");

	hps.setVisible(bShowDetail);
	fps.setVisible(bShowDetail);
	injury.setVisible(bShowDetail);
	fatigue.setVisible(bShowDetail);
	status.setVisible(bShowStatus);
end

function updateShowOrder()
	local sFaction = friendfoe.getValue();
	local sOptCTSI = OptionsManager.getOption("CTSI");
	local bShowSpeed = ((sOptCTSI == "friend") and (sFaction == "friend")) or (sOptCTSI == "on");
	speed.setVisible(bShowSpeed);
end
