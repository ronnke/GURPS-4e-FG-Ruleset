"""Static checks shared by the working tree and the packaged ruleset."""
import re
import xml.etree.ElementTree as ET

RUNTIME_DIRS = ("campaign", "ct", "desktop", "graphics", "ps", "scripts", "strings", "utility")
# Fantasy Grounds does not allow HTML files in a pak, so license.html stays out.
ROOT_FILES = ("base.xml", "gameelements.xml", "Info.txt", "license.txt", "logo.png")
BUILTINS = {
    "buttoncontrol", "buttonfield", "chatwindow", "genericcontrol", "imagecontrol",
    "numberfield", "stringcontrol", "stringfield", "subwindow", "windowlist",
}


def documents(read):
    docs = {}

    def visit(path):
        if path in docs:
            return
        root = docs[path] = ET.fromstring(read(path))
        for include in root.findall("includefile"):
            visit(include.attrib["source"])

    visit("base.xml")
    return docs


def window_classes(docs):
    """List every definition of each window class. A joined class adds to the one before it."""
    classes = {}
    for root in docs:
        for e in root.findall("windowclass"):
            if e.get("merge") != "join":
                classes[e.get("name")] = []
            classes.setdefault(e.get("name"), []).append(e)
    return classes


def read_window(classes, name):
    """Return a window with the scripts and controls of the windows it copies, the first copied one first."""
    window = ET.Element("windowclass", name=name)
    controls = []
    for source in classes[name]:
        if source.get("copy"):
            base = read_window(classes, source.get("copy"))
            controls = list(base.find("sheetdata"))
            window.extend(e for e in base if e.tag != "sheetdata")
        window.extend(e for e in source if e.tag != "sheetdata")
        for control in source.findall("sheetdata/*"):
            names = [c.get("name") for c in controls]
            key, before = control.get("name"), control.get("insertbefore")
            if key and key in names:
                index = names.index(key)
                inherited = controls[index]
                if inherited.tag != control.tag:
                    raise AssertionError(f"{name}: {key} is a {inherited.tag} in the window it copies, not a {control.tag}")
                if control.get("merge") == "delete":
                    del controls[index]
                    continue
                merged = ET.Element(control.tag, {**inherited.attrib, **control.attrib})
                changed = {e.tag for e in control}
                merged.extend([e for e in inherited if e.tag not in changed])
                merged.extend(control)
                controls[index] = merged
            elif control.get("merge") == "delete":
                raise AssertionError(f"{name}: nothing to delete named {key}")
            elif before:
                if before not in names:
                    raise AssertionError(f"{name}: {key} goes before the missing control {before}")
                controls.insert(names.index(before), control)
            else:
                controls.append(control)
    ET.SubElement(window, "sheetdata").extend(controls)
    return window


def validate(files, core, compile_lua):
    """Use case-sensitive paths even when checking a Windows checkout."""
    read = files.__getitem__
    docs = documents(read)
    layers = [*documents(core.read).values(), *docs.values()]
    available = set(files) | set(core.namelist())
    referenced = set(docs)
    managers = [e.attrib["name"] for e in docs["base.xml"].findall("script")]
    if len(set(managers)) != len(managers):
        raise AssertionError("Duplicate manager registration")

    def names(tag):
        return {e.get("name") for root in layers for e in root.findall(tag)}

    controls = names("template") | BUILTINS
    classes = names("windowclass")
    icons = names("icon")
    strings = names("string")
    used_strings = set()

    for path, root in docs.items():
        for e in root.iter():
            for attr in ("file", "logo", "bitmap"):
                if e.get(attr):
                    referenced.add(e.get(attr))
            if e.tag == "bitmap" and e.text:
                referenced.add(e.text.strip())
            if e.tag == "class" and e.text and e.text.strip() not in classes:
                raise AssertionError(f"{path}: unknown window class {e.text}")
            if e.tag == "static" and re.search("[A-Za-z]", e.text or ""):
                raise AssertionError(f"{path}: label text {e.text} belongs in the strings file")
            if "cycler" in e.tag and e.find("tooltip") is not None:
                raise AssertionError(f"{path}: a cycler shows only tooltipsres and defaulttooltipres, not the tooltip of {e.tag}")
            if e.tag == "windowclass" and e.get("copy") and e.get("copy") not in classes:
                raise AssertionError(f"{path}: unknown base window class {e.get('copy')}")
            if e.tag in ("sheetdata", "template"):
                control_names = set()
                for control in e:
                    if control.tag not in controls:
                        raise AssertionError(f"{path}: unknown control {control.tag}")
                    name = control.get("name")
                    if name:
                        if name in control_names:
                            raise AssertionError(f"{path}: duplicate control {name}")
                        control_names.add(name)
            for key, value in (*e.items(), (e.tag, (e.text or "").strip())):
                if key in ("textres", "nameres", "tooltipres", "tabres", "labelres", "labelsres",
                           "tooltipsres", "defaultlabelres", "defaulttooltipres"):
                    used_strings.update(part for part in value.split("|") if part)
                if e.tag == "cursor":
                    if value and value not in ("hand", "arrow"):
                        raise AssertionError(f"{path}: unknown cursor {value}")
                elif key in ("icon", "normal", "pressed", "hover", "disabled") and value and value not in icons:
                    raise AssertionError(f"{path}: unknown icon {value}")
            if e.tag == "script" and e.text and e.text.strip():
                compile_lua(e.text, path)
                used_strings.update(literal_strings(e.text))

    windows = window_classes(layers)
    for root in docs.values():
        for e in root.findall("windowclass"):
            read_window(windows, e.get("name"))
    check_rollable_cursors(layers, docs)

    for path in files:
        if path.endswith(".lua"):
            code = read(path)
            compile_lua(code, path)
            source = code.decode("utf-8-sig")
            used_strings.update(literal_strings(source))
            unknown = set(re.findall(r'"(action_\w+)"', source)) - icons
            if unknown:
                raise AssertionError(f"{path}: unknown icons {sorted(unknown)}")
        if path.endswith((".xml", ".lua")) and path not in referenced:
            raise AssertionError(f"Unreferenced ruleset file {path}")
    if referenced - available:
        raise AssertionError(f"Missing files {sorted(referenced - available)}")
    if used_strings - strings:
        raise AssertionError(f"Missing strings {sorted(used_strings - strings)}")
    return f"{len(managers)} managers, {len(docs)} XML files, {len(used_strings)} string resources"


def check_rollable_cursors(layers, docs):
    """A rollable number uses CoreRPG's rollable tag. Any other rollable control sets the hand itself."""
    templates = {e.get("name"): e[0] for root in layers for e in root.findall("template") if len(e)}
    for path, root in docs.items():
        for control in (e for sheet in root.iter("sheetdata") for e in sheet):
            settings, base = list(control), control
            while base.tag in templates:
                base = templates[base.tag]
                settings.extend(base)
            tags = {e.tag for e in settings}
            if "button_run_action" != control.tag and not any(tag.startswith("rollable_") for tag in tags):
                continue
            hand = any(e.tag == "cursor" and e.get("hover") == "hand" for e in settings)
            number = base.tag in ("numberfield", "numbercontrol")
            if hand == number or ("rollable" in tags) != number:
                raise AssertionError(f"{path}: {control.get('name')} has no hand pointer or sets it twice")


def literal_strings(source):
    return re.findall(r'Interface[.]getString[(]"([^"]+)"[)]', source)
