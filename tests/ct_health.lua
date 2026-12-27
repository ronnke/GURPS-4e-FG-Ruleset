-- The tracker can update before the linked character sheet on a player client.
Session = { IsHost = false }
local ct = { ["attributes.hitpoints"] = 12, ["attributes.fatiguepoints"] = 12,
    hps = 12, fps = 12, injury = 0, fatigue = 0 }
local pc = { ["attributes.hitpoints"] = 12, ["attributes.fatiguepoints"] = 12,
    ["attributes.injury"] = 0, ["attributes.fatigue"] = 0 }
local handlers = {}
local function eventKey(field, event)
    return event == "onUpdate" and field or field .. "." .. event
end
DB = {
    getPath = function(node, field) assert(node == ct) return field end,
    addHandler = function(field, event, fn)
        local key = eventKey(field, event)
        assert(fn and not handlers[key])
        handlers[key] = fn
    end,
    removeHandler = function(field, event, fn)
        local key = eventKey(field, event)
        assert(handlers[key] == fn)
        handlers[key] = nil
    end,
    getValue = function(node, field, default) return node[field] or default end,
    findNode = function(path) return ({sheet = pc, tracker = ct})[path] end,
    isOwner = function() return false end,
}
local resolve, isPC = ActorManager.resolveActor, true
ActorManager.resolveActor = function(v)
    if v == ct then
        return {sType = isPC and "charsheet" or "npc", sCreatureNode = isPC and "sheet" or "tracker", sCTNode = "tracker"}
    end
    return resolve(v)
end
local actor = ActorManagerGURPS4e
actor.onInit()
local function control()
    local c = {}
    c.setColor = function(color) c.color = color end
    return c
end
entry.self = entry
entry.getDatabaseNode = function() return ct end
entry.link = {getValue = function() return "charsheet", "sheet" end}
entry.hps, entry.fps, entry.status = control(), control(), control()
local function update(field, value)
    ct[field] = value
    assert(handlers[field], "missing tracker update for " .. field)()
end
local function check(hp, fp)
    assert(entry.hps.color == hp and entry.status.color == hp, "wrong player HP or status colour")
    assert(entry.fps.color == fp, "wrong player FP colour")
end
entry.onInit()
check(actor.COLOR_HEALTH_HEALTHY, actor.COLOR_FATIGUE_NORMAL)
update("injury", 6)
update("hps", 6)
check(actor.COLOR_HEALTH_GOOD, actor.COLOR_FATIGUE_NORMAL)
update("injury", 7)
update("hps", 5)
check(actor.COLOR_HEALTH_FAIR, actor.COLOR_FATIGUE_NORMAL)
update("fps", 3)
update("fatigue", 9)
check(actor.COLOR_HEALTH_FAIR, actor.COLOR_FATIGUE_FATIGUED)
-- Regular actor queries still read the sheet.
local sheetActor = ActorManager.resolveActor(ct)
assert(actor.getInjury(sheetActor) == 0 and actor.getFatigue(sheetActor) == 0)
entry.onClose()
assert(not next(handlers))
entry.onInit()
check(actor.COLOR_HEALTH_FAIR, actor.COLOR_FATIGUE_FATIGUED)
update("attributes.hitpoints", 6)
update("hps", 0)
update("attributes.fatiguepoints", 9)
update("fps", 0)
check(actor.COLOR_HEALTH_SERIOUS, actor.COLOR_FATIGUE_SERIOUS)
update("hps", 6)
update("injury", 0)
update("fatigue", 0)
update("fps", 9)
check(actor.COLOR_HEALTH_HEALTHY, actor.COLOR_FATIGUE_NORMAL)
entry.onClose()
assert(not next(handlers))
print("PASS player tracker HP, FP and status colours with delayed sheet updates")

do
    local opened
    Interface = { openContextMenu = function() opened = true end }
    assert(trackerMenu.onClickRelease(1, 0, 0) and opened)
    print("PASS the tracker's Menu button opens its menu")
end

-- Run host pool calculations with the PC crosslinks or a standalone NPC row.
Session.IsHost = true
local function noop() end
actor.updateHalfMoveDodge, actor.updateLowFatigue, actor.onHitPointsChanged = noop, noop, noop
ActionInjury.onHitPointsChanged, ActionInjury.isDown = noop, noop
gm.self, gm.getDatabaseNode = gm, entry.getDatabaseNode
gm.isPC = function() return isPC end
gm.idelete = {setVisible = function(b) gm.idelete.visible = b end}
gm.hps, gm.fps = control(), control()
gm.status = {setValue = function(s) ct.status = s end}
local labels = {hpstatus = control(), fpstatus = control()}
gm.ctstatus = {subwindow = labels}
local function checkGM(hp, fp)
    local h, f = actor["COLOR_HEALTH_" .. hp], actor["COLOR_FATIGUE_" .. fp]
    assert(ct.status == actor["STATUS_HEALTH_" .. hp], "wrong GM injury status")
    assert(gm.hps.color == h and labels.hpstatus.color == h, "wrong GM HP colour")
    assert(gm.fps.color == f and labels.fpstatus.color == f, "wrong GM FP colour")
end
DB.setValue = function(node, field, _, value)
    if node[field] == value then return end
    node[field] = value
    if node == pc then
        field = field:gsub("^attributes%.", "")
        if field == "hitpoints" or field == "fatiguepoints" then field = "attributes." .. field end
        ct[field] = value
    end
    if handlers[field] then handlers[field]() end
end
for _,kind in ipairs({"PC", "NPC"}) do
    isPC = kind == "PC"
    ct, pc = {}, {}
    local a = ActorManager.resolveActor(ct)
    local function set(field, n) GameManager.setRecordFieldValue(a, field, "number", n) end
    local function apply(pool, n)
        assert(InjuryManager.addToPool(a, pool, n))
        InjuryManager.updatePool(a, pool)
    end
    set("hitpoints", 12)
    set("fatiguepoints", 12)
    set("injury", 0)
    set("fatigue", 0)
    InjuryManager.updatePools(a)
    gm.onInit()
    checkGM("HEALTHY", "NORMAL")
    apply("HP", 6)
    checkGM("GOOD", "NORMAL")
    apply("HP", 1)
    checkGM("FAIR", "NORMAL")
    apply("FP", 8)
    checkGM("FAIR", "NORMAL")
    apply("FP", 1)
    checkGM("FAIR", "FATIGUED")
    apply("HP", 5)
    apply("FP", 3)
    checkGM("SERIOUS", "SERIOUS")
    gm.idelete.visible = nil
    apply("FP", 12)
    assert(gm.idelete.visible ~= nil or isPC, "losing FP left the delete button alone")
    apply("HP", 12)
    checkGM("CRITICAL", "UNCONSCIOUS")
    apply("HP", -18)
    apply("FP", -15)
    checkGM("GOOD", "FATIGUED")
    -- A batch edit can change the proportions without changing 6 HP or 3 FP.
    set("hitpoints", 8)
    set("injury", 2)
    set("fatiguepoints", 9)
    set("fatigue", 6)
    InjuryManager.updatePools(a)
    assert(ct.hps == 6 and ct.fps == 3)
    checkGM("GOOD", "NORMAL")
    apply("HP", -2)
    apply("FP", -6)
    checkGM("HEALTHY", "NORMAL")
    gm.onClose()
    assert(not next(handlers))
    print("PASS GM tracker " .. kind .. " HP, FP and status label colours during injury, fatigue and recovery")
end
