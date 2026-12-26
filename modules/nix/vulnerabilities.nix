{ inputs, lib, ... }:
{
  perSystem =
    { pkgs, ... }:
    let
      vulnix =
        assert lib.assertMsg (
          pkgs.vulnix.version == "1.12.5"
        ) "nixpkgs ships vulnix ${pkgs.vulnix.version}: drop the vulnix pin and this override";
        pkgs.vulnix.overrideAttrs { src = inputs.vulnix; };
    in
    {
      apps.vulnerabilities = {
        meta.description = "vulnerabilities: scan each host's derivations against the NVD with vulnix, print a Markdown report of every CVE found by host, whitelisted ones too, and fail on one that assets/vulnix-whitelist.toml does not list";
        program = pkgs.writers.writePython3Bin "vulnerabilities" { flakeIgnore = [ "E501" ]; } ''
          import json
          import subprocess
          import sys
          import tempfile
          import time

          NVD = "https://nvd.nist.gov/vuln/detail/"
          SEVERITY = [(9.0, "Critical"), (7.0, "High"), (4.0, "Medium"), (0.1, "Low")]


          def severity(score):
              if score is None:
                  return "Unknown"
              return next((name for floor, name in SEVERITY if score >= floor), "None")


          assert [severity(s) for s in (None, 0.0, 0.1, 4.0, 6.9, 7.0, 9.0, 10.0)] == ["Unknown", "None", "Low", "Medium", "Medium", "High", "Critical", "Critical"]


          def nvd_failed(stderr):
              return "requests.exceptions." in stderr


          assert [nvd_failed(s) for s in ("requests.exceptions.ReadTimeout: x", "KeyError: 'name'", "")] == [True, False, False]


          def vulnix(root, drv):
              with tempfile.TemporaryFile("w+") as out:
                  proc = subprocess.Popen(
                      ["${lib.getExe vulnix}", "--json", "--show-whitelisted", "--whitelist", "assets/vulnix-whitelist.toml", *sys.argv[1:], drv],
                      cwd=root, stdout=out, stderr=subprocess.PIPE, text=True,
                  )
                  err = []
                  for line in proc.stderr:
                      sys.stderr.write(line)
                      err.append(line)
                  proc.wait()
                  out.seek(0)
                  return proc.returncode, out.read(), "".join(err)


          def scan(root, host, drv, attempts=3):
              for attempt in range(1, attempts + 1):
                  code, stdout, stderr = vulnix(root, drv)
                  try:
                      items = json.loads(stdout)
                      break
                  except json.JSONDecodeError:
                      if not nvd_failed(stderr) or attempt == attempts:
                          sys.exit(f"vulnerabilities: vulnix failed on {host} (exit {code})")
                      print(f"vulnerabilities: NVD download failed on {host}, retry {attempt} of {attempts - 1} in 60s", file=sys.stderr)
                      time.sleep(60)
              expected = 2 if any(i["affected_by"] for i in items) else 1 if any(i["whitelisted"] for i in items) else 0
              if code != expected:
                  sys.exit(f"vulnerabilities: vulnix exited {code} on {host}, its report implies {expected}")
              rows = []
              for item in items:
                  scores = item.get("cvssv3_basescore", {})
                  for status, cves in (("new", item["affected_by"]), ("whitelisted", item["whitelisted"])):
                      rows += [(scores.get(cve), cve, item["name"], status) for cve in cves]
              rows.sort(key=lambda r: (-(r[0] or 0), r[3] != "new", r[1], r[2]))
              return rows


          def table(rows):
              lines = ["| Severity | CVSS | CVE | Package | Status |", "|---|---|---|---|---|"]
              for score, cve, name, status in rows:
                  shown = "**new**" if status == "new" else status
                  lines.append(f"| {severity(score)} | {score if score is not None else '-'} | [{cve}]({NVD}{cve}) | `{name}` | {shown} |")
              return "\n".join(lines)


          root = subprocess.run(["${lib.getExe pkgs.git}", "rev-parse", "--show-toplevel"], check=True, stdout=subprocess.PIPE, text=True).stdout.strip()
          hosts = json.loads(subprocess.run(
              ["nix", "eval", "--json", ".#nixosConfigurations", "--apply", "builtins.mapAttrs (_: host: host.config.system.build.toplevel.drvPath)"],
              cwd=root, check=True, stdout=subprocess.PIPE, text=True,
          ).stdout)
          if not hosts:
              sys.exit("vulnerabilities: no host evaluated")

          results = {host: scan(root, host, drv) for host, drv in sorted(hosts.items())}
          new = sum(r[3] == "new" for rows in results.values() for r in rows)

          out = ["# Vulnerability report", "", f"{new} CVEs not on the whitelist. Each host's table lists every CVE vulnix matched in its closure, build-time inputs included, highest CVSS first.", ""]
          out += ["| Host | New | Whitelisted | Critical | High |", "|---|---|---|---|---|"]
          for host, rows in results.items():
              count = sum(r[3] == "new" for r in rows)
              critical = sum(severity(r[0]) == "Critical" for r in rows)
              high = sum(severity(r[0]) == "High" for r in rows)
              out.append(f"| [{host}](#{host}) | {count} | {len(rows) - count} | {critical} | {high} |")
          for host, rows in results.items():
              count = sum(r[3] == "new" for r in rows)
              details = "<details open>" if count else "<details>"
              out += ["", f"## {host}", "", f"{details}<summary>{count} new, {len(rows) - count} whitelisted</summary>", "", table(rows), "", "</details>"]
          print("\n".join(out))
          sys.exit(2 if new else 0)
        '';
      };
    };
}
