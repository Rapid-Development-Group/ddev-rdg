#!/usr/bin/env bash
#ddev-generated
# Keeps the theme's node_modules out of Mutagen. Called from 'ddev rdg-sync'.
#
# Left in the sync, node_modules (~200k files) is written from both sides at once: the
# container (yarn, the theme watcher) and the host (Finder/IDE litter, stale copies).
# That gives "file exists" / directory-vs-missing conflicts, a permanent
# "Mutagen sync completed with problems" on every start, and a slow first sync.
#
# Three parts, all needed:
#   1. a container-only named volume over <docroot>/node_modules;
#   2. an ignore for that path in .ddev/mutagen/mutagen.yml, or Mutagen still tries to
#      write the host copy into the volume and fails with "permission denied";
#   3. a post-start chown, because a fresh volume is root-owned and yarn runs as the
#      ddev user.
#
# Runs on the HOST. Usage: node-modules.sh <ddev_dir> <docroot>
set -euo pipefail

ddev_dir="${1:?ddev dir}"; ddev_dir="${ddev_dir%/}"
docroot="${2:-}"
root="$(cd "$ddev_dir/.." && pwd)"

compose="$ddev_dir/docker-compose.rdg-node_modules.yaml"
hook_config="$ddev_dir/config.rdg-node_modules.yaml"
mutagen="$ddev_dir/mutagen/mutagen.yml"

# Only ours to remove, and only when the project has no theme build to protect.
if [ -z "$docroot" ] || [ ! -f "$root/$docroot/package.json" ]; then
  for f in "$compose" "$hook_config"; do
    [ -f "$f" ] && grep -q '#ddev-generated' "$f" && rm -f "$f"
  done
  exit 0
fi

# A path with a space or YAML metacharacter would need quoting we'd rather not get wrong.
case "$docroot" in *[!a-zA-Z0-9._/-]*)
  echo "rdg: docroot '$docroot' has unusual characters; skipping the node_modules volume." >&2
  exit 0 ;;
esac

target="/var/www/html/$docroot/node_modules"

cat > "$compose" <<YAML
#ddev-generated
# Written by 'ddev rdg-sync'. node_modules lives in a container-only volume so Mutagen
# never syncs it. See rdg/node-modules.sh.
services:
  web:
    volumes:
      - rdg_node_modules:$target
volumes:
  rdg_node_modules:
YAML

cat > "$hook_config" <<YAML
#ddev-generated
# Written by 'ddev rdg-sync'. A new volume is root-owned; yarn runs as the ddev user.
hooks:
  post-start:
    - exec: "sudo chown \$(id -u):\$(id -g) $target"
YAML

# Mutagen ignore. mutagen.yml ships from DDEV with a #ddev-generated marker and is
# overwritten while the marker is there, so editing it means dropping the marker --
# and from then on DDEV no longer updates it. Idempotent.
if [ -f "$mutagen" ] && ! grep -qF "\"/$docroot/node_modules\"" "$mutagen"; then
  tmp="$(mktemp)"
  awk -v line="        - \"/$docroot/node_modules\"" '
    /^#ddev-generated/ { next }
    { print }
    /^[[:space:]]+paths:[[:space:]]*$/ && !done { print line; done = 1 }
  ' "$mutagen" > "$tmp"
  if grep -qF "/$docroot/node_modules" "$tmp"; then
    { echo "# Customized by 'ddev rdg-sync' (node_modules ignore). Not ddev-generated: DDEV will not update it."; cat "$tmp"; } > "$mutagen"
  else
    echo "rdg: no ignore:paths block in $mutagen; add \"/$docroot/node_modules\" by hand." >&2
  fi
  rm -f "$tmp"
fi

echo "Wrote $(basename "$compose"), $(basename "$hook_config"); node_modules is ignored by Mutagen"
echo "First time on a project: 'ddev mutagen reset && ddev restart'. The theme daemon installs dependencies itself."
echo "A one-time 'web_extra_daemons ... spawn error' on that first start is expected; it clears in about 30s."
