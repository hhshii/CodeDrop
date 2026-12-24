"""Check the documented color pairs against the actual iOS sRGB values."""
from pathlib import Path
import json
import re

root = Path(__file__).resolve().parents[2]
app = root / "CodeDrop"
colors = dict(re.findall(r'^  ([a-z-]+): "(#[0-9A-F]{6})"$',
                         (root / "DESIGN.md").read_text(), re.M))
tokens = (app / "DesignTokens.swift").read_text()
shared = (root / "Shared/CodeActivityViews.swift").read_text()


def verify(name, actual):
    if colors[name] != actual:
        raise ValueError(f"{name}: DESIGN.md {colors[name]}, implementation {actual}")


def hex_color(channels):
    return "#" + "".join(f"{n:02X}" for n in channels)


semantic = {"canvas": "groupedBackground", "surface": "elevatedSurface", "ink": "ink",
            "secondary": "secondaryText", "soft": "accentSoft",
            "success-text": "successText", "warning": "warningText", "error": "error"}
for role, prop in semantic.items():
    light, dark = re.search(fr"let {prop} = adaptive\(0x(\w+), 0x(\w+)\)", tokens).groups()
    verify(role, "#" + light)
    verify(role + "-dark", "#" + dark)

for role, prop, source in [("success", "success", tokens), ("action", "copyButtonTint", shared)]:
    rgb = re.search(fr"let {prop} = Color\(red: (\d+) / 255, green: (\d+) / 255, blue: (\d+) / 255\)",
                    source).groups()
    verify(role, hex_color(map(int, rgb)))

accent = json.loads((app / "Assets.xcassets/AccentColor.colorset/Contents.json").read_text())
for entry in accent["colors"]:
    components = entry["color"]["components"]
    dark = any(x["value"] == "dark" for x in entry.get("appearances", []))
    verify("link-dark" if dark else "action",
           hex_color(round(float(components[c]) * 255) for c in ("red", "green", "blue")))


def luminance(name):
    def linear(byte):
        v = byte / 255
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4
    channels = bytes.fromhex(colors[name][1:])
    return sum(linear(c) * w for c, w in zip(channels, (0.2126, 0.7152, 0.0722)))


def contrast(pair):
    low, high = sorted(map(luminance, pair))
    return (high + 0.05) / (low + 0.05)


pairs = [("surface", "action"), ("surface", "success")]
for suffix in ("", "-dark"):
    link = "link-dark" if suffix else "action"
    pairs.extend((fg + suffix, bg + suffix)
                 for fg in ("ink", "secondary", "success-text", "warning", "error") for bg in ("canvas", "surface"))
    pairs.extend((link, bg + suffix) for bg in ("canvas", "surface", "soft"))
for pair in pairs:
    if contrast(pair) < 4.5:
        raise ValueError(f"{pair}: {contrast(pair):.2f} below 4.5")
weakest = min(pairs, key=contrast)
print(f"{len(pairs)} pairs passed. Lowest contrast {contrast(weakest):.2f}:1 for {weakest}.")
