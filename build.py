#!/usr/bin/env python3
"""Builds the Roku app and the Home Assistant automations from settings.json.

    python3 build.py                     uses settings.json, writes to output/
    python3 build.py other.json out2     another settings file and folder, such as for a second Roku

Needs Python 3.8 or later and nothing else. Nothing is sent anywhere.
"""
import json, pathlib, re, sys, zipfile

HERE = pathlib.Path(__file__).resolve().parent
ORANGE, GOLD, RED, LILAC, BLUE, PEACH = "#FF9900", "#FFCC66", "#E7885F", "#CC99CC", "#9999FF", "#FFCC99"
COLORS = {"orange": ORANGE, "gold": GOLD, "red": RED, "lilac": LILAC, "blue": BLUE, "peach": PEACH}
W, H, GAP, STEP = 284, 62, 12, 74      # button size and spacing
LEFT, MIDDLE, RIGHT = 60, 652, 1264    # the three columns
problems = []


def bad(text):
    problems.append(text)


def entity(value, where, kinds=(), optional=False):
    """Checks that a setting looks like an entity ID, such as light.kitchen."""
    if optional and not value:
        return ""
    if not isinstance(value, str) or not re.fullmatch(r"[a-z0-9_]+\.[a-z0-9_]+", value):
        bad(f"{where}: {value!r} is not an entity ID, such as light.kitchen")
        return "x.x"
    if kinds and value.split(".")[0] not in kinds:
        bad(f"{where}: {value} should start with {' or '.join(k + '.' for k in kinds)}")
    return value


def rows(cfg, key, most):
    """Returns a list from the settings, and complains if it doesn't fit on the screen."""
    value = cfg.get(key) or []
    if not isinstance(value, list):
        bad(f"{key}: should be a list in [ ]")
        return []
    if len(value) > most:
        bad(f"{key}: has {len(value)} items, but only {most} fit on the screen")
    return value


def named(cfg, key, most, longest=22):
    good = []
    for n, item in enumerate(rows(cfg, key, most), 1):
        if not isinstance(item, dict) or not item.get("name"):
            bad(f"{key}, item {n}: needs a name")
            continue
        if len(item["name"]) > longest:
            bad(f"{key}: the name {item['name']!r} is longer than {longest} characters")
        good.append(item)
    return good


