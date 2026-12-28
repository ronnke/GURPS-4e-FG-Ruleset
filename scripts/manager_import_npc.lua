--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

local MAX_HEADING_LENGTH = 40;
local MAX_WRAPPED_STAT_LENGTH = 40;
local MAX_WORD_LENGTH = 40;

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
-- The name of an attack before its skill level, as in "9mm Pistol (14): "
local ATTACK_NAME = "^([%u%d%.\"'\128-\255][^:]-)%s*";
local _tNamedSections = { traits = true, ["traits and skills"] = true, skills = true, spells = true, class = true, notes = true };
local _tBlankValues = { [""] = true, ["-"] = true, ["n/a"] = true, ["none"] = true };
-- Words before "reach" when it is an attack's reach
local _tReachWords = { at = true, give = true, gives = true, has = true, have = true, ["with"] = true };
-- Words that show which stat a remark on its own line belongs to
local _tRemarkStats = { move = "move", unarmed = "parry" };
-- Words that make "Move" another stat, as in "Water Move: 3"
local _tMoveKinds = { air = true, space = true, water = true };
local _tLigatures = { ["\239\172\128"] = "ff", ["\239\172\129"] = "fi", ["\239\172\130"] = "fl", ["\239\172\131"] = "ffi", ["\239\172\132"] = "ffl" };

local _tRangedFields = {
	{ sField = "acc", sType = "number", sPattern = "%f[%a][Aa]cc%s+(%d+)" },
	{ sField = "range", sType = "string", sPattern = "%f[%a][Rr]ange%s+(%d[%d,]*/?[%d,]*)" },
	{ sField = "rof", sType = "string", sPattern = "%f[%a][Rr]o[Ff]%s+(%d[%dx]*!?)" },
	{ sField = "shots", sType = "string", sPattern = "%f[%a][Ss]hots%s+([%dTN][%w/%+]*%(?[%w%-]*%)?)" },
	{ sField = "rcl", sType = "number", sPattern = "%f[%a][Rr]cl%s+(%d+)" },
	{ sField = "bulk", sType = "number", sPattern = "%f[%a][Bb]ulk%s+(%-?%d+)", bWeapon = true },
};

--
-- Text
--

local function cleanText(s)
	-- Word and web pages have line breaks of their own
	s = s:gsub("\r\n?", "\n"):gsub("\v", "\n"):gsub("\226\128[\168\169]", "\n");
	s = s:gsub("\194\160", " "):gsub("\226\128[\128-\138\175]", " ");
	-- Characters without width
	s = s:gsub("\226\128[\139-\141]", ""):gsub("\226\129\160", ""):gsub("\239\187\191", "");
	s = s:gsub("\239\172[\128-\132]", _tLigatures);
	-- Tabs separate the stat columns
	s = s:gsub("\t%s*(%S)", "\n%1"):gsub("‐", "-"):gsub("‑", "-");
	-- A soft hyphen only marks where a word was split
	s = s:gsub("\194\173%s*\n%s*", ""):gsub("\194\173", "");
	-- Some PDF fonts copy the multiplication sign as a yen sign
	s = s:gsub("¥", "×");
	-- A skill level on the line after its heading
	return (s:gsub("\n%s*(%([^%(%)\n]*%)%s*:)", " %1"));
end

local function normalizeSymbols(s)
	return (StringManagerGURPS4e.normalizeMinus(s):gsub("×", "x"):gsub("(%d)½", "%1.5"):gsub("½", "1/2"));
end

local function joinLines(sFirst, sSecond)
	-- A search of the whole text for its end would take far longer
	local sEnd = sFirst:sub(-MAX_WORD_LENGTH);
	-- Keeps the hyphen of a compound such as "10-yard-long"
	local sSplitWord = sEnd:match("(%S*%l)%-$");
	if sSplitWord and not sSplitWord:find("-", 1, true) and sSecond:match("^%l") then
		return sFirst:sub(1, -2) .. sSecond;
	elseif sFirst == "" or sEnd:match("%w[%-/]$") then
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

