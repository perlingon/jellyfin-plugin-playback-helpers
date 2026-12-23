#!/bin/sh
# Installs (or updates) the Playback Helpers plugin in a Jellyfin that runs in Docker.
#
#   cd /mnt/user/appdata/playback-helpers/service && git pull && sh install.sh
#   sh install.sh --dry-run     only show what would be done
#
# Folders:
#   $BASE/service   this repository
#   $BASE/work      the downloaded plugin zips. Outside the repository, so git never touches it.
#
# The plugin has no service of its own, so no container is created. It is installed only when VERSION
# is newer than the one Jellyfin has: the release zip is downloaded from GitHub to work/, Jellyfin is
# stopped while the folders change, and is started again, also if a step fails.
#
# Environment variables (default in parentheses):
#   BASE (/mnt/user/appdata/playback-helpers)  SERVICE ($BASE/service)  WORK ($BASE/work)
#   JELLYFIN_CONTAINER (Jellyfin)
#   PLUGINS (<Jellyfin's config>/plugins or /data/plugins)  Jellyfin's plugin folder
#   RESTART_JELLYFIN=0   install the plugin but leave Jellyfin running
set -eu

BASE=${BASE:-/mnt/user/appdata/playback-helpers}
SERVICE=${SERVICE:-$BASE/service}
WORK=${WORK:-$BASE/work}
JELLYFIN_CONTAINER=${JELLYFIN_CONTAINER:-Jellyfin}
RESTART=${RESTART_JELLYFIN:-1}
REPO=perlingon/jellyfin-plugin-playback-helpers
GUID=b3d1f5a2-6c47-4e0a-9a1d-7f2c8e4b5d90
DRY=0
[ "${1:-}" = "--dry-run" ] && DRY=1

say() { echo "playback-helpers: $*"; }
die() { echo "playback-helpers: ERROR: $*" >&2; exit 1; }
run() { if [ $DRY = 1 ]; then echo "  (dry run) $*" >&2; else "$@"; fi; }

command -v docker >/dev/null || die "docker is not available here"
docker inspect "$JELLYFIN_CONTAINER" >/dev/null 2>&1 || die "no container named $JELLYFIN_CONTAINER (set JELLYFIN_CONTAINER)"
[ -f "$SERVICE/VERSION" ] || die "$SERVICE/VERSION is missing (git clone https://github.com/$REPO $SERVICE)"
WANT=$(cat "$SERVICE/VERSION")

# --- Jellyfin's plugin folder
if [ -z "${PLUGINS:-}" ]; then
    CONFIG=$(docker inspect "$JELLYFIN_CONTAINER" --format '{{range .Mounts}}{{.Source}}|{{.Destination}}{{println}}{{end}}' \
        | awk -F'|' '$2 == "/config" { print $1 }')
    for d in "$CONFIG/plugins" "$CONFIG/data/plugins"; do
        if [ -n "$CONFIG" ] && [ -d "$d" ]; then PLUGINS=$d; break; fi
    done
fi
[ -n "${PLUGINS:-}" ] && [ -d "$PLUGINS" ] || die "cannot find Jellyfin's plugin folder (set PLUGINS)"

# --- what is there now
newer() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" = "$1" ]; }
metaver() { sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$1" | head -1; }
# our folders: those with our GUID, and half-removed ones (no meta.json left) with our name
ours() {
    if [ -f "$1/meta.json" ]; then grep -q "$GUID" "$1/meta.json"; return; fi
    case "$(basename "$1")" in PlaybackHelpers_*|"Playback Helpers_"*) return 0 ;; esac
    return 1
}
HAVE=""
for d in "$PLUGINS"/*/; do
    d=${d%/}
    [ -f "$d/meta.json" ] && ours "$d" || continue
    v=$(metaver "$d/meta.json")
    if [ -z "$HAVE" ] || newer "$v" "$HAVE"; then HAVE=$v; fi
done
say "plugin folder: $PLUGINS"
say "work folder:   $WORK"
if [ -n "$HAVE" ] && ! newer "$WANT" "$HAVE"; then
    say "Playback Helpers $HAVE is already in Jellyfin (the repository has $WANT), nothing to do"
    exit 0
fi

# --- the zip, checked before Jellyfin is stopped
say "installing Playback Helpers $WANT${HAVE:+ (replaces $HAVE)}"
ZIP="$WORK/PlaybackHelpers_$WANT.zip"
run mkdir -p "$WORK"
if [ ! -f "$ZIP" ]; then
    URL="https://github.com/$REPO/releases/download/plugin-v$WANT/PlaybackHelpers_$WANT.zip"
    if ! run curl -fsSL -o "$ZIP.part" "$URL"; then
        rm -f "$ZIP.part"
        die "could not download $URL. The release is made a minute or two after a merge; the repository must be public"
    fi
    run mv "$ZIP.part" "$ZIP"
fi
NEW="$WORK/unpacked"
run rm -rf "$NEW"
run mkdir -p "$NEW"
run unzip -oq "$ZIP" -d "$NEW" || { rm -rf "$NEW" "$ZIP"; die "the zip is damaged and was removed; run install.sh again"; }
[ $DRY = 1 ] || [ -f "$NEW/meta.json" ] || die "$ZIP has no meta.json"

# --- swap. A running Jellyfin writes into its plugin folders, so it is stopped meanwhile.
if [ "$RESTART" = 1 ]; then
    say "stopping $JELLYFIN_CONTAINER while the plugin is replaced (playback in progress is interrupted)"
    trap 'say "starting $JELLYFIN_CONTAINER"; run docker start "$JELLYFIN_CONTAINER" >/dev/null || true' EXIT
    run docker stop "$JELLYFIN_CONTAINER" >/dev/null
    for d in "$PLUGINS"/*/; do
        d=${d%/}
        ours "$d" || continue
        say "removing $(basename "$d")"
        run rm -rf "$d" || say "NOTE: could not remove all of $d; remove it by hand"
    done
else
    say "older versions are left in place (Jellyfin is running); Jellyfin picks the newest"
fi
DEST="$PLUGINS/PlaybackHelpers_$WANT"
run rm -rf "$DEST"
run cp -r "$NEW" "$DEST"
run chown -R "$(stat -c %u:%g "$PLUGINS")" "$DEST"
run rm -rf "$NEW"
if [ "$RESTART" != 1 ]; then
    say "restart Jellyfin yourself to load $WANT"
    exit 0
fi
trap - EXIT
say "starting $JELLYFIN_CONTAINER"
SINCE=$(date +%s)
run docker start "$JELLYFIN_CONTAINER" >/dev/null
[ $DRY = 1 ] && exit 0

# --- did Jellyfin load it?
i=0
until docker logs --since "$SINCE" "$JELLYFIN_CONTAINER" 2>&1 | grep -q "Loaded plugin: Playback Helpers $WANT"; do
    i=$((i + 1)); [ $i -gt 90 ] && die "Jellyfin has not reported the plugin as loaded; see docker logs $JELLYFIN_CONTAINER"
    sleep 1
done
say "done: Jellyfin has loaded Playback Helpers $WANT"
