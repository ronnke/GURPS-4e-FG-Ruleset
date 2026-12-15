"""Run with Python 3 and lupa (pip install lupa). Pass the CoreRPG.pak path if needed."""
import argparse
import xml.etree.ElementTree as ET
from pathlib import Path
from zipfile import ZipFile

from lupa.lua51 import LuaRuntime

from validate import ROOT_FILES, RUNTIME_DIRS, validate

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("core", type=Path, nargs="?", default=ROOT.parent / "CoreRPG.pak")
parser.add_argument("--package", type=Path, help="Test runtime code directly from a GURPS.pak")
args = parser.parse_args()
if args.package:
    with ZipFile(args.package) as pak:
        files = {p: pak.read(p) for p in pak.namelist() if not p.endswith("/")}
else:
    files = {p: (ROOT / p).read_bytes() for p in ROOT_FILES}
    for folder in RUNTIME_DIRS:
        for path in (ROOT / folder).rglob("*"):
            if path.is_file():
                files[path.relative_to(ROOT).as_posix()] = path.read_bytes()

lua = LuaRuntime()
compile_lua = lua.eval("function(s, name) return assert(loadstring(s, '@' .. name)) end")
loader = """
function(name, code, file)
    -- Keep the loader's metatable helper out of the FG script environment.
    local env = setmetatable({setmetatable = false}, { __index = _G })
    _G[name] = env
    setfenv(assert(loadstring(code, '@' .. file)), env)()
end
"""

sources = []
# Use the installed CoreRPG implementation for dispatch, targeting and effect queries.
with ZipFile(args.core) as core:
    managers = {s.get("name"): s.get("file") for s in ET.fromstring(core.read("base.xml")).findall("script")}
    for name in (
        "GameManager", "ActorManager", "UtilityManager", "StringManager", "ActionsManager", "CombatManager",
        "ImageDeathMarkerManager", "ActorHealthManager", "EffectManager", "EffectQueryManager",
        "OOBManager", "ActorEffectManager", "ActionCore", "ActionHealthD20", "ModifierStack", "ModifierManager", "SetManager",
        "PowerManagerCore", "PowerActionManagerCore", "PartyManager", "DiceRollManager", "DiceManager",
        "ActionEffect", "EffectVarManager", "ActionHealCore", "DiceTowerManager", "ManualRollManager",
        "ActionsPerformManager", "ActionDamageCore", "ActionAttackCore",
    ):
        file = managers[name]
        sources.append((name, core.read(file), file))

    print("PASS", validate(files, core, compile_lua), flush=True)
    manual_entry = core.read("utility/scripts/manualroll_entry.lua")

for script in ET.fromstring(files["base.xml"]).findall("script"):
    file = script.attrib["file"]
    sources.append((script.attrib["name"], files[file], file))

for suite in (
    "tests/regression.lua", "tests/character_party.lua", "tests/ability_sequence.lua",
    "tests/effects.lua", "tests/actions.lua", "tests/requests.lua",
):
    # Each suite replaces different FG services and needs fresh callback lists.
    runtime = LuaRuntime()
    load_manager = runtime.eval(loader)
    for source in sources:
        load_manager(*source)
    if suite == "tests/ability_sequence.lua":
        runtime.globals().coreManualEntry = manual_entry
        runtime.globals().gurpsManualEntry = files["utility/scripts/manualroll_entry_GURPS4e.lua"]
    if suite == "tests/character_party.lua":
        xml = "campaign/record_char_actions.xml"
        quick = ET.fromstring(files[xml]).find("windowclass[@name='gurps_quick_actions']/script")
        load_manager("quick_actions", quick.text, xml)
        for name in ("combat_contents", "combat_equipment_filter", "ready_ability", "ability_action"):
            path = f"campaign/scripts/{name}.lua"
            load_manager(name, files[path], path)
    runtime.execute((ROOT / suite).read_bytes(), name="@" + suite)
