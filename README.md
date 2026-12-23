# Playback Helpers

A small Jellyfin plugin for servers whose media disks spin down. A client calls

`POST /PlaybackHelpers/Warmup/{itemId}` (normal Jellyfin authentication)

when a film or episode is opened, and the server reads the first 8 MB and last 2 MB of the file
(and any local alternate versions) in the background. The call answers `202` at once; repeat
calls for the same item within 10 minutes are ignored. One small read at a random place comes first,
so the disk wakes even when the server still has both ends of the file in memory. Each warm-up is
one line in Jellyfin's log, with the time the disk took to answer. Items that are not a video file on disk
get `404`. The plugin has no settings and no pages.

## Install

From Jellyfin: add this address under Plugins → Repositories, install *Playback Helpers* and restart.

`https://github.com/perlingon/jellyfin-plugin-playback-helpers/releases/latest/download/manifest.json`

Or with `install.sh`, on a server that runs Jellyfin in Docker. The repository goes in `service/`
and the downloaded plugin zips in `work/`:

```sh
git clone https://github.com/perlingon/jellyfin-plugin-playback-helpers /mnt/user/appdata/playback-helpers/service
cd /mnt/user/appdata/playback-helpers/service && sh install.sh
```

Update with `git pull && sh install.sh`. Jellyfin is restarted only when the version is new.
`sh install.sh --dry-run` shows what would be done. Settings are listed at the top of the script.

## Release

Raise `VERSION` and the changelog in `package.sh`. When that reaches `main`, GitHub Actions publishes
the zip and `manifest.json` as release `plugin-v<version>`.
