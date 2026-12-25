--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function toNumber(v, nDefault)
	return tonumber(tostring(v or ""):match("%-?%d+%.?%d*") or "") or nDefault;
end

function containsAny(tWords, s)
	for _,sWord in ipairs(tWords) do
		local sEscaped = sWord:gsub("([^%w])", "%%%1");
		if s:find("%f[%w%p]" .. sEscaped .. "%f[^%w%p]") then
			return true;
		end
	end
	return false;
end

function splitDamageTypes(sDamageTypes)
	local tTypes = {};
	for sType in sDamageTypes:gsub('"[^"]*"', " "):gmatch("%S+") do
		table.insert(tTypes, sType);
	end
	for sOwnType in sDamageTypes:gmatch('"([^"]+)"') do
		table.insert(tTypes, sOwnType);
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
