-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

function onInit()
    DB.addHandler(DB.getPath(getDatabaseNode(), "sthp"), "onUpdate", self.onHPSTChanged);
end

function onClose()
    DB.removeHandler(DB.getPath(getDatabaseNode(), "sthp"), "onUpdate", self.onHPSTChanged);
end

function onHPSTChanged()
    local node = getDatabaseNode();
    local nHP = ManagerGURPS4e.getVehicleHP(node);
    DB.setValue(node, "attributes.hitpoints", "number", nHP);
    DB.setValue(node, "hps", "number", nHP);

    ActionDamage.updateDamage(node);
    ActionFatigue.updateFatigue(node);
end
