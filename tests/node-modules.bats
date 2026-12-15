#!/usr/bin/env bats

setup() {
  SCRIPT="$BATS_TEST_DIRNAME/../rdg/node-modules.sh"
  R="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$R/.ddev/mutagen" "$R/app/web"
  echo '{}' > "$R/app/web/package.json"
  printf '#ddev-generated\nsync:\n  defaults:\n    ignore:\n      paths:\n        - "/.git"\n' > "$R/.ddev/mutagen/mutagen.yml"
}

@test "writes the volume, the chown hook, and the mutagen ignore" {
  run bash "$SCRIPT" "$R/.ddev" app/web
  [ "$status" -eq 0 ]
  grep -qF 'rdg_node_modules:/var/www/html/app/web/node_modules' "$R/.ddev/docker-compose.rdg-node_modules.yaml"
  grep -qF 'sudo chown' "$R/.ddev/config.rdg-node_modules.yaml"
  grep -qF '"/app/web/node_modules"' "$R/.ddev/mutagen/mutagen.yml"
}

@test "drops mutagen.yml's generated marker so DDEV stops overwriting the edit" {
  bash "$SCRIPT" "$R/.ddev" app/web
  ! grep -q '^#ddev-generated' "$R/.ddev/mutagen/mutagen.yml"
}

@test "is idempotent" {
  bash "$SCRIPT" "$R/.ddev" app/web
  cp "$R/.ddev/mutagen/mutagen.yml" "$BATS_TEST_TMPDIR/once"
  bash "$SCRIPT" "$R/.ddev" app/web
  diff "$BATS_TEST_TMPDIR/once" "$R/.ddev/mutagen/mutagen.yml"
}

@test "removes its own files when the docroot has no package.json" {
  bash "$SCRIPT" "$R/.ddev" app/web
  rm "$R/app/web/package.json"
  bash "$SCRIPT" "$R/.ddev" app/web
  [ ! -e "$R/.ddev/docker-compose.rdg-node_modules.yaml" ]
  [ ! -e "$R/.ddev/config.rdg-node_modules.yaml" ]
}

@test "skips a docroot with unusual characters" {
  run bash "$SCRIPT" "$R/.ddev" 'app/we b'
  [ "$status" -eq 0 ]
  [ ! -e "$R/.ddev/docker-compose.rdg-node_modules.yaml" ]
}
