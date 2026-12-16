"""Builds release/Nautilus-<version>.zip, the file to upload: python tools/release.py 1.0.0

Runs the checks first. The zip holds the one folder Nautilus/ with what the game needs and nothing else."""
import os
import re
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KEEP = re.compile(r"^(Nautilus\.toc|\w+\.lua|LICENSE|CHANGELOG\.md|Textures/\w+\.tga|Sounds/\w+\.mp3|Fonts/[\w.-]+)$")

if len(sys.argv) != 2 or not re.match(r"^\d+\.\d+\.\d+$", sys.argv[1]):
    sys.exit("which version? python tools/release.py 1.0.0")
version = sys.argv[1]
if ("## " + version) not in open(os.path.join(ROOT, "CHANGELOG.md"), encoding="utf-8").read():
    sys.exit("CHANGELOG.md has no ## %s" % version)
subprocess.run([sys.executable, os.path.join(ROOT, "test", "run.py")], check=True)
files = subprocess.run(["git", "ls-files"], cwd=ROOT, check=True, capture_output=True, text=True).stdout.split("\n")
files = [f for f in files if KEEP.match(f)]
os.makedirs(os.path.join(ROOT, "release"), exist_ok=True)
out = os.path.join(ROOT, "release", "Nautilus-%s.zip" % version)
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for f in files:
        with open(os.path.join(ROOT, f), "rb") as h:
            data = h.read()
        z.writestr("Nautilus/" + f, data.replace(b"@project-version@", version.encode()) if f.endswith(".toc") else data)
print(out, len(files), "files", os.path.getsize(out) // 1024, "KB")
