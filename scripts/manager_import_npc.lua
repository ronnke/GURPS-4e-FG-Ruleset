--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local MAX_HEADING_LENGTH = 40;
local MAX_WRAPPED_STAT_LENGTH = 40;

local _tStatFields = {
	st = { sPath = "attributes.strength", sType = "number" },
	dx = { sPath = "attributes.dexterity", sType = "number" },
	iq = { sPath = "attributes.intelligence", sType = "number" },
	ht = { sPath = "attributes.health", sType = "number" },
	will = { sPath = "attributes.will", sType = "number" },
	per = { sPath = "attributes.perception", sType = "number" },
	hp = { sPath = "attributes.hitpoints", sType = "number" },
	fp = { sPath = "attributes.fatiguepoints", sType = "number" },
	speed = { sPath = "attributes.basicspeed", sType = "string" },
	move = { sPath = "attributes.move", sType = "string" },
	sm = { sPath = "traits.sizemodifier", sType = "string", bSizeModifier = true },
	dodge = { sPath = "combat.dodge", sType = "number" },
	parry = { sPath = "combat.parry", sType = "number" },
	block = { sPath = "combat.block", sType = "number" },
	dr = { sPath = "combat.dr", sType = "string" },
};
local _tNamedSections = { traits = true, ["traits and skills"] = true, skills = true, spells = true, class = true, notes = true };
local _tBlankValues = { [""] = true, ["-"] = true, ["n/a"] = true, ["none"] = true };
local _tLocationWords = {
	skull = true, head = true, face = true, eye = true, eyes = true, neck = true, groin = true, vitals = true,
	arm = true, arms = true, leg = true, legs = true, limbs = true, hand = true, hands = true, foot = true, feet = true,
	["and"] = true, ["or"] = true,
};
-- Remarks on DR that do not limit where or when it counts. Flexible DR lets blunt trauma through (B47)
local _tDRRemarks = {
	["can't wear armor"] = true, ablative = true, ["semi-ablative"] = true, ["force field"] = true, hardened = true,
	flexible = true, ["tough skin"] = true,
};
local _tFlexibleRemarks = { flexible = true, ["tough skin"] = true };
local _tTorsoWords = { torso = true, body = true, chest = true };
-- "All" leaves out the eyes, because armor does
local WHOLE_BODY = "All, Eyes";

-- Words before "reach" when it is an attack's reach
local _tReachWords = { at = true, give = true, gives = true, has = true, have = true, ["with"] = true };
-- Words that show which stat a remark on its own line belongs to
local _tRemarkStats = { move = "move", unarmed = "parry" };

local _tRangedFields = {
	{ sField = "acc", sType = "number", sPattern = "%f[%a][Aa]cc%s+(%d+)" },
	{ sField = "range", sType = "string", sPattern = "%f[%a][Rr]ange%s+(%d[%d,]*/?[%d,]*)" },
	{ sField = "rof", sType = "string", sPattern = "%f[%a][Rr]o[Ff]%s+(%d[%dx]*!?)" },
	{ sField = "shots", sType = "string", sPattern = "%f[%a][Ss]hots%s+([%w/%+]*%(?%w*%)?)" },
	{ sField = "rcl", sType = "number", sPattern = "%f[%a][Rr]cl%s+(%d+)" },
	{ sField = "bulk", sType = "number", sPattern = "%f[%a][Bb]ulk%s+(%-?%d+)", bWeapon = true },
};

--
-- Text
--

local function cleanText(s)
	s = s:gsub("\r\n?", "\n"):gsub("\194\160", " "):gsub("\226\128[\128-\138\175]", " ");
	-- Tabs separate the stat columns
	s = s:gsub("\t%s*(%S)", "\n%1"):gsub("‐", "-"):gsub("‑", "-");
	-- A soft hyphen only marks where a word was split
	s = s:gsub("\194\173%s*\n%s*", ""):gsub("\194\173", "");
	-- Some PDF fonts copy the multiplication sign as a yen sign
	s = s:gsub("¥", "×");
	-- A skill level on the line after its heading
	return (s:gsub("\n%s*(%(%d+%)%s*:)", " %1"));
end

local function normalizeSymbols(s)
	return (StringManagerGURPS4e.normalizeMinus(s):gsub("×", "x"):gsub("½", "1/2"));
end

local function joinLines(sFirst, sSecond)
	-- Keeps the hyphen of a compound such as "10-yard-long"
	local sSplitWord = sFirst:match("(%S*%l)%-$");
	if sSplitWord and not sSplitWord:find("-", 1, true) and sSecond:match("^%l") then
		return sFirst:sub(1, -2) .. sSecond;
	elseif sFirst == "" or sFirst:match("%a%-$") then
		return sFirst .. sSecond;
	end
	return sFirst .. " " .. sSecond;
end

local function trimPunctuation(s)
	return (s:gsub("^[%s,;%.]+", ""):gsub("[%s,;]+$", ""));
end

local function trimSentence(s)
	return StringManager.trim((s:gsub("%.%s*$", "")));
end

-- Joins the text on either side of a value that was taken out, without doubled punctuation
local function closeGap(sBefore, sAfter)
	sBefore, sAfter = StringManager.trim(sBefore), StringManager.trim(sAfter);
	if sAfter:match("^[%.,;]") and (sBefore == "" or sBefore:match("[%.!%?,;%(]$")) then
		if sBefore:match("[,;]$") then
			sBefore = sBefore:sub(1, -2);
		else
			sAfter = StringManager.trim(sAfter:sub(2));
		end
	end
	if sAfter:match("^%)") then
		sBefore = sBefore:gsub("[%s,;]+$", "");
		if sBefore:match("%($") then
			return closeGap(sBefore:sub(1, -2), sAfter:sub(2));
		end
	end
	if sBefore == "" or sAfter:match("^[%.,;%)]") or sBefore:match("%($") then
		return sBefore .. sAfter;
	end
	return sBefore .. " " .. sAfter;
end

-- Hides alternatives inside parentheses from the code that splits text at them
local function hideNested(s)
	return (s:gsub("%b()", function(sGroup) return (sGroup:gsub("(%d)d", "%1\1")); end));
