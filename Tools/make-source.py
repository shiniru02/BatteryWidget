#!/usr/bin/env python3
"""Writes source.json, an AltStore-format app source (GBox, ESign, SideStore,
AltStore read it), from this repo's GitHub releases: the newest first.
Pre-releases (test builds) are in too, marked «Тестовая», so GBox offers
them; a later release (X.Y) passes them by version. Run after `gh release create`,
then commit and push docs/source.json (GitHub Pages serves it)."""
import json, subprocess, sys, re

REPO = "shiniru02/BatteryWidget"
RAW = "https://shiniru02.github.io/BatteryWidget"
OUT = __import__("os").path.join(__import__("os").path.dirname(__file__), "..", "docs", "source.json")

def gh(*args):
    return json.loads(subprocess.check_output(["gh", "api", *args]))

def numbers(v):
    return tuple(int(x) for x in re.findall(r"\d+", v))

versions = []
for r in gh(f"repos/{REPO}/releases?per_page=30"):
    if r["draft"]:
        continue
    ipa = next((a for a in r["assets"] if a["name"] == "BatteryWidget.ipa"), None)
    if not ipa:
        continue
    notes = (r.get("body") or "").split("Установка:", 1)[0].strip()
    if r["prerelease"]:
        notes = "Тестовая. " + notes
    versions.append({
        "version": r["tag_name"].lstrip("v"),
        "date": r["published_at"],
        "localizedDescription": notes,
        "downloadURL": ipa["browser_download_url"],
        "size": ipa["size"],
        "minOSVersion": "17.0",
    })
if not versions:
    sys.exit("no releases with BatteryWidget.ipa")
versions.sort(key=lambda v: numbers(v["version"]), reverse=True)
latest = versions[0]
app = {
    "name": "BatteryWidget",
    "bundleIdentifier": "io.github.shiniru02.batterywidget",
    "developerName": "shiniru02",
    "subtitle": "Заряд всех устройств Apple",
    "localizedDescription": "Заряд iPhone, iPad, Mac, AirPods и мыши в приложении, виджетах и строке меню Mac. Синхронизация через Google Drive.",
    "iconURL": f"{RAW}/icon.png",
    "tintColor": "34D370",
    "category": "utilities",
    "screenshotURLs": [f"{RAW}/screenshot-app.png"],
    # Older readers (GBox, ESign) take the top-level fields.
    "version": latest["version"],
    "versionDate": latest["date"],
    "versionDescription": latest["localizedDescription"],
    "downloadURL": latest["downloadURL"],
    "size": latest["size"],
    "versions": versions,
}
source = {
    "name": "BatteryWidget",
    "identifier": "io.github.shiniru02.batterywidget.source",
    "sourceURL": f"{RAW}/source.json",
    "website": f"{RAW}/",
    "apps": [app],
    "news": [],
}
with open(OUT, "w", encoding="utf-8") as f:
    json.dump(source, f, ensure_ascii=False, indent=2)
    f.write("\n")
print("source.json →", latest["version"])
