#!/usr/bin/env bash
set -euo pipefail

cache="https://${CACHIX_CACHE_NAME:?}.cachix.org"
plan="${RUNNER_TEMP:?}/cepheus-plan.json"

# Check the exact signed store path. Ignore cached misses from before upload.
verify() {
  nix store verify --store "$cache" --sigs-needed 1 \
    --option narinfo-cache-negative-ttl 0 "$@"
}

if [[ $1 == probe ]]; then
  # A successful setup step alone does not prove the action chose daemon mode.
  socket="${CACHIX_DAEMON_DIR:?Cachix daemon unavailable}/daemon.sock"
  # The action spawns the daemon asynchronously. Wait for its socket to bind.
  for ((attempt=0; attempt<30; attempt++)); do
    [[ -S $socket ]] && break
    sleep 1
  done
  if [[ ! -S $socket ]]; then
    echo '::error::Cachix daemon did not create its socket within 30 seconds.'
    exit 1
  fi
  nix config show substituters | grep -F "$cache"
  probe=$(nix build --no-link --print-out-paths --impure --file ci/probe.nix)
  # Only the post-build hook can publish this unique output. Read the full NAR.
  for delay in 1 2 4 8 16 30; do
    sleep "$delay"
    if verify "$probe"; then exit 0; fi
  done
  echo '::error::Cachix round trip failed. Check token permissions, quota and post-build hook.'
  exit 1
fi

for stage in "$@"; do
  path=$(jq -er --arg key "$stage" '.[$key].path' "$plan")
  target=$(jq -er --arg key "$stage" '.[$key].target' "$plan")
  hash=${path##*/}
  status=$(curl --silent --show-error --location --retry 3 --max-time 20 \
    --output /dev/null --write-out '%{http_code}' "$cache/${hash%%-*}.narinfo")
  case "$status" in
    200)
      # Never silently recompile an output already advertised by Cachix.
      verify --no-contents "$path"
      result=restored
      echo "Cache hit: $path"
      nix build --max-jobs 0 --no-link "$target"
      ;;
    404)
      result=published
      echo "Cache miss: $path"
      nix build --no-link -L "$target"
      # The daemon pushes dependencies during the build. Confirm this stage
      # before moving on, including after a transient background push failure.
      if ! verify --no-contents "$path" 2>/dev/null; then
        cachix push "$CACHIX_CACHE_NAME" "$path"
        verify --no-contents "$path"
      fi
      ;;
    *) echo "::error::Cache returned HTTP $status for $path"; exit 1 ;;
  esac
  test -e "$path"
  ln -s "$path" "result-$stage"
  echo "- $stage ($result) — verified \`$path\`" >> "$GITHUB_STEP_SUMMARY"
done