end

local function showNested(s)
	return (s:gsub("\1", "d"));
end

-- Removes the text a pattern matches and returns its capture
local function takeMatch(s, sPattern)
	local nStart, nEnd, sValue = s:find(sPattern);
	if not nStart then
		return nil, s;
	end
	return sValue, closeGap(s:sub(1, nStart - 1), s:sub(nEnd + 1));
end

-- Splits at semicolons, or at commas if there are none, except inside parentheses
local function splitList(s)
	local sSeparator = s:gsub("%b()", ""):find(";", 1, true) and ";" or ",";
	s = s:gsub("%b()", function(sGroup) return (sGroup:gsub(sSeparator, "\1")); end);
	local tItems = StringManager.split(s, sSeparator, true);
	for k,sItem in ipairs(tItems) do
		tItems[k] = StringManager.trim((sItem:gsub("\1", sSeparator)));
	end
	return tItems, sSeparator;
end

--
-- Sections of a stat block
--

-- Returns the stats a label names, as in "ST" or "Parry/Block", or nil if it names anything else
local function getStatKeys(sLabel)
	local tKeys = StringManager.split(sLabel:lower(), "/", true);
	for _,sKey in ipairs(tKeys) do
		if not _tStatFields[sKey] then
			return nil;
		end
	end
	return tKeys;
end

-- Joins a stat label to the number on the next line, as in "HT" and "12"
local function joinLabels(s)
	return (s:gsub("(%f[%a]%a[%a/]*) *\n( *[^%a%(\n]-%d)", function(sLabel, sNumber)
		return getStatKeys(sLabel) and (sLabel .. " " .. sNumber) or nil;
	end));
end

-- Returns the position of the first stat label with a colon
local function findStat(s)
	for nStart,sLabel in s:gmatch("()%f[%a](%a[%a/]*)%s*:") do
		if getStatKeys(sLabel) then
			return nStart;
		end
	end
	return nil;
end

local function isStatLine(sLine)
	local sLabel = sLine:match("^(%a[%a/]*)%s*:");
	return sLabel ~= nil and getStatKeys(sLabel) ~= nil;
end

-- Returns whether every entry before the first stat is a label with a number, as in "Damage 1d/2d-1; BL 34 lbs.; "
local function isShortList(s)
	for _,sEntry in ipairs(StringManager.split((s:gsub("[;,]%s*$", "")), ";,", true)) do
		if not sEntry:gsub("%s+lbs?%.?$", ""):match("^%u[%a ]*%s[%+%-]?%d%S*$") then
			return false;
		end
	end
	return true;
end

-- Adds the colons to a line such as "ST 11; DX 12; IQ 6; HT 12." The first one must start with ST, so a sentence does not count.
-- Also returns the entries before the first stat.
local function labelShortStats(sLine, bAfterStats)
	if not bAfterStats and not sLine:match("^ST%s+%d+[;,]%s*DX%s") and not sLine:match("^ST%s+%d+[;,]?$") then
		return sLine;
	end
	local sLabelled = ("; " .. normalizeSymbols(sLine)):gsub("([;,]%s+)(%a[%a/]*)%s+([%+%-]?%d)", function(sSeparator, sLabel, sNumber)
		return getStatKeys(sLabel) and string.format("%s%s: %s", sSeparator, sLabel, sNumber) or nil;
	end);
	local nStart = findStat(sLabelled);
	if not nStart then
		return sLine;
	end
	local sOther = sLabelled:sub(3, nStart - 1);
	if sOther ~= "" and not isShortList(sOther) then
		return sLine;
	end
	return sLabelled:sub(nStart), trimPunctuation(sOther);
end

local function getHeading(sLine, bAfterSentence)
	local sName, sSkill, sText = sLine:match("^(%u[^:]-)%s*%((%d+)%)%s*:%s*(.*)$");
	if not sName then
		sName, sSkill, sText = sLine:match("^(%u[^:]-)%s*%((%d+) or %d+%)%s*:%s*(.*)$");
	end
	if sName then
		return { sKind = "attack", sName = sName, nSkill = tonumber(sSkill), sText = sText };
	end
	sName, sText = sLine:match("^(%u[^:%.]*):%s*(.*)$");
	if not sName then
		return nil;
	end
	local sKind = sName:lower();
	if _tNamedSections[sKind] then
		return { sKind = sKind, sName = sName, sText = sText };
	elseif bAfterSentence and #sName <= MAX_HEADING_LENGTH then
		return { sKind = "feature", sName = sName, sText = sText };
	end
	return nil;
end

-- Splits a line among the stats that starts with a label the sheet does not know, as in "Size: 2 HT: 12".
-- Returns the line's heading and its stats, or nil if the stats end here.
local function splitUnknownStat(sLine, sNextLine)
	local tHeading = getHeading(sLine, true);
	if not tHeading or tHeading.sKind ~= "feature" or #tHeading.sText > MAX_WRAPPED_STAT_LENGTH then
		return nil;
	end
	local nStart = findStat(tHeading.sText);
	if nStart then
		local sStats = tHeading.sText:sub(nStart);
		tHeading.sText = trimPunctuation(tHeading.sText:sub(1, nStart - 1));
		return tHeading, sStats;
	end
	return isStatLine(sNextLine) and tHeading or nil;
end

-- Returns whether a stat value goes on after a line break
local function isUnfinished(sValue)
	local _,nOpened = sValue:gsub("%(", "");
	local _,nClosed = sValue:gsub("%)", "");
	return nOpened > nClosed or sValue:match("/$") ~= nil;
end

local function isWrappedStat(tStatLines, sLine)
	return sLine:match("^[%l%d%(]") ~= nil or sLine:match("^[^%(]*%)") ~= nil or isUnfinished(table.concat(tStatLines, " "));
end

local function shortenLabels(sLine)
	return (sLine:gsub("%f[%a]Basic%s+(%u%l+%s*:)", "%1"):gsub("^Basic%s+(%u%l+%s+%d)", "%1"):gsub("([;,]%s+)Basic%s+(%u%l+%s+%d)", "%1%2"));
end

