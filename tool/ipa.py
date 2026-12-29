"""Packs an unsigned iPhone app for AltStore and SideStore, and writes their source file for it.

usage: python3 tool/ipa.py Runner.app NAME DOWNLOADS ICON FOLDER
DOWNLOADS is the address the files will have. AltStore refuses an app whose id, version or permissions differ from the
source file, so all of them are read from the app itself.
"""

import json
import plistlib
import shutil
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

app, name, downloads, icon, folder = Path(sys.argv[1]), *sys.argv[2:5], Path(sys.argv[5]).resolve()
info = plistlib.loads((app / "Info.plist").read_bytes())
shutil.copytree(app, folder / "ipa/Payload" / app.name, symlinks=True)
file = folder / f"gullysquare-{name}-{info['CFBundleVersion']}.ipa"
subprocess.run(["zip", "-qry", file, "Payload"], cwd=folder / "ipa", check=True)

title = info["CFBundleDisplayName"]
source = {
    "name": title,
    "apps": [
        {
            "name": title,
            "bundleIdentifier": info["CFBundleIdentifier"],
            "developerName": title,
            "localizedDescription": "Buy your squad in a live auction and win the cup.",
            "iconURL": icon,
            "category": "games",
            "versions": [
                {
                    "version": info["CFBundleShortVersionString"],
                    "buildVersion": info["CFBundleVersion"],
                    "date": datetime.now(timezone.utc).isoformat(timespec="seconds"),
                    "downloadURL": f"{downloads}/{file.name}",
                    "size": file.stat().st_size,
                    "minOSVersion": info["MinimumOSVersion"],
                }
            ],
            "appPermissions": {"entitlements": [], "privacy": {k: v for k, v in info.items() if k.endswith("UsageDescription")}},
        }
    ],
    "news": [],
}
(folder / "altstore.json").write_text(json.dumps(source, indent=2) + "\n")
print(file)
