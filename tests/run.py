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
load_manager = lua.eval("""
function(name, code, file)
    local env = setmetatable({}, { __index = _G })
    _G[name] = env
    setfenv(assert(loadstring(code, '@' .. file)), env)()
end
""")

# Use the installed CoreRPG implementation for dispatch, targeting and effect queries.
with ZipFile(CORE) as core:
    managers = {s.get("name"): s.get("file") for s in ET.fromstring(core.read("base.xml")).findall("script")}
    for name in (
        "GameManager", "UtilityManager", "StringManager", "ActionsManager", "CombatManager",
        "ImageDeathMarkerManager", "ActorHealthManager", "EffectManager", "EffectQueryManager",
        "ActionCore", "ActionHealthD20", "ModifierStack", "ModifierManager", "SetManager",
    ):
        file = managers[name]
        load_manager(name, core.read(file), file)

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
    load_manager(script.attrib["name"], (ROOT / file).read_bytes(), file)

compile_lua((ROOT / "tests/regression.lua").read_bytes(), "tests/regression.lua")()
