-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

function onInit()
	if super and super.onInit then
		super.onInit();
	end

    self.onInjuryChanged();
    self.onFatigueChanged();

	self.onSkipChanged();
    
    local node = getDatabaseNode();
    DB.addHandler(DB.getPath(node, "injury"), "onUpdate", self.onInjuryChanged);
    DB.addHandler(DB.getPath(node, "fatigue"), "onUpdate", self.onFatigueChanged);
    DB.addHandler(DB.getPath(node, "traits.sizemodifier"), "onUpdate", self.onSMReachChanged);
    DB.addHandler(DB.getPath(node, "traits.reach"), "onUpdate", self.onSMReachChanged);
end

function onClose()
    local node = getDatabaseNode();
    DB.removeHandler(DB.getPath(node, "injury"), "onUpdate", self.onInjuryChanged);
    DB.removeHandler(DB.getPath(node, "fatigue"), "onUpdate", self.onFatigueChanged);
    DB.removeHandler(DB.getPath(node, "traits.sizemodifier"), "onUpdate", self.onSMReachChanged);
    DB.removeHandler(DB.getPath(node, "traits.reach"), "onUpdate", self.onSMReachChanged);
end

function onActiveChanged()
	self.onSectionChanged("stats");
	self.onSectionChanged("combat");
end

function getSectionToggle(sKey)
	local bResult = false;

	local sButtonName = "button_section_" .. sKey;
	local cButton = self[sButtonName];
	if cButton then
		bResult = (cButton.getValue() == 1);
		if ((sKey == "stats") or (sKey == "combat")) and self.isActive() and not self.isPC() then
			bResult = true;
		end
	end

	return bResult;
end

function onHitPointsChanged(nValue)
    hitpoints.setValue(nValue);
	self.onInjuryChanged();
end

function onFatiguePointsChanged(nValue)
    fatiguepoints.setValue(nValue);
	self.onFatigueChanged();
end

function onInjuryChanged()
    local rActor = ActorManager.resolveActor(getDatabaseNode());
    ActionDamage.updateDamage(rActor);

    local _, sStatus, sColor = ActorManagerGURPS4e.getInjuryStatus(rActor);

    hps.setColor(sColor);
    status.setValue(sStatus);
    ctstatus.subwindow.hpstatus.setColor(sColor);

    if not self.isPC() then
		idelete.setVisible(ActorManagerGURPS4e.isDyingOrDeadStatus(sStatus));
	end
end

function onFatigueChanged()
    local rActor = ActorManager.resolveActor(getDatabaseNode());
    ActionFatigue.updateFatigue(rActor);

    local _, _, sColor = ActorManagerGURPS4e.getFatigueStatus(rActor);

    fps.setColor(sColor);
    ctstatus.subwindow.fpstatus.setColor(sColor);
end

function onSMReachChanged()
    local node = getDatabaseNode();
    CombatManagerGURPS4e.updateSpaceReach(node);
end

function onSkipChanged()
  local nodeRecord = getDatabaseNode();
  DB.setValue(nodeRecord, "skip", "number", skip.getValue());
end

function linkPCFields()
  super.linkPCFields();

  local nodeChar = link.getTargetDatabaseNode();
  if nodeChar then
	senses.setLink(DB.createChild(nodeChar, "senses", "string"), true);

    strength.setLink(DB.createChild(nodeChar, "attributes.strength", "number"), true);
    dexterity.setLink(DB.createChild(nodeChar, "attributes.dexterity", "number"), true);
    intelligence.setLink(DB.createChild(nodeChar, "attributes.intelligence", "number"), true);
    health.setLink(DB.createChild(nodeChar, "attributes.health", "number"), true);
    hitpoints.setLink(DB.createChild(nodeChar, "attributes.hitpoints", "number"), true);
    will.setLink(DB.createChild(nodeChar, "attributes.will", "number"), true);
    perception.setLink(DB.createChild(nodeChar, "attributes.perception", "number"), true);
    fatiguepoints.setLink(DB.createChild(nodeChar, "attributes.fatiguepoints", "number"), true);

    sizemodifier.setLink(DB.createChild(nodeChar, "traits.sizemodifier", "string"), true);
    reach.setLink(DB.createChild(nodeChar, "traits.reach", "string"), true);

    dodge.setLink(DB.createChild(nodeChar, "combat.dodge", "number"), true);
    parry.setLink(DB.createChild(nodeChar, "combat.parry", "number"), true);
    block.setLink(DB.createChild(nodeChar, "combat.block", "number"), true);
    dr.setLink(DB.createChild(nodeChar, "combat.dr", "string"), true);
    move.setLink(DB.createChild(nodeChar, "attributes.move", "string"), true);
	
	halfmovedodge.setLink(DB.createChild(nodeChar, "attributes.halfmovedodge", "number"));

    hps.setLink(DB.createChild(nodeChar, "attributes.hps", "number"), true);
    fps.setLink(DB.createChild(nodeChar, "attributes.fps", "number"), true);
    injury.setLink(DB.createChild(nodeChar, "attributes.injury", "number"));
    fatigue.setLink(DB.createChild(nodeChar, "attributes.fatigue", "number"));
    hpstatus.setLink(DB.createChild(nodeChar, "attributes.hpstatus", "string"));
    fpstatus.setLink(DB.createChild(nodeChar, "attributes.fpstatus", "string"));
  end
end
