#!/usr/bin/env bash
#
# Local firmware build for the Mriya keyboard.
#
# Runs in the same Docker image and with the same west/build steps as the
# GitHub Actions workflow (.github/workflows/build.yml), so the output matches
# the CI artifact. ZMK and Zephyr sources are cached in the Docker volume named
# below, so only the first build (and occasional updates) downloads anything.
#
# ZMK_IMAGE and ZMK_BUILD_VOLUME can be set in the environment to use a
# different Docker image or cache volume.

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMAGE="${ZMK_IMAGE:-zmkfirmware/zmk-build-arm:stable}"
VOLUME="${ZMK_BUILD_VOLUME:-zmk-config-mriya-build}"
OUT="$REPO/firmware"
UPDATE_INTERVAL=$((7 * 24 * 60 * 60)) # seconds: ZMK sources older than this get refreshed

usage() {
  cat <<'USAGE'
Usage: ./build.sh [left|right|settings_reset]... [options]

  ./build.sh                 build both halves into ./firmware
  ./build.sh left            only the left (central) half
  ./build.sh right           only the right half
  ./build.sh settings_reset  settings_reset firmware for nice_nano_v2

Options:
  --update   fetch the latest Docker image and ZMK sources before building
  --offline  never update anything (no network needed)
  --fast     incremental build instead of a clean one
  -h, --help show this help
USAGE
}

targets=""
force_update=0
offline=0
pristine="-p"
for arg in "$@"; do
  case "$arg" in
    left|right|settings_reset) targets="$targets $arg" ;;
    --update) force_update=1 ;;
    --offline) offline=1 ;;
    --fast) pristine="" ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $arg" >&2; echo >&2; usage >&2; exit 2 ;;
  esac
done
targets="${targets# }"
[ -n "$targets" ] || targets="left right"

if ! docker info >/dev/null 2>&1; then
  if [ -d /Applications/OrbStack.app ]; then
    echo "Starting OrbStack..."
    open -a OrbStack
    for _ in $(seq 1 60); do
      docker info >/dev/null 2>&1 && break
      sleep 1
    done
  fi
  if ! docker info >/dev/null 2>&1; then
    echo "Docker is not running. Start OrbStack (or Docker Desktop) and try again." >&2
    exit 1
  fi
fi

mkdir -p "$OUT"
if [ "$force_update" = 1 ]; then
  docker pull "$IMAGE"
fi

docker run --rm -i \
  -v "$VOLUME":/work \
  -v "$REPO":/cfg:ro \
  -v "$OUT":/out \
  -e TARGETS="$targets" \
  -e UPDATE="$force_update" \
  -e OFFLINE="$offline" \
  -e UPDATE_INTERVAL="$UPDATE_INTERVAL" \
  -e PRISTINE="$pristine" \
  "$IMAGE" bash -s <<'CONTAINER'
set -eu
mkdir -p /work
cd /work

# First run: create the west workspace from config/west.yml.
if [ ! -d .west ]; then
  cp -R /cfg/config config
  west init -l config
  UPDATE=1
fi

# Refresh the ZMK/Zephyr sources when asked, when west.yml changes or when stale.
west_yml_hash="$(sha256sum /cfg/config/west.yml | cut -d ' ' -f1)"
last_update="$(cat .last-update 2>/dev/null || echo 0)"
if [ "$OFFLINE" != 1 ]; then
  if [ "$UPDATE" = 1 ] || [ "$west_yml_hash" != "$(cat .west-yml.sha 2>/dev/null)" ] ||
    [ $(( $(date +%s) - last_update )) -gt "$UPDATE_INTERVAL" ]; then
    west update --fetch-opt=--filter=tree:0
    date +%s > .last-update
    echo "$west_yml_hash" > .west-yml.sha
  fi
elif [ "$west_yml_hash" != "$(cat .west-yml.sha 2>/dev/null)" ]; then
  echo "WARNING: config/west.yml changed, but --offline skips 'west update'." >&2
fi

# Always build with the current keymap and config from the repo.
rm -rf config
cp -R /cfg/config config
west zephyr-export

for target in $TARGETS; do
  shield=""
  case "$target" in
    left) board=mriya_left ;;
    right) board=mriya_right ;;
    settings_reset) board=nice_nano_v2; shield=settings_reset ;;
  esac
  echo "==> Building $target"
  # shellcheck disable=SC2086  # $PRISTINE is either empty or "-p"
  west build $PRISTINE -s zmk/app -d "build/$target" -b "$board" -- \
    -DZMK_CONFIG=/work/config -DZMK_EXTRA_MODULES=/cfg ${shield:+-DSHIELD=$shield}
  cp "build/$target/zephyr/zmk.uf2" "/out/${shield:+$shield-}$board-zmk.uf2"
done
CONTAINER

echo
echo "Firmware in $OUT:"
ls -lh "$OUT"/*.uf2
echo
echo "Flash: double-tap reset on a half and drag its .uf2 file onto the USB drive."
