#!/usr/bin/env python3
"""Regenerate Schema.js and the setting labels in i18n/en.json (for maintainers).

Run it after moving HYPRIMATE_COMMIT in bin/hyprimate-build, with two files
from a checkout of that hyprimate commit:

    python3 -I tools/gen-schema.py <hyprimate>/README.md <hyprimate>/config/generated/config_generated.hpp

The settings come from the table in hyprimate's README. The header is
optional; settings it does not register are left out.
"""

import json
import re
import sys
from pathlib import Path

PLUGIN = Path(__file__).resolve().parent.parent

WINDOW_STYLES = ["liquid", "paper", "cloth", "swarm", "bubble", "smoke", "burn", "construction"]
WORKSPACE_STYLES = ["rotation", "planet_hop", "cube", "lava"]
PHASES = {"open": "Opening", "close": "Closing", "movement": "Moving"}

# Settings the panel leaves to hand-written Lua: external shader manifests,
# wallpaper effects, Hyprland curve names, file paths, and colours.
SKIP_SUFFIXES = (":effect", ":effect_parameters", ":effect_duration", ":curve", ":depth_source")
SKIP_PREFIXES = ("wallpaper:",)
# Legacy Paper keys: set explicitly, they override the newer stiffness and
# settle_damping, which the panel offers instead.
SKIP_KEYS = {"window:options:paper:paper_stiffness", "window:options:paper:settling"}

# Durations are documented as "≥ 0" with no upper bound; the panel offers 0-3 s.
DURATION_MAX = 3000

# Strings that are not documented with an "Allowed:" list but take known values.
EXTRA_CHOICES = {
    "window:options:swarm:sprite": ["spider", "cat", "bird"],  # the sprites built into the plugin
    "window:options:swarm:lone_window_sides": ["all", "top", "bottom", "left", "right"],
}

# The switches at the top of the panel, in the order they are shown.
GENERAL = [
    "window:enabled",
    "window:style",
    "window:open:enabled",
    "window:close:enabled",
    "window:movement:enabled",
    "window:movement:workspace_movement",
    "window:during_workspace_switch",
    "workspace:enabled",
    "workspace:style",
]

ROW = re.compile(r"^\| `([a-z0-9_:]+)` \| (.*?) \| (.*?) \| (.*) \|$")
NUMBER = r"-?\d+(?:\.\d+)?"

# A window style's duration is documented once, as a shared setting with a
# default per animation ("open `600`, close `500`"), and it times only opening
# and closing: moving has no duration. The panel offers it as two settings,
# window:open:options:<style>:duration and window:close:options:<style>:duration,
# the per-animation overrides hyprimate documents for every style option.
SHARED_DURATION = re.compile(r"^window:options:([a-z_]+):duration$")
PHASE_DURATION = re.compile(r"^window:(open|close):options:([a-z_]+):duration$")
DURATION_LABEL = {"open": "Opening duration", "close": "Closing duration"}
DURATION_DETAIL = {
    "open": "How long a new window takes to appear. 0 skips the effect. Moving windows is not affected.",
    "close": "How long a closing window takes to go. 0 skips the effect. Moving windows is not affected.",
}
NATURAL_DETAIL = " Natural lets the motion take as long as it needs."
NATURAL_HINT = 1000


def unescape(text):
    return text.replace("\\", "")


def parse_default(typedef):
    """The default after the type: one value, or None when it is unset or differs per animation."""
    rest = typedef.split("/", 1)[1].strip() if "/" in typedef else ""
    if rest.startswith("unset") or re.search(r"\bopen `", rest):
        return None
    m = re.search(r"`([^`]*)`", rest)
    if not m:
        return None
    raw = m.group(1)
    if raw in ("true", "false"):
        return raw == "true"
    if raw.startswith('"') and raw.endswith('"'):
        return raw[1:-1]
    if re.fullmatch(NUMBER, raw):
        return float(raw) if "." in raw else int(raw)
    return raw


def parse_range(text, key):
    text = unescape(text).strip()
    m = re.fullmatch(rf"({NUMBER})–({NUMBER})", text)
    if m:
        return float(m.group(1)), float(m.group(2))
    if text == "≥ 0":
        return 0.0, float(DURATION_MAX)
    return None


