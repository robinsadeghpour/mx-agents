"""Pin checksums after testing the three compressed binaries in build/dist."""
import hashlib
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
dist = root / "build/dist"
script = root / "docs/install.sh"
version = re.search(r'print\("mx (\d+\.\d+\.\d+)"\)', (root / "src/main.swift").read_text())[1]
settings = {"version": version}
manifest = []
for target in ("linux-arm64", "linux-x86_64", "macos-universal"):
    name = f"mx-{target}.gz"
    digest = hashlib.sha256((dist / name).read_bytes()).hexdigest()
    key = "macos" if target == "macos-universal" else target.replace("-", "_")
    settings[f"sha_{key}"] = digest
    manifest.append(f"{digest}  {name}\n")

image = dist / "mx-macos-universal.dmg"
manifest.append(f"{hashlib.sha256(image.read_bytes()).hexdigest()}  {image.name}\n")
text = script.read_text()
for key, value in settings.items():
    text, count = re.subn(rf"^{key}=.*$", f"{key}={value}", text, flags=re.MULTILINE)
    if count != 1:
        raise ValueError(f"Expected one assignment to {key}")
script.write_text(text)
(dist / "SHA256SUMS").write_text("".join(manifest))
