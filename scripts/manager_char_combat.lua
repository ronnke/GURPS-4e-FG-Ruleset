-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

function onInit()
end

function onTabletopInit()
	if Session.IsHost then
		DB.addHandler("charsheet.*.inventorylist.*.isidentified", "onUpdate", onItemIDChanged);
		DB.addHandler("charsheet.*.inventorylist.*.carried", "onUpdate", onCarriedChanged);
	end
end

function addItem(nodeItem)
	if not nodeItem then
		return false;
	end

	local bAdded = false;
	if LibraryDataGURPS4e.isDefense(nodeItem) then
		bAdded = addDefense(nodeItem);
	end

	if LibraryDataGURPS4e.isMeleeWeapon(nodeItem) then
		bAdded = addMeleeWeapon(nodeItem);
	end

	if LibraryDataGURPS4e.isRangedWeapon(nodeItem) then
		bAdded = addRangedWeapon(nodeItem);
	end

	return bAdded;
end

-- Combat entries link back to their inventory item with a relative path, stored from the
-- shortcut field: shortcut > entry > list > combat > charsheet.id, so five dots.
-- Absolute paths and the older four-dot form are also accepted.
function isLinkedToItem(sRecord, nodeItem)
	if not sRecord or sRecord == "" or not nodeItem then
		return false;
	end
	local sName = DB.getName(nodeItem);
	return sRecord == DB.getPath(nodeItem)
		or sRecord == (".....inventorylist." .. sName)
		or sRecord == ("....inventorylist." .. sName);
end

function removeItem(nodeItem)
	if not nodeItem then
		return false;
	end

	-- Check to see if any of the weapon nodes linked to this item node should be deleted
	local sItemNode = nodeItem.getPath();
	local bFound = false;
	for _,v in pairs(DB.getChildren(nodeItem, "...combat.defenseslist")) do
		local sClass, sRecord = DB.getValue(v, "shortcut", "", "");
		if isLinkedToItem(sRecord, nodeItem) then
			bFound = true;
			v.delete();
		end
	end

	for _,v in pairs(DB.getChildren(nodeItem, "...combat.meleecombatlist")) do
		local sClass, sRecord = DB.getValue(v, "shortcut", "", "");
		if isLinkedToItem(sRecord, nodeItem) then
			bFound = true;
			v.delete();
		end
	end

	for _,v in pairs(DB.getChildren(nodeItem, "...combat.rangedcombatlist")) do
		local sClass, sRecord = DB.getValue(v, "shortcut", "", "");
		if isLinkedToItem(sRecord, nodeItem) then
			bFound = true;
			v.delete();
		end
	end

	return bFound;
end

function onItemIDChanged(nodeField)
	local nodeItem = nodeField.getChild("..");
	local sItemNode = nodeItem.getPath();

	for _,v in pairs(DB.getChildren(nodeItem, "...combat.defenseslist")) do
		local sClass, sRecord = DB.getValue(v, "shortcut", "", "");
		if isLinkedToItem(sRecord, nodeItem) then
			itemIDChange(v, nodeItem);
		end
	end

	for _,v in pairs(DB.getChildren(nodeItem, "...combat.meleecombatlist")) do
		local sClass, sRecord = DB.getValue(v, "shortcut", "", "");
		if isLinkedToItem(sRecord, nodeItem) then
			itemIDChange(v, nodeItem);
		end
	end

	for _,v in pairs(DB.getChildren(nodeItem, "...combat.rangedcombatlist")) do
		local sClass, sRecord = DB.getValue(v, "shortcut", "", "");
		if isLinkedToItem(sRecord, nodeItem) then
			itemIDChange(v, nodeItem);
		end
	end
end

function onCarriedChanged(nodeField)
	local nodeItem = nodeField.getChild("..");
	local sItemNode = nodeItem.getPath();
	
	for _,v in pairs(DB.getChildren(nodeItem, "...combat.defenseslist")) do
		local sClass, sRecord = DB.getValue(v, "shortcut", "", "");
		if isLinkedToItem(sRecord, nodeItem) then
			if DB.getValue(nodeItem, "carried", 0) == 2 then
				DB.setValue(v, "isHidden", "number", 0);
			else
				DB.setValue(v, "isHidden", "number", 1);
			end
		end
	end

	for _,v in pairs(DB.getChildren(nodeItem, "...combat.meleecombatlist")) do
		local sClass, sRecord = DB.getValue(v, "shortcut", "", "");
		if isLinkedToItem(sRecord, nodeItem) then
			if DB.getValue(nodeItem, "carried", 0) == 2 then
				DB.setValue(v, "isHidden", "number", 0);
			else
				DB.setValue(v, "isHidden", "number", 1);
			end
		end
	end

	for _,v in pairs(DB.getChildren(nodeItem, "...combat.rangedcombatlist")) do
		local sClass, sRecord = DB.getValue(v, "shortcut", "", "");
		if isLinkedToItem(sRecord, nodeItem) then
			if DB.getValue(nodeItem, "carried", 0) == 2 then
				DB.setValue(v, "isHidden", "number", 0);
			else
				DB.setValue(v, "isHidden", "number", 1);
			end
		end
	end
