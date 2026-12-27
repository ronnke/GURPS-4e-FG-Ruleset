--
-- Please see the license.txt file included with this distribution for
-- attribution and copyright information.
--

-- Text copied from a book has printed minus signs, hyphens and dashes
function normalizeMinus(s)
	return (s:gsub("\226\128[\144-\148]", "-"):gsub("\226\136\146", "-"));
end

function toNumber(v, nDefault)
	return tonumber(StringManagerGURPS4e.normalizeMinus(tostring(v or "")):match("%-?%d+%.?%d*") or "") or nDefault;
end

function containsAny(tWords, s)
	s = s:gsub('"[^"]*"', " ");
	for _,sWord in ipairs(tWords) do
		local sEscaped = sWord:gsub("([^%w])", "%%%1");
		if s:find("%f[%w%p]" .. sEscaped .. "%f[^%w%p]") then
			return true;
		end
	end
	return false;
end

function getDamageKeywords(sDamageTypes)
	local tTypes = {};
	for sType in sDamageTypes:gsub('"[^"]*"', " "):gmatch("%S+") do
		table.insert(tTypes, sType);
	end
	return tTypes;
end

function splitDamageTypes(sDamageTypes, tNames)
	local tTypes = StringManagerGURPS4e.getDamageKeywords(sDamageTypes);
	for sOwnType in sDamageTypes:gmatch('"([^"]+)"') do
		table.insert(tNames or tTypes, sOwnType);
	end
	return tTypes;
end

function convertRelativeLevel(s)
	if not s then
		return "+", 0;
	end

	local sOperator, sNumber = s:match("%a+([+-])%s*([%dF]*)%s*$");
	if not sOperator then
		return "+", 0;
	end
	return sOperator, tonumber(sNumber) or 0;
end
