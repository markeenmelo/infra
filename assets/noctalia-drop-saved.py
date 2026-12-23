import os, re, sys, tomllib
path = sys.argv[1]
def stamp():
    s = os.stat(path)
    return s.st_ino, s.st_size, s.st_mtime_ns
layouts = ("desktop_widgets", "lockscreen_widgets")
def dropped(header):
    return header == "[[wallpaper.favorite]]" or any(header == f"[{name}]" or header.startswith(f"[{name}.") for name in layouts)
read_at = stamp()
text = open(path).read()
before = tomllib.loads(text)
if "favorite" not in before.get("wallpaper", {}) and not any(name in before for name in layouts):
    sys.exit(0)
kept, skip = [], False
for line in text.splitlines(keepends=True):
    if re.match(r"\s*\[", line):
        skip = dropped(line.strip())
    if not skip:
        kept.append(line)
new = "".join(kept)
before.get("wallpaper", {}).pop("favorite", None)
for name in layouts:
    before.pop(name, None)
after = tomllib.loads(new)
for parsed in (before, after):
    if parsed.get("wallpaper") == {}:
        del parsed["wallpaper"]
if after != before:
    sys.exit("Noctalia's saved favourites or widgets are not in their own tables: settings.toml is left as is")
with open(path + ".nix-tmp", "w") as out:
    out.write(new)
    out.flush()
    os.fsync(out.fileno())
if stamp() != read_at:
    os.remove(path + ".nix-tmp")
    sys.exit("Noctalia saved settings.toml meanwhile: what it saved is dropped on the next activation")
os.replace(path + ".nix-tmp", path)
