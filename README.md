# Playback Helpers

A small Jellyfin plugin for servers whose media disks spin down. A client calls

`POST /PlaybackHelpers/Warmup/{itemId}` (normal Jellyfin authentication)

when a film or episode is opened, and the server reads the first 8 MB and last 2 MB of the file
(and any local alternate versions) in the background. The call answers `202` at once; repeat
calls for the same item within 10 minutes are ignored. Items that are not a video file on disk
get `404`. The plugin has no settings and no pages.

Install: add this repository's `manifest.json` as a plugin catalog, or unzip the build into the
server's plugins folder, then restart Jellyfin.
