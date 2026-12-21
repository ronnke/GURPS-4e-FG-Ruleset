-- Guarded presentation must never hide a failed assertion in a test double.
local notices = {}
Debug = {console=function(text) table.insert(notices,text) end}

function checkDisplayErrors()
	assert(#notices==0,"Unexpected diagnostic: "..tostring(notices[1]))
end

function withDisplayFailure(manager, field, expected, fn)
	checkDisplayErrors()
	local original=manager[field]
	local calls=0
	manager[field]=function()
		calls=calls+1
		error("secret actor and roll details")
	end
	fn()
	manager[field]=original
	assert(calls==#expected and #notices==#expected,field.." failed an unexpected number of times")
	for i,context in ipairs(expected) do
		assert(notices[i]=="GURPS display failed ("..context..")",tostring(notices[i]))
	end
	notices={}
end
