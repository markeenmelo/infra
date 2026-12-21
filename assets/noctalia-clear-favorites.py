import os, re, sys, tomllib
path = sys.argv[1]
def stamp():
    s = os.stat(path)
    return s.st_ino, s.st_size, s.st_mtime_ns
read_at = stamp()
text = open(path).read()
before = tomllib.loads(text)
if "favorite" not in before.get("wallpaper", {}):
    sys.exit(0)
kept, skip = [], False
for line in text.splitlines(keepends=True):
    if re.match(r"\s*\[", line):
        skip = line.strip() == "[[wallpaper.favorite]]"
    if not skip:
        kept.append(line)
new = "".join(kept)
before["wallpaper"].pop("favorite")
after = tomllib.loads(new)
for parsed in (before, after):
    if parsed.get("wallpaper") == {}:
        del parsed["wallpaper"]
if after != before:
    sys.exit("Noctalia's saved favourites are not [[wallpaper.favorite]] blocks: settings.toml is left as is")
with open(path + ".nix-tmp", "w") as out:
    out.write(new)
    out.flush()
    os.fsync(out.fileno())
if stamp() != read_at:
    os.remove(path + ".nix-tmp")
    sys.exit("Noctalia saved settings.toml meanwhile: its favourites are dropped on the next activation")
os.replace(path + ".nix-tmp", path)