-- Hides the text in brackets from a search, without moving the text around it
local function maskGroups(s)
	local function mask(sGroup)
		return string.rep("_", #sGroup);
	end
	return (s:gsub("%b()", mask):gsub("%b[]", mask));
end

-- Splits the text where a pattern matches outside brackets. fnAccept can refuse a cut by the text on either side of it.
local function splitOutside(s, sPattern, fnAccept)
	local tParts = {};
	local function addPart(sPart)
		sPart = StringManager.trim(sPart);
		if sPart ~= "" then
			table.insert(tParts, sPart);
		end
	end
	local sMasked = maskGroups(s);
	local nFrom, nStart, nEnd = 1, sMasked:find(sPattern);
	while nStart do
		if not fnAccept or fnAccept(s:sub(nFrom, nStart - 1), s:sub(nEnd + 1)) then
			addPart(s:sub(nFrom, nStart - 1));
			nFrom = nEnd + 1;
		end
		nStart, nEnd = sMasked:find(sPattern, nEnd + 1);
	end
	addPart(s:sub(nFrom));
	return tParts;
end

-- Removes the text a pattern matches and returns its capture
local function takeMatch(s, sPattern)
	local nStart, nEnd, sValue = s:find(sPattern);
	if not nStart then
		return nil, s;
	end
	return sValue, closeGap(s:sub(1, nStart - 1), s:sub(nEnd + 1));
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

-- Joins a stat label to its value on the next line, as in "HT" and "12" or "SM:" and "+1"
local function joinLabels(s)
	local function join(sLabel, sValue)
		return getStatKeys(sLabel) and (sLabel .. sValue) or nil;
	end
	s = s:gsub("(%a/) *\n *(%a+%s*:)", "%1%2");
	s = s:gsub("(%f[%a]%a[%a/]*) *\n( *[^%a%(\n]-%d)", function(sLabel, sNumber) return join(sLabel, " " .. sNumber); end);
	s = s:gsub("(%f[%a]%a[%a/]*)( *:) *\n *%f[^%a%s]", join);
	return (s:gsub("(%f[%a]%a[%a/]*)( *:) *\n *(%a[%a/]*)", function(sLabel, sColon, sWord)
		return _tBlankValues[sWord:lower()] and join(sLabel, sColon .. " " .. sWord) or nil;
	end));
end

-- Joins the lines of a remark in brackets, unless wrapped columns put another label inside it
local function joinRemarks(s)
	return (s:gsub("%([^%(%)]*%)", function(sRemark)
		if sRemark:find("\n%s*\n") or sRemark:find("\n%s*%a[%a/ ]*:") then
			return nil;
		end
		local sJoined = "";
		for sLine in sRemark:gmatch("[^\n]+") do
			sJoined = joinLines(sJoined, StringManager.trim(sLine));
		end
		return sJoined;
	end));
end

-- Returns the label and position of each stat with a colon outside brackets
local function findStats(s)
	local tStats = {};
	for nStart,sLabel,nEnd in maskGroups(s):gmatch("()%f[%a](%a[%a/]*)%s*:()") do
		local nKind, sKind = s:sub(1, nStart - 1):match("()%f[%a](%a+)%s+$");
		if sLabel:lower() == "move" and _tMoveKinds[(sKind or ""):lower()] then
			table.insert(tStats, { sLabel = sKind .. " " .. sLabel, nStart = nKind, nEnd = nEnd });
		elseif getStatKeys(sLabel) then
			table.insert(tStats, { sLabel = sLabel, nStart = nStart, nEnd = nEnd });
		end
	end
	return tStats;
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
	if not bAfterStats and not sLine:match("^ST%s+%d[%d,]*[;,]%s*DX%s") and not sLine:match("^ST%s+%d[%d,]*;?$") then
		return sLine;
	end
	local sLabelled = ("; " .. normalizeSymbols(sLine)):gsub("([;,]%s+)(%a[%a/]*)%s+([%+%-]?%d)", function(sSeparator, sLabel, sNumber)
		return getStatKeys(sLabel) and string.format("%s%s: %s", sSeparator, sLabel, sNumber) or nil;
	end);
	local tFirst = findStats(sLabelled)[1];
	if not tFirst then
		return sLine;
	end
	local sOther = sLabelled:sub(3, tFirst.nStart - 1);
	if sOther ~= "" and not isShortList(sOther) then
		return sLine;
	end
	return sLabelled:sub(tFirst.nStart), trimPunctuation(sOther);
end

-- Returns whether the line starts the stats of a creature
local function startsStats(sLine)
	return labelShortStats(sLine):match("^ST%s*:%s*%d") ~= nil;
end

-- Returns whether the text before a colon belongs to a sentence, as in "Effects depend on the brood: 2d burning for red newts."
local function isSentenceStart(s)
	local _,nWords = s:gsub("%S+", "");
	return nWords > 3 and (s:find("%s%l%l%l%l") or s:find("Contest$")) ~= nil;
end

-- Returns the heading of a line. The end of an entry before it allows any name, and tSection is the section the line would go on in otherwise.
local function getHeading(sLine, bNewParagraph, bAfterEntry, tSection)
	local sAttack = sLine:gsub("^[%*%-]%s+", ""):gsub("^\226\128[\147\148\162]%s*", "");
	for _,sLevel in ipairs({ "%((%d+)%)", "%((%d+) or %d+%)" }) do
		local sName, sSkill, sText = sAttack:match(ATTACK_NAME .. sLevel .. "%s*:%s*(.*)$");
		if sName then
			return { sKind = "attack", sName = sName, nSkill = tonumber(sSkill), sText = sText };
		end
	end

	local nColon, nText = maskGroups(sLine):match("^%a[^:%.]*():%s*()");
	local sName = nColon and StringManager.trim(sLine:sub(1, nColon - 1)) or "";
	local sBareName = sName:gsub("%s*%b()", "");
	local bCapital = sName:match("^%u") ~= nil;
	local sText = sLine:sub(nText or 1);
	if _tNamedSections[sName:lower()] and (bCapital or bAfterEntry) then
		return { sKind = sName:lower(), sName = StringManager.capitalize(sName), sText = sText };
	elseif not bNewParagraph and not bAfterEntry then
		return nil;
	elseif not nColon and tSection and tSection.sKind == "attack" then
		-- "Scalding! Anyone who touches it takes 1d burning."
		sName, sText = sLine:match("^(%u%a*)!%s+(%u.*)$");
		return sName and { sKind = "feature", sName = sName, sText = sText };
	elseif not bCapital or #sBareName > MAX_HEADING_LENGTH or (not bNewParagraph and isSentenceStart(sBareName)) then
		return nil;
	elseif tSection and tSection.sKind ~= "notes" and isStatLine(sLine) and sText:match("^[%+%-]?%d") then
		return { sKind = "unknown", sText = sLine };
	end
	return { sKind = "feature", sName = sName, sText = sText };
end

-- Returns the heading of a line among the stats that starts with a label the sheet does not know, as in "Size: 2 HT: 12", and the stats after it
local function splitUnknownStat(sLine)
	local tHeading = getHeading(sLine, true, true);
	if not tHeading or tHeading.sKind ~= "feature" or #tHeading.sText > MAX_WRAPPED_STAT_LENGTH then
		return nil;
	end
	local tFirst = findStats(tHeading.sText)[1];
	if not tFirst then
		return tHeading, "";
	end
	local sStats = tHeading.sText:sub(tFirst.nStart);
	tHeading.sText = trimPunctuation(tHeading.sText:sub(1, tFirst.nStart - 1));
	return tHeading, sStats;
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

local function endsSentence(sLine)
	return sLine:match("[%.!%?]%W*$") ~= nil;
end

-- Returns whether a section can end with this line. A list of traits or skills needs no full stop.
local function endsSection(tSection, sLine)
	local bList = _tNamedSections[tSection.sKind] and tSection.sKind ~= "notes";
	return endsSentence(sLine) or (bList and not sLine:match("[,;:%-]$") and not isUnfinished(sLine)) or false;
end

local function shortenLabels(sLine)
	for _,sLabel in ipairs({ "Speed", "Move" }) do
		sLine = sLine:gsub("%f[%a]Basic%s+(" .. sLabel .. "%s*:)", "%1"):gsub("^Basic%s+(" .. sLabel .. "%s+%d)", "%1"):gsub("([;,]%s+)Basic%s+(" .. sLabel .. "%s+%d)", "%1%2");
	end
	return sLine;
end

local function getNextLine(tLines, nLine)
	for k = nLine + 1, #tLines do
		if tLines[k] ~= "" then
			return tLines[k];
		end
	end
	return "";
end

-- Returns whether more stats follow a line, with no more than labels the sheet does not know between them
local function isBeforeStats(tLines, nLine)
	for k = nLine + 1, #tLines do
		local sLine = labelShortStats(shortenLabels(tLines[k]), true);
		local tHeading, sStats = splitUnknownStat(sLine);
		if isStatLine(sLine) or (sStats or "") ~= "" then
			return true;
		elseif sLine ~= "" and not tHeading then
			return false;
		end
	end
	return false;
end

-- Returns a line with a colon after each stat, and adds anything before its first stat to tOtherStats
local function readStatLine(tLines, nLine, bAfterStats, tOtherStats)
	local sLine, sOther = labelShortStats(shortenLabels(tLines[nLine]), bAfterStats);
	if (sOther or "") ~= "" then
		table.insert(tOtherStats, { sKind = "unknown", sText = sOther });
	end
	-- "Size: 2 ST: 13" can be the first stats
	if isStatLine(sLine) or not (bAfterStats or sLine:match("^%u[%a ]-:%s*[%+%-]?%d[^:%.]*%f[%a]ST%s*:%s*%d")) then
		return sLine;
	end
	local tHeading, sStats = splitUnknownStat(sLine);
	if tHeading and (sStats ~= "" or isBeforeStats(tLines, nLine)) then
		table.insert(tOtherStats, tHeading);
		return sStats;
	end
	return sLine;
end

-- Returns whether another creature starts at a line, with its name or with its stats
local function isNextCreature(sLine, sNextLine, bAfterEntry)
	return startsStats(sLine) or (bAfterEntry and not sLine:find(":", 1, true) and startsStats(sNextLine));
end

-- Returns whether a line is a number alone between paragraphs or sentences
local function isPageNumber(sLine, sNextLine, bNewParagraph, bAfterSentence)
	return sLine:match("^%d+$") ~= nil and (bNewParagraph or (bAfterSentence and not sNextLine:match("^%l")));
end

-- Returns the name, the description paragraphs, the stat lines and the sections after them
local function splitSections(sText)
	local sName;
	local tDescription, tStatLines, tSections, tOtherStats = {}, {}, {}, {};
	local bNewParagraph, bAfterSentence, bAfterEntry = true, false, true;
	local bStrength, bStatsEnded = false, false;
	-- The search for a line without a line break at its end would take far longer
	local tLines = StringManager.splitByPattern(joinRemarks(joinLabels(cleanText(sText))) .. "\n", "\n", true, true);
	for nLine,sLine in ipairs(tLines) do
		local sNextLine = getNextLine(tLines, nLine);
		-- Only the first creature is imported
		if bStrength and isNextCreature(sLine, sNextLine, bAfterEntry) then
			for k = nLine, #tLines do
				if tLines[k] ~= "" then
					table.insert(tSections, { sKind = "unknown", sText = tLines[k] });
				end
			end
			break;
		end
		if not bStatsEnded then
			sLine = readStatLine(tLines, nLine, #tStatLines > 0, tOtherStats);
		end
		if sLine == "" or (sName and isPageNumber(sLine, sNextLine, bNewParagraph, bAfterSentence)) then
			bNewParagraph = bNewParagraph or sLine == "";
		elseif isStatLine(sLine) and not bStatsEnded then
			table.insert(tStatLines, sLine);
			bStrength = bStrength or startsStats(sLine);
			bNewParagraph, bAfterSentence, bAfterEntry = false, false, true;
		elseif #tStatLines == 0 then
			if not sName then
				sName = sLine;
			elseif bNewParagraph then
				table.insert(tDescription, sLine);
				bNewParagraph = false;
			else
				tDescription[#tDescription] = joinLines(tDescription[#tDescription], sLine);
			end
			bAfterSentence = endsSentence(sLine);
		else
			local tSection = tSections[#tSections];
			local tHeading = getHeading(sLine, bNewParagraph, bAfterEntry, tSection);
			if tHeading then
				table.insert(tSections, tHeading);
				bStatsEnded = true;
			elseif not tSection and #sLine <= MAX_WRAPPED_STAT_LENGTH and isWrappedStat(tStatLines, sLine) then
				table.insert(tStatLines, sLine);
			elseif not tSection or (bNewParagraph and bAfterEntry and (bAfterSentence or sLine:match("^%u"))) then
				local bNotes = tSection and tSection.sKind == "notes";
				table.insert(tSections, { sKind = bNotes and "notes" or "unknown", sText = sLine });
			else
				tSection.sText = joinLines(tSection.sText, sLine);
			end
			bNewParagraph = false;
			bAfterSentence = endsSentence(sLine);
			bAfterEntry = #tSections == 0 or endsSection(tSections[#tSections], sLine);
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
		local tFound = findStats(sLine);
		local sBefore = trimPunctuation(sLine:sub(1, tFound[1] and (tFound[1].nStart - 1) or nil));
		if sBefore ~= "" then
			table.insert(tWrapped, { sLine = sBefore, nAfter = #tValues });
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
	-- "Special (see p. 14)" is not a DR of 14
	if not sValue:find("%d") or (sKey == "dr" and not sValue:match("^%+?%d")) then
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
		if getStatKeys(tValue.sLabel) then
			local tLabels = StringManager.split(tValue.sLabel, "/", true);
			-- The slash of "N/A" does not separate two values
			local tParts = splitOutside(sValue:gsub("%f[%a][Nn]/[Aa]%f[%A]", "-"), "/");
			for k,sLabel in ipairs(tLabels) do
				parseStat(tBlock, sLabel:lower(), sLabel, (#tLabels > 1 and #tParts == #tLabels) and tParts[k] or sValue);
			end
		else
			addNote(tBlock, sValue, tValue.sLabel);
		end
	end
end

-- The Basic Set leaves out HP equal to ST and FP equal to HT (B456)
local function fillOmittedStats(tBlock)
	for sKey,sSource in pairs({ hp = "st", fp = "ht" }) do
		if not tBlock.tNamed[sKey] then
			tBlock.tStats[sKey] = tBlock.tStats[sSource];
		end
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
	-- An armor divisor and the fragments of an explosion can stand in either order
	for _ = 1, 2 do
		local sDivisor, sAfterDivisor = sRest:match("^(%b())%s*(.*)$");
		local sFragments, sAfterFragments = sRest:match("^(%[%d+d[^%]]*%])%s*(.*)$");
		if sDivisor and DamageManager.getArmorDivisor(sDivisor) then
			sDamage, sRest = sDamage .. sDivisor, sAfterDivisor;
		elseif sFragments then
			sDamage, sRest = sDamage .. " " .. sFragments, sAfterFragments;
		end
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
		-- "Any polearm with reach 2+" does not give the reach
		if bReach and not sRest:match("^[%w%+]") then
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
	local sMasked = maskGroups(s);
	sMasked = sMasked:match("^(.-)follow%-?up") or sMasked;
	for _,sPattern in ipairs({ "()%f[%d]%d+d", "()%f[%w]%d+ points?%s" }) do
		for nStart in sMasked:gmatch(sPattern) do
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

-- Takes the values of a ranged attack out of the text
local function takeRanged(s)
	local tRanged;
	for _,tField in ipairs(_tRangedFields) do
		local sValue;
		sValue, s = takeMatch(s, tField.sPattern);
		if sValue then
			sValue = trimPunctuation(sValue);
			tRanged = tRanged or {};
			tRanged[tField.sField] = (tField.sType == "number") and tonumber(sValue) or sValue;
		end
	end
	return tRanged, s;
end

local function parseMode(s, sName)
	local tMode = { sName = sName };
	tMode.sDamage, s, tMode.sDamageType = findDamage(s);
	tMode.tRanged, s = takeRanged(s);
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

-- Splits "2d cutting or 1d impaling" into a text for each damage. An "or" after a follow-up belongs to the follow-up.
local function splitDamage(s)
	local function startsDamage(sBefore, sAfter)
		local _,_,sType = takeDamage(sAfter);
		return sType ~= nil and not maskGroups(sBefore):find("follow%-?up");
	end
	local tChoices = splitOutside(s, ",?%s+or%s+%f[%d]", startsDamage);
	local tTexts = {};
	for _,sChoice in ipairs(tChoices) do
		-- Commas separate the damages only where an "or" does too
		for _,sDamage in ipairs((#tChoices > 1) and splitOutside(sChoice, ",%s+%f[%d]", startsDamage) or tChoices) do
			for _,sText in ipairs(splitDamageTypes(sDamage)) do
				table.insert(tTexts, sText);
			end
		end
	end
	return tTexts;
end

local function parseModes(s, sName)
	local sLead, tTexts = "", { s };
	local nDamage = s:match("^()%d+d") or maskGroups(s):match("^.-[%.!%?]%s+()%d+d");
	local tChoices = nDamage and splitDamage(s:sub(nDamage)) or {};
	if #tChoices > 1 then
		-- "Up to two attacks! 2d cutting or 1d impaling." gives the sentence once for both
		sLead, tTexts = s:sub(1, nDamage - 1), tChoices;
	end
	local tModes = {};
	for _,sText in ipairs(tTexts) do
		local tMode = parseMode(sText, sName);
		tMode.sNotes = StringManager.trim(closeGap(sLead, tMode.sNotes));
		table.insert(tModes, tMode);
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
	local sShared = s:gsub("([^,;:%.%(%)]+)(%b())", function(sName, sDetails)
		sDetails = StringManager.trim(sDetails:sub(2, -2));
		local _,_,sType = takeDamage(sDetails);
		-- "2d cutting (3d cutting on a slam)" is one attack
		if not sType or sName:find("%f[%w]%d+d") then
			return nil;
		end
		sName = StringManager.trim(sName):gsub("^or%s+", ""):gsub("^and%s+", "");
		for _,tMode in ipairs(parseModes(sDetails, StringManager.capitalize(sName))) do
			table.insert(tModes, tMode);
		end
		return "";
	end);
	local sReach = takeReach(sShared);
	local tRanged = not sReach and takeRanged(sShared) or nil;
	for _,tMode in ipairs(tModes) do
		if not tMode.sReach and not tMode.tRanged then
			tMode.sReach, tMode.tRanged = sReach, tRanged;
		end
	end
	return tModes;
end

-- Writes the damage and the ranged values as the sheet does, as in "6dx5", "RoF 3x9" and "Range 100/1,000" for "1/2D 100, Max 1,000"
local function normalizeAttack(s)
	s = normalizeSymbols(s);
	s = s:gsub("(%d+d)%s*([%+%-])%s*(%d+)%f[^%w]", "%1%2%3"):gsub("(%d+d[%+%-%d]*)%s*x%s*(%d)", "%1x%2");
	s = s:gsub("(%f[%a][Rr]o[Ff]%s+%d+)%s*x%s*(%d)", "%1x%2"):gsub("(%f[%a][Rr]ange%s+%d[%d,]*)%s*/%s*(%d)", "%1/%2");
	if s:find("%f[%a][Rr]anged%f[%A]") or s:find("%f[%a]Acc%s+%d") or s:find("1/2D%s+%d") then
		s = s:gsub("(1/2D%s+%d[%d,]*)%s+ya?r?ds?%f[%A]", "%1"):gsub("(%f[%a]Max%s+%d[%d,]*)%s+ya?r?ds?%f[%A]", "%1");
		s = s:gsub("1/2D%s+(%d[%d,]-)[,;]?%s+Max%s+(%d)", "Range %1/%2");
		if not s:find("%f[%a][Rr]ange%s+%d") then
			s = s:gsub("%f[%a]Max%s+(%d)", "Range %1", 1);
		end
	end
	return s;
end

local function parseAttack(tBlock, tSection)
	local s = normalizeAttack(tSection.sText);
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

local function isBlank(s)
	return _tBlankValues[trimSentence(normalizeSymbols(s)):lower()] ~= nil;
end

-- Separates the abilities from a sentence after them, as in "Brawling-14; Tactics-10. A pack leader has Tactics-14."
local function splitAbilities(sText)
	local nEnd, nRest = maskGroups(sText):match("^.-[%-–]%s*%d+[^;,%.]*%.()%s+()%u");
	if not nEnd then
		return sText, nil;
	end
	return sText:sub(1, nEnd - 1), sText:sub(nRest);
end

-- Returns the name and level of a skill or spell and the remark after them, or nil if the text is anything else
local function readAbility(sText)
	local s = normalizeSymbols(sText):gsub("^and%s+", ""):gsub("^or%s+", ""):gsub(",?%s+and$", ""):gsub(",?%s+or$", "");
	local sName, sLevel = s:match("^(%u.-)%s*%-%s*(%d+)$");
	local sRemark;
	if not sName then
		-- "Stealth-12 (14 if motionless)", "Stealth-12 [4]" and footnote marks
		sName, sLevel, sRemark = s:match("^(%u.-)%s*%-%s*(%d+)%s*([%(%[%*\226].*)$");
	end
	-- "Stealth (A) DX+2 [8]-12" says how the level was bought
	local sShortName, sBought = (sName or ""):match("^(.-)%s+(%([EAVH]+%)%s.*)$");
	if sShortName then
		return sShortName, sLevel, sRemark and (sBought .. " " .. sRemark) or sBought;
	end
	return sName, sLevel, sRemark;
end

-- Returns the options of a choice such as "one of Axe/Mace-13, Shortsword-14, or Flail-13", or nil for anything else
local function getChoice(sEntry)
	local sLead, sOptions = sEntry:match("^(%a[%l%s]*)%f[%u](.*)$");
	sLead = " " .. (sLead or ""):lower();
	if sLead:find("%sone of%s+$") or sLead:find("%stwo of%s+$") or sLead:find("%seither%s+$") then
		return sOptions;
	end
	return maskGroups(sEntry):find("[%d_],? or %u") and sEntry or nil;
end

-- Splits at commas, but keeps the options of a choice together
local function splitCommas(s)
	return splitOutside(s, ",", function(sBefore, sAfter)
		return not getChoice(StringManager.trim(sBefore)) or sBefore:find("%sor%s+%u") ~= nil or not sAfter:find("%f[%a]or%s+%u");
	end);
end

-- Splits an entry such as "Brawling-14, Stealth-12 and Tracking-11" between semicolons, if every part has a level
local function splitSharedEntry(sEntry)
	local tAbilities = {};
	for _,sPart in ipairs(splitOutside(sEntry, ",")) do
		-- The abilities can also stand on separate lines
		for _,sAbility in ipairs(splitOutside(sPart, "%s+%f[%u]", readAbility)) do
			if not readAbility(sAbility) then
				return { sEntry };
			end
			table.insert(tAbilities, sAbility);
		end
	end
	return tAbilities;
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

-- Adds the skills or spells of an entry, and returns the parts of it that are anything else
local function parseEntry(tBlock, sEntry, sSection)
	local bChoice = false;
	for _,sPart in ipairs(splitOutside(getChoice(sEntry) or "", ",?%s+or%s+%f[%u]")) do
		for _,sOption in ipairs(splitOutside(sPart, ",")) do
			bChoice = parseAbility(tBlock, sOption) or bChoice;
		end
	end
	if bChoice then
		addNote(tBlock, sEntry, sSection);
		return {};
	end
	local tUnread = {};
	for _,sPart in ipairs(splitSharedEntry(sEntry)) do
		if not parseAbility(tBlock, sPart) then
			table.insert(tUnread, sPart);
		end
	end
	return tUnread;
end

local function parseAbilities(tBlock, tSection)
	if isBlank(tSection.sText) then
		return;
	end
	local sAbilities, sRest = splitAbilities(tSection.sText);
	local sList = trimSentence(sAbilities);
	local bCommas = not maskGroups(sList):find(";", 1, true);
	local tEntries = bCommas and splitCommas(sList) or splitOutside(sList, ";");
	local tUnread = {};
	for _,sEntry in ipairs(tEntries) do
		for _,sPart in ipairs(parseEntry(tBlock, sEntry, tSection.sName)) do
			table.insert(tUnread, sPart);
		end
	end
	-- Commas in plain text are not a list
	if bCommas and #tUnread == #tEntries then
		tUnread = { sAbilities };
	end
	for _,sPart in ipairs(tUnread) do
		addUnplaced(tBlock, sPart, tSection.sName);
	end
	if sRest then
		addNote(tBlock, sRest, tSection.sName);
	end
end

local function parseClass(tBlock, tSection)
	if isBlank(tSection.sText) then
		return;
	elseif tBlock.sType ~= "" then
		addNote(tBlock, tSection.sText, tSection.sName);
		return;
	end
	local sClass = trimSentence(tSection.sText);
	local sType = StringManager.trim(sClass:match("^[^%(%[]*"));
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
	for _,sItem in ipairs(splitOutside(trimSentence((splitAbilities(tSection.sText))), ";")) do
		for _,sEntry in ipairs(splitCommas(sItem)) do
			sEntry = sEntry:gsub("^plus%s+", "");
			-- "Status -1" is a trait
			if not normalizeSymbols(sEntry):find("%s%-%d$") then
				parseEntry(tBlock, sEntry, tSection.sName);
			end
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
-- DR
--

-- The hit locations that each word stands for
local _tLocationWords = {
	skull = { "skull" }, face = { "face" }, head = { "skull", "face" }, eye = { "eye" }, eyes = { "eye" }, neck = { "neck" }, groin = { "groin" }, vitals = { "vitals" },
	arm = { "arm" }, arms = { "arm" }, leg = { "leg" }, legs = { "leg" }, limbs = { "arm", "leg" },
	hand = { "hand" }, hands = { "hand" }, foot = { "foot" }, feet = { "foot" }, ["and"] = {}, ["or"] = {},
};
local _tTorsoWords = { torso = true, body = true, chest = true };
-- Remarks on DR that do not limit where or when it counts. Flexible DR lets blunt trauma through (B47)
local _tDRRemarks = {
	["can't wear armor"] = true, ablative = true, ["semi-ablative"] = true, ["force field"] = true, hardened = true,
	absorption = true, reflection = true, ["except eyes"] = true, ["except the eyes"] = true, flexible = true, ["tough skin"] = true,
};
local _tFlexibleRemarks = { flexible = true, ["tough skin"] = true };
-- "All" leaves out the eyes, because armor does
local WHOLE_BODY = "All, Eyes";

-- Returns "skull" for "vs. attacks on skull only" and "Partial, Skull"
local function getDRCondition(s)
	s = StringManager.trim(s):lower();
	for _,sPattern in ipairs({ "^and%s+", "^limited,%s*", "^partial,%s*", "^only%s+", "^vs%.?%s+", "^against%s+", "^attacks%s+", "^on%s+", "^the%s+", "%s+only$", "%s+damage$", "%s+attacks$" }) do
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

-- Returns the damage types or locations that a condition names, one by one
local function getDRTargets(sCondition)
	local tTargets = {};
	for sWord in (getDRTypes(sCondition) or sCondition):gmatch("[^%s,/]+") do
		for _,sTarget in ipairs(_tLocationWords[sWord] or { sWord }) do
			table.insert(tTargets, sTarget);
		end
	end
	return tTargets;
end

-- Reads "DR 4", "DR 3* (Skull only) [6]" and "DR 8 vs. cutting only", or returns nil if the text is anything else. General DR has no condition.
local function readDR(sText)
	local s = normalizeSymbols(sText):gsub("^Damage Resistance%s+", "DR "):gsub("\226\128[\160\161]", ""):gsub("%s*%[[^%]]*%]$", "");
	local sDR, sFlexible, sRemarks = s:match("^DR%s+(%d+)(%*?)%s*(.*)$");
	if not sDR then
		return nil;
	end
	local tDR = { sName = sText, nDR = tonumber(sDR), bFlexible = sFlexible ~= "" };
	local tConditions = {};
	sRemarks = (sRemarks:match("^%((.*)%)$") or sRemarks):lower():gsub("’", "'"):gsub("armour", "armor"):gsub("[,;]?%s*[%+%-]?%d+%%", "");
	for _,sPart in ipairs(StringManager.split(sRemarks, ",;", true)) do
		local sRemark = sPart:gsub("%s+%d+$", "");
		tDR.bFlexible = tDR.bFlexible or _tFlexibleRemarks[sRemark] or false;
		if not _tDRRemarks[sRemark] then
			table.insert(tConditions, sPart);
		end
	end
	tDR.sCondition = getDRCondition(table.concat(tConditions, ", "));
	return tDR;
end

local function getDRTraits(sTraits)
	local tTraits = {};
	-- "DR 8 vs. Cutting" is not the end of a sentence
	for _,sSentence in ipairs(splitOutside(sTraits, "%.%s+%f[%u]", function(sBefore) return not sBefore:find("%f[%a]vs$"); end)) do
		for _,sItem in ipairs(splitOutside(sSentence, ";")) do
			-- "DR 5 vs. crushing, cutting, and impaling only" is one trait
			for _,sTrait in ipairs(splitOutside(sItem, ",", function(sBefore, sAfter)
				return not sBefore:find("%f[%a]DR %d+%*?%s+%a") or sAfter:match("^%s*%u") or sAfter:match("^%s*and%s+%u");
			end)) do
				table.insert(tTraits, readDR((sTrait:gsub("^and%s+", ""))));
			end
		end
	end
	return tTraits;
end

-- The Basic Set can list DR with the traits only (B456)
local function setGeneralDR(tBlock, tTraits)
	local nTotal, bFlexible = nil, true;
	for _,tTrait in ipairs(tTraits) do
		if tTrait.sCondition == "" then
			nTotal = (nTotal or 0) + tTrait.nDR;
			bFlexible = bFlexible and tTrait.bFlexible;
		end
	end
	if not tBlock.tNamed.dr then
		tBlock.tStats.dr = nTotal and tostring(nTotal);
	end

	-- The remark can stand with the DR stat or with the trait that repeats it
	local sDR = tBlock.tStats.dr or "";
	local tStat = readDR("DR " .. sDR);
	if tStat and (tStat.bFlexible or (bFlexible and nTotal == tStat.nDR)) then
		tBlock.tStats.dr = sDR:gsub("^(%d+)%*?", "%1*");
	end
end

local function addDefense(tBlock, sName, sDR, sTypes, sLocations)
	table.insert(tBlock.tDefenses, { sName = sName, sDR = sDR, sTypes = sTypes, sLocations = sLocations });
end

-- Adds DR to the general DR. An entry without locations is listed but not counted.
local function addExtraDR(tBlock, tDR)
	local sDR = tDR.nDR .. (tDR.bFlexible and "*" or "");
	local sTypes = getDRTypes(tDR.sCondition);
	if sTypes then
		addDefense(tBlock, tDR.sName, "0/" .. sDR, "*/" .. sTypes, WHOLE_BODY);
	elseif isLocationText(tDR.sCondition, StringManagerGURPS4e.toNumber(tBlock.tStats.dr, 0) == 0) then
		addDefense(tBlock, tDR.sName, sDR, "", StringManager.capitalize(tDR.sCondition));
	else
		addDefense(tBlock, tDR.sName, sDR, "", "");
		tBlock.bUncountedDR = true;
	end
end

-- Returns the conditions with a DR of their own in "6 (4 vs. crushing and cutting, 9 on skull)", which give the total DR
local function getDRExceptions(sExceptions)
	local tExceptions = {};
	for _,sPart in ipairs(splitOutside(sExceptions:gsub("%s+and%s+%f[%d]", ", "):gsub("%s+or%s+%f[%d]", ", "), "[,;]")) do
		local sDR, sFlexible, sCondition = sPart:match("^(%d+)(%*?)%s+(.*)$");
		sCondition = getDRCondition(sCondition or sPart);
		local tLast = tExceptions[#tExceptions];
		if sDR then
			table.insert(tExceptions, { nDR = tonumber(sDR), bFlexible = sFlexible ~= "", sCondition = sCondition });
		elseif tLast and (getDRTypes(sCondition) or isLocationText(sCondition)) then
			tLast.sCondition = tLast.sCondition .. ", " .. sCondition;
		end
	end
	return tExceptions;
end

-- Lists the exceptions of the DR stat and returns them
local function parseDRExceptions(tBlock)
	local sStat = tBlock.tStats.dr or "";
	local sGeneral, sFlexible, sExceptions = sStat:match("^(%d+)(%*?)%s*%((.*)%)$");
	local tExceptions = sGeneral and getDRExceptions(sExceptions) or {};
	local sName = "DR " .. sStat;
	local sValues, sTypes = sGeneral, "*";
	for _,tException in ipairs(tExceptions) do
		local sExceptionTypes = getDRTypes(tException.sCondition);
		local nExtra = tException.nDR - tonumber(sGeneral);
		if sExceptionTypes then
			sValues, sTypes = sValues .. "/" .. tException.nDR, sTypes .. "/" .. sExceptionTypes;
		elseif nExtra > 0 then
			addExtraDR(tBlock, { sName = sName, nDR = nExtra, bFlexible = tException.bFlexible, sCondition = tException.sCondition });
		elseif nExtra < 0 and isLocationText(tException.sCondition, true) then
			-- Entries under Defenses can only add DR
			addUnplaced(tBlock, sStat, "DR");
		end
	end
	if sValues ~= sGeneral then
		addDefense(tBlock, sName, sValues .. sFlexible, sTypes, WHOLE_BODY);
	end
	return tExceptions;
end

local function parseDR(tBlock)
	local tTraits = getDRTraits(tBlock.sTraits);
	-- A DR stat such as "2 (Skull only)" is not general DR, so it is read like the trait "DR 2 (Skull only)"
	local sStat = tBlock.tStats.dr or "";
	local tStat = readDR("DR " .. sStat);
	local sCondition = tStat and tStat.sCondition or "";
	local bLimited = isLocationText(sCondition, true) or getDRTypes(sCondition) or sStat:lower():find("%f[%a]only%)?$");
	-- "6 (4 vs. crushing)" gives another total
	if not bLimited or sCondition:match("^%d") then
		tStat = nil;
	end
	if tStat then
		tBlock.tStats.dr, tBlock.tNamed.dr = nil, nil;
	end
	setGeneralDR(tBlock, tTraits);

	local tExceptions = { tStat };
	if tStat then
		addExtraDR(tBlock, tStat);
	else
		tExceptions = parseDRExceptions(tBlock);
	end
	-- A trait can repeat what the DR stat gives, as in "2 (4 on skull)" and "DR 2 (Skull only)"
	local tGiven = {};
	for _,tException in ipairs(tExceptions) do
		for _,sTarget in ipairs(getDRTargets(tException.sCondition)) do
			tGiven[sTarget] = true;
		end
	end
	local nGeneral = StringManagerGURPS4e.toNumber(tBlock.tStats.dr, 0);
	for _,tTrait in ipairs(tTraits) do
		local bGiven = (tTrait.sCondition ~= "") or (tTrait.nDR <= nGeneral);
		for _,sTarget in ipairs(getDRTargets(tTrait.sCondition)) do
			bGiven = bGiven and tGiven[sTarget];
		end
		if not bGiven then
			addExtraDR(tBlock, tTrait);
		end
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
		fillOmittedStats(tBlock);
		parseDR(tBlock);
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
