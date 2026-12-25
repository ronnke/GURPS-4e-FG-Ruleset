-- Guarded presentation must never hide a failed assertion in a test double.
local notices = {}
Debug = {console=function(text) table.insert(notices,text) end}

function checkDisplayErrors()
	assert(#notices==0,"Unexpected diagnostic: "..tostring(notices[1]))
end

-- run.py runs each case in its own Lua runtime.
cases = {}
function case(name, run)
	table.insert(cases,{name=name,run=run})
end

-- CoreRPG marks the drag secret after modifiers when GM dice are hidden.
-- Round trip the real metadata so a lost or mistyped marker fails the tests.
function hiddenThrow(source,target,roll,total)
	assert(Session.IsHost and OptionsManager.isOption("REVL","off"))
	local throw=ActionsManager.buildThrow(source,target,roll)
	local slot=throw.slots[1]
	local drag={
		setSlot=function() end,
		getDescription=function() return throw.description end,
		setSecret=function(v) throw.secret=v end, getSecret=function() return throw.secret end,
		getMetaDataList=function() return slot.metadata end, getSlotType=function() return throw.type end,
		getStringData=function() return roll.sDesc or "" end, getNumberData=function() return slot.number end,
		getDiceData=function() return {total=total} end,
	}
	DiceManager.onDiceLaunched(drag)
	local landed=ActionsManager.decodeRollFromDrag(drag,1,true)
	local msg=ActionsManagerGURPS4e.createActionMessage(source,landed)
	local hidden=not roll.bGurpsPlayerDice
	assert(landed.bSecret==hidden and (msg.secret or false)==hidden)
	return landed,msg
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