end

function itemIDChange(nodeCombatItem, nodeItem)
	if not nodeItem then
		-- The stored link is usually relative, which DB.findNode cannot resolve,
		-- so callers should pass the item node they already have.
		local _,sRecord = DB.getValue(nodeCombatItem, "shortcut", "", "");
		if sRecord == "" then
			return;
		end
		nodeItem = DB.findNode(sRecord);
		if not nodeItem then
			return;
		end
	end
	
	local bItemID = LibraryData.getIDState("item", nodeItem, true);
	
	local sName;
	if bItemID then
		sName = DB.getValue(nodeItem, "name", "");
	else
		sName = DB.getValue(nodeItem, "nonid_name", "");
		if sName == "" then
			sName = Interface.getString("item_unidentified");
		end
		sName = "** " .. sName .. " **";
	end
	DB.setValue(nodeCombatItem, "name", "string", sName);
end

function hasWeaponModes(nodeItem)
    if DB.getChild(nodeItem, "meleemodelist") or DB.getChild(nodeItem, "rangedmodelist") then 
        return true;
    end
    return false;
end

function addDefense(nodeItem)
	if not nodeItem then
		return false;
	end

	local nodeChar = nodeItem.getChild("...");
	local nodeCombat = nodeChar.createChild("combat.defenseslist");
	if not nodeCombat then
		return false;
	end

	local nItemID = LibraryData.getIDState("item", nodeItem, true) and 1 or 0;

	local sName;
	if nItemID == 1 then
		sName = DB.getValue(nodeItem, "name", "");
	else
		sName = DB.getValue(nodeItem, "nonid_name", "");
		if sName == "" then
			sName = Interface.getString("item_unidentified");
		end
		sName = "** " .. sName .. " **";
	end

	local nodeCombatItem = nodeCombat.createChild();
	if not nodeCombatItem then
		return false;
	end

	DB.setValue(nodeCombatItem, "isidentified", "number", nItemID);
	DB.setValue(nodeCombatItem, "isHidden", "number", 0);
	DB.setValue(nodeCombatItem, "shortcut", "windowreference", "item", ".....inventorylist." .. nodeItem.getName());

	DB.setValue(nodeCombatItem, "name", "string", sName);
	DB.setValue(nodeCombatItem, "db", "number", tonumber(DB.getValue(nodeItem, "db", "0")));
	DB.setValue(nodeCombatItem, "dr", "string", DB.getValue(nodeItem, "dr", ""));
	DB.setValue(nodeCombatItem, "locations", "string", DB.getValue(nodeItem, "locations", ""));
	DB.setValue(nodeCombatItem, "text", "formattedtext", DB.getValue(nodeItem, "notes", ""));

    return true;
end

