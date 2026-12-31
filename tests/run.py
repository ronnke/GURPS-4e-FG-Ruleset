"""Run with Python 3 and lupa (pip install lupa). Pass the CoreRPG.pak path if needed."""
import argparse
import locale
import sys
import traceback
import xml.etree.ElementTree as ET
from pathlib import Path
from zipfile import ZipFile

from lupa.lua51 import LuaError, LuaRuntime

from validate import documents, read_window, validate, window_classes

ROOT = Path(__file__).resolve().parents[1]
sys.path.append(str(ROOT))
from tools.build import ROOT_FILES, RUNTIME_DIRS

SUITES = (
    "tests/regression.lua", "tests/effect_builder.lua", "tests/character_party.lua", "tests/combat_equipment.lua", "tests/party_main.lua", "tests/ability_sequence.lua",
    "tests/effects.lua", "tests/effect_syntax.lua", "tests/effect_actions.lua", "tests/actions.lua", "tests/defense.lua", "tests/attack_result.lua", "tests/contest.lua", "tests/requests.lua", "tests/injury_chat.lua",
    "tests/ct_damage.lua", "tests/ct_prompts.lua", "tests/ct_health.lua", "tests/migrations.lua", "tests/char_abilities.lua",
    "tests/record_visibility.lua", "tests/injury_rules.lua", "tests/rule_values.lua", "tests/campaigns.lua",
)
parser = argparse.ArgumentParser()
parser.add_argument("core", type=Path, nargs="?", default=ROOT.parent / "CoreRPG.pak")
parser.add_argument("--package", type=Path, help="Test runtime code directly from a GURPS.pak")
parser.add_argument("--stress", action="store_true", help="Repeat queue, request, and damage checks in the same Lua sessions")
parser.add_argument("--suite", action="append", choices=[Path(suite).stem for suite in SUITES], metavar="NAME",
                    help="Run one suite, such as defense. Repeat it to run several")
args = parser.parse_args()
sys.stdout.reconfigure(errors="backslashreplace")
if args.package:
    with ZipFile(args.package) as pak:
        files = {p: pak.read(p) for p in pak.namelist() if not p.endswith("/")}
else:
    files = {p: (ROOT / p).read_bytes() for p in ROOT_FILES}
    for folder in RUNTIME_DIRS:
        for path in (ROOT / folder).rglob("*"):
            if path.is_file():
                files[path.relative_to(ROOT).as_posix()] = path.read_bytes()

