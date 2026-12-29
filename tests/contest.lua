local result = ActionsManagerGURPS4e.getRollResult
local function contest(mode, skill, total, resistance, opposing, outcome, victory, cap)
	local context = {tOpening=result(total, skill)}
	ActionsManagerGURPS4e.applyOpeningCap(context, cap)
	ContestManager.resolve(context, mode, opposing and result(opposing, resistance))
	assert(context.sOutcome == outcome and context.nMOV == victory)
	assert(context.tMargins.nMOV == victory and context.tMargins.nMOS == context.tOpening.nMOS
			and context.tMargins.nMOF == context.tOpening.nMOF)
	return context
end

contest("", 15, 11, 13, 11, "success", 2)
contest("", 15, 11, 13, 15, "success", 6)
contest("", 10, 12, 10, 15, "success", 3)
contest("", 10, 15, 10, 12, "failure", 0)
contest("", 10, 15, 13, 11, "failure", 0)
contest("", 12, 10, 14, 12, "tie", 0)
contest("", 12, 14, 14, 16, "tie", 0)
contest("", 10, 4, 20, 10, "failure", 0)
contest("", 20, 17, 12, 12, "failure", 0)
contest("", 12, 12, 20, 18, "success", 0)
assert(not contest("", 2, 4, 10, 13, "failure", 0).nDifference and not contest("", 2, 3, 10, 11, "failure", 0).nDifference)
contest("", 3, 5, 10, 13, "success", 1)
print("PASS an opening roll at an effective skill below 3 never wins a Quick Contest (B345)")
print("PASS Quick Contests compare both successes and both failures, ordinary ties and automatic outcomes")

contest("resist", 10, 12, 10, nil, "failure", 0)
contest("resist", 12, 10, 14, 12, "failure", 0)
contest("resist", 20, 10, 15, 9, "success", 4)
local capped = contest("resist", 20, 10, 15, 9, "failure", 0, 16)
assert(capped.nUncapped == 20 and capped.tOpening.nTarget == 16 and capped.tMargins.nMOS == 6)
local high = contest("resist", 20, 10, 18, 12, "failure", 0, 16)
assert(high.tOpening.nTarget == 16 and high.tOpposing.nTarget == 18 and high.tMargins.nMOS == 6)
local low = contest("resist", 13, 11, 15, 16, "success", 3, 14)
assert(low.tOpening.nTarget == 13 and not low.nUncapped)
assert(not contest("resist", 18, 11, 20, 15, "success", 2, 18).nUncapped)
assert(contest("resist", 20, 13, 18, nil, "failure", 0, 12).tMargins.nMOF == 1)
assert(contest("", 20, 13, 14, 18, "success", 3, 12).tMargins.nMOF == 1)
print("PASS a fixed cap can reduce only the originating score, even against stronger opponents")