function addMeleeWeapon(nodeItem)
	if not nodeItem then
		return false;
	end

	local nodeChar = nodeItem.getChild("...");
	local nodeCombat = nodeChar.createChild("combat.meleecombatlist");
	if not nodeCombat then
		return false;
	end

	local nItemID = LibraryData.getIDState("item", nodeItem, true) and 1 or 0;

	local sName;
	if nItemID == 1 then
		sName = DB.getValue(nodeItem, "name", "");
	else
		sName = DB.getValue(nodeItem, "nonid_name", "");
		if sName == "" then
			sName = Interface.getString("item_unidentified");
		end
		sName = "** " .. sName .. " **";
	end

	local nodeCombatItem = nodeCombat.createChild();
	if not nodeCombatItem then
		return false;
	end

	DB.setValue(nodeCombatItem, "isidentified", "number", nItemID);
	DB.setValue(nodeCombatItem, "isHidden", "number", 0);
	DB.setValue(nodeCombatItem, "shortcut", "windowreference", "item", ".....inventorylist." .. nodeItem.getName());

	DB.setValue(nodeCombatItem, "name", "string", sName);
	DB.setValue(nodeCombatItem, "st", "string", DB.getValue(nodeItem, "st", ""));
	DB.setValue(nodeCombatItem, "weight", "string", DB.getValue(nodeItem, "weight", ""));
	DB.setValue(nodeCombatItem, "cost", "string", DB.getValue(nodeItem, "cost", ""));
	DB.setValue(nodeCombatItem, "tl", "string", DB.getValue(nodeItem, "tl", ""));
	DB.setValue(nodeCombatItem, "text", "formattedtext", DB.getValue(nodeItem, "notes", ""));

	local charST = DB.getValue(nodeChar, "attributes.strength", 0);
	local charThrust = DB.getValue(nodeChar, "attributes.thrust", ManagerGURPS4e.getItemThrust(charST));
	local charSwing = DB.getValue(nodeChar, "attributes.swing", ManagerGURPS4e.getItemSwing(charST));

	local function resolveDamage(sDamage)
		if string.find(sDamage, "thr") or string.find(sDamage, "thrust") then
			return "Thrust", ManagerGURPS4e.calculateDam(charThrust, sDamage);
		elseif string.find(sDamage, "sw") or string.find(sDamage, "swing") then
			return "Swing", ManagerGURPS4e.calculateDam(charSwing, sDamage);
		end
		return "", sDamage;
	end

	local nodeModeList = DB.createChild(nodeCombatItem, "meleemodelist");
	if not hasWeaponModes(nodeItem) then
		local aModesDamage = StringManager.split(DB.getValue(nodeItem, "damage", ""), "|");
		local aModesReach = StringManager.split(DB.getValue(nodeItem, "reach", ""), "|");
		local aModesParry = StringManager.split(DB.getValue(nodeItem, "parry", ""), "|");

		for index, _ in ipairs(aModesDamage) do
			local modeDamage = StringManager.trim(aModesDamage[index] or DB.getValue(nodeItem, "damage", ""));
			local modeReach = StringManager.trim(aModesReach[index] or DB.getValue(nodeItem, "reach", ""));
			local modeParry = StringManager.trim(aModesParry[index] or DB.getValue(nodeItem, "parry", ""));

			local sModeName, sResolvedDamage = resolveDamage(modeDamage);

			local nodeMode = DB.createChild(nodeModeList);
			DB.setValue(nodeMode, "lvl", "number", 0);
			DB.setValue(nodeMode, "name", "string", sModeName);
			DB.setValue(nodeMode, "damage", "string", sResolvedDamage);
			DB.setValue(nodeMode, "reach", "string", modeReach);
			DB.setValue(nodeMode, "parry", "string", modeParry);
		end
	else
		local minstVals = ManagerGURPS4e.strsplit("|", DB.getValue(nodeItem, "st", ""));
		local minstCount = 0;

		for _, flds in pairs(DB.getChildren(nodeItem, "")) do
			for _, idk in pairs(DB.getChildren(flds, "")) do
				local sModeName = DB.getValue(idk, "modename", "");
				local sReach = DB.getValue(idk, "reach", "");
				if sModeName ~= "" and sReach ~= "" then
					minstCount = minstCount + 1;

					local sDamage = DB.getValue(idk, "damage", "");
					local nLevel = DB.getValue(idk, "Level", "0");
					local sResolvedName, sResolvedDamage = resolveDamage(sDamage);

					local nodeMode = DB.createChild(nodeModeList);
					DB.setValue(nodeMode, "name", "string", sModeName ~= "" and sModeName or sResolvedName);
					DB.setValue(nodeMode, "lvl", "number", nLevel);
					DB.setValue(nodeMode, "damage", "string", sResolvedDamage);
					DB.setValue(nodeMode, "reach", "string", sReach);
					DB.setValue(nodeMode, "parry", "string", ManagerGURPS4e.calculateParry(DB.getValue(idk, "parry", "")));
				end
			end
		end

		local lastVal = "";
		local mstr = "";
		for i = 1, minstCount do
			if minstVals[i] and tonumber(minstVals[i]) ~= tonumber(lastVal) then
				if lastVal ~= "" then mstr = mstr .. "|"; end
				lastVal = minstVals[i];
				mstr = mstr .. minstVals[i];
			end
		end
		DB.setValue(nodeCombatItem, "st", "string", mstr);
	end

    return true;
end

