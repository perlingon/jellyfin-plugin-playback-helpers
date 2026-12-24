#!/bin/sh
# Builds the plugin and zips it for manual install.
set -e
cd "$(dirname "$0")"
VERSION=${VERSION:-$(cat VERSION)}
rm -rf dist && mkdir -p dist
out=dist/build
dotnet publish src/Jellyfin.Plugin.PlaybackHelpers -c Release -f net10.0 -o "$out" -p:AssemblyVersion="$VERSION" -p:FileVersion="$VERSION" >/dev/null
rm -f "$out"/*.pdb
cat > "$out/meta.json" <<JSON
{
  "category": "General",
  "guid": "b3d1f5a2-6c47-4e0a-9a1d-7f2c8e4b5d90",
  "name": "Playback Helpers",
  "description": "Small server-side helpers for smoother playback in third-party clients. First feature: wake sleeping disks before playback.",
  "overview": "Server helpers for smoother playback",
  "owner": "perlingon",
  "targetAbi": "12.0.0.0",
  "version": "$VERSION",
  "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "changelog": "The time in the log now includes opening the file, which can be what wakes the disk.",
  "status": "Active",
  "autoUpdate": false,
  "imagePath": "",
  "assemblies": []
}
JSON
(cd "$out" && zip -qr "../PlaybackHelpers_${VERSION}.zip" .)
rm -rf "$out"
ls dist
