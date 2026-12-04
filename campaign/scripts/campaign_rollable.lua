-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

function onInit()
    if super and super.onInit then
	    super.onInit();
    end

    setHoverCursor("arrow");
  
    if isRollable() then
        local w = addBitmapWidget("field_rollable");
        w.setPosition("bottomleft", -1, -4);
    end

    if isRollable() or isRollableButton() then
        setHoverCursor("hand");
    end
end

function update(bReadOnly)
	setReadOnly(bReadOnly);
end

function isRollable()
  if rollable_attribute or
     rollable_skill or
     rollable_spell or
     rollable_power or
     rollable_other or
     rollable_ability or
     rollable_melee or
     rollable_ranged or
     rollable_block or
     rollable_parry or
     rollable_dodge or
     rollable_weaponparry or
     rollable_damage or 
     rollable_halfdamage or 
     rollable_reaction or 
     rollable_thrust or 
     rollable_swing or 
     rollable_initiative then

    return true;
  end
  
  return false;
end

function isRollableButton()
  if rollable_button_attribute or
     rollable_button_skill or  
     rollable_button_spell or
     rollable_button_power or
     rollable_button_other or
     rollable_button_ability or
     rollable_button_melee or
     rollable_button_ranged or
     rollable_button_block or
     rollable_button_parry or
     rollable_button_dodge or
     rollable_button_weaponparry or
     rollable_button_damage or
     rollable_button_halfdamage or
     rollable_button_reaction or
     rollable_button_thrust or 
     rollable_button_swing or 
     rollable_button_initiative then

    return true;
  end
  
  return false;
end

-- A CT field showing a defense after effects (<aftereffects>parry</aftereffects>) rolls the defense as
-- written: the roll applies the effects.
function getDefenseTarget(node)
    if aftereffects then
        return ActorManagerGURPS4e.getBaseDefense(node, aftereffects[1]);
    end
    return getValue();
end

-- The kind of success roll (3d against a value) this control makes. nil for the rolls of dice alone:
-- damage, reaction and initiative.
function getSuccessRollKind()
    if rollable_attribute or rollable_button_attribute then
      return "attribute";
    elseif rollable_skill or rollable_button_skill then
      return "skill";
    elseif rollable_spell or rollable_button_spell then
      return "spell";
    elseif rollable_power or rollable_button_power then
      return "power";
    elseif rollable_other or rollable_button_other then
      return "other";
    elseif rollable_ability or rollable_button_ability then
      return "ability";
    elseif rollable_melee or rollable_button_melee then
      return "melee";
    elseif rollable_ranged or rollable_button_ranged then
      return "ranged";
    elseif rollable_dodge or rollable_button_dodge then
      return "dodge";
    elseif rollable_parry or rollable_button_parry then
      return "parry";
    elseif rollable_block or rollable_button_block then
      return "block";
    elseif rollable_weaponparry or rollable_button_weaponparry then
      return "weaponparry";
    end
    return nil;
end

-- Builds this control's success roll without rolling it: action() rolls it, and the tooltip previews it.
-- nil for a weapon that can't parry.
function getSuccessRoll(sKind, node, rActor)
    if sKind == "attribute" then
      return ActionAbility.getAttributeRoll(rActor, stat[1], getValue());
    elseif sKind == "skill" then
      return ActionAbility.getSkillRoll(rActor, DB.getValue(node, "name", ""), DB.getValue(node, "level", ""), DB.getPath(node));
    elseif sKind == "spell" then
      return ActionAbility.getSpellRoll(rActor, DB.getValue(node, "name", ""), DB.getValue(node, "level", ""), DB.getPath(node));
    elseif sKind == "power" then
      return ActionAbility.getPowerRoll(rActor, DB.getValue(node, "name", ""), DB.getValue(node, "level", ""), DB.getPath(node));
    elseif sKind == "other" then
      return ActionAbility.getOtherRoll(rActor, DB.getValue(node, "name", ""), DB.getValue(node, "level", ""), DB.getPath(node));
    elseif sKind == "ability" then
      return ActionAbility.getAbilityRoll(rActor, DB.getValue(node, "name", ""), DB.getValue(node, "level", ""), DB.getPath(node));
    elseif sKind == "melee" then
      return ActionMelee.getRoll(rActor, DB.getPath(node));
    elseif sKind == "ranged" then
      return ActionRanged.getRoll(rActor, DB.getPath(node));
    elseif sKind == "dodge" then
      return ActionDefense.getDodgeRoll(rActor, getDefenseTarget(node));
    elseif sKind == "parry" then
      return ActionDefense.getParryRoll(rActor, getDefenseTarget(node));
    elseif sKind == "block" then
      return ActionDefense.getBlockRoll(rActor, getDefenseTarget(node));
    elseif sKind == "weaponparry" then
      local nParry, sFlags = ManagerGURPS4e.getParryTarget(DB.getValue(node, "parry", ""), DB.getValue(node, "level", 0));
      if not nParry then
        return nil;
      end
      local sMode = DB.getValue(node, "name", "");
      return ActionDefense.getWeaponParryRoll(rActor, DB.getValue(DB.getChild(node, "..."), "name", ""), sMode, sMode, tostring(nParry) .. sFlags);
    end
    return nil;
end

