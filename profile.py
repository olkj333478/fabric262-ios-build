from pathlib import Path
import json
root = Path("Natives")
import urllib.request
for version, file in [("26.2", "fabric262.json"), ("1.21.11", "fabric12111.json")]:
    url = f"https://meta.fabricmc.net/v2/versions/loader/{version}/0.19.3/profile/json"
    with urllib.request.urlopen(url, timeout=45) as response:
        profile = json.load(response)
    assert profile["id"] == f"fabric-loader-0.19.3-{version}"
    assert profile["inheritsFrom"] == version
    assert profile["mainClass"] == "net.fabricmc.loader.impl.launch.knot.KnotClient"
    assert any(lib["name"] == "net.fabricmc:fabric-loader:0.19.3" for lib in profile["libraries"])
    (root/"resources"/file).write_text(json.dumps(profile))
    print("PASS: verified Fabric profile", profile["id"])