def step_for(lo, hi, integer):
    if integer:
        return 1
    span = hi - lo
    if span <= 1.5:
        return 0.005
    if span <= 4:
        return 0.05
    if span <= 20:
        return 0.1
    if span <= 100:
        return 1
    if span <= 1000:
        return 5
    return 10


def humanize(segment):
    words = segment.replace("_", " ").strip()
    return words[:1].upper() + words[1:]


def describe(key):
    """Which part of the panel a key belongs to, its gate, and its label."""
    parts = key.split(":")
    entry = {"style": "", "phase": "", "when": None}
    label_parts = []

    if key in GENERAL:
        entry["style"] = "general"
        return entry, humanize(parts[-1])

    if parts[0] == "window" and len(parts) >= 4 and parts[1] == "options":
        style, rest = parts[2], parts[3:]
    elif parts[0] == "window" and len(parts) >= 5 and parts[1] in PHASES and parts[2] == "options":
        entry["phase"] = parts[1]
        style, rest = parts[3], parts[4:]
        label_parts.append(PHASES[parts[1]])
    elif parts[0] == "workspace" and len(parts) >= 4 and parts[1] == "options":
        style, rest = "ws:" + parts[2], parts[3:]
    else:
        return None, None

    if style not in WINDOW_STYLES and style[3:] not in WORKSPACE_STYLES:
        return None, None
    entry["style"] = style

    # Subtables that only one variant reads.
    if style == "paper" and rest[:1] == ["move"] and len(rest) == 3:
        entry["when"] = {"key": "window:options:paper:move:style", "value": rest[1]}
        rest = ["move", rest[2]]
    elif style in ("ws:cube", "ws:lava") and len(rest) == 2:
        entry["when"] = {"key": f"workspace:options:{style[3:]}:variant", "value": rest[0]}
        rest = rest[1:]

    label_parts.extend(humanize(p) for p in rest[:-1])
    label = humanize(rest[-1])
    if label_parts:
        label = " · ".join(label_parts) + " · " + label.lower()
    return entry, label


def phase_defaults(typedef):
    """Opening and closing defaults of a duration: both, one for both, or none (natural timing)."""
    m = re.search(rf"open `({NUMBER})`, close `({NUMBER})`", typedef)
    if m:
        return float(m.group(1)), float(m.group(2))
    single = parse_default(typedef)
    if isinstance(single, (int, float)) and not isinstance(single, bool):
        return float(single), float(single)
    return None, None


def duration_option(key, phase, style, default):
    option = {
        "key": key, "style": style, "phase": phase, "when": None, "def": default,
        "type": "real", "min": 0.0, "max": float(DURATION_MAX), "step": step_for(0, DURATION_MAX, False),
    }
    if default is None:
        option["unset"] = "natural"
        option["hint"] = NATURAL_HINT
    return option


