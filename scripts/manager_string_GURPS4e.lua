-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-----------------------
--  CONVERSION FUNCTIONS
-----------------------

-- NOTE: Ignores negative dice references

function containsAny(a, s)
  for _, word in ipairs(a) do
    -- Inline escape of Lua pattern magic characters
    local escaped = word:gsub("([^%w])", "%%%1")
    local pattern = "%f[%w%p]" .. escaped .. "%f[^%w%p]"
    if string.find(s, pattern) then
      return true
    end
  end
  return false
end

function splitDamageTypes(damageString)
    local types = {}
    for t in string.gmatch(damageString, "%S+") do
        table.insert(types, t)
    end
    return types
end

function convertRelativeLevel(s)
  -- SETUP
  local sOperator = "+";
  local nNum = 0
  
  -- PARSING
  if s then
    sOperator, nNum = s:match("%a+([+-])%s*([%dF]*)%s*$");
    
    if sOperator and nNum then
      nNum = (tonumber(nNum) or 0);
    else
      return "+", 0
    end
  end
  
  -- RESULTS
  return sOperator, nNum;
end