def build_layout(s):
    """Places everything on the 1920 x 1080 screen. The app draws exactly this."""
    lay = {"frames": [], "texts": [], "pills": [], "cameras": []}

    def text(t, x, y, w, color, size, key="", align="left", lines=1):
        lay["texts"].append(dict(text=t, x=x, y=y, w=w, color=color, size=size, key=key, align=align, lines=lines))

    def frame(image, x, y, w, h, color, title=None):
        lay["frames"].append(dict(image=image, x=x, y=y, w=w, h=h, color=color))
        if title:
            text(title, x + 40, y + 20, w - 50, color, 30)

    def group(title, x, y, items):
        if items:
            text(title, x + 6, y, 560, LILAC, 30)
        for i, item in enumerate(items):
            lay["pills"].append(dict(item, x=x + (i % 2) * (W + GAP), y=y + 46 + (i // 2) * STEP, w=W, h=H))

    frame("header", 60, 36, 1800, 96, LILAC)
    text(s["title"], 214, 74, 900 if not s["weather"] else 540, ORANGE, 36, "header")
    text("", 1100, 64, 480, LILAC, 30, "weather", "right")
    text("", 1600, 58, 254, PEACH, 56, "time", "right")
    if s["camera"]:
        frame("camframe", LEFT, 150, 560, 392, BLUE, "CAMERAS")
        lay["cameras"].append(dict(kind="doorbell", name=s["camera_name"], x=100, y=214, w=504, h=284))
        text(s["camera_name"], 100, 502, 504, PEACH, 24)
    if s["people"]:
        frame("locations", LEFT, 558, 560, 268, BLUE, "LOCATIONS")
        text("", 264, 584, 340, PEACH, 22, "people", "right")
        lay["map"] = dict(x=100, y=626, w=504, h=190)
    if s["notes"]:
        frame("uniform", LEFT, 842, 560, 194, LILAC, s["notes_title"])
        text("", 100, 902, 512, PEACH, 22, "uniform", lines=4)
    if s["weather"]:
        for i in range(3):
            text("", 760 + i * 200, 62, 190, PEACH, 26, f"f{i}top")
            text("", 760 + i * 200, 98, 190, LILAC, 20, f"f{i}sky")

    group("QUICK ACTIONS", MIDDLE, 146, s["actions"])
    group("LIGHTS", MIDDLE, 414, s["lights"])
    if s["calendars"]:
        frame("calendar", MIDDLE, 756, 580, 202, LILAC, "UPCOMING")
        for i in range(4):
            text("", MIDDLE + 40, 818 + i * 33, 158, ORANGE, 24, f"ev{i}when")
            text("", MIDDLE + 204, 818 + i * 33, 362, PEACH, 24, f"ev{i}what")
    home = dict(name="ROKU HOME", color=BLUE, service="script/turn_on", data=dict(entity_id=s["script"]))
    lay["pills"].append(dict(home, x=MIDDLE, y=966, w=W, h=H))
    if s["voice"]:
        lay["pills"].append(dict(name="HOLD OK TO TALK", color=GOLD, voice=True, x=MIDDLE + W + GAP, y=966, w=W, h=H))

    group("APPS", RIGHT, 146, s["apps"])
    group("SHADES", RIGHT, 340, s["shades"])
    if s["doors"]:
        frame("doors", RIGHT, 544, 596, 272, BLUE, "DOORS")
        for i, (name, e) in enumerate(s["doors"]):
            x, y = RIGHT + 40 + (i % 2) * 280, 612 + (i // 2) * 39
            text(name, x, y, 170, PEACH, 24)
            text("...", x + 160, y, 100, LILAC, 24, e, "right")
    if s["playing"]:
        frame("playing", RIGHT, 830, 596, 186, ORANGE, "NOW PLAYING")
        text("", RIGHT + 40, 896, 540, PEACH, 24, "playing", lines=3)
    return lay


def read_settings(cfg):
    """Turns settings.json into checked values."""
    s = {}
    s["url"] = str(cfg.get("home_assistant_url", "")).rstrip("/")
    if not re.fullmatch(r"https?://[^/\s]+", s["url"]):
        bad("home_assistant_url: should look like http://192.168.1.50:8123, with nothing after it")
    s["app_title"] = cfg.get("title") or "Home Operations"
    if len(s["app_title"]) > 16 or "\n" in s["app_title"]:
        bad("title: should be 16 characters or fewer")
    s["title"] = s["app_title"].upper()

    roku = cfg.get("roku") or {}
    s["roku"] = entity(roku.get("media_player"), "roku, media_player", ["media_player"])
    name = s["roku"].split(".")[1]
    s["sensor"] = entity(roku.get("active_app_sensor") or f"sensor.{name}_active_app", "roku, active_app_sensor", ["sensor"])
    s["remote"] = entity(roku.get("remote") or f"remote.{name}", "roku, remote", ["remote"])
    s["script"] = f"script.{name}_show_roku_home"
    s["home_name"] = roku.get("home_screen_name") or "Roku Dynamic Menu"

    cam = cfg.get("camera") or {}
    s["camera"] = entity(cam.get("camera"), "camera, camera", ["camera"], True)
    s["camera_name"] = (cam.get("name") or "Camera").upper()
    if cam.get("picture") is False:    # live video only, no still picture
        s["picture"] = ""
    else:
        s["picture"] = entity(cam.get("picture"), "camera, picture", ["image", "camera"], True) or s["camera"]
    s["ring"] = entity(cam.get("ring"), "camera, ring", ["event", "binary_sensor"], True) if s["camera"] else ""

    s["weather"] = entity(cfg.get("weather"), "weather", ["weather"], True)
    s["people"] = [entity(e, "people", ["person", "device_tracker"]) for e in rows(cfg, "people", 3)]
    s["calendars"] = [entity(e, "calendars", ["calendar"]) for e in rows(cfg, "calendars", 10)]
    notes = cfg.get("notes") or {}
    s["notes_title"] = (notes.get("title") or "Notes").upper()
    s["notes"] = [entity(e, "notes") for e in rows(notes, "entities", 6)]

    s["actions"] = []
    palette = [GOLD, RED, LILAC, BLUE, ORANGE, ORANGE]
    for i, a in enumerate(named(cfg, "quick_actions", 6)):
        action = str(a.get("action", ""))
        if not re.fullmatch(r"[a-z0-9_]+\.[a-z0-9_]+", action):
            bad(f"quick_actions, {a['name']}: {action!r} is not an action, such as light.turn_off")
        color = a.get("color")
        if color and color not in COLORS:
            bad(f"quick_actions, {a['name']}: color should be one of {', '.join(COLORS)}")
        targets = [entity(e, f"quick_actions, {a['name']}") for e in a.get("entities") or []]
        if not targets:
            bad(f"quick_actions, {a['name']}: needs at least one entity")
        s["actions"].append(dict(name=a["name"].upper(), color=COLORS.get(color, palette[i % 6]),
                                 service=action.replace(".", "/"), data=dict(entity_id=targets)))

    def toggles(key, most, kinds):
        found = []
        for item in named(cfg, key, most):
            e = entity(item.get("entity"), f"{key}, {item['name']}", kinds)
            found.append(dict(name=item["name"].upper(), color=GOLD, id=e,
                              service=e.split(".")[0] + "/toggle", data=dict(entity_id=e)))
        return found
    s["lights"] = toggles("lights", 8, ["light", "switch", "fan", "input_boolean"])
    s["shades"] = toggles("shades", 4, ["cover"])

    s["apps"] = []
    s["words"] = []
    aliases = {"youtube": "you ?tube", "tubi": "tubi|tubby|to be$"}
    for a in named(cfg, "apps", 4):
        upper = a["name"].upper()
        s["apps"].append(dict(name=upper, color=ORANGE, service="media_player/select_source",
                              data=dict(entity_id=s["roku"], source=a.get("source") or a["name"])))
        spoken = re.sub(r"[^a-z ]", "", a["name"].lower()).strip()
        if spoken:
            s["words"].append([aliases.get(spoken, spoken), upper])
    s["words"].append(["roku home|roku screen", "ROKU HOME"])
    if s["camera"]:
        s["words"].append(["doorbell|camera", "DOORBELL"])

    s["doors"] = [(d["name"].upper(), entity(d.get("entity"), f"doors, {d['name']}", ["binary_sensor", "cover", "lock"]))
                  for d in named(cfg, "doors", 10, 16)]
    s["playing"] = []
    for p in named(cfg, "now_playing", 3):
        where = f"now_playing, {p['name']}"
        s["playing"].append([p["name"], entity(p.get("roku"), where, ["media_player"]),
                             [entity(e, where, ["media_player"]) for e in p.get("players") or []]])

    voice = cfg.get("voice") or {}
    s["voice"] = voice.get("enabled") is True
    s["stt"] = entity(voice.get("speech_to_text") or "stt.home_assistant_cloud", "voice, speech_to_text", ["stt"])
    s["block_garage"] = voice.get("allow_garage_commands") is not True
    return s


def fill(name, swaps):
    """Fills in a file from templates/."""
    text = (HERE / "templates" / name).read_text(encoding="utf-8")
    for key, value in swaps.items():
        text = text.replace(f"__{key}__", value)
    return text


def main():
    source = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else HERE / "settings.json")
    out = pathlib.Path(sys.argv[2] if len(sys.argv) > 2 else HERE / "output")
    try:
        cfg = json.loads(source.read_text(encoding="utf-8-sig"))
    except json.JSONDecodeError as e:
        sys.exit(f"{source.name}, line {e.lineno}: {e.msg}. Look for a missing or extra comma, quote or bracket near there.")
    s = read_settings(cfg)
    if problems:
        sys.exit("Please fix these in " + source.name + ":\n" + "\n".join("  - " + p for p in problems))

    q = lambda value: json.dumps(value, ensure_ascii=False)
    state = fill("state.jinja", {
        "PEOPLE": q(s["people"]), "CALENDARS": q(s["calendars"]), "PLAYING": q(s["playing"]),
        "NOTES": q(s["notes"]), "TITLE": q(s["title"]), "PICTURE": s["picture"], "WEATHER": s["weather"] or "weather.none",
    })
    kind = "image" if s["picture"].startswith("image.") else "camera"
    config = {
        "url": s["url"], "roku": s["roku"], "camera": s["camera"], "weather": s["weather"],
        "picture": f"/api/{kind}_proxy/{s['picture']}" if s["picture"] else "",
        "stt": s["stt"], "block_garage": s["block_garage"], "voice_words": s["words"],
    }
    made = {
        "source/config.json": json.dumps(config, indent=1, ensure_ascii=False),
        "source/layout.json": json.dumps(build_layout(s), indent=1, ensure_ascii=False),
        "source/state.jinja": state,
    }
    out.mkdir(parents=True, exist_ok=True)
    app = HERE / "app"
    with zipfile.ZipFile(out / "roku-app.zip", "w", zipfile.ZIP_DEFLATED) as z:
        for p in sorted(app.rglob("*")):
            rel = p.relative_to(app).as_posix()
            if not p.is_file() or p.name.startswith(".") or rel in made:
                continue
            data = p.read_bytes()
            if rel == "manifest":
                data = data.replace(b"__TITLE__", s["app_title"].encode())
            z.writestr(rel, data)
        for rel, text in made.items():
            z.writestr(rel, text)

    # Text placed inside {{ }} goes in single quotes.
    jq = lambda value: "'" + value.replace("\\", "\\\\").replace("'", "\\'") + "'"
    common = {"ROKU": s["roku"], "APP_SENSOR": s["sensor"], "REMOTE": s["remote"], "SCRIPT": s["script"], "CAMERA": s["camera"]}
    alias = s["script"].split(".")[1].replace("_", " ").title()
    write = lambda name, text: (out / name).write_text(text, encoding="utf-8")
    write("1-roku-home-script.yaml", fill("1-roku-home-script.yaml", dict(common, SCRIPT_ALIAS=alias)))
    text = fill("2-home-screen-automation.yaml", common)
    text = text.replace("to: __HOME_NAME__", "to: " + q(s["home_name"])).replace("__HOME_NAME__", jq(s["home_name"]))
    write("2-home-screen-automation.yaml", text)
    doorbell = out / "3-doorbell-automation.yaml"
    if s["ring"]:
        if s["ring"].startswith("event."):
            trigger = (f"  - trigger: state\n    entity_id: {s['ring']}\n    not_from:\n      - unavailable\n"
                       "    not_to:\n      - unavailable\n      - unknown")
            rang = ("{{ trigger.to_state.attributes.get('event_type') == 'ring' and\n"
                    "         (now() - as_datetime(trigger.to_state.state)).total_seconds() < 120 }}")
        else:
            trigger = f"  - trigger: state\n    entity_id: {s['ring']}\n    from: \"off\"\n    to: \"on\""
            rang = "{{ true }}"
        write(doorbell.name, fill(doorbell.name, dict(common, TRIGGER=trigger, RANG=rang,
                                                      HOME_NAME=jq(s["home_name"]), TITLE=jq(s["app_title"]))))
    elif doorbell.exists():
        doorbell.unlink()

    left = sorted(set(re.findall(r"[a-z_]+\.example_\w+", json.dumps(cfg))))
    if left:
        print("These example names are still in the settings. Replace or remove them:\n  " + "\n  ".join(left))
    print(f"Done. The app and the Home Assistant files are in {out}")


if __name__ == "__main__":
    main()