def build(readme, registered=None):
    rows = []
    for line in readme.splitlines():
        m = ROW.match(line)
        if m:
            rows.append(m.groups())
    documented = {row[0] for row in rows}

    options, labels = [], {}
    for key, typedef, rng, meaning in rows:
        if key in SKIP_KEYS or key.startswith(SKIP_PREFIXES) or key.endswith(SKIP_SUFFIXES):
            continue
        kind = typedef.split("/", 1)[0].strip()
        if kind == "color":
            continue

        shared = SHARED_DURATION.match(key)
        if shared and shared.group(1) in WINDOW_STYLES:
            style = shared.group(1)
            for phase, default in zip(("open", "close"), phase_defaults(typedef)):
                phase_key = f"window:{phase}:options:{style}:duration"
                if phase_key not in documented:
                    options.append(duration_option(phase_key, phase, style, default))
            continue

        entry, label = describe(key)
        if entry is None:
            print(f"skipped (unknown place): {key}", file=sys.stderr)
            continue

        option = {"key": key, **entry, "def": parse_default(typedef)}
        allowed = re.findall(r"`([a-z0-9_]+)`", meaning.split("Allowed:", 1)[1]) if "Allowed:" in meaning else []
        allowed = allowed or EXTRA_CHOICES.get(key, [])

        if kind == "boolean":
            option["type"] = "bool"
        elif kind in ("string", "set"):
            if not allowed:
                print(f"skipped (free text): {key}", file=sys.stderr)
                continue
            option["type"] = "enum"
            option["choices"] = allowed
        elif kind in ("float", "int"):
            bounds = parse_range(rng, key)
            if bounds is None:
                print(f"skipped (no range): {key}", file=sys.stderr)
                continue
            integer = kind == "int"
            option["type"] = "int" if integer else "real"
            option["min"], option["max"] = bounds
            option["step"] = step_for(*bounds, integer)
            if option["def"] is None:
                # Where the slider rests while the setting is unset: the
                # opening default when there is one, else the middle.
                first = re.search(rf"`({NUMBER})`", typedef)
                option["hint"] = float(first.group(1)) if first else round((bounds[0] + bounds[1]) / 2)
        else:
            print(f"skipped (type {kind}): {key}", file=sys.stderr)
            continue

        if option["type"] == "enum" and option["def"] is not None and option["def"] not in option["choices"]:
            option["choices"] = [option["def"]] + option["choices"]
        if option["when"] is not None:
            gate = next((o for o in options if o["key"] == option["when"]["key"]), None)
            option["when"]["def"] = gate["def"] if gate else None
        options.append(option)
        labels["opt." + key] = label

    for option in options:
        m = PHASE_DURATION.match(option["key"])
        if m:
            labels["opt." + option["key"]] = DURATION_LABEL[m.group(1)]
            natural = option.get("def") is None
            if natural:
                option["unset"] = "natural"
            labels["opt." + option["key"] + ".detail"] = DURATION_DETAIL[m.group(1)] + (NATURAL_DETAIL if natural else "")

    if registered is not None:
        for option in [o for o in options if o["key"] not in registered]:
            print(f"skipped (not registered by this build): {option['key']}", file=sys.stderr)
        options = [o for o in options if o["key"] in registered]
        labels = {k: v for k, v in labels.items()
                  if k.removeprefix("opt.").removesuffix(".detail") in registered}

    # General switches first; within a style, its durations first.
    order = {key: i for i, key in enumerate(GENERAL)}
    options.sort(key=lambda o: (0, order[o["key"]]) if o["key"] in order
                 else (1, 0 if o["key"].endswith(":duration") else 1))
    missing = [key for key in GENERAL if key not in {o["key"] for o in options}]
    if missing:
        sys.exit(f"README no longer documents: {', '.join(missing)}")
    return options, labels


def main():
    if len(sys.argv) not in (2, 3):
        sys.exit(__doc__)
    readme = Path(sys.argv[1]).read_text(encoding="utf-8")
    registered = None
    if len(sys.argv) == 3:
        header = Path(sys.argv[2]).read_text(encoding="utf-8")
        registered = set(re.findall(r'"plugin:hyprimate:([a-z0-9_:]+)"', header))
        if len(registered) < 50:
            sys.exit(f"only {len(registered)} settings registered in {sys.argv[2]}; is this hyprimate's config_generated.hpp?")
    options, labels = build(readme, registered)
    if len(options) < 50:
        sys.exit(f"only {len(options)} settings found; is this hyprimate's README?")

    schema = PLUGIN / "Schema.js"
    schema.write_text(
        ".pragma library\n\n"
        "// Generated by tools/gen-schema.py from hyprimate's README. Do not edit by hand.\n\n"
        f"var windowStyles = {json.dumps(WINDOW_STYLES)}\n"
        f"var workspaceStyles = {json.dumps(WORKSPACE_STYLES)}\n"
        f"var options = {json.dumps(options, indent=1, ensure_ascii=False)}\n",
        encoding="utf-8",
    )

    catalog_path = PLUGIN / "i18n" / "en.json"
    catalog = json.loads(catalog_path.read_text(encoding="utf-8")) if catalog_path.exists() else {}
    catalog = {k: v for k, v in catalog.items() if not k.startswith("opt.")}
    catalog.update(labels)
    catalog_path.parent.mkdir(exist_ok=True)
    catalog_path.write_text(json.dumps(catalog, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"{len(options)} settings -> {schema.name}, {len(labels)} labels -> i18n/en.json")


if __name__ == "__main__":
    main()