local function getNextLine(tLines, nLine)
	for k = nLine + 1, #tLines do
		if tLines[k] ~= "" then
			return tLines[k];
		end
	end
	return "";
end

-- Returns the name, the description paragraphs, the stat lines and the sections after them
local function splitSections(sText)
	local sName;
	local tDescription, tStatLines, tSections = {}, {}, {};
	local bNewParagraph, bAfterSentence, bStatsEnded = true, true, false;
	local tLines = StringManager.splitByPattern(joinLabels(cleanText(sText)), "\n", true, true);
	local tOtherStats = {};
	for nLine,sLine in ipairs(tLines) do
		if not bStatsEnded then
			local sOther;
			sLine, sOther = labelShortStats(shortenLabels(sLine), #tStatLines > 0);
			if (sOther or "") ~= "" then
				table.insert(tOtherStats, { sKind = "unknown", sText = sOther });
			end
			if #tStatLines > 0 and not isStatLine(sLine) then
				local tHeading, sStats = splitUnknownStat(sLine, shortenLabels(getNextLine(tLines, nLine)));
				if tHeading then
					table.insert(tOtherStats, tHeading);
					sLine = sStats or "";
				end
			end
		end
		-- A number alone between paragraphs is a page number
		if sLine == "" or (bNewParagraph and sName and sLine:match("^%d+$")) then
			bNewParagraph = true;
		elseif isStatLine(sLine) and not bStatsEnded then
			table.insert(tStatLines, sLine);
			bNewParagraph, bAfterSentence = false, true;
		elseif #tStatLines == 0 then
			if not sName then
				sName = sLine;
			elseif bNewParagraph then
				table.insert(tDescription, sLine);
				bNewParagraph = false;
			else
				tDescription[#tDescription] = joinLines(tDescription[#tDescription], sLine);
			end
		else
			local tSection = tSections[#tSections];
			local tHeading = getHeading(sLine, bNewParagraph or bAfterSentence);
			if tHeading then
				table.insert(tSections, tHeading);
				bStatsEnded = true;
			elseif not tSection and #sLine <= MAX_WRAPPED_STAT_LENGTH and isWrappedStat(tStatLines, sLine) then
				table.insert(tStatLines, sLine);
			elseif not tSection or (bNewParagraph and bAfterSentence) then
				local bNotes = tSection and tSection.sKind == "notes";
				table.insert(tSections, { sKind = bNotes and "notes" or "unknown", sText = sLine });
			else
				tSection.sText = joinLines(tSection.sText, sLine);
			end
			bNewParagraph = false;
			bAfterSentence = #tSections == 0 or sLine:match("[%.!%?]%W*$") ~= nil;
		end
	end
	for k,tOther in ipairs(tOtherStats) do
		table.insert(tSections, k, tOther);
	end
	return sName or "", tDescription, tStatLines, tSections;
end

--
-- Stats
--

local function addNote(tBlock, sText, sName)
	table.insert(tBlock.tNotes, { sName = sName, sText = sText });
end

local function addUnplaced(tBlock, sText, sName)
	table.insert(tBlock.tUnplaced, { sName = sName, sText = sText });
end

-- Returns the stat value that a line without a label belongs to
local function getWrappedValue(tValues, tWrapped)
	for _,tValue in ipairs(tValues) do
		if isUnfinished(tValue.sValue) then
			return tValue;
		end
	end
	for sWord in tWrapped.sLine:lower():gmatch("%a+") do
		for _,tValue in ipairs(tValues) do
			if _tRemarkStats[sWord] == tValue.sLabel:lower() then
				return tValue;
			end
		end
	end
	return tValues[tWrapped.nAfter];
end

-- Returns the label and value of each stat. Columns can wrap, so the rest of a value can come anywhere among the stats.
local function readStatValues(tStatLines)
	local tValues, tWrapped = {}, {};
	for _,sLine in ipairs(tStatLines) do
		local tFound = {};
		for nStart,sLabel,nEnd in sLine:gmatch("()%f[%a](%a[%a/]*)%s*:()") do
			if getStatKeys(sLabel) then
				table.insert(tFound, { sLabel = sLabel, nStart = nStart, nEnd = nEnd });
			end
		end
		if #tFound == 0 then
			table.insert(tWrapped, { sLine = sLine, nAfter = #tValues });
		end
		for k,tStat in ipairs(tFound) do
			local sValue = sLine:sub(tStat.nEnd, tFound[k + 1] and (tFound[k + 1].nStart - 1) or nil);
			table.insert(tValues, { sLabel = tStat.sLabel, sValue = trimPunctuation(sValue) });
		end
	end
	for _,tLine in ipairs(tWrapped) do
		local tValue = getWrappedValue(tValues, tLine);
		tValue.sValue = joinLines(tValue.sValue, tLine.sLine);
	end
	return tValues;
end

local function parseStat(tBlock, sKey, sLabel, sValue)
	local tField = _tStatFields[sKey];
	-- "1,200" is one number
	while sValue:match("^[%+%-]?%d+,%d%d%d%f[%D]") do
		sValue = sValue:gsub(",", "", 1);
	end
	tBlock.tNamed[sKey] = true;
	local vValue, sRest = sValue, "";
	if not sValue:find("%d") then
		vValue, sRest = nil, sValue;
	elseif tField.sType == "number" or tField.bSizeModifier then
		local sNumber, sAfter = sValue:match("^([%+%-]?%d+)(.*)$");
		if tField.bSizeModifier and sAfter and sAfter:match("^[SsBbUu]%f[%A]") then
			sNumber, sAfter = sNumber .. sAfter:sub(1, 1), sAfter:sub(2);
		end
		vValue, sRest = (tField.sType == "number") and tonumber(sNumber) or sNumber, sAfter or sValue;
	end
	if _tBlankValues[sValue:lower()] then
		return;
	elseif tBlock.tStats[sKey] ~= nil then
		addUnplaced(tBlock, sValue, sLabel);
		return;
	end
	tBlock.tStats[sKey] = vValue;
	if trimPunctuation(sRest) ~= "" then
		addNote(tBlock, sValue, sLabel);
	end
end

local function parseStats(tBlock, tStatLines)
	for _,tValue in ipairs(readStatValues(tStatLines)) do
		local sValue = trimSentence(trimPunctuation(normalizeSymbols(tValue.sValue)));
		local tLabels = StringManager.split(tValue.sLabel, "/", true);
		local tParts = StringManager.split(sValue, "/", true);
		for k,sLabel in ipairs(tLabels) do
			parseStat(tBlock, sLabel:lower(), sLabel, (#tParts == #tLabels) and tParts[k] or sValue);
		end
	end
end

-- Returns the DR of a trait that protects the whole body, as in "DR 4" and "DR 4 (Tough Skin)", and whether it is flexible
local function getGeneralDR(sTrait)
	local sDR, sRemarks = normalizeSymbols(sTrait):gsub("%s*%[[%d%-]+%]$", ""):match("^DR (%d+)%s*(.*)$");
	if not sDR or sRemarks == "" then
		return tonumber(sDR), false;
	end
	local bFlexible = false;
	for _,sRemark in ipairs(StringManager.split((sRemarks:match("^%((.*)%)$") or "?"):lower():gsub("’", "'"), ",;", true)) do
		sRemark = sRemark:gsub("%s+%d+$", ""):gsub("armour", "armor");
		if not _tDRRemarks[sRemark] then
			return nil;
		end
		bFlexible = bFlexible or _tFlexibleRemarks[sRemark] or false;
	end
	return tonumber(sDR), bFlexible;
end

-- Returns the general DR of all the traits, and whether all of it is flexible
local function getTotalTraitDR(sTraits)
	local nTotal, bAllFlexible = nil, true;
	for _,sTrait in ipairs(splitList(sTraits)) do
		local nDR, bFlexible = getGeneralDR(sTrait);
		if nDR then
			nTotal = (nTotal or 0) + nDR;
			bAllFlexible = bAllFlexible and bFlexible;
		end
	end
	return nTotal, (nTotal ~= nil) and bAllFlexible;
end

-- The Basic Set leaves out HP equal to ST and FP equal to HT, and lists DR with the traits (B456)
local function fillOmittedStats(tBlock)
	for sKey,sSource in pairs({ hp = "st", fp = "ht" }) do
		if not tBlock.tNamed[sKey] then
			tBlock.tStats[sKey] = tBlock.tStats[sSource];
		end
	end
	local nTraitDR, bFlexible = getTotalTraitDR(tBlock.sTraits);
	if not tBlock.tNamed.dr then
		tBlock.tStats.dr = nTraitDR and tostring(nTraitDR);
	end

	-- The remark can stand with the DR stat or with the trait that repeats it
	local sDR = tBlock.tStats.dr or "";
	local _, bFlexibleStat = getGeneralDR("DR " .. sDR);
	if bFlexibleStat or (bFlexible and nTraitDR == StringManagerGURPS4e.toNumber(sDR)) then
		tBlock.tStats.dr = sDR:gsub("^(%d+)%*?", "%1*");
	end
end

--
-- Attacks
--

local function takeDamageType(s)
	for _,sPattern in ipairs({ "^(%a+%s+%a+)%f[%A](.*)$", "^(%a+[%+%-]*)(.*)$" }) do
		local sWord, sRest = s:match(sPattern);
		sWord = sWord and sWord:lower():gsub("%s+", " ");
		local sType = DataCommon.tDamageWords[sWord] or (StringManager.contains(DataCommon.aDamageTypeData, sWord) and sWord);
		if sType then
			return sType, StringManager.trim(sRest);
		end
	end
	return nil, s;
end

local function takeDamage(s)
	local sDamage, sRest = s:match("^(%d+d[%d%+%-x]*)%s*(.*)$");
	if not sDamage then
		-- "2 points burning" is damage without dice
		sDamage, sRest = s:match("^(%d+) points?%s+(.*)$");
		if not takeDamageType(sRest or "") then
			return nil, s;
		end
	end
	local sDivisor, sAfterDivisor = sRest:match("^(%b())%s*(.*)$");
	if sDivisor and DamageManager.getArmorDivisor(sDivisor) then
		sDamage, sRest = sDamage .. sDivisor, sAfterDivisor;
	end

	-- The sheet has no field for a tight beam, so it goes to the notes
	local sBeam, sAfterBeam = sRest:match("^([Tt]ight%-beam)%s+(.*)$");
	if sBeam and takeDamageType(sAfterBeam) then
		sRest = sAfterBeam;
	else
		sBeam = nil;
	end

	local sFirstType;
	local sType, sAfterType = takeDamageType(sRest);
	while sType do
		sFirstType = sFirstType or sType;
		sDamage, sRest = sDamage .. " " .. sType, sAfterType;
		sType, sAfterType = takeDamageType(sRest);
	end
	sRest = sRest:gsub("^damage%f[%A]%s*", "");

	for _,sPattern in ipairs({ "^,?%s*plus%s+(%d+d.*)$", "^,?%s*and%s+(%d+d.*)$", "^%+%s*(%d+d.*)$" }) do
		local sLinked = sRest:match(sPattern);
		if sLinked then
			local sLinkedDamage, sAfterLinked = takeDamage(sLinked);
			return sDamage .. ", " .. sLinkedDamage, sBeam and closeGap(sBeam, sAfterLinked) or sAfterLinked, sFirstType;
		end
	end
	return sDamage, sBeam and closeGap(sBeam, sRest) or sRest, sFirstType;
end

-- Takes a value out of the text if it stands alone, and leaves it there if the sentence needs it
local function takeClause(sBefore, sClause, sAfter)
	local sLead = StringManager.trim((sBefore:gsub("%f[%a][Aa]t%s*$", "")));
	if sLead == "" or sLead:match("[%.!%?,;%(%)]$") then
		return closeGap(sLead, sAfter);
	end
	return sBefore .. sClause .. sAfter;
end

local function takeReach(s)
	local nInit = 1;
	while true do
		local nStart, nEnd, sWord, sReach = s:find("%f[%a]([Rr]each)%s+([C1-9][%d%-]*%*?)", nInit);
		if not nStart then
			return nil, s;
		end
		local sBefore, sRest = s:sub(1, nStart - 1), s:sub(nEnd + 1);
		-- "Until both reach 5" is not a reach
		local bReach = sWord == "Reach" or sBefore:match("^%s*$") or sBefore:match("[,;%(]%s*$") or _tReachWords[sBefore:match("(%a+)%s*$")];
		if bReach and not sRest:match("^%w") then
			while true do
				local sNext, sAfter = sRest:match("^%s*,%s*([C%d][%d%-]*%*?)(.*)$");
				-- A number before a word, as in "Reach C, 2 attacks", is not a reach
				if not sNext or sAfter:match("^%s*%w") then
					break;
				end
				sReach, sRest = sReach .. ", " .. sNext, sAfter;
			end
			return sReach, takeClause(sBefore, s:sub(nStart, #s - #sRest), sRest);
		end
		nInit = nEnd + 1;
	end
end

-- Finds the damage in "Costs 1 FP. 2d burning." Text that gives several types leaves the choice to the GM.
local function findDamage(s)
	local sDamage, sRest, sType = takeDamage(s);
	if sDamage then
		return sDamage, sRest, sType;
	end
	local nFoundStart, sFound, sAfterFound, sFoundType;
	local sHidden = hideNested(s:match("^(.-)follow%-?up") or s);
	for _,sPattern in ipairs({ "()%f[%d]%d+d", "()%f[%w]%d+ points?%s" }) do
		for nStart in sHidden:gmatch(sPattern) do
			sDamage, sRest, sType = takeDamage(s:sub(nStart));
			if sType and not sFoundType then
				nFoundStart, sFound, sAfterFound, sFoundType = nStart, sDamage, sRest, sType;
			elseif sType and sType ~= sFoundType and nStart > #s - #sAfterFound then
				return nil, s;
			end
		end
	end
	if not sFound then
		return nil, s;
	end
	return sFound, takeClause(s:sub(1, nFoundStart - 1), s:sub(nFoundStart, #s - #sAfterFound), sAfterFound), sFoundType;
end

local function parseMode(s, sName)
	local tMode = { sName = sName };
	tMode.sDamage, s, tMode.sDamageType = findDamage(s);
	for _,tField in ipairs(_tRangedFields) do
		local sValue;
		sValue, s = takeMatch(s, tField.sPattern);
		if sValue then
			sValue = trimPunctuation(sValue);
			tMode.tRanged = tMode.tRanged or {};
			tMode.tRanged[tField.sField] = (tField.sType == "number") and tonumber(sValue) or sValue;
		end
	end
	-- Ranged modes have no Reach field
	if tMode.tRanged then
		s = s:gsub("%f[%a][Rr]anged,?%s+with%f[%A][%s,%.]*", "");
	else
		tMode.sReach, s = takeReach(s);
	end
	tMode.sNotes = trimPunctuation(s);
	if not tMode.sNotes:find("%w") then
		tMode.sNotes = "";
	end
	return tMode;
end

-- "2d cutting, crushing or impaling" is a mode for each type with the same dice
local function splitDamageTypes(s)
	local sDice, sRest = s:match("^(%d+d%S*)%s+(.*)$");
	local tTypes, nChoices, sTail, sOr = {}, 0, nil, nil;
	local sType, sAfter = takeDamageType(sRest or "");
	while sType do
		table.insert(tTypes, sType);
		if sOr then
			nChoices, sTail = #tTypes, sAfter;
		end
		sOr = sAfter:match("^,?%s*or%s+(.*)$");
		sType, sAfter = takeDamageType(sOr or sAfter:match("^,%s*(.*)$") or "");
	end
	if nChoices == 0 then
		return { s };
	end

	local tModes = {};
	for k = 1, nChoices do
		table.insert(tModes, string.format("%s %s %s", sDice, tTypes[k], sTail));
	end
	return tModes;
end

local function parseModes(s, sName)
	-- An "or" after a follow-up belongs to the follow-up
	local nFollowUp = s:find("follow%-?up") or (#s + 1);
	local sModes = hideNested(s:sub(1, nFollowUp - 1));
	if sModes:match("^%d+d") and sModes:find("%f[%a]or%s+%d+d") then
		sModes = sModes:gsub(",?%s+or%s+(%d+d)", "\n%1"):gsub(",%s+(%d+d)", "\n%1");
	end

	local tModes = {};
	for _,sMode in ipairs(StringManager.splitByPattern(showNested(sModes) .. s:sub(nFollowUp), "\n", true, true)) do
		for _,sTypeMode in ipairs(splitDamageTypes(sMode)) do
			table.insert(tModes, parseMode(sTypeMode, sName));
		end
	end
	-- "2d cutting or 1d impaling. Reach 1." gives the reach once for both
	for k = #tModes - 1, 1, -1 do
		if not tModes[k].sReach and not tModes[k].tRanged then
			tModes[k].sReach, tModes[k].tRanged = tModes[k + 1].sReach, tModes[k + 1].tRanged;
		end
	end
	return tModes;
end

-- Reads a choice of weapons, as in "Axe (2d cutting), mace (2d+1 crushing), etc. Reach 1."
local function parseWeaponChoice(s)
	local tModes = {};
	for sName,sDetails in s:gmatch("([^,;:%.%(%)]+)(%b())") do
		sDetails = StringManager.trim(sDetails:sub(2, -2));
		local _,_,sType = takeDamage(sDetails);
		if sType then
			sName = StringManager.trim(sName):gsub("^or%s+", ""):gsub("^and%s+", "");
			for _,tMode in ipairs(parseModes(sDetails, StringManager.capitalize(sName))) do
				table.insert(tModes, tMode);
			end
		end
	end
	local sReach = takeReach((s:gsub("%b()", "")));
	for _,tMode in ipairs(tModes) do
		tMode.sReach = tMode.sReach or (not tMode.tRanged and sReach) or nil;
	end
	return tModes;
end

local function parseAttack(tBlock, tSection)
	local s = normalizeSymbols(tSection.sText);
	s = s:gsub("(%d+d)%s*([%+%-])%s*(%d+)%f[^%w]", "%1%2%3");
	if s:find("%f[%a][Rr]anged%f[%A]") or s:find("%f[%a]Acc%s+%d") then
		s = s:gsub("1/2D%s+(%d[%d,]-),?%s+Max%s+(%d)", "Range %1/%2"):gsub("%f[%a]Max%s+(%d)", "Range %1");
	end
	local tAttack = { sName = tSection.sName, nSkill = tSection.nSkill, tModes = {} };
	if not s:match("^%d") then
		tAttack.tModes = parseWeaponChoice(s);
	end
	if #tAttack.tModes > 0 then
		addNote(tBlock, tSection.sText, tSection.sName);
	else
		tAttack.tModes = parseModes(s);
	end
	table.insert(tBlock.tAttacks, tAttack);
end

--
-- Other sections
--

-- Separates the abilities from a sentence after them, as in "Brawling-14; Tactics-10. A pack leader has Tactics-14."
local function splitAbilities(sText)
	-- A full stop in brackets, as in "Savoir-Faire-12 (16 vs. Nobles)", does not end the list
	local sOutside = sText:gsub("%b()", function(sGroup) return string.rep("_", #sGroup); end);
	local nEnd, nRest = sOutside:match("^.-[%-–]%s*%d+[^;,%.]*%.()%s+()%u");
	if not nEnd then
		return sText, nil;
	end
	return sText:sub(1, nEnd - 1), sText:sub(nRest);
end

-- Returns the name and level of a skill or spell and the remark after them, or nil if the text is anything else
local function readAbility(sText)
	local s = normalizeSymbols(sText):gsub("^and%s+", ""):gsub("^or%s+", "");
	local sName, sLevel = s:match("^(%u.-)%s*%-%s*(%d+)$");
	if sName then
		return sName, sLevel;
	end
	-- "Stealth-12 (14 if motionless)" and footnote marks
	return s:match("^(%u.-)%s*%-%s*(%d+)%s*([%(%*\226].*)$");
end

-- Splits an entry such as "Brawling-14, Stealth-12" between semicolons, if every part has a level
local function splitSharedEntry(sItem)
	local tParts = splitList(sItem);
	for _,sPart in ipairs(tParts) do
		if not readAbility(sPart) then
			return { sItem };
		end
	end
	return tParts;
end

-- Returns whether the text is a skill or spell with a level
local function parseAbility(tBlock, sText)
	local sName, sLevel, sRemark = readAbility(sText);
	if not sName then
		return false;
	end
	table.insert(tBlock.tAbilities, { sName = sName, nLevel = tonumber(sLevel) });
	if sRemark then
		addNote(tBlock, sLevel .. " " .. sRemark, sName);
	end
	return true;
end

local function parseAbilities(tBlock, tSection)
	if _tBlankValues[trimSentence(normalizeSymbols(tSection.sText)):lower()] then
		return;
	end
	local sAbilities, sRest = splitAbilities(tSection.sText);
	local tItems, sSeparator = splitList(trimSentence(sAbilities));
	local tUnread = {};
	for _,sItem in ipairs(tItems) do
		local sChoice = sItem:match("^one of%s+(.*)$") or sItem:match("^.*%d,? or %u.*$");
		if sChoice then
			for _,sOption in ipairs(splitList((sChoice:gsub("(%d) or (%u)", "%1, %2")))) do
				parseAbility(tBlock, sOption);
			end
			addNote(tBlock, sItem, tSection.sName);
		else
			for _,sPart in ipairs(splitSharedEntry(sItem)) do
				if not parseAbility(tBlock, sPart) then
					table.insert(tUnread, sPart);
				end
			end
		end
	end
	-- Commas in plain text are not a list
	if sSeparator == "," and #tUnread == #tItems then
		tUnread = { sAbilities };
	end
	for _,sItem in ipairs(tUnread) do
		addUnplaced(tBlock, sItem, tSection.sName);
	end
	if sRest then
		addNote(tBlock, sRest, tSection.sName);
	end
end

local function parseClass(tBlock, tSection)
	if tBlock.sType ~= "" then
		addNote(tBlock, tSection.sText, tSection.sName);
		return;
	end
	local sClass = trimSentence(tSection.sText);
	local sType = sClass:match("^(.-)%s*%b()$") or sClass;
	sType = sType:match("^(.-)[%.!%?]+%s") or sType:gsub("[!%?]+$", "");
	if sType == "" then
		sType = sClass;
	elseif #sType + 1 < #sClass then
		addNote(tBlock, tSection.sText, tSection.sName);
	end
	tBlock.sType = sType;
end

local function parseTraits(tBlock, tSection)
	local sTraits = trimSentence(tSection.sText);
	tBlock.sTraits = (tBlock.sTraits ~= "") and (tBlock.sTraits .. "; " .. sTraits) or sTraits;
end

-- "As black bear, plus Swimming-13" is mostly traits, but can add skills
local function parseTraitsAndSkills(tBlock, tSection)
	parseTraits(tBlock, tSection);
	for _,sItem in ipairs(splitList(trimSentence((splitAbilities(tSection.sText))))) do
		for _,sPart in ipairs(splitList(sItem)) do
			parseAbility(tBlock, (sPart:gsub("^plus%s+", "")));
		end
	end
end

local function parseNote(tBlock, tSection)
	addNote(tBlock, tSection.sText, tSection.sName);
end

local _tSectionParsers = {
	attack = parseAttack,
	traits = parseTraits,
	["traits and skills"] = parseTraitsAndSkills,
	skills = parseAbilities,
	spells = parseAbilities,
	class = parseClass,
	notes = parseNote,
	feature = parseNote,
	unknown = function(tBlock, tSection)
		addUnplaced(tBlock, tSection.sText);
	end,
};

--
-- DR by location and damage type
--

-- Returns "skull" for "vs. attacks on skull only" and "(Partial, Skull)"
local function getDRCondition(s)
	s = StringManager.trim(s:match("^%((.*)%)$") or s):lower();
	for _,sPattern in ipairs({ "^limited,%s*", "^partial,%s*", "^only%s+", "^vs%.?%s+", "^against%s+", "^attacks%s+", "^on%s+", "^the%s+", "%s+only$", "%s+damage$", "%s+attacks$" }) do
		s = s:gsub(sPattern, "");
	end
	return s;
end

-- Returns the damage types a condition names, as in "cr, cut", or nil if it names anything else
local function getDRTypes(sCondition)
	local tTypes = {};
	for _,sWord in ipairs(StringManager.split((sCondition:gsub("%s+and%s+", ","):gsub("%s+or%s+", ",")), ",/", true)) do
		local sType, sRest = takeDamageType(sWord);
		if not sType or sRest ~= "" then
			return nil;
		end
		table.insert(tTypes, sType);
	end
	return #tTypes > 0 and table.concat(tTypes, ", ") or nil;
end

-- DR on the torso counts as part of the general DR, so it can only be added when there is none
local function isLocationText(sCondition, bNoGeneralDR)
	for sWord in sCondition:gmatch("[^%s,/]+") do
		if not _tLocationWords[sWord] and not (bNoGeneralDR and _tTorsoWords[sWord]) then
			return false;
		end
	end
	return sCondition ~= "";
end

-- An entry without locations is listed but not counted
local function addDefense(tBlock, sName, nDR, sCondition)
	local bNoGeneralDR = StringManagerGURPS4e.toNumber(tBlock.tStats.dr, 0) == 0;
	local tDefense = { sName = sName, sDR = tostring(nDR), sTypes = "", sLocations = "", sCondition = sCondition };
	if isLocationText(sCondition, bNoGeneralDR) then
		tDefense.sLocations = StringManager.capitalize(sCondition);
	else
		tBlock.bUncountedDR = true;
	end
	table.insert(tBlock.tDefenses, tDefense);
end

-- Reads "6 (4 vs. crushing)" and "2 (4 on skull)", which give the total DR
local function parseStatDR(tBlock)
	local sGeneral, sFlexible, sExceptions = (tBlock.tStats.dr or ""):match("^(%d+)(%*?)%s*%((.*)%)$");
	if not sGeneral then
		return;
	end
	local sName = "DR " .. tBlock.tStats.dr;
	local tValues, tTypes = { sGeneral }, { "*" };
	for _,sException in ipairs(StringManager.split(sExceptions, ",;", true)) do
		local sDR, sCondition = sException:match("^(%d+)%s+(.*)$");
		sCondition = sDR and getDRCondition(sCondition);
		local sTypes = sDR and getDRTypes(sCondition);
		if sTypes then
			table.insert(tValues, sDR);
			table.insert(tTypes, sTypes);
		elseif sDR and isLocationText(sCondition) and tonumber(sDR) > tonumber(sGeneral) then
			addDefense(tBlock, sName, tonumber(sDR) - tonumber(sGeneral), sCondition);
		end
	end
	if #tValues > 1 then
		table.insert(tBlock.tDefenses, { sName = sName, sDR = table.concat(tValues, "/") .. sFlexible, sTypes = table.concat(tTypes, "/"), sLocations = WHOLE_BODY });
	end
end

-- A DR stat such as "2 (Skull only)" is not general DR, so it is read like the trait "DR 2 (Skull only)"
local function takeConditionalDR(tBlock)
	local sDR, sText = (tBlock.tStats.dr or ""):match("^(%d+%*?)%s*(%D.*)$");
	if not sText then
		return;
	end
	local sCondition = getDRCondition(sText);
	local bCondition = isLocationText(sCondition, true) or getDRTypes(sCondition) or sText:lower():match("%f[%a]only%)?$");
	-- "6 (4 vs. crushing)" gives another total
	if not bCondition or sCondition:match("^%d") then
		return;
	end
	tBlock.sConditionalDR = string.format("DR %s %s", sDR, sText);
	tBlock.tStats.dr, tBlock.tNamed.dr = nil, nil;
end

-- The DR stat and a trait can both give the same DR, as in "2 (4 on skull)" and "DR 2 (Skull only)"
local function isListedDR(tBlock, sDR, sCondition)
	for _,tDefense in ipairs(tBlock.tDefenses) do
		if tDefense.sCondition == sCondition and tDefense.sDR:match("(%d+)%*?$") == sDR:match("%d+") then
			return true;
		end
	end
	return false;
end

-- Reads "DR 2 (Skull only)" and "DR 8 vs. cutting only", which add to the general DR
local function parseTraitDR(tBlock, sTrait)
	local sDR, sCondition = sTrait:match("^DR (%d+%*?)%s+(.+)$");
	local nGeneral = getGeneralDR(sTrait);
	-- General DR is in the stats already, unless the DR stat gives another number
	if not sDR or (nGeneral and (not tBlock.tNamed.dr or nGeneral == StringManagerGURPS4e.toNumber(tBlock.tStats.dr, 0))) then
		return;
	end
	sCondition = getDRCondition(sCondition);
	if isListedDR(tBlock, sDR, sCondition) then
		return;
	end
	local sTypes = getDRTypes(sCondition);
	if sTypes then
		table.insert(tBlock.tDefenses, { sName = sTrait, sDR = "0/" .. sDR, sTypes = "*/" .. sTypes, sLocations = WHOLE_BODY, sCondition = sCondition });
	else
		addDefense(tBlock, sTrait, sDR, sCondition);
	end
end

local function parseDefenses(tBlock)
	parseStatDR(tBlock);
	if tBlock.sConditionalDR then
		parseTraitDR(tBlock, tBlock.sConditionalDR);
	end
	for _,sTrait in ipairs(splitList(tBlock.sTraits)) do
		parseTraitDR(tBlock, sTrait);
	end
end

function parseStatBlock(sText)
	local sName, tDescription, tStatLines, tSections = splitSections(sText);
	local tBlock = {
		sName = sName,
		tDescription = tDescription,
		sType = "",
		sTraits = "",
		tStats = {},
		tNamed = {},
		tAttacks = {},
		tDefenses = {},
		tAbilities = {},
		tNotes = {},
		tUnplaced = {},
	};
	parseStats(tBlock, tStatLines);
	for _,tSection in ipairs(tSections) do
		_tSectionParsers[tSection.sKind](tBlock, tSection);
	end
	if next(tBlock.tStats) then
		takeConditionalDR(tBlock);
		fillOmittedStats(tBlock);
		parseDefenses(tBlock);
	end
	return tBlock;
end

--
-- NPC record
--

-- Modes of the same weapon are told apart by their weapon or damage type
local function getModeName(tAttack, tMode)
	local nSameName = 0;
	for _,tOther in ipairs(tAttack.tModes) do
		nSameName = nSameName + ((tOther.sName == tMode.sName) and 1 or 0);
	end
	local sType = nSameName > 1 and tMode.sDamageType and DamageManager.getTypeLabel(tMode.sDamageType);
	if tMode.sName and sType then
		return string.format("%s (%s)", tMode.sName, sType);
	end
	return tMode.sName or sType or "";
end

local function addAttack(nodeNPC, tAttack)
	local tWeapons = {};
	for _,tMode in ipairs(tAttack.tModes) do
		local sKind = tMode.tRanged and "ranged" or "melee";
		local nodeWeapon = tWeapons[sKind];
		if not nodeWeapon then
			nodeWeapon = DB.createChild(DB.createChild(nodeNPC, "combat." .. sKind .. "combatlist"));
			DB.setValue(nodeWeapon, "name", "string", tAttack.sName);
			tWeapons[sKind] = nodeWeapon;
		end

		local nodeMode = DB.createChild(DB.createChild(nodeWeapon, sKind .. "modelist"));
		DB.setValue(nodeMode, "name", "string", getModeName(tAttack, tMode));
		DB.setValue(nodeMode, "level", "number", tAttack.nSkill);
		DB.setValue(nodeMode, "basedamage", "string", tMode.sDamage or "");
		DB.setValue(nodeMode, "damage", "string", tMode.sDamage or "");
		if tMode.sReach then
			DB.setValue(nodeMode, "reach", "string", tMode.sReach);
		end
		DB.setValue(nodeMode, "notes", "string", tMode.sNotes);
		for _,tField in ipairs(tMode.tRanged and _tRangedFields or {}) do
			local vValue = tMode.tRanged[tField.sField];
			if vValue then
				DB.setValue(tField.bWeapon and nodeWeapon or nodeMode, tField.sField, tField.sType, vValue);
			end
		end
	end
end

local function getLongestReach(tAttacks)
	local sLongest, nLongest = "", -1;
	for _,tAttack in ipairs(tAttacks) do
		for _,tMode in ipairs(tAttack.tModes) do
			for sNumber in (tMode.sReach or ""):gsub("C", "0"):gmatch("%d+") do
				if tonumber(sNumber) > nLongest then
					sLongest, nLongest = tMode.sReach, tonumber(sNumber);
				end
			end
		end
	end
	return sLongest;
end

local function getNotesText(tBlock)
	local tText = {};
	local function addParagraph(sText, sName)
		local sHeading = sName and string.format("<b>%s:</b> ", (UtilityManager.encodeXML(sName))) or "";
		table.insert(tText, string.format("<p>%s%s</p>", sHeading, (UtilityManager.encodeXML(sText))));
	end
	for _,sText in ipairs(tBlock.tDescription) do
		addParagraph(sText);
	end
	for _,tNote in ipairs(tBlock.tNotes) do
		addParagraph(tNote.sText, tNote.sName);
	end
	if #tBlock.tUnplaced > 0 then
		table.insert(tText, string.format("<h>%s</h>", Interface.getString("import_npc_notes_unplaced")));
		for _,tUnplaced in ipairs(tBlock.tUnplaced) do
			addParagraph(tUnplaced.sText, tUnplaced.sName);
		end
	end
	return table.concat(tText);
end

function createNPC(tBlock)
	local nodeNPC = DB.createChild(LibraryData.getRootMapping("npc"));
	DB.setValue(nodeNPC, "name", "string", tBlock.sName);
	DB.setValue(nodeNPC, "type", "string", tBlock.sType);
	for sKey,vValue in pairs(tBlock.tStats) do
		DB.setValue(nodeNPC, _tStatFields[sKey].sPath, _tStatFields[sKey].sType, vValue);
	end
	DB.setValue(nodeNPC, "traits.description", "string", tBlock.sTraits);
	DB.setValue(nodeNPC, "traits.reach", "string", getLongestReach(tBlock.tAttacks));
	for _,tAttack in ipairs(tBlock.tAttacks) do
		addAttack(nodeNPC, tAttack);
	end
	for _,tDefense in ipairs(tBlock.tDefenses) do
		local nodeDefense = DB.createChild(DB.createChild(nodeNPC, "combat.defenseslist"));
		DB.setValue(nodeDefense, "name", "string", tDefense.sName);
		DB.setValue(nodeDefense, "locations", "string", tDefense.sLocations);
		DB.setValue(nodeDefense, "dr", "string", tDefense.sDR);
		DB.setValue(nodeDefense, "drtypes", "string", tDefense.sTypes);
	end
	for _,tAbility in ipairs(tBlock.tAbilities) do
		local nodeAbility = DB.createChild(DB.createChild(nodeNPC, "abilities.abilitieslist"));
		DB.setValue(nodeAbility, "name", "string", tAbility.sName);
		DB.setValue(nodeAbility, "level", "number", tAbility.nLevel);
	end
	DB.setValue(nodeNPC, "text", "formattedtext", getNotesText(tBlock));
	return nodeNPC;
end

-- Returns whether the text held a stat block
function performImport(sText)
	local tBlock = ImportNPCManager.parseStatBlock(sText);
	if not next(tBlock.tStats) then
		ChatManager.SystemMessageResource("import_npc_message_nostats");
		return false;
	end

	ImportUtilityManager.showRecord("npc", ImportNPCManager.createNPC(tBlock));
	if #tBlock.tUnplaced > 0 then
		ChatManager.SystemMessageResource("import_npc_message_unplaced", tBlock.sName);
	end
	if tBlock.bUncountedDR then
		ChatManager.SystemMessageResource("import_npc_message_uncounted_dr", tBlock.sName);
	end
	return true;
end