function addRangedWeapon(nodeItem)
	if not nodeItem then
		return false;
	end

	-- Get the combat list we are going to add to
	local nodeChar = nodeItem.getChild("...");
	local nodeCombat = nodeChar.createChild("combat.rangedcombatlist");
	if not nodeCombat then
		return false;
	end
	
	-- Determine identification
	local nItemID = 0;
	if LibraryData.getIDState("item", nodeItem, true) then
		nItemID = 1;
	end
	
	-- Grab some information from the source node to populate the new weapon entries
	local sName;
	if nItemID == 1 then
		sName = DB.getValue(nodeItem, "name", "");
	else
		sName = DB.getValue(nodeItem, "nonid_name", "");
		if sName == "" then
			sName = Interface.getString("item_unidentified");
		end
		sName = "** " .. sName .. " **";
	end
	
	-- Create entries
	local nodeCombatItem = nodeCombat.createChild();
	if nodeCombatItem then
		DB.setValue(nodeCombatItem, "isidentified", "number", nItemID);
		DB.setValue(nodeCombatItem, "isHidden", "number", 0);
		DB.setValue(nodeCombatItem, "shortcut", "windowreference", "item", ".....inventorylist." .. nodeItem.getName());

		DB.setValue(nodeCombatItem, "name", "string", sName);
		DB.setValue(nodeCombatItem, "st", "string", DB.getValue(nodeItem, "st", ""));
		DB.setValue(nodeCombatItem, "bulk", "number", tonumber(DB.getValue(nodeItem, "bulk", "0")));
		DB.setValue(nodeCombatItem, "lc", "string", DB.getValue(nodeItem, "lc", ""));
		DB.setValue(nodeCombatItem, "tl", "string", DB.getValue(nodeItem, "tl", ""));
		DB.setValue(nodeCombatItem, "text", "formattedtext", DB.getValue(nodeItem, "notes", ""));

		local charST = DB.getValue(nodeChar, "attributes.strength", 0);
		local charThrust = DB.getValue(nodeChar, "attributes.thrust", ManagerGURPS4e.getItemThrust(charST));
		local charSwing = DB.getValue(nodeChar, "attributes.swing", ManagerGURPS4e.getItemSwing(charST));		

		local function resolveDamage(sDamage)
			if string.find(sDamage, "thr") or string.find(sDamage, "thrust") then
				return "Thrust", ManagerGURPS4e.calculateDam(charThrust, sDamage);
			elseif string.find(sDamage, "sw") or string.find(sDamage, "swing") then
				return "Swing", ManagerGURPS4e.calculateDam(charSwing, sDamage);
			end
			return "", sDamage;
		end

		local nodeModeList = DB.createChild(nodeCombatItem, "rangedmodelist");  
		if not hasWeaponModes(nodeItem) then
			local aModesDamage = StringManager.split(DB.getValue(nodeItem, "damage", ""), "|");
			local aModesAcc = StringManager.split(DB.getValue(nodeItem, "acc", "0"), "|");
			local aModesRange = StringManager.split(DB.getValue(nodeItem, "range", ""), "|");
			local aModesRoF = StringManager.split(DB.getValue(nodeItem, "rof", ""), "|");
			local aModesShots = StringManager.split(DB.getValue(nodeItem, "shots", ""), "|");
			local aModesRcl = StringManager.split(DB.getValue(nodeItem, "rcl", ""), "|");

			for index, value in ipairs(aModesDamage) do
				local modeDamage = StringManager.trim(aModesDamage[index] or DB.getValue(nodeItem, "damage", ""));
				local modeAcc = StringManager.trim(aModesAcc[index] or DB.getValue(nodeItem, "acc", ""));
				local modeRange = StringManager.trim(aModesRange[index] or DB.getValue(nodeItem, "range", ""));
				local modeRoF = StringManager.trim(aModesRoF[index] or DB.getValue(nodeItem, "rof", ""));
				local modeShots = StringManager.trim(aModesShots[index] or DB.getValue(nodeItem, "shots", ""));
				local modeRcl = StringManager.trim(aModesRcl[index] or DB.getValue(nodeItem, "rcl", ""));

				local nodeMode = DB.createChild(nodeModeList);
				DB.setValue(nodeMode, "lvl", "number", 0);

				if (string.find(modeDamage, "thr") or string.find(modeDamage, "thrust")) then
					DB.setValue(nodeMode, "name", "string", "Thrust");				  
					DB.setValue(nodeMode, "damage", "string", ManagerGURPS4e.calculateDam(charThrust, modeDamage));
				elseif (string.find(modeDamage, "sw") or string.find(modeDamage, "swing")) then   
					DB.setValue(nodeMode, "name", "string", "Swing");				  
					DB.setValue(nodeMode, "damage", "string", ManagerGURPS4e.calculateDam(charSwing, modeDamage));
				else
					DB.setValue(nodeMode, "name", "string", "");				  
					DB.setValue(nodeMode, "damage", "string", modeDamage);
				end		  
	    
				DB.setValue(nodeMode, "acc", "number", tonumber(modeAcc));
				DB.setValue(nodeMode, "range", "string", ManagerGURPS4e.calculateRange(charST, modeRange)); 		  		  		  	  
				DB.setValue(nodeMode, "rof", "string", modeRoF); 		  		  		  	  
				DB.setValue(nodeMode, "shots", "string", modeShots); 		  		  		  	  
				DB.setValue(nodeMode, "rcl", "number", tonumber(modeRcl)); 		  		  		  	  
			end
		else
			local accMods = "";
			local modifierFlag = 0;
			local minstVals = ManagerGURPS4e.strsplit("|", DB.getValue(nodeItem, "st", ""));  
			local minstCount = 0;

			for _, flds, mmNode in pairs(DB.getChildren(nodeItem, "")) do
				for i, idk, idNode in pairs(DB.getChildren(flds, "")) do
					if (DB.getValue(idk, "modename", "") ~= "") and (DB.getValue(idk, "rof", "") ~= "") then				  
						local nodeMode = DB.createChild(nodeModeList); 
						local newDmg = "";
						minstCount = minstCount + 1;
						DB.setValue(nodeMode, "name", "string", DB.getValue(idk, "modename", "atk name"));
						DB.setValue(nodeMode, "lvl", "number", 0);			  
                    
						local useST = DB.getValue(nodeItem, "weaponst", charST);			  		  
						useST = (useST ~= "" and useST or charST);
						local useThrust = ManagerGURPS4e.getItemThrust(useST);
						local useSwing = ManagerGURPS4e.getItemSwing(useST);

						if (string.find(DB.getValue(idk, "damage", ""), "thr") or string.find(DB.getValue(idk, "damage", ""), "thrust")) then
							newDmg = ManagerGURPS4e.calculateDam(useThrust, DB.getValue(idk, "damage", "") );
						elseif (string.find(DB.getValue(idk, "damage", ""), "sw") or string.find(DB.getValue(idk, "damage", ""), "swing")) then
							newDmg = ManagerGURPS4e.calculateDam(useSwing, DB.getValue(idk, "damage", "") );
						else
							newDmg = DB.getValue(idk, "damage", "");			
						end		  		  		  
						DB.setValue(nodeMode, "damage", "string", newDmg); 
						accMods = DB.getValue(idk,"acc","0");		  
						accMods = ManagerGURPS4e.strsplit("%+", accMods);	
						DB.setValue(nodeMode, "acc", "number", tonumber(accMods[1]));		  
						DB.setValue(nodeMode, "range", "string", ManagerGURPS4e.calculateRange(useST, DB.getValue(idk, "range", "")));
						DB.setValue(nodeMode, "rof", "string", DB.getValue(idk,"rof",""));
						DB.setValue(nodeMode, "shots", "string", DB.getValue(idk,"shots",""));
						DB.setValue(nodeMode, "rcl", "number", tonumber(DB.getValue(idk,"rcl","0")));
						if (#accMods > 1) and (modifierFlag ~= 1) then
							modifierFlag = 1;
							local modifNode = DB.createChild(nodeCombatItem, "modifierlist");		
							local mofNode = DB.createChild(modifNode);
							DB.setValue(mofNode, "name", "string", "Bonus Acc");
							DB.setValue(mofNode, "modifier", "number", tonumber(accMods[2]));
						end	    
					end		
				end 
			end
  
			local lastVal = "";
			local mstr = "";
			local startPos = #minstVals - minstCount + 1;	
			for i=startPos, #minstVals do		
				if minstVals[i] and tonumber(minstVals[i]) ~= tonumber(lastVal) then						
					if lastVal ~= "" then mstr = mstr .. "|"; end
					lastVal = minstVals[i];
					mstr = mstr .. minstVals[i];
				end
			end
			DB.setValue(nodeCombatItem, "st", "string", mstr);
		end
	end

    return true;
end
