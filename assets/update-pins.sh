github_token=${GITHUB_TOKEN:-$(gh auth token 2> /dev/null || true)}

caddy=pkgs/caddy.nix
modules=$(grep -o 'github\.com/[^@"]*' "$caddy")
while read -r module; do
  latest=$(curl -fsS "https://proxy.golang.org/$module/@latest" | jaq -er .Version)
  sed -i "s|\"$module@[^\"]*\"|\"$module@$latest\"|" "$caddy"
  grep -qF "\"$module@$latest\"" "$caddy"
done <<< "$modules"

hub=$(git ls-remote https://github.com/crowdsecurity/hub HEAD | cut -f1)
[[ $hub =~ ^[0-9a-f]{40}$ ]]
sed -i "s/hub_branch = \"[0-9a-f]*\"/hub_branch = \"$hub\"/" modules/crowdsec.nix
grep -qF "hub_branch = \"$hub\"" modules/crowdsec.nix

pin_image() {
  local file=$1 image=$2 digest=$3 tag=$4 hash
  grep -qF "imageDigest = \"$digest\"" "$file" && grep -qF "finalImageTag = \"$tag\"" "$file" && return 0
  hash=$(nix-prefetch-docker --quiet --json --os linux --arch amd64 --image-name "$image" --image-digest "$digest" --final-image-tag "$tag" | jaq -er .hash) || return 1
  [[ $hash =~ ^sha256-[A-Za-z0-9+/]{43}=$ ]] || return 1
  sed -i -e "s|imageDigest = \"sha256:[0-9a-f]*\"|imageDigest = \"$digest\"|" -e "s|hash = \"sha256-[A-Za-z0-9+/=]*\"|hash = \"$hash\"|" -e "s|finalImageTag = \"[^\"]*\"|finalImageTag = \"$tag\"|" "$file" &&
    grep -qF "imageDigest = \"$digest\"" "$file" &&
    grep -qF "hash = \"$hash\"" "$file" &&
    grep -qF "finalImageTag = \"$tag\"" "$file"
}

update_jobops() {
  local jobops=modules/jobops.nix image=ghcr.io/dakheera47/job-ops tag digest claude current
  tag=$(skopeo list-tags "docker://$image" | jaq -er '.Tags[] | select(test("^v[0-9]+\\.[0-9]+\\.[0-9]+$"))' | sort -V | tail -n1) || return 1
  digest=$(skopeo inspect --raw "docker://$image:$tag" |
    jaq -er '.manifests[] | select(.platform.os == "linux" and .platform.architecture == "amd64") | .digest') || return 1
  [[ $digest =~ ^sha256:[0-9a-f]{64}$ ]] || return 1
  claude=$(skopeo inspect --config "docker://$image@$digest" | jaq -r '.history[].created_by' |
    grep -F 'npm install -g @anthropic-ai/claude-code@' | grep -oP 'CLAUDE_CLI_VERSION=\K[0-9][0-9A-Za-z.-]*' | sort -u) || return 1
  [[ $claude =~ ^[0-9][0-9A-Za-z.-]*$ ]] || return 1
  current=$(grep -oP '# Claude Code \K[0-9][0-9A-Za-z.-]*' "$jobops") || return 1
  if [ "$claude" != "$current" ]; then
    echo "update-pins: JobOps $tag bundles Claude Code $claude, not $current; left at its pin until the deny list in $jobops is read against the new CLI's tools (services/jobops.md)" >&2
    return 1
  fi
  pin_image "$jobops" "$image" "$digest" "$tag"
}
images_failed=0
update_jobops || {
  echo "update-pins: the JobOps image was not bumped" >&2
  images_failed=1
}

update_companion() {
  local invidious=modules/invidious.nix image=quay.io/invidious/invidious-companion digest revision tag
  digest=$(skopeo inspect --raw "docker://$image:latest" |
    jaq -er '.manifests[] | select(.platform.os == "linux" and .platform.architecture == "amd64") | .digest') || return 1
  [[ $digest =~ ^sha256:[0-9a-f]{64}$ ]] || return 1
  revision=$(skopeo inspect "docker://$image@$digest" | jaq -er '.Labels."org.opencontainers.image.revision"') || return 1
  [[ $revision =~ ^[0-9a-f]{40}$ ]] || return 1
  tag=${revision:0:7}
  pin_image "$invidious" "$image" "$digest" "$tag"
}
update_companion || {
  echo "update-pins: the invidious-companion image was not bumped" >&2
  images_failed=1
}

update_minuspod() {
  local minuspod=modules/minuspod.nix image=docker.io/ttlequals0/minuspod tag digest
  tag=$(skopeo list-tags "docker://$image" | jaq -er '.Tags[] | select(test("^[0-9]+\\.[0-9]+\\.[0-9]+-cpu$"))' | sort -V | tail -n1) || return 1
  digest=$(skopeo inspect --raw "docker://$image:$tag" |
    jaq -er '.manifests[] | select(.platform.os == "linux" and .platform.architecture == "amd64") | .digest') || return 1
  [[ $digest =~ ^sha256:[0-9a-f]{64}$ ]] || return 1
  pin_image "$minuspod" "$image" "$digest" "$tag"
}
update_minuspod || {
  echo "update-pins: the MinusPod image was not bumped" >&2
  images_failed=1
}

update_wallos() {
  local wallos=modules/wallos.nix image=docker.io/bellamy/wallos tag digest
  tag=$(skopeo list-tags "docker://$image" | jaq -er '.Tags[] | select(test("^[0-9]+\\.[0-9]+\\.[0-9]+$"))' | sort -V | tail -n1) || return 1
  digest=$(skopeo inspect --raw "docker://$image:$tag" |
    jaq -er '.manifests[] | select(.platform.os == "linux" and .platform.architecture == "amd64") | .digest') || return 1
  [[ $digest =~ ^sha256:[0-9a-f]{64}$ ]] || return 1
  pin_image "$wallos" "$image" "$digest" "$tag"
}
update_wallos || {
  echo "update-pins: the Wallos image was not bumped" >&2
  images_failed=1
}

dashboards=assets/grafana-dashboards.json
names=$(jaq -er 'keys[]' "$dashboards")
while read -r name; do
  id=$(jaq -r --arg n "$name" '.[$n].id' "$dashboards")
  revision=$(curl -fsS "https://grafana.com/api/dashboards/$id" | jaq -er '.revision | numbers')
  [ "$revision" = "$(jaq -r --arg n "$name" '.[$n].revision' "$dashboards")" ] && continue
  hash=$(nix store prefetch-file --json "https://grafana.com/api/dashboards/$id/revisions/$revision/download" < /dev/null | jaq -er .hash)
  jaq --arg n "$name" --argjson r "$revision" --arg h "$hash" '.[$n] += { revision: $r, hash: $h }' "$dashboards" > "$dashboards.new"
  mv "$dashboards.new" "$dashboards"
done <<< "$names"

tack init --resolver

update_providers() {
  local failed=0 project main lock before saved sources source latest
  for project in opentofu/*/; do
    main=${project}main.tf
    lock=${project}.terraform.lock.hcl
    before=$(cat "$main")
    saved=$(mktemp -d)
    cp "$main" "$saved/main.tf"
    [ ! -e "$lock" ] || cp "$lock" "$saved/lock"
    sources=$(grep -oP '^\s*source\s*=\s*"\K[^"]+' "$main")
    while read -r source; do
      latest=$(curl -fsS "https://registry.opentofu.org/v1/providers/$source/versions" |
        jaq -er '[.versions[].version | select(test("^[0-9]+\\.[0-9]+\\.[0-9]+$"))] | sort_by(split(".") | map(tonumber)) | last')
      sed -i "\|source *= \"$source\"|{n;s|version *= \"~> [^\"]*\"|version = \"~> $latest\"|}" "$main"
      grep -qF "version = \"~> $latest\"" "$main"
    done <<< "$sources"
    [ "$(cat "$main")" = "$before" ] || rm -f "$lock"
    if ! tofu -chdir="$project" providers lock -platform=linux_amd64 -platform=linux_arm64 ||
      ! tofu -chdir="$project" init -backend=false -input=false -lockfile=readonly ||
      ! tofu -chdir="$project" validate; then
      cp "$saved/main.tf" "$main"
      rm -f "$lock"
      [ ! -e "$saved/lock" ] || cp "$saved/lock" "$lock"
      echo "update-pins: ${project} does not validate after the provider bump; reverted it, edit main.tf by hand" >&2
      failed=1
    fi
    rm -rf "$saved"
  done
  return "$failed"
}