-- One roll for all targets: one total compared with each target's own score
do
	local shared, resolve = SharedRollManager, ContestManager.resolve
	local function open(total, score, rows, mode)
		local context, list = {tOpening = result(total, score), sUse = "use"}, {}
		for i,row in ipairs(rows) do
			local own = shared.getTargetContext(context, row[1], row.cap)
			if row.resist then
				if mode == "regular" then ContestManager.prepareRegular(own, row.resist) end
				resolve(own, mode or "", result(row.roll, mode == "regular" and own.nDefense or row.resist))
			end
			list[i] = own
		end
		assert(context.tOpening.nTarget == score and not context.sOutcome and not context.tMargins, "a target changed the roll that they share")
		return list
	end
	local function same(list, best, ...)
		for i,want in ipairs({...}) do
			local margins = list[i].tMargins or list[i].tOpening
			local got = string.format("%s %d/%d/%s", list[i].sOutcome, margins.nMOS, margins.nMOF, margins.nMOV or "-")
			assert(got == want, string.format("target %d: %s, not %s", i, got, want))
		end
		assert(shared.getBest(list) == list[best], "wrong best target")
	end

	-- Hypnotism 14 against targets at -3, -5 and -8
	local ranges = {{-3}, {-5}, {-8}}
	same(open(8, 14, ranges), 1, "success 3/0/-", "success 1/0/-", "failure 0/2/-")
	same(open(16, 14, ranges), 1, "failure 0/5/-", "failure 0/7/-", "failure 0/10/-")
	same(open(8, 14, {{-8}, {-5}, {-5}, {-3, cap = 9}}), 2, "failure 0/2/-", "success 1/0/-", "success 1/0/-", "success 1/0/-")
	local capped = open(10, 20, {{-3, cap = 16}, {-5, cap = 16}, {0, cap = 18}})
	same(capped, 3, "success 6/0/-", "success 5/0/-", "success 8/0/-")
	assert(capped[1].nUncapped == 17 and not capped[2].nUncapped and capped[3].nUncapped == 20)
	-- B348: 3 and 4 are critical successes, but nobody may try a score below 3
	same(open(4, 14, {{-14}, {-12}, {-11}, {-3}}), 4, "failure 0/4/-", "failure 0/2/-", "success 0/0/-", "success 7/0/-")

	-- Quick Contest: the highest margin of victory wins, not the best opening margin
	same(open(8, 14, {{0, resist = 12, roll = 11}, {-3, resist = 12, roll = 16}, {-3, resist = 12, roll = 9}}), 2, "success 6/0/5", "success 3/0/7", "tie 3/0/0")
	same(open(8, 14, {{0, resist = 14, roll = 3}, {-3, resist = 12, roll = 9}, {0, resist = 14, roll = 8}}), 3, "failure 6/0/0", "tie 3/0/0", "tie 6/0/0")
	same(open(16, 14, {{-8, resist = 12, roll = 3}, {-3, resist = 12, roll = 3}, {-5, resist = 12, roll = 3}}), 2, "failure 0/10/0", "failure 0/5/0", "failure 0/7/0")
	-- Resistance: the resister wins ties
	same(open(8, 14, {{0, resist = 14, roll = 8}, {-3, resist = 12, roll = 10}}, "resist"), 2, "failure 6/0/0", "success 3/0/1")
	-- Regular Contest: the adjusted score sets the margin, and no margin of victory exists
	same(open(10, 25, {{0, resist = 24, roll = 9}, {-3, resist = 13, roll = 14}, {0, resist = 15, roll = 16}}, "regular"), 2, "tie 0/0/-", "success 12/0/-", "success 10/0/-")
	assert(shared.getBest({}) == nil)
	print("PASS one roll gives every target its own score, cap, outcome and margins, and picks the best target")

	local function read(mods, count, range)
		local list = shared.readModifiers(mods, count, range)
		return list and table.concat(list, ",")
	end
	assert(read("-3|-5|0", 3, true) == "-3,-5,0" and read(nil, 3, false) == "" and read("", 2, false) == "")
	for _,mods in ipairs({"-3|-5", "-3|-5|0|0", "-3|-5|1", "-3|-5|-0.5", "-3|-5|-inf", "-3|-5|nan", "-3|-5|-1e2", "-3|-5|", "-3|x|-5", ""}) do
		assert(read(mods, 3, true) == nil, "accepted " .. mods)
	end
	assert(read(nil, 3, true) == nil and read("0|0|0", 3, false) == nil, "accepted modifiers without a range")
	local function distinct(excluded, ...) return table.concat(shared.getDistinctPaths({...}, excluded), ",") end
	assert(distinct(nil, "b", "a", "", "b", "c") == "b,a,c" and distinct("a", "b", "a") == "b" and distinct(nil) == "")
	print("PASS only one whole range modifier of 0 or less for each target is accepted")
end

local function regular(a, b, x, y, cap)
	local context = {tOpening=result(x, a)}
	ActionsManagerGURPS4e.applyOpeningCap(context, cap)
	ContestManager.prepareRegular(context, b)
	ContestManager.resolve(context, "regular", result(y, context.nDefense, true))
	assert(context.nMOV == nil and context.nDifference == nil)
	assert(context.tMargins.nMOV == nil and context.tMargins.nMOS == context.tActing.nMOS
		and context.tMargins.nMOF == context.tActing.nMOF)
	return context