-- The kind of damage roll this control makes, or nil.
function getDamageRollKind()
    if rollable_damage or rollable_button_damage then
      return "damage";
    elseif rollable_halfdamage or rollable_button_halfdamage then
      return "halfdamage";
    elseif rollable_thrust or rollable_button_thrust then
      return "thrust";
    elseif rollable_swing or rollable_button_swing then
      return "swing";
    end
    return nil;
end

-- What this control's damage roll is made from: the weapon, mode, damage, whether it is halved, and the
-- mode's path. action() rolls it (ActionDamage.performRoll) and the tooltip previews it (ActionDamage.getRolls).
function getDamageRollArgs(sKind, node)
    if sKind == "thrust" then
      return ActionDamage.THRUST_NAME, "", DB.getValue(DB.getChild(node, "attributes"), "thrust", "");
    elseif sKind == "swing" then
      return ActionDamage.SWING_NAME, "", DB.getValue(DB.getChild(node, "attributes"), "swing", "");
    end
    return DB.getValue(DB.getChild(node, "..."), "name", ""), DB.getValue(node, "name", ""), DB.getValue(node, "damage", ""), (sKind == "halfdamage"), DB.getPath(node);
end

function action(draginfo)
    local  node = window.getDatabaseNode();
    if not node then
        return;
    end

    local rActor = ActorManagerGURPS4e.resolveActor(node);

    if draginfo then
      draginfo.setDatabaseNode(node);
    end

    local sKind = getSuccessRollKind();
    local sDamageKind = getDamageRollKind();
    if sKind then
      -- Nothing is rolled for a weapon that can't parry.
      ActionsManagerGURPS4e.performAction(draginfo, rActor, getSuccessRoll(sKind, node, rActor));
    elseif sDamageKind then
      ActionDamage.performRoll(draginfo, rActor, getDamageRollArgs(sDamageKind, node));
    elseif rollable_reaction or rollable_button_reaction then
      ActionReaction.performRoll(draginfo, rActor);
    elseif rollable_initiative or rollable_button_initiative then
      ActionInitiative.performRoll(draginfo, rActor);
    else
      local rRoll = { sType = "dice", sDesc = "[ROLL]", aDice = { "d6","d6","d6" }, nMod = 0 };
      ActionsManagerGURPS4e.performAction(draginfo, rActor, rRoll);
    end  
end

-- Hovering over a roll shows it after the roller's effects, under the control's own tooltip: the value
-- a success roll would be made against, or the dice of a damage, reaction or initiative roll. A field
-- that already shows a defense after effects keeps its tooltip.
local _sTooltip = nil;

function onHover(bOnControl)
    if super and super.onHover then
        super.onHover(bOnControl);
    end
    if bOnControl and not aftereffects then
        updateEffectTooltip();
    end
end

-- This control's roll after the roller's effects, or nil when they leave it as it is.
function getEffectTooltip(node, rActor)
    local sKind = getSuccessRollKind();
    local sDamageKind = getDamageRollKind();
    if sKind then
      return ActionsManagerGURPS4e.getRollPreviewText(rActor, getSuccessRoll(sKind, node, rActor));
    elseif sDamageKind then
      return ActionDamage.getPreviewText(rActor, ActionDamage.getRolls(rActor, getDamageRollArgs(sDamageKind, node)));
    elseif rollable_reaction or rollable_button_reaction then
      return ActionReaction.getPreviewText(rActor);
    elseif rollable_initiative or rollable_button_initiative then
      return ActionInitiative.getPreviewText(rActor);
    end
    return nil;
end

function updateEffectTooltip()
    local node = window.getDatabaseNode();
    if not node then
        return;
    end

    local sText = getEffectTooltip(node, ActorManagerGURPS4e.resolveActor(node));
    if sText then
        -- The control's own tooltip is kept from before the first change.
        if not _sTooltip then
            _sTooltip = getTooltipText and getTooltipText() or "";
        end
        setTooltipText((_sTooltip ~= "") and (_sTooltip .. "\r" .. sText) or sText);
    elseif _sTooltip then
        setTooltipText(_sTooltip);
        _sTooltip = nil;
    end
end

function onButtonPress()
  if isRollableButton() then
    action();
  end

  return true;
end

function onDoubleClick()
  if isRollable() then
    action();
  end

  return true;
end

function onDrop(x, y, draginfo)
  if draginfo.getDescription() == "[SKILL]" and rollable_attribute then
      local node = draginfo.getDatabaseNode();
      local sOperator, nNum = StringManagerGURPS4e.convertRelativeLevel(DB.getValue(node, "relativelevel", ""));
      local rActor = ActorManagerGURPS4e.resolveActor(node);
      local sTargetDesc = string.format("%s [%s%s%s]", DB.getValue(node, "name", ""), stat[1], sOperator, nNum);
      local nTarget = ActionsManagerGURPS4e.getRollTargetNumber({ nTarget = getValue() }) + tonumber(string.format("%s%s", sOperator, nNum));

      ActionAbility.performRelativeSkillRoll(nil, rActor, sTargetDesc, nTarget, DB.getPath(node), stat[1]);
  end

  return true;
end

function onDragStart(button, x, y, draginfo)
  if isRollable() or isRollableButton() then
    action(draginfo);
  end

  return true;
end
