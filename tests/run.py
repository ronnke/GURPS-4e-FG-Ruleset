"""Run with Python 3 and lupa (pip install lupa). Pass the CoreRPG.pak path if needed."""
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from zipfile import ZipFile

from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
CORE = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT.parent / "CoreRPG.pak"
lua = LuaRuntime()
compile_lua = lua.eval("function(s, name) return assert(loadstring(s, '@' .. name)) end")
loader = """
function(name, code, file)
    local env = setmetatable({}, { __index = _G })
    _G[name] = env
    setfenv(assert(loadstring(code, '@' .. file)), env)()
end
"""

sources = []
# Use the installed CoreRPG implementation for dispatch, targeting and effect queries.
with ZipFile(CORE) as core:
    managers = {s.get("name"): s.get("file") for s in ET.fromstring(core.read("base.xml")).findall("script")}
    for name in (
        "GameManager", "UtilityManager", "StringManager", "ActionsManager", "CombatManager",
        "ImageDeathMarkerManager", "ActorHealthManager", "EffectManager", "EffectQueryManager",
        "OOBManager", "ActorEffectManager", "ActionCore", "ActionHealthD20", "ModifierStack", "ModifierManager", "SetManager",
        "PowerManagerCore", "PowerActionManagerCore", "PartyManager", "DiceRollManager", "DiceManager",
        "ActionEffect", "EffectVarManager", "ActionHealCore",
        "ActionsPerformManager", "ActionDamageCore", "ActionAttackCore",
    ):
        file = managers[name]
        sources.append((name, core.read(file), file))

    for path in ROOT.rglob("*.xml"):
        if path.relative_to(ROOT).parts[0].startswith("."):
            continue
        for element in ET.parse(path).iter():
            if element.tag in ("includefile", "script"):
                file = element.get("file") or element.get("source")
                if file and not (ROOT / file).is_file() and file not in core.namelist():
                    raise AssertionError(f"{path}: missing {file}")
                if element.tag == "script" and element.text and element.text.strip():
                    compile_lua(element.text, str(path))
for path in ROOT.rglob("*.lua"):
    if not path.relative_to(ROOT).parts[0].startswith("."):
        compile_lua(path.read_bytes(), str(path))
for script in ET.parse(ROOT / "base.xml").findall("script"):
    file = script.attrib["file"]
    sources.append((script.attrib["name"], (ROOT / file).read_bytes(), file))

for suite in ("tests/regression.lua", "tests/character_party.lua", "tests/ability_sequence.lua", "tests/effects.lua", "tests/actions.lua", "tests/requests.lua"):
    # Each suite replaces different FG services and needs fresh callback lists.
    runtime = LuaRuntime()
    load_manager = runtime.eval(loader)
    for source in sources:
        load_manager(*source)
    if suite == "tests/character_party.lua":
        for name in ("combat_contents", "combat_equipment_filter", "ready_ability", "ability_action"):
            path = ROOT / "campaign/scripts" / (name + ".lua")
            load_manager(name, path.read_bytes(), str(path))
    runtime.execute((ROOT / suite).read_bytes(), name="@" + suite)