end
for _,case in ipairs({{5,3,12,10}, {6,6,10,10}, {6,7,6,7}, {13,14,13,14}, {14,14,10,10},
		{19,16,13,10}, {21,20,11,10}, {21,22,10,10}, {500,600,10,12}, {37,23,16,10}}) do
	local a,b,x,y = unpack(case)
	local left,right = ContestManager.getRegularScores(a,b)
	assert(left == x and right == y)
	left,right = ContestManager.getRegularScores(b,a)
	assert(left == y and right == x)
end
assert(regular(20,15,12,9).sOutcome == "tie")
assert(regular(20,15,12,9,16).sOutcome == "failure")
local highRegular = regular(37,23,11,9,23)
assert(highRegular.tOpening.nTarget == 23 and highRegular.tActing.nTarget == 10 and highRegular.nDefense == 10)
assert(highRegular.sOutcome == "failure" and highRegular.tMargins.nMOF == 1)
print("PASS the optional opening cap precedes both Regular Contest extreme score adjustments")
assert(regular(5,3,10,11).sOutcome == "success")
assert(regular(19,16,14,10).sOutcome == "failure")
assert(regular(600,500,12,11).sOutcome == "success")
print("PASS Regular Contest extreme score boundaries, proportional rounding and adjusted results")
for x=3,18 do
	for y=3,18 do
		local context = regular(13,12,x,y)
		local success, opposing = x <= 13, y <= 12
		assert(context.sOutcome == (success == opposing and "tie" or success and "success" or "failure"))
	end
end
assert(regular(13,20,11,17).sOutcome == "success")
assert(regular(2,8,4,6).sOutcome == "failure" and regular(8,2,6,4).sOutcome == "tie" and regular(2,3,4,4).sOutcome == "tie")
print("PASS Regular Contest checks every pair of 3d6 totals, tying matched outcomes regardless of margins or criticals")

ActorCommonManager = {getBonus=function() return 0 end, getEffectsBonus=function() return 0 end}
local margins = {nMOV=5, nMOS=7, nMOF=0}
assert(EffectAmountManager.resolveRollMargins("MOVE: [MOV]; DX: [MOVE]", margins) == "MOVE: 5; DX: [MOVE]")
assert(EffectAmountManager.resolveRollMargins("[MOV] [-MOV] [MOV*2] [MOV/2] [MOV^/2] [MOV3] [MOS] [MOF]", margins)
		== "5 -5 10 2 3 3 7 0")
for tag,value in pairs({["[MOV]"]=5, ["[MOV*2]"]=10, ["[MOV/2]"]=2, ["[MOV^/2]"]=3, ["[MOV3]"]=3}) do
	local n, expr = EffectDurationManager.parseActionDuration(tag)
	assert(n == 0 and expr == tag and EffectDurationManager.resolveActionDuration(expr, margins) == value)
end
assert(not EffectDurationManager.resolveActionDuration("[MOV]", capped.tMargins))
local plain, reason = EffectAmountManager.resolveRollMargins("DR: [MOV]", result(8, 12))
assert(not plain and reason == "gurps_action_victory_missing")
print("PASS MOV amounts, rounding, caps and duration arithmetic distinguish zero victory from a missing contest")

