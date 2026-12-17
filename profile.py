from pathlib import Path
import json
root = Path("Natives")
import urllib.request
url = "https://meta.fabricmc.net/v2/versions/loader/26.2/0.19.3/profile/json"
with urllib.request.urlopen(url,timeout=45) as response:
    profile = json.load(response)
assert profile["id"] == "fabric-loader-0.19.3-26.2"
assert profile["inheritsFrom"] == "26.2"
assert profile["mainClass"] == "net.fabricmc.loader.impl.launch.knot.KnotClient"
assert any(lib["name"] == "net.fabricmc:fabric-loader:0.19.3" for lib in profile["libraries"])
(root/"resources/fabric262.json").write_text(json.dumps(profile))
