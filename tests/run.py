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
    -- FG loads script definitions before exposing globals such as pairs.
    local env = {setmetatable = false}
    _G[name] = env
    setfenv(assert(loadstring(code, '@' .. file)), env)()
    setmetatable(env, { __index = _G })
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
    select_dialog = core.read("utility/scripts/dialog_select.lua")
    select_base = core.read("common/scripts/control_select_base.lua")

for script in ET.fromstring(files["base.xml"]).findall("script"):
    file = script.attrib["file"]
    sources.append((script.attrib["name"], files[file], file))

for suite in (
    "tests/regression.lua", "tests/character_party.lua", "tests/combat_equipment.lua", "tests/party_main.lua", "tests/ability_sequence.lua",
    "tests/effects.lua", "tests/actions.lua", "tests/requests.lua",
):
    # Each suite replaces different FG services and needs fresh callback lists.
    runtime = LuaRuntime()
    load_manager = runtime.eval(loader)
    for source in sources:
        load_manager(*source)
    if suite == "tests/party_main.lua":
        strings = ET.fromstring(files["strings/strings_GURPS4e.xml"])
        runtime.globals().partyStrings = runtime.table_from(
            {e.get("name"): e.text for e in strings.findall("string") if e.get("name", "").startswith(("gurps_party_", "roll_tooltip_"))}
        )
        templates = ET.fromstring(files["ps/template_ps.xml"])
        for name in ("score_ps_gurps", "defense_ps_gurps"):
            script = templates.find(f"template[@name='{name}']//script")
            load_manager(name, script.text, "ps/template_ps.xml")
        for entry in ET.fromstring(files["ps/ps_main.xml"]).findall("windowclass"):
            if entry.get("name") in ("ps_mainitem", "ps_main"):
                path = entry.find("script").get("file")
                load_manager(entry.get("name"), files[path], path)
                runtime.globals()[entry.get("name")].controls = runtime.table_from(
                    [e.get("name") for e in entry.find("sheetdata") if e.get("name")]
                )
    if suite == "tests/ability_sequence.lua":
        path = "campaign/record_char_actions.xml"
        run_button = ET.fromstring(files[path]).find("template[@name='button_run_action']/buttoncontrol/script")
        load_manager("run_button", run_button.text, path)
        runtime.globals().coreManualEntry = manual_entry
        runtime.globals().gurpsManualEntry = files["utility/scripts/manualroll_entry_GURPS4e.lua"]
    if suite == "tests/combat_equipment.lua":
        strings = ET.fromstring(files["strings/strings_GURPS4e.xml"])
        runtime.globals().equipmentStrings = runtime.table_from(
            {e.get("name"): e.text for e in strings.findall("string")}
        )
        load_manager("select_dialog", select_dialog, "utility/scripts/dialog_select.lua")
        defense = ET.fromstring(files["ct/ct_entry_defense.xml"])
        path = defense.find("windowclass[@name='ct_section_defense']/script").get("file")
        load_manager("ct_defense", files[path], path)
        for name in ("combat_contents", "combat_equipment_filter"):
            path = f"campaign/scripts/{name}.lua"
            load_manager(name, files[path], path)
        for category, row_name in (("meleecombat", "meleeweapon"), ("rangedcombat", "rangedweapon"), ("defenses", "defense")):
            path = f"campaign/record_common_{category}.xml"
            row_script = ET.fromstring(files[path]).find(f"windowclass[@name='common_listitem_{row_name}']/script")
            load_manager("row_" + category, row_script.text, path)
        for sheet, prefix in (("char", "charsheet"), ("npc", "npc")):
            combat = ET.fromstring(files[f"campaign/record_{sheet}_combat.xml"])
            contents = combat.find(f"windowclass[@name='{prefix}_combat_contents']/sheetdata")
            sections = contents.findall("sub_content_top")
            assert [c.get("name") for c in sections] == ["meleecombat", "rangedcombat", "defenses", "actions"]
            assert sections[-1].findtext("class") == "common_list_actions" and contents.find("*[@name='actionmode']") is None
            for equipment in sections[:3]:
                name = equipment.findtext("class")
                script = combat.find(f"windowclass[@name='{name}']/sheetdata/*[@name='list']/script")
                if sheet == "char":
                    assert script.get("file") == "campaign/scripts/combat_equipment_filter.lua"
                else:
                    assert script is None
    if suite == "tests/character_party.lua":
        strings = ET.fromstring(files["strings/strings_GURPS4e.xml"])
        runtime.globals().actionStrings = runtime.table_from(
            {e.get("name"): e.text for e in strings.findall("string") if e.get("name", "").startswith(("gurps_action_", "gurps_sequence_", "library_recordtype_single_", "gurps_party_attribute"))}
        )
        xml = "campaign/record_char_actions.xml"
        actions = ET.fromstring(files[xml])
        compact = actions.find("windowclass[@name='gurps_sheet_action_icons']")
        assert compact.findtext("sheetdata/list_gurps_action_parts[@name='icons']/class") == "gurps_action_icon"
        icon_list = compact.find("sheetdata/list_gurps_action_parts[@name='icons']")
        assert icon_list.find("columns").get("fillwidth") == "true"
        assert icon_list.find("anchored/top").get("relation") == "relative"
        assert compact.find("sheetdata/button_run_action[@name='run']") is not None
        assert actions.find("windowclass[@name='gurps_action_icon']/sheetdata/button_gurps_action[@name='execute']") is not None
        load_manager("sheet_icons", compact.findtext("script"), xml)
        load_manager("sheet_icon_filter", compact.findtext("sheetdata/list_gurps_action_parts/script"), xml)
        card = actions.find("windowclass[@name='gurps_ability_action']/sheetdata")
        # Right-anchored controls are placed from right to left before the name fills the gap.
        names = [c.get("name") for c in card]
        assert names.index("execute") < names.index("kind") < names.index("movesteps") < names.index("name")
        for direction in ("up", "down"):
            button = card.find(f"buttoncontrol[@name='move{direction}']")
            assert button.find("anchored").get("to") == "movesteps"
            assert button.find("icon").get("normal") == "arrow_sm_" + direction
            assert button.find("tooltip").get("textres") == "gurps_action_move_" + direction
            load_manager("step_" + direction, button.findtext("script"), xml)
        load_manager("parts", actions.find("template[@name='list_gurps_action_parts']//script").text, xml)
        load_manager("sheet_actions", actions.find("template[@name='button_sheet_actions']//script").text, xml)
        for path, name in (("traits", "charsheet_trait_item"), ("sub_ability_skills", "char_skill"),
                           ("sub_ability_powers", "char_power"), ("sub_ability_other", "char_other")):
            sheet = ET.fromstring(files[f"campaign/record_char_{path}.xml"])
            item = sheet.find(f"windowclass[@name='{name}']/sheetdata")
            assert item.find("button_sheet_actions") is not None and item.find("sub_sheet_actions[@name='actioneditor']") is not None
            assert item.find("*[@name='actionicons']") is None
            assert "updateSheetActions" in sheet.findtext(f"windowclass[@name='{name}']/script")
            names = [c.get("name") for c in item]
            assert names.index("actioneditor") < names.index("spacer_bottom")
            if path != "traits":
                # Right-anchored controls are laid out from right to left.
                assert names.index("imodifier") < names.index("iactions") < names.index("button_roll")
        spell_path = "campaign/record_char_sub_ability_spells.xml"
        spells = ET.fromstring(files[spell_path])
        spell = spells.find("windowclass[@name='char_spell']/sheetdata")
        assert spell.find("button_sheet_actions") is None and spells.find(".//*[@name='spacer_actions']") is None
        assert spell.findtext("*[@name='idetails']/target") == "details"
        assert spell.find("*[@name='actionicons']") is None
        for tab, name in (("main", "npc_main"), ("abilities", "npc_listitem_ability")):
            item = ET.fromstring(files[f"campaign/record_npc_{tab}.xml"]).find(f"windowclass[@name='{name}']/sheetdata")
            assert item.find("button_sheet_actions[@name='iactions']") is not None
            assert item.find("sub_sheet_actions[@name='actioneditor']") is not None
            assert item.find("*[@name='actionicons']") is None
        details = spell.find("*[@name='details']")
        panel = spells.find(f"windowclass[@name='{details.findtext('class')}']")
        assert panel.find("sheetdata/sub_content_top[@name='actioneditor']") is not None
        load_manager("spell_details_control", details.findtext("script"), spell_path)
        load_manager("spell_details", panel.findtext("script"), spell_path)
        assert actions.find("windowclass[@name='gurps_sheet_action_editor']//button_checkbox[@name='showincombat']") is not None
        editor = actions.find("windowclass[@name='gurps_sheet_action_editor']/sheetdata")
        assert actions.find("windowclass[@name='gurps_action_editor']//button_stringcycler[@name='seqtarget']") is None
        assert actions.find("template[@name='button_action_recipient']//sourceless") is not None
        assert "window.importSteps()" in editor.findtext("*[@name='importsteps']/script")
        assert editor.find("*[@name='importsettings']") is None
        assert actions.find("windowclass[@name='gurps_imported_settings']") is None
        linked = actions.find("windowclass[@name='gurps_linked_action']/sheetdata")
        assert linked.find("*[@name='idelete']").get("merge") == "delete"
        # New controls in a copied class otherwise follow the inherited arrow.
        assert linked.find("*[@name='source_name']").get("insertbefore") == "isteps"
        assert linked.find("*[@name='isteps']/anchored").get("to") == "source_name"
        assert linked.find("*[@name='abilityroll']").get("insertbefore") == "icons"
        assert linked.find("*[@name='abilityroll']/rollable_button_linkedability") is not None
        section = actions.find("windowclass[@name='common_list_actions']/sheetdata")
        assert section.find("*[@name='add_ability']") is None and section.find("*[@name='list_iadd']") is not None
        action_list = section.find("*[@name='list']")
        assert action_list.findtext("datasource") == ".combat.actionlist"
        assert action_list.findtext("sortby/control") == "name"
        row = actions.find("windowclass[@name='gurps_combat_action']/sheetdata")
        run = actions.find("template[@name='button_run_action']/buttoncontrol")
        assert run.find("icon").get("normal") == "button_action_execute" and run.find("invisible") is not None
        assert actions.find("windowclass[@name='gurps_sheet_action_editor']//button_run_action[@name='run']") is not None
        assert row.find("*[@name='isteps']/target").text == "editor"
        assert row.find("*[@name='isteps']/anchored").get("to") == "name"
        assert row.find("button_run_action[@name='run']/anchored").get("to") == "isteps"
        assert row.find("*[@name='icons']/anchored/left").get("parent") == "isteps"
        picker = actions.find("template[@name='combo_action_rollkind']/comboboxc/script").get("file")
        choice = actions.findtext("template[@name='combo_action_rollchoice']/comboboxc/script")
        assert actions.find("template[@name='label_action_rolltarget']/stringcontrol/readonly") is not None
        conditions = []
        for name in ("gurps_action_add", "gurps_action_step_details"):
            step = actions.find(f"windowclass[@name='{name}']/sheetdata")
            controls = [c.get("name") for c in step if c.get("name")]
            assert len(controls) == len(set(controls))
            assert {"expression", "rollkind", "rollchoice", "rollmod", "rolltarget", "duration", "condition", "when_label"} <= set(controls)
            assert "level" not in controls
            prefix = "draft" if name == "gurps_action_add" else "saved"
            load_manager(prefix + "_picker", select_base + b"\n" + files[picker], picker)
            load_manager(prefix + "_choice", select_base + b"\n" + choice.encode(), xml)
            conditions.append(step.findtext("*[@name='condition']/parameters/values"))
            for field in ("expiration", "unit", "initsource"):
                control = step.find(f"*[@name='{field}']")
                assert (control.find("sourceless") is not None) == (name == "gurps_action_add")
            assert step.find("button_action_effect_builder") is not None
            assert step.find("button_action_recipient[@name='seqtarget']") is not None
        assert conditions == ["success|failure|manual"] * 2
        path = "utility/scripts/effect_builder_GURPS4e.lua"
        load_manager("action_builder", files[path], path)
        for name in ("combat_action", "combat_action_editor", "ability_action", "campaign_rollable",
                     "combat_action_list", "combat_action_add", "combat_action_fields", "combat_linked_actions"):
            path = f"campaign/scripts/{name}.lua"
            load_manager(name, files[path], path)
    runtime.execute((ROOT / suite).read_bytes(), name="@" + suite)
