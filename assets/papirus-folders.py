import os
import sys
from pathlib import Path

source = Path(sys.argv[1]) / "Papirus"
output = Path(os.environ["out"]) / "share/icons"
sizes = (22, 24, 32, 48, 64)
directories = [f"{size}x{size}/places" for size in sizes]
sections = "".join(
    f"\n[{directory}]\nSize={size}\nContext=Places\nType=Fixed\n"
    for directory, size in zip(directories, sizes)
)

colors = os.environ["colors"].split()
if not colors:
    raise ValueError("No Papirus colors in the Noctalia template")
for color in colors:
    folders = output / f"Papirus-{color}"
    for directory in directories:
        places = folders / directory
        places.mkdir(parents=True)
        for prefix in ("folder", "user"):
            for icon in (source / directory).glob(f"{prefix}-{color}[.-]*svg"):
                places.joinpath(icon.name.replace(f"-{color}", "", 1)).symlink_to(icon)
        if not (places / "folder.svg").is_file():
            raise ValueError(f"Missing Papirus folders in {places}")
    for theme in os.environ["themes"].split():
        name = f"{theme}-{color}"
        target = output / name
        if target != folders:
            target.mkdir()
            for size in sizes:
                (target / f"{size}x{size}").symlink_to(f"../{folders.name}/{size}x{size}")
        (target / "index.theme").write_text(
            f"[Icon Theme]\nName={name}\nComment=Papirus with {color} folders\nInherits={theme}\n"
            f"Directories={','.join(directories)}\n{sections}"
        )