-- A client advertises only its own roll preference. Changing scope or mode
-- must leave other request types in the shared dialog untouched.
Session = {IsHost=false, UserName="Jo"}
User = {addEventHandler=function() end}
local choices = {PROMPTCONTEST="off", AUTOCONTESTRES="all"}
local callbacks, sent = {}, {}
OptionsManager = {
	getOption=function(k) return choices[k] end,
	registerCallback=function(k,fn) callbacks[k]=fn end,
}
Comm = {deliverOOBMessage=function(msg,to)
	assert(to=="" and msg.type=="gurpscontestuser" and msg.sUser=="Jo")
	table.insert(sent,msg.sRollMode)
end}
Interface = {findWindow=function() end}
DialogManager = {openDialog=function() end}
ActionContest.onTabletopInit()
assert(#sent==1 and sent[1]=="off")
choices.PROMPTCONTEST="prompt"
callbacks.PROMPTCONTEST()
assert(sent[2]=="prompt")
local prompts = PromptManager
prompts.addPrompt({sId="defense",sKind="defense"},true)
prompts.addPrompt({sId="first",sKind="contest",sSourceKind="pc",sRollMode="prompt"},true)
prompts.addPrompt({sId="second",sKind="contest",sSourceKind="npc",sRollMode="prompt"},true)
choices.AUTOCONTESTRES="npc"
callbacks.AUTOCONTESTRES()
assert(not prompts.getPrompt("first") and prompts.getPrompt("second") and #sent==2)
choices.PROMPTCONTEST="on"
callbacks.PROMPTCONTEST()
assert(not prompts.getPrompt("second") and prompts.getPrompt("defense") and sent[3]=="on")
assert(select(3,prompts.getPage("defense",0))==1)
print("PASS client sync on join and option changes withdraws only affected contest pages without rolling")

for i=1,8 do
	prompts.addPrompt({sId="page"..i, sKind=i%2==1 and "damage" or "defense"}, i~=4)
end
assert(prompts.getPrompt("page4") and not prompts.getPage("page4",0))
prompts.dismissMatching(function(t) return t.sKind=="damage" or t.sId=="page4" end)
assert(not prompts.getPrompt("page4"))
for i,id in ipairs({"defense","page2","page6","page8"}) do
	local current, index, count = prompts.getPage("defense",i-1)
	assert(current == id and index == i and count == 4)
end
print("PASS bulk prompt withdrawal preserves remaining page order and clears waiting requests")

-- Every kind of request follows the same rules when its PC or a combatant leaves.
do
	local released, deleted
	User.addEventHandler = function(event,fn) assert(event=="onIdentityActivation") released=fn end
	DB = {
		getPath = function(v) return v end,
		addHandler = function(path,event,fn) assert(path==CombatManager.CT_COMBATANT_PATH and event=="onDelete") deleted=fn end,
	}
	prompts.onTabletopInit()
	prompts.dismissMatching(function() return true end)
	local kinds = {"defense","damage","injury","contest"}
	local function add(roller, opponent)
		for _,kind in ipairs(kinds) do
			local id = kind..roller
			assert(prompts.acceptRequest(id))
			prompts.addPrompt({sId=id, sKind=kind, sRoller="charsheet."..roller, sRollerCT="ct."..roller, sOpponentCT=opponent}, true)
		end
	end
	local function count(roller)
		local n = 0
		for _,kind in ipairs(kinds) do n = n + (prompts.getPrompt(kind..roller) and 1 or 0) end
		return n
	end
	add("ann","ct.orc") add("bob","ct.elf")
	released("ann","Someone",false)
	released("ann","Jo",true)
	assert(count("ann")==4 and count("bob")==4)
	released("ann","Jo",false)
	assert(count("ann")==0 and count("bob")==4 and select(3,prompts.getPage("defensebob",0))==4)
	add("ann","ct.orc")
	assert(count("ann")==4, "a request could not be offered again after the PC came back")
	deleted("ct.orc")
	assert(count("ann")==0 and count("bob")==4)
	deleted("ct.bob")
	assert(count("bob")==0 and not prompts.getPage("defensebob",0))
	for _,kind in ipairs(kinds) do
		assert(not prompts.acceptRequest(kind.."ann") and not prompts.acceptRequest(kind.."bob"),
			"a late offer reopened a request for a deleted combatant")
	end
	prompts.handleWithdraw({sId="early"})
	assert(not prompts.acceptRequest("early"), "an offer that arrived after its withdrawal was accepted")
end
print("PASS every kind of prompt closes with its PC or combatant, and only a released PC can be offered it again")
