github_token=${GITHUB_TOKEN:-$(gh auth token 2> /dev/null || true)}

rehash() { GITHUB_TOKEN="$github_token" nix-update --flake --override-filename "$1" --version=skip "$2"; }

update_dependencies() {
  rehash "$1" "$2" || {
    echo "update-pins: the dependency hash in $1 failed, so its pin may not build" >&2
    return 1
  }
}

caddy=pkgs/caddy.nix

update_caddy() {
  local saved module latest bumped=
  saved=$(< "$caddy")
  while read -r module; do
    latest=$(curl -fsS "https://proxy.golang.org/$module/@latest" | jaq -er .Version) &&
      sed -i "s|\"$module@[^\"]*\"|\"$module@$latest\"|" "$caddy" &&
      grep -qF "\"$module@$latest\"" "$caddy" &&
      continue
    break
  done < <(grep -o 'github\.com/[^@"]*' "$caddy")
  [ "$(< "$caddy")" = "$saved" ] || bumped=1
  if [ -n "$module" ] || ! rehash "$caddy" "$1"; then
    if [ -n "$module" ]; then
      echo "update-pins: could not read or set the newest version of $module" >&2
    else
      echo "update-pins: caddy's hash failed for its plugins" >&2
    fi
    printf '%s\n' "$saved" > "$caddy"
    if [ -n "$module$bumped" ] && rehash "$caddy" "$1"; then
      echo "update-pins: caddy's plugins stay as they were, rehashed for this nixpkgs" >&2
    else
      printf '%s\n' "$saved" > "$caddy"
      echo "update-pins: caddy stays as it was, and its hash may not match this nixpkgs" >&2
    fi
    return 1
  fi
}

tack init --resolver

update_providers() {
  local failed=0 project main lock before saved sources source latest fetched
  for project in opentofu/*/; do
    main=${project}main.tf
    lock=${project}.terraform.lock.hcl
    before=$(cat "$main")
    saved=$(mktemp -d)
    cp "$main" "$saved/main.tf"
    [ ! -e "$lock" ] || cp "$lock" "$saved/lock"
    sources=$(grep -oP '^\s*source\s*=\s*"\K[^"]+' "$main")
    fetched=1
    while read -r source; do
      if ! latest=$(curl -fsS "https://registry.opentofu.org/v1/providers/$source/versions" |
        jaq -er '[.versions[].version | select(test("^[0-9]+\\.[0-9]+\\.[0-9]+$"))] | sort_by(split(".") | map(tonumber)) | last') ||
        ! sed -i "\|source *= \"$source\"|{n;s|version *= \"~> [^\"]*\"|version = \"~> $latest\"|}" "$main" ||
        ! grep -qF "version = \"~> $latest\"" "$main"; then
        echo "update-pins: could not read or set the newest version of $source" >&2
        fetched=0
      fi
    done <<< "$sources"
    [ "$(cat "$main")" = "$before" ] || rm -f "$lock"
    if [ "$fetched" = 0 ] || ! tofu -chdir="$project" providers lock -platform=linux_amd64 -platform=linux_arm64 ||
      ! tofu -chdir="$project" init -backend=false -input=false -lockfile=readonly ||
      ! tofu -chdir="$project" validate; then
      cp "$saved/main.tf" "$main"
      rm -f "$lock"
      [ ! -e "$saved/lock" ] || cp "$saved/lock" "$lock"
      echo "update-pins: ${project} was not bumped or does not validate after the bump; reverted it, edit main.tf by hand" >&2
      failed=1
    fi
    rm -rf "$saved"
  done
  return "$failed"
}