# Python uses the locale of Windows, where Lua patterns can take a byte of a character such as "†" for a space
locale.setlocale(locale.LC_CTYPE, "C")
lua = LuaRuntime()
lua.execute("io.stdout:setvbuf('no')")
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
# A copied window adds its script over the ones it inherits. Each reaches the one below as super.
layered_loader = """
function(load, name, codes, file)
    local layers = {}
    for i, code in ipairs(codes) do
        load(name, code, file)
        layers[i] = _G[name]
        layers[i].super = layers[i - 1]
    end
    for i, env in ipairs(layers) do
        setmetatable(env, { __index = function(_, key)
            if key == "super" then return nil end
            for j = i - 1, 1, -1 do
                if rawget(layers[j], key) ~= nil then return rawget(layers[j], key) end
            end
            local value = rawget(layers[#layers], key)
            if value ~= nil then return value end
            return _G[key]
        end })
    end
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
        "ActionsPerformManager", "ActionDamageCore", "ActionAttackCore", "DialogManager",
    ):
        file = managers[name]
        sources.append((name, core.read(file), file))

    print("PASS", validate(files, core, compile_lua), flush=True)
    windows = window_classes([*documents(core.read).values(), *documents(files.__getitem__).values()])
    layout = ET.fromstring(core.read("layout/template_layout_content_misc.xml"))
    spacer_height = int(layout.find("template[@name='spacer_content_top']/genericcontrol/anchored").get("height"))
    manual_entry = core.read("utility/scripts/manualroll_entry.lua")
    core_chat = core.read(managers["ChatManager"])
    core_token = core.read(managers["TokenManager"])
    core_actor_display = core.read(managers["ActorDisplayManager"])
    core_options = core.read(managers["OptionsManager"])
    core_records = [(name, core.read(managers[name]), managers[name]) for name in (
        "LibraryData", "RecordDataManager", "RecordIndexViewManager", "RecordShareManager", "ListManager")]
    core_tracker = [(name, core.read(managers[name]), managers[name]) for name in (
        "ActorCommonManager", "CharEncumbranceManager", "CombatRecordManager", "RecordManager", "EffectIndexManager")]
    core_number = [core.read(f"common/scripts/{name}.lua") for name in ("number", "number_crosslink")]
    core_ct_effect = core.read("ct/scripts/ct_effect.lua")
    core_presets = core.read("utility/scripts/effectlist_presets.lua")
    core_preset_item = core.read("utility/scripts/effect_preset.lua")
    select_dialog = core.read("utility/scripts/dialog_select.lua")
    select_base = core.read("common/scripts/control_select_base.lua")

for script in ET.fromstring(files["base.xml"]).findall("script"):
    file = script.attrib["file"]
    sources.append((script.attrib["name"], files[file], file))

strings = {e.attrib["name"]: e.text for e in ET.fromstring(files["strings/strings_GURPS4e.xml"]).findall("string")}


def strings_for(runtime, *prefixes):
    return runtime.table_from({name: text.replace("\\n", "\n") for name, text in strings.items() if name.startswith(prefixes)})


def script_text(script):
    return files[script.get("file")] if script.get("file") else script.text.encode()


def check_defense_buttons(row, buttons):
    # Hidden controls take no room in a relative row, so the visible buttons close up.
    gap, width = 8, 90
    assert row.get("width") == "0" and row.find("left").get("anchor") == "center"
    assert int(row.find("left").get("offset")) + gap == -(3 * width + 2 * gap) // 2
    assert all(button.find("anchored") is None for button in buttons), "The buttons use the anchor of their template"
    anchor = ET.fromstring(files["ct/ct_entry_defense.xml"]).find("template[@name='button_ct_prompt_defense']//anchored")
    assert anchor.get("to") == "defense_row" and anchor.get("width") == str(width) and anchor.find("top") is not None
    assert anchor.find("left").attrib == {"anchor": "right", "relation": "relative", "offset": str(gap)}


def load_suite(suite, repeat=False):
    # Each suite replaces different FG services and needs fresh callback lists.
    runtime = LuaRuntime()
    runtime.globals().stressTest = args.stress
    load_manager = runtime.eval(loader)
    for source in sources:
        load_manager(*source)

    def load_window(name, window):
        codes = runtime.table_from([script_text(script) for script in window.findall("script")])
        runtime.eval(layered_loader)(load_manager, name, codes, window.get("name"))

    if suite in ("tests/ability_sequence.lua", "tests/defense.lua", "tests/attack_result.lua", "tests/ct_damage.lua"):
        runtime.execute((ROOT / "tests/prompt_paths.lua").read_bytes(), name="@tests/prompt_paths.lua")
    if suite in ("tests/regression.lua", "tests/effect_builder.lua", "tests/effect_syntax.lua", "tests/effect_actions.lua"):
        runtime.execute((ROOT / "tests/custom_effects.lua").read_bytes(), name="@tests/custom_effects.lua")
    if suite == "tests/effect_actions.lua":
        path = "campaign/scripts/field_reach.lua"
        load_manager("field_reach", files[path], path)
    if suite == "tests/injury_chat.lua":
        runtime.globals().injuryStrings = strings_for(runtime, "injuryroll_", "attack_result_", "damage_message_", "roll_result_")
    if suite == "tests/record_visibility.lua":
        for source in core_records:
            load_manager(*source)
        for name in ("npc", "vehicle"):
            path = f"campaign/record_{name}.xml"
            window = ET.fromstring(files[path]).find(f"windowclass[@name='{name}']")
            load_manager(name + "Window", "".join(script.text for script in window.findall("script")), path)
        for name in ("itemMain", "vehicleMain"):
            window = read_window(windows, name.replace("Main", "_main"))
            load_window(name, window)
            runtime.globals()[name].control_names = runtime.table_from(
                [c.get("name") for c in window.find("sheetdata") if c.get("name")])
        # A vehicle has one notes box, and it shows the field that is shared to chat
        tabs = [read_window(windows, tab.findtext("class")) for tab in read_window(windows, "vehicle").findall("tab")]
        assert [[name for name in ("notes", "text") if tab.find(f"sheetdata/*[@name='{name}']") is not None] for tab in tabs] == [[], ["notes"]]
    if suite in ("tests/effects.lua", "tests/effect_actions.lua", "tests/defense.lua", "tests/attack_result.lua"):
        load_manager(*core_tracker[-1])
    if suite == "tests/effect_actions.lua":
        load_manager("TokenManager", core_token, managers["TokenManager"])
        load_manager("ActorDisplayManager", core_actor_display, managers["ActorDisplayManager"])
        path = "campaign/scripts/image_record.lua"
        load_manager("mapImage", files[path], path)
    if suite == "tests/campaigns.lua":
        for source in core_tracker:
            load_manager(*source)
        runtime.globals().dataVersion = int(ET.fromstring(files["base.xml"]).get("release"))
    if suite in ("tests/defense.lua", "tests/attack_result.lua"):
        load_manager("ChatManager", core_chat, managers["ChatManager"])
        load_manager("OptionsManager", core_options, managers["OptionsManager"])
        runtime.globals().defenseStrings = strings_for(runtime, "attack_result_", "roll_result_", "ct_label_",
                                                      "defense_prompt_", "defense_message_", "damage_prompt_", "option_label_PROMPT", "option_label_AUTO",
                                                      "option_val_gurps_prompt", "injuryroll_",
                                                      "ct_defense_button_score", "ct_damage_", "ct_prompt_", "gurps_action_contest_")
        runtime.execute((ROOT / "tests/defense_world.lua").read_bytes(), name="@tests/defense_world.lua")
    if suite == "tests/ability_sequence.lua":
        runtime.globals().contestStrings = strings_for(runtime, "gurps_action_contest_", "ct_prompt_", "attack_result_sender", "attack_result_margin", "roll_result_")
        path = "ct/ct_entry_contest.xml"
        row = ET.fromstring(files[path]).find("windowclass[@name='ct_section_contestroll']/sheetdata")
        for button in ("clear", "roll"):
            code = row.findtext(f"*[@name='{button}']/script")
            load_manager("contest_tracker_" + button, code, path)
    if suite in ("tests/ability_sequence.lua", "tests/defense.lua"):
        prompt = ET.fromstring(files["utility/utility_prompt.xml"]).find("windowclass[@name='gurps_prompt']")
        runtime.globals().promptControls = runtime.table_from([c.get("name") for c in prompt.find("sheetdata")])
        templates = ET.fromstring(files["ct/template_ct_prompt.xml"])
        for name in ("previous", "next"):
            code = templates.findtext(f"template[@name='{name}_ct_prompt']/buttoncontrol/script")
            load_manager("prompt_" + name, code, "ct/template_ct_prompt.xml")
        buttons = prompt.findall("sheetdata/button_ct_prompt_defense")
        assert [b.get("name") for b in buttons] == ["dodge", "parry", "block"]
        assert all(b.find("invisible") is not None for b in buttons)
        assert prompt.findtext("sheetdata/windowlist[@name='weaponparries']/class") == "ct_listitem_weaponparry"
        assert prompt.findtext("sheetdata/scrollbar/target") == "weaponparries"
        # A fixed window clips the list even when the script requests more height.
        assert prompt.find("sizelimits/dynamic") is not None
        size = prompt.find("placement/size")
        assert size.attrib == prompt.find("sizelimits/minimum").attrib
        width, height = int(size.get("width")), int(size.get("height"))
        maximum = int(prompt.find("sizelimits/maximum").get("height"))
        frame = prompt.findtext("sheetdata/genericcontrol[@name='detailsframe']/bounds")
        left, top, right, bottom = map(int, frame.split(","))
        for button in ("undefended", "roll"):
            anchor = prompt.find(f"sheetdata/*[@name='{button}']/anchored")
            assert anchor.get("position") == "insidebottomright" and anchor.get("offset") == "39,30"
        assert prompt.find("sheetdata/button_ct_damage_action[@name='pass']/anchored/bottom").get("offset") == "-30"
        bounds = prompt.findtext("sheetdata/windowlist[@name='weaponparries']/bounds")
        x, y, end_x, end_y = map(int, bounds.split(","))
        assert x >= left + 16 and end_x <= right - 16 and end_y <= -30 - 20 - 5
        defense_height = maximum - 6 * 22
        assert defense_height + end_y >= y
        band_bottom = 46 + 28 + 1 + 8 + 44
        button_row = prompt.find("sheetdata/genericcontrol[@name='defense_row']/anchored")
        label_top = int(prompt.findtext("sheetdata/label[@name='label_parries']/bounds").split(",")[1])
        assert button_row.get("to") == "breakdown" and button_row.get("height") == "20"
        check_defense_buttons(button_row, buttons)
        assert band_bottom + int(button_row.find("top").get("offset")) + 20 < label_top < y
        runtime.globals().promptLayout = runtime.table_from(dict(
            width=width, height=height, defenseHeight=defense_height, maximum=maximum, listTop=y, listBottom=end_y))
        tracker = ET.fromstring(files["ct/ct_entry_defense.xml"])
        if suite == "tests/defense.lua":
            runtime.globals().gurpsManualEntry = files["utility/scripts/manualroll_entry_GURPS4e.lua"]
            host = ET.fromstring(files["ct/ct_host_entry.xml"])
            assert host.find(".//sub_ct_section_damagerolls[@name='sub_damagerolls']") is not None
            assert host.find(".//sub_ct_section_contestrolls[@name='sub_contestrolls']") is not None
            assert b"sub_contestrolls" not in files["ct/ct_client_entry.xml"]
            contest = ET.fromstring(files["ct/ct_entry_contest.xml"])
            contest_row = contest.find("windowclass[@name='ct_section_contestroll']/sheetdata")
            damage = ET.fromstring(files["ct/ct_entry_damage.xml"])
            damage_row = damage.find("windowclass[@name='ct_section_damageroll']/sheetdata")
            defense_row = tracker.find("windowclass[@name='ct_section_defense']/sheetdata")
            for row in (damage_row, defense_row, contest_row):
                for tag in ("frame_ct_section_content", "band_ct_prompt", "spacer_ct_section", "discard_ct_prompt",
                            "previous_ct_prompt", "position_ct_prompt", "next_ct_prompt"):
                    assert row.find(tag) is not None, tag
            for button, field in (("roll_ct_prompt[@name='roll']", "clear"),
                                  ("discard_ct_prompt[@name='clear']", "actors")):
                control = damage_row.find(button)
                anchor = control.find("anchored")
                assert anchor.get("to") == field and anchor.get("position") == "righthigh"
                assert int(anchor.get("offset")) == 8
                load_manager("tracker_" + control.get("name"), control.findtext("script"), "ct/ct_entry_damage.xml")
            assert damage_row.find("actors_ct_prompt[@name='actors']") is not None
            actors = templates.find("template[@name='actors_ct_prompt']/stringcontrol")
            assert actors.findtext("multilinespacing") == "20"
            assert -int(actors.find("anchored/right").get("offset")) == 5 + 82 + 132 + 2 * 8
            path = templates.find("template[@name='list_ct_roll_prompts']/list_ct_pending_actions/script").get("file")
            load_manager("tracker_defenses", files[path], path)
            load_manager("trackerDefense", files["ct/scripts/ct_defense.lua"], "ct/scripts/ct_defense.lua")
            runtime.globals().tracker_defenses.promptkind = runtime.table_from(["defense"])
        row = tracker.find("windowclass[@name='ct_listitem_weaponparry']")
        runtime.globals().parryRowScript = row.findtext("script")
        load_manager("parryButton", row.findtext("sheetdata/buttoncontrol[@name='roll']/script"), "ct/ct_entry_defense.xml")
        load_manager("defenseButton", tracker.findtext("template[@name='button_ct_prompt_defense']/button_ct_damage_action/script"), "ct/ct_entry_defense.xml")
        runtime.globals().contestDialog = files[prompt.find("script").get("file")]
        load_manager("prompt_undefended", prompt.findtext("sheetdata/undefended_ct_prompt/script"), "utility/utility_prompt.xml")
        load_manager("trackerUndefended", tracker.findtext(".//undefended_ct_prompt[@name='undefended']/script"), "ct/ct_entry_defense.xml")
        for button in ("roll", "pass"):
            code = prompt.findtext(f"sheetdata/button_ct_damage_action[@name='{button}']/script")
            load_manager("prompt_" + button, code, "utility/utility_prompt.xml")
    if suite == "tests/actions.lua":
        runtime.globals().rollStrings = strings_for(
            runtime, "roll_result_", "attack_result_margin", "reaction_", "ranged_result_", "damage_result_", "init_label", "char_select_")
    if suite == "tests/injury_rules.lua":
        runtime.globals().injuryStrings = strings_for(runtime, "injury_note_", "ct_damage_", "damage_note_", "damage_result_")
    if suite == "tests/effect_builder.lua":
        path = "utility/scripts/effect_builder_modifier_GURPS4e.lua"
        load_manager("modifierPanel", files[path], path)
        runtime.globals().builderStrings = strings_for(runtime, "effect_builder_", "effect_syntax_error_", "effect_message_mistake")
    if suite == "tests/effects.lua":
        layout = ET.fromstring(files["utility/utility_effects_GURPS4e.xml"])
        panel = layout.find("windowclass[@name='effectlist_preset_content']")
        group = panel.findtext("sheetdata/list_content_noscroll_top[@name='condition_groups']/class")
        grid = layout.find(f"windowclass[@name='{group}']/sheetdata/list_content_noscroll_top[@name='buttons']")
        assert grid.findtext("class") == "effect_preset_item"
        path = panel.find("script").get("file")
        load_manager("presetPanel", files[path], path)
        load_manager("corePresets", core_presets, "utility/scripts/effectlist_presets.lua")
        codes = runtime.table_from([core_ct_effect, files["utility/scripts/effect_GURPS4e.lua"]])
        runtime.eval(layered_loader)(load_manager, "trackerEffect", codes, "ct/ct_host_entry_section.xml")
        runtime.globals().presetItemScript = core_preset_item
        runtime.globals().groupTitles = strings_for(runtime, "effect_group_")
    if suite == "tests/ct_health.lua":
        for name, file in (("entry", "clientct_entry"), ("gm", "ct_entry"), ("trackerMenu", "ct_menu")):
            path = f"ct/scripts/{file}.lua"
            load_manager(name, files[path], path)
    if suite == "tests/ct_prompts.lua":
        runtime.globals().promptStrings = runtime.table_from(strings)
        templates = ET.fromstring(files["ct/template_ct_prompt.xml"])
        assert b"sub_injuryrolls" in files["ct/ct_host_entry.xml"]
        assert b"sub_injuryrolls" not in files["ct/ct_client_entry.xml"], "a player's tracker shows waiting injury checks"
        # Fantasy Grounds calculates controls in declaration order, including
        # anchor targets inherited from the shared prompt templates.
        sections = ET.fromstring(files["ct/template_ct_entry_section.xml"])
        shared = {t.get("name"): t[0] for t in [*templates.findall("template"), *sections.findall("template")]}

        def check_prompt_anchors(row, controls):
            seen = set()
            for control in row.find("sheetdata"):
                source = control
                while source is not None:
                    for anchor in source.findall("anchored"):
                        targets = [anchor.get("to")] + [edge.get("parent") for edge in anchor]
                        for target in filter(None, targets):
                            assert target in seen, (
                                f"{row.get('name')}: {control.get('name')} anchors to {target} before it is calculated"
                            )
                    source = controls.get(source.tag)
                seen.add(control.get("name"))

        path = templates.find("template[@name='list_ct_roll_prompts']/list_ct_pending_actions/script").get("file")
        for kind, xml, section in (("defense", "defense", "defense"), ("damage", "damage", "damageroll"),
                                   ("contest", "contest", "contestroll"), ("injury", "injuryroll", "injuryroll")):
            doc = ET.fromstring(files[f"ct/ct_entry_{xml}.xml"])
            controls = {**shared, **{t.get("name"): t[0] for t in doc.findall("template")}}
            for window in doc.findall("windowclass"):
                check_prompt_anchors(window, controls)
            queue = doc.find("template/list_ct_roll_prompts")
            assert queue.findtext("promptkind") == kind
            assert queue.findtext("class") == "ct_section_" + section
            load_manager(kind, files[path], path)
            row = doc.find(f"windowclass[@name='ct_section_{section}']")
            if kind == "defense":
                sheet = row.find("sheetdata")
                names = [c.get("name") for c in sheet]
                assert "parry_toggle" not in names
                assert names.index("defense_row") < names.index("dodge") < names.index("weaponparries") < names.index("undefended") < names.index("spacer")
                for name in ("defense_row", "weaponparries", "undefended"):
                    anchor = sheet.find(f"*[@name='{name}']/anchored")
                    assert anchor.get("to") == "anchor_section" and anchor.find("top").get("relation") == "relative"
                check_defense_buttons(sheet.find("*[@name='defense_row']/anchored"), sheet.findall("button_ct_prompt_defense"))
                anchor = sheet.find("*[@name='clear']/anchored")
                assert anchor.get("to") == "undefended" and anchor.get("position") == "lefthigh"
            row_path = row.find("script").get("file")
            load_manager(kind + "Row", files[row_path], row_path)
            runtime.globals()[kind + "Row"].names = runtime.table_from([e.get("name") for e in row.find("sheetdata")])
        dialog = ET.fromstring(files["utility/utility_prompt.xml"]).find("windowclass[@name='gurps_prompt']")
        check_prompt_anchors(dialog, shared)
        print("PASS tracker and player prompt controls anchor only to previously declared controls")
        for name in ("previous", "next"):
            code = templates.findtext(f"template[@name='{name}_ct_prompt']/buttoncontrol/script")
            load_manager(name + "Button", code, "ct/template_ct_prompt.xml")
        icons = ET.fromstring(files["graphics/graphics_GURPS4e.xml"])
        for name, width in (("roll90", 90), ("roll132", 132), ("undefended", 112)):
            for end in ("", "_down"):
                asset = icons.find(f"icon[@name='button_action_{name}{end}']")
                image = files[asset.get("file")]
                assert int.from_bytes(image[16:20], "big") == 2 * width and int.from_bytes(image[20:24], "big") == 40
    if suite == "tests/ct_damage.lua":
        tracker = ET.fromstring(files["ct/ct_host.xml"]).find("windowclass[@name='combattracker_host']")
        for size in ("placement/size", "sizelimits/minimum"):
            assert int(tracker.find(size).get("height")) >= 520, "Allow room for modifiers and injury override"
        runtime.globals().damageStrings = strings_for(runtime, "ct_damage_", "injury_note_", "button_apply")
        damage = ET.fromstring(files["ct/ct_entry_damage.xml"])
        row = damage.find("windowclass[@name='ct_section_damage']")
        for name, element in (("review", row), ("queue", damage.find("template[@name='sub_ct_section_damage']/list_ct_pending_actions"))):
            path = element.find("script").get("file")
            load_manager(name, files[path], path)
        runtime.globals().review.controls = runtime.table_from([e.get("name") for e in row.find("sheetdata")])
        modifier = damage.findtext("template[@name='combo_ct_damage_modifier']/combobox/script")
        for control in row.findall("sheetdata/combo_ct_damage_modifier"):
            name = control.attrib["name"] + "_combo"
            load_manager(name, modifier, "ct/ct_entry_damage.xml")
            runtime.globals()[name].choicefield = runtime.table_from([control.findtext("choicefield")])
        load_manager("flexible_checkbox", row.findtext("sheetdata/button_checkbox[@name='flexible']/script"), "ct/ct_entry_damage.xml")
        host = ET.fromstring(files["ct/ct_host_entry.xml"])
        assert host.find(".//sub_ct_section_damage[@name='sub_damage']") is not None
        templates = ET.fromstring(files["ct/template_ct_prompt.xml"])
        caption = templates.findtext("template[@name='button_ct_damage_action']/buttoncontrol/script")
        icons = ET.fromstring(files["graphics/graphics_GURPS4e.xml"])
        def check_damage_icons(button, key):
            width = int(button.find("anchored").get("width"))
            assets = [button.find("icon").get(state) for state in ("normal", "pressed")]
            if key == "modifiers":
                assert assets == ["button_action_modifiers", "button_action_modifiers_down"]
                assets.extend(["button_action_modifiers_open", "button_action_modifiers_open_down"])
            for asset in assets:
                image = files[icons.find(f"icon[@name='{asset}']").get("file")]
                assert int.from_bytes(image[16:20], "big") == 2 * width and int.from_bytes(image[20:24], "big") == 40

        for key in ("prevhit", "nexthit"):
            button = row.find(f"sheetdata/buttoncontrol[@name='{key}']")
            assert button.find("anchored").get("height") == "20"
            assert button.find("icon").get("normal") == "button_action_" + key
            assert button.find("icon").get("pressed") == "button_action_" + key + "_down"
            check_damage_icons(button, key)
            load_manager(key + "_button", button.findtext("script"), "ct/ct_entry_damage.xml")
        for key in ("apply", "discard", "modifiers", "restore"):
            button = row.find(f"sheetdata/*[@name='{key}']")
            if button.tag != "button_ct_damage_action":
                button = templates.find(f"template[@name='{button.tag}']/button_ct_damage_action")
            check_damage_icons(button, key)
            load_manager(key + "_button", caption, "ct/ct_entry_damage.xml")
            runtime.globals()[key + "_button"].labelres = runtime.table_from([button.findtext("labelres")])
    if suite == "tests/party_main.lua":
        runtime.globals().partyStrings = strings_for(runtime, "gurps_party_", "roll_tooltip_", "roll_result_", "attack_result_margin")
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
    if suite in ("tests/character_party.lua", "tests/combat_equipment.lua"):
        path = "campaign/template_char.xml"
        templates = ET.fromstring(files[path])
        load_manager("combat_toggle", templates.findtext(
            "template[@name='button_combat_section_toggle']/button_collapse_expand_toggle/script"), path)
        load_manager("combat_header", templates.findtext("template[@name='label_combat_section']//script"), path)
    if suite == "tests/combat_equipment.lua":
        runtime.globals().equipmentStrings = runtime.table_from(strings)
        load_manager("select_dialog", select_dialog, "utility/scripts/dialog_select.lua")
        defense = ET.fromstring(files["ct/ct_entry_defense.xml"])
        path = defense.find("windowclass[@name='ct_section_defense']/script").get("file")
        load_manager("ct_defense", files[path], path)
        for name in ("combat_contents", "combat_equipment_filter"):
            path = f"campaign/scripts/{name}.lua"
            load_manager(name, files[path], path)
        for name, row_name in (("actions", None), ("meleecombat", "meleeweapon"), ("rangedcombat", "rangedweapon"), ("defenses", "defense")):
            section = read_window(windows, f"common_list_{row_name or name}")
            assert section.find("sheetdata/label_combat_section[@name='header']") is not None
            assert section.find("sheetdata/button_combat_section_toggle[@name='section_toggle']") is not None
            load_window("section_" + name, section)
            runtime.globals()["section_" + name].control_names = runtime.table_from(
                [c.get("name") for c in section.find("sheetdata") if c.get("name")])
            if row_name:
                load_window("row_" + name, read_window(windows, "common_listitem_" + row_name))
        lists = []
        for name in sorted({e.get("name") for doc in documents(files.__getitem__).values() for e in doc.findall("windowclass")}):
            window = read_window(windows, name)
            # The tracker is read-only
            if not name.startswith("ct_") and window.find("sheetdata/*[@name='idelete_header']") is not None \
                    and window.find("sheetdata/*[@name='section_toggle']") is None:
                load_window("list_" + name, window)
                lists.append(runtime.globals()["list_" + name])
                lists[-1].window_name = name
        runtime.globals().heading_lists = runtime.table_from(lists)
        for sheet, prefix in (("char", "charsheet"), ("npc", "npc")):
            combat = ET.fromstring(files[f"campaign/record_{sheet}_combat.xml"])
            contents = combat.find(f"windowclass[@name='{prefix}_combat_contents']/sheetdata")
            sections = contents.findall("sub_content_top")
            assert [c.get("name") for c in sections] == ["meleecombat", "rangedcombat", "defenses", "actions"]
            assert sections[-1].findtext("class") == "common_list_actions" and contents.find("*[@name='actionmode']") is None
            for equipment, base in zip(sections[:3], ("meleeweapon", "rangedweapon", "defense")):
                name = equipment.findtext("class")
                assert combat.find(f"windowclass[@name='{name}']").get("copy") == "common_list_" + base
                script = combat.find(f"windowclass[@name='{name}']/sheetdata/*[@name='list']/script")
                if sheet == "char":
                    assert script.get("file") == "campaign/scripts/combat_equipment_filter.lua"
                else:
                    assert script is None
    if suite == "tests/character_party.lua":
        runtime.globals().actionStrings = strings_for(
            runtime, "gurps_action_", "gurps_sequence_", "library_recordtype_single_", "gurps_party_attribute"
        )
        xml = "campaign/record_char_actions.xml"
        actions = ET.fromstring(files[xml])
        compact = actions.find("windowclass[@name='gurps_sheet_action_icons']")
        icon_list = compact.find("sheetdata/list_gurps_configured_steps[@name='icons']")
        assert icon_list.findtext("class") == "gurps_action_icon"
        assert icon_list.find("columns").get("fillwidth") == "true"
        assert icon_list.find("anchored/top").get("relation") == "relative"
        assert compact.find("sheetdata/button_run_action[@name='run']") is not None
        assert actions.find("windowclass[@name='gurps_action_icon']/sheetdata/button_gurps_action[@name='execute']") is not None
        load_manager("sheet_icons", compact.findtext("script"), xml)
        configured = actions.find("template[@name='list_gurps_configured_steps']/list_gurps_action_parts")
        load_manager("configured_steps", configured.findtext("script"), xml)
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
        sheet_row = "campaign/scripts/char_sheet_action_row.lua"
        load_manager("sheet_row", files[sheet_row], sheet_row)

        def check_ability_buttons(item, arrow):
            # Right-anchored buttons are declared in reverse visual order.
            order = ["name", arrow, "button_roll", "imodifier"]
            assert [c.get("name") for c in item if c.get("name") in order] == order[::-1]
            for left, right in zip(order, order[1:]):
                assert item.find(f"*[@name='{left}']/tabtarget").get("next") == right
                assert item.find(f"*[@name='{right}']/tabtarget").get("prev") == left

        def check_framed_action_dropdown(item):
            dropdown = item.find("sub_content_section_top[@name='actioneditor']")
            assert dropdown is not None and dropdown.find("invisible") is not None
            names = [c.get("name") for c in item]
            assert names.index("actioneditor") < names.index("spacer_bottom")

        for name in ("charsheet_trait_item", "char_skill", "char_power", "char_other", "npc_listitem_ability"):
            window = read_window(windows, name)
            item = window.find("sheetdata")
            assert item.find("button_sheet_actions[@name='iactions']") is not None
            check_framed_action_dropdown(item)
            assert item.find("*[@name='actionicons']") is None
            assert window.find("script").get("file") == sheet_row
            if name != "charsheet_trait_item":
                check_ability_buttons(item, "iactions")
        spell_path = "campaign/record_char_sub_ability_spells.xml"
        spells = ET.fromstring(files[spell_path])
        window = read_window(windows, "char_spell")
        spell = window.find("sheetdata")
        assert window.find("script").get("file") == sheet_row
        assert spell.find("button_sheet_actions") is None
        assert spell.findtext("*[@name='idetails']/target") == "details"
        check_ability_buttons(spell, "idetails")
        assert spell.find("*[@name='actionicons']") is None
        npc = read_window(windows, "npc_main")
        load_window("npc_main", npc)
        for control in ("sub_content_top[@name='actioneditor']", "button_sheet_actions[@name='iactions']"):
            assert npc.find("sheetdata/" + control) is not None
        assert npc.find("sheetdata/*[@name='actionicons']") is None
        details = spell.find("sub_content_section_top[@name='details']")
        panel = spells.find(f"windowclass[@name='{details.findtext('class')}']")
        assert panel.find("sheetdata/sub_content_top[@name='actioneditor']") is not None
        load_manager("spell_details_control", details.findtext("script"), spell_path)
        load_manager("spell_details", panel.findtext("script"), spell_path)
        assert actions.find("windowclass[@name='gurps_sheet_action_editor']//button_checkbox[@name='showincombat']") is not None
        editor = actions.find("windowclass[@name='gurps_sheet_action_editor']/sheetdata")
        assert actions.find("windowclass[@name='gurps_action_editor']//button_stringcycler[@name='seqtarget']") is None
        assert actions.find("template[@name='button_action_recipient']//sourceless") is not None
        assert editor.find("*[@name='importsettings']") is None
        assert actions.find("windowclass[@name='gurps_imported_settings']") is None
        linked = actions.find("windowclass[@name='gurps_linked_action']/sheetdata")
        assert linked.find("*[@name='idelete']").get("merge") == "delete"
        # New controls in a copied class otherwise follow the inherited arrow.
        names = [c.get("name") for c in read_window(windows, "gurps_linked_action").find("sheetdata")]
        assert names.index("idelete_spacer") < names.index("source_name") < names.index("isteps")
        assert linked.find("*[@name='isteps']/anchored").get("to") == "source_name"
        assert linked.find("*[@name='abilityroll']").get("insertbefore") == "icons"
        assert linked.find("button_action_ability_roll[@name='abilityroll']") is not None
        assert actions.find("template[@name='button_action_ability_roll']/buttoncontrol/rollable_button_linkedability") is not None
        tracker = ET.fromstring(files["ct/ct_host_entry_section.xml"])
        npc_combat = tracker.find("windowclass[@name='ct_section_combat_npc']/sheetdata")
        npc_actions = npc_combat.find("*[@name='actions']")
        assert npc_actions.find("includestandalone") is not None and npc_actions.find("hideonempty") is not None
        assert npc_actions.find("readonly") is not None and npc_actions.findtext("sortby/control") == "source_name"
        assert npc_actions.find("script").get("file") == "campaign/scripts/combat_linked_actions.lua"
        assert npc_actions.find("frame") is None and len(npc_actions.findall("child")) == 2
        assert npc_actions.findtext("child/backcolor") == "1A40301E"
        action_row = tracker.find(f"windowclass[@name='{npc_actions.findtext('class')}']")
        assert action_row.get("copy") is None
        assert action_row.find("script").get("file") == "campaign/scripts/combat_action.lua"
        controls = action_row.find("sheetdata")
        assert action_row.find("frame") is None and controls.find("frame_modecard_header") is None
        names = [c.get("name") for c in controls]
        # Fantasy Grounds needs each anchor calculated before the control that uses it.
        # updateRun can also anchor the ability roll and icons to preceding buttons.
        order = ["source_name", "isteps", "run", "abilityroll", "icons", "editor"]
        assert [name for name in names if name in order] == order
        assert controls.find("*[@name='source_name']/readonly") is not None
        arrow = controls.find("button_listitem_isection_right[@name='isteps']")
        assert arrow.find("anchored").get("to") == "source_name" and arrow.findtext("target") == "editor"
        assert controls.find("*[@name='run']/anchored").get("to") == "isteps"
        assert controls.find("*[@name='abilityroll']/anchored").get("to") == "isteps"
        assert controls.find("button_action_ability_roll[@name='abilityroll']") is not None
        icons = controls.find("list_gurps_configured_steps[@name='icons']")
        assert icons.find("anchored/left").get("parent") == "isteps"
        icon = actions.find(f"windowclass[@name='{icons.findtext('class')}']")
        assert icon.get("copy") == "gurps_action_icon"
        # A single line of icons should occupy the same height as a collapsed weapon.
        bounds = actions.findtext("windowclass[@name='gurps_action_icon']/sheetdata/*[@name='execute']/bounds")
        _, top, _, height = map(int, bounds.split(","))
        bottom = int(icon.find("margins").get("control").split(",")[-1])
        minimum = int(icons.find("anchored/sizelimits/minimum").get("height"))
        row_height = max(minimum, top + height + bottom) + int(controls.find("*[@name='spacer_bottom']/anchored").get("height"))
        for kind in ("melee", "ranged"):
            parts = read_window(windows, f"common_listitem_{kind}weapon").find("sheetdata")
            assert row_height == int(parts.find("*[@name='spacer_section']/anchored").get("height")) + spacer_height
        panel = controls.find("sub_content_section_top[@name='editor']")
        assert panel.find("invisible") is not None
        steps = tracker.find(f"windowclass[@name='{panel.findtext('class')}']/sheetdata")
        assert steps.findtext("list_gurps_configured_steps[@name='list']/class") == "gurps_ability_action"
        # The heading, the opening roll and the steps follow each other down the panel.
        for panel_steps in (steps, actions.find("windowclass[@name='gurps_action_editor']/sheetdata")):
            names = [c.get("name") for c in panel_steps]
            assert names.index("label_steps") + 1 == names.index("opening") == names.index("list") - 1
            assert panel_steps.find("*[@name='label_steps']/static").get("textres") == "gurps_action_steps"
            assert panel_steps.find("sub_action_opening[@name='opening']") is not None
            for name in ("label_steps", "list"):
                anchored = panel_steps.find(f"*[@name='{name}']/anchored")
                assert anchored.get("to") == "contentanchor" and anchored.find("top").get("relation") == "relative"
        opening = actions.find("windowclass[@name='gurps_action_opening']/sheetdata")
        names = [c.get("name") for c in opening]
        assert names.index("more") < names.index("execute") < names.index("kind") < names.index("title")
        assert not {"idelete", "moveup", "movedown", "name"} & set(names)
        opening_details = actions.find("windowclass[@name='gurps_action_opening_details']")
        load_manager("opening_details", opening_details.findtext("script"), xml)
        load_manager("opening_control", actions.find("template[@name='sub_action_opening']//script").text, xml)
        ranges = [w.find("sheetdata/button_action_range[@name='rollrange']") for w in (
            opening_details, *(actions.find(f"windowclass[@name='{n}']") for n in ("gurps_action_step_details", "gurps_action_add")))]
        # "Speed/Range Table" is 146 pixels wide.
        assert all(int(c.find("anchored").get("width")) >= 150 for c in ranges)
        assert [c.find("sourceless") is not None for c in ranges] == [False, False, True]
        # The setting for a shared roll follows Range. "One roll for all targets" is 133 pixels wide beside it and 177 in the form.
        for name, offset, width in (("opening_details", (28, 0), 140), ("step_details", (28, 0), 140), ("add", (0, 37), 180)):
            parts = actions.find(f"windowclass[@name='gurps_action_{name}']/sheetdata")
            names = [c.get("name") for c in parts]
            assert names.index("rollrange") < names.index("rollshared") < names.index("rollshared_label")
            x, y = map(int, parts.find("*[@name='rollrange']/anchored").get("offset").split(","))
            box = [int(v) for v in parts.findtext("*[@name='rollshared']/bounds").split(",")]
            label = [int(v) for v in parts.findtext("*[@name='rollshared_label']/bounds").split(",")]
            assert box[1] == label[1] == y + offset[1] and box[0] == (x if offset[1] else x + 166) and label[2] >= width
            assert parts.find("*[@name='rollshared_label']/static").get("textres") == "gurps_action_shared"
        form = actions.find("windowclass[@name='gurps_action_add']")
        lowest = max(int(c.findtext("bounds").split(",")[1]) for c in form.find("sheetdata") if c.findtext("bounds"))
        # The rows start 55 pixels down, 15 below the top of the form.
        assert lowest + 20 < 40 + int(form.find("sheetdata/*[@name='form']/anchored").get("height"))
        assert int(form.find("placement/size").get("height")) - int(form.find("sheetdata/*[@name='form']/anchored").get("height")) == 122
        load_manager("draft_range", form.findtext("sheetdata/*[@name='rollrange']/script"), xml)
        modes = actions.find("template[@name='button_action_range']/button_stringcycler/parameters")
        assert modes.findtext("values").split("|") == ["yard", "table"]
        assert modes.findtext("labelsres").split("|") == ["gurps_action_range_yard", "gurps_action_range_table"]
        assert steps.find("*[@name='list_iadd']") is None
        load_manager("ct_arrow", ET.fromstring(files["campaign/template_campaign.xml"]).findtext(
            "template[@name='button_listitem_isection_right']//script"), "campaign/template_campaign.xml")
        runtime.globals().ct_arrow.target = runtime.table_from([arrow.findtext("target")])
        section = actions.find("windowclass[@name='common_list_actions']/sheetdata")
        assert section.find("*[@name='add_ability']") is None and section.find("*[@name='list_iadd']") is not None
        action_list = section.find("*[@name='list']")
        assert action_list.findtext("datasource") == ".combat.actionlist"
        assert action_list.findtext("sortby/control") == "name"
        row = actions.find("windowclass[@name='gurps_combat_action']/sheetdata")
        # Both PC and NPC Combat tabs use the same standalone and linked row spacing as the tracker.
        assert action_list.findtext("class") == "gurps_combat_action"
        assert section.findtext("*[@name='linked']/class") == "gurps_linked_action"
        assert actions.find("windowclass[@name='gurps_linked_action']").get("copy") == "gurps_combat_action"
        assert linked.find("*[@name='icons']") is None and linked.find("*[@name='spacer_bottom']") is None
        assert row.findtext("*[@name='icons']/class") == icons.findtext("class")
        assert int(row.find("*[@name='icons']/anchored/sizelimits/minimum").get("height")) == minimum
        assert row.find("*[@name='spacer_bottom']/anchored").get("height") == controls.find("*[@name='spacer_bottom']/anchored").get("height")
        run = actions.find("template[@name='button_run_action']/buttoncontrol")
        assert run.find("icon").get("normal") == "button_action_execute" and run.find("invisible") is not None
        assert actions.find("windowclass[@name='gurps_sheet_action_editor']//button_run_action[@name='run']") is not None
        assert row.find("*[@name='isteps']/target").text == "editor"
        assert row.find("*[@name='isteps']/anchored").get("to") == "name"
        assert row.find("button_run_action[@name='run']/anchored").get("to") == "isteps"
        assert row.find("*[@name='icons']/anchored/left").get("parent") == "isteps"
        picker = actions.find("template[@name='combo_action_rollkind']/comboboxc/script").get("file")
        choice = actions.findtext("template[@name='combo_action_rollchoice']/comboboxc/script")
        contest_picker = actions.find("template[@name='combo_action_contestkind']/comboboxc/script").get("file")
        contest_choice = actions.findtext("template[@name='combo_action_contestchoice']/comboboxc/script")
        assert actions.find("template[@name='label_action_rolltarget']/stringcontrol/readonly") is not None
        for template, control in (("button_action_rollcap", "buttonc_checkbox"), ("number_action_rollcap", "basicnumberc")):
            xml_control = actions.find(f"template[@name='{template}']/{control}")
            assert xml_control.find("tooltip").get("textres") == "gurps_action_roll_cap_hint"
            load_manager(template, xml_control.findtext("script"), xml)
        assert actions.findtext("template[@name='number_action_rollcap']/basicnumberc/min") == "1"
        assert actions.find("template[@name='string_action_duration']/basicstringc") is not None
        modes = actions.find("template[@name='button_action_contest_mode']/button_stringcycler/parameters")
        assert modes.findtext("defaultlabelres") == "gurps_action_contest_quick"
        assert modes.findtext("values").split("|") == ["resist", "regular"]
        assert modes.findtext("labelsres").split("|") == ["gurps_action_contest_" + mode for mode in ("resist", "regular")]
        conditions = []
        for name in ("gurps_action_add", "gurps_action_step_details"):
            step = actions.find(f"windowclass[@name='{name}']/sheetdata")
            controls = {c.get("name") for c in step if c.get("name")}
            assert {"expression", "rollkind", "rollchoice", "rollmod", "rolltarget", "duration", "condition", "when_label"} <= controls
            assert "level" not in controls
            assert step.find("button_action_rollcap[@name='rollcapenabled']") is not None
            assert step.find("number_action_rollcap[@name='rollcap']") is not None
            assert step.find("*[@name='rollcap_label']/static").get("textres") == "gurps_action_contest_cap"
            assert {"contestmode", "contestmod", "contestmode_label", "contestmod_label"} <= controls
            assert step.find("*[@name='contestcap_label']/static").get("textres") == "gurps_action_contest_cap"
            assert step.find("buttonc_checkbox[@name='contestcapenabled']") is not None
            assert step.findtext("basicnumberc[@name='contestcap']/min") == "1"
            assert step.find("*[@name='contestmode']/sourceless") is not None
            duration = step.find("string_action_duration[@name='duration']")
            assert duration is not None and "duration_label" in controls
            if name == "gurps_action_step_details":
                mode = step.find("*[@name='contestmode']/anchored")
                assert 320 + int(mode.find("right").get("offset")) - int(mode.find("left").get("offset")) >= 122
                for suffix in ("cap_label", "capenabled", "cap"):
                    assert step.findtext(f"*[@name='contest{suffix}']/bounds") == step.findtext(f"*[@name='roll{suffix}']/bounds")
                load_manager("saved_duration", duration.findtext("script"), xml)
                for field in ("contestmode", "contestcapenabled", "contestcap"):
                    load_manager("saved_" + field, step.findtext(f"*[@name='{field}']/script"), xml)
            prefix = "draft" if name == "gurps_action_add" else "saved"
            for suffix in ("kind", "choice"):
                assert step.find(f"combo_action_contest{suffix}[@name='contest{suffix}']") is not None
                assert step.find(f"*[@name='contest{suffix}']/anchored").attrib == step.find(f"*[@name='roll{suffix}']/anchored").attrib
            load_manager(prefix + "_contestkind", select_base + b"\n" + files[contest_picker], contest_picker)
            load_manager(prefix + "_contestchoice", select_base + b"\n" + contest_choice.encode(), xml)
            load_manager(prefix + "_picker", select_base + b"\n" + files[picker], picker)
            load_manager(prefix + "_choice", select_base + b"\n" + choice.encode(), xml)
            conditions.append(step.findtext("*[@name='condition']/parameters/values"))
            for field in ("expiration", "unit", "initsource"):
                control = step.find(f"*[@name='{field}']")
                assert (control.find("sourceless") is not None) == (name == "gurps_action_add")
            assert step.find("button_action_effect_builder") is not None
            assert step.find("button_action_recipient[@name='seqtarget']") is not None
        assert conditions == ["success|failure|tie|manual"] * 2
        assert "contest" in actions.findtext("windowclass[@name='gurps_action_add']//comboboxc[@name='kind']/parameters/values").split("|")
        path = "utility/scripts/effect_builder_GURPS4e.lua"
        load_manager("action_builder", files[path], path)
        for name in ("combat_action", "combat_action_editor", "combat_action_opening", "ability_action", "campaign_rollable",
                     "combat_action_list", "combat_action_add", "combat_action_fields", "combat_linked_actions"):
            path = f"campaign/scripts/{name}.lua"
            load_manager(name, files[path], path)
        codes = runtime.table_from([*core_number, files["campaign/scripts/campaign_rollable.lua"]])
        runtime.eval(layered_loader)(load_manager, "tracker_number", codes, "ct/template_ct_entry_section.xml")
    runtime.execute((ROOT / "tests/presentation.lua").read_bytes(), name="@tests/presentation.lua")
    if suite == "tests/char_abilities.lua":
        path = "campaign/scripts/campaign_rollable.lua"
        load_manager("campaign_rollable", files[path], path)
        for name in ("skill", "spell", "power", "other"):
            for window in (f"char_{name}", f"ability_{name}_main"):
                assert read_window(windows, window).findtext("sheetdata/*[@name='points']/min") == "0", window
        record = ET.fromstring(files["campaign/record_ability.xml"])
        runtime.globals().abilityFields = runtime.table_from(
            {"name": True, **{e.get("name"): True for e in record.iter() if e.get("name")}})
    runtime.globals().loadedForCase = repeat
    if repeat:
        # The first load has already reported the checks outside cases.
        runtime.execute("print = function() end")
    runtime.execute((ROOT / suite).read_bytes(), name="@" + suite)
    runtime.globals().checkDisplayErrors()
    return runtime.globals()


failures = []


def attempt(label, action, *values):
    try:
        return action(*values)
    except Exception as error:
        failures.append(label)
        detail = error if isinstance(error, LuaError) else traceback.format_exc()
        print(f"FAIL {label}\n{detail}", flush=True)


def run_case(suite, index):
    # A new runtime for each case, so nothing carries over from the one before.
    lua_globals = load_suite(suite, repeat=True)
    lua_globals.cases[index].run()
    lua_globals.checkDisplayErrors()
    print("PASS", lua_globals.cases[index].name, flush=True)


selected = [suite for suite in SUITES if not args.suite or Path(suite).stem in args.suite]
for suite in selected:
    loaded = attempt(suite, load_suite, suite)
    for index, case in loaded.cases.items() if loaded else ():
        attempt(f"{suite}: {case.name}", run_case, suite, index)
if failures:
    sys.exit("\n".join([f"{len(failures)} failed:", *failures]))
