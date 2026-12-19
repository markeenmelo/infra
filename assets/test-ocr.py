import json
import subprocess
import tempfile
from pathlib import Path


def run(*args):
    return subprocess.check_output(args, cwd=repo)


with tempfile.TemporaryDirectory() as repo:
    commit = ["git", "-c", "user.name=test", "-c", "user.email=test@example.org", "commit"]
    run("git", "init", "-q")
    run(*commit, "--allow-empty", "-qm", "base")
    files = ["module.nix", "main.tf", "settings.hcl", "README.md"]
    for name in files:
        Path(repo, name).write_text("fixture\n")
    run("git", "add", *files)
    run(*commit, "-qm", "head")
    options = ["--from", "HEAD^", "--to", "HEAD", "--format", "json"]
    preview = json.loads(run("ocr", "delegate", "preview", *options))
    rules = json.loads(run("ocr", "delegate", "rule", *options, "--", *files))
    assert preview["schema_version"] == rules["schema_version"] == "1"
    assert {f["path"] for f in preview["reviewable_files"]} >= set(files[:3])
    patterns = {f: g["pattern"] for g in rules["groups"] if g["rule"] for f in g["files"]}
    assert patterns["module.nix"] == "**/*.nix"
    assert patterns["main.tf"] == patterns["settings.hcl"] == "**/*.{tf,tofu,hcl,tfvars}"
    assert "README.md" in patterns
