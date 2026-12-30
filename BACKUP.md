# Backups

houdini and copperfield each run [Backrest](https://github.com/garethgeorge/backrest), a web UI for
[restic](https://restic.net/). Every night they send an encrypted backup straight to dumbledore.

| Host | Role |
|---|---|
| **houdini** | Runs most apps. Backrest backs up its app folders. |
| **copperfield** | Runs Immich and Paperless. Backrest backs up its app folders. |
| **dumbledore** | Receives the backups. Runs Home Assistant OS with the Restic Server app. |

## Overview

```mermaid
flowchart LR
    subgraph copper["copperfield"]
        dumps["02:00 Immich database dump<br/>03:00 Paperless export"]
        backrest2["Backrest"]
    end

    subgraph houdini["houdini"]
        apps["App folders<br/>and .env files"]
        backrest1["Backrest"]
        cloud["Dropbox<br/>Google Drive"]
        snap["rsnapshot<br/>to be replaced"]
    end

    dumbledore[("dumbledore<br/>one restic repo per host")]

    dumps --> backrest2
    backrest2 -->|03:30| dumbledore
    apps --> backrest1
    backrest1 -->|04:30| dumbledore
    cloud -->|03:30| snap
    snap -->|06:30| dumbledore
```

## Nightly schedule

| Time | Job | Runs in | What it does |
|---|---|---|---|
| Hourly | `syncdropbox.sh`, `syncgoogledrive.sh` | `houdini`'s crontab | Copies both cloud drives to the NAS disk |
| 02:00 | Immich's own database dump | Immich on copperfield | Writes a dump to Immich's `backups` folder |
| 03:00 | `export_paperless.sh` | `copperfield`'s crontab | Exports documents and database to `paperless/export` |
| 03:30 | Plan `docker-apps` | Backrest on copperfield | Backs up `/home/copperfield` to dumbledore |
| 04:30 | Plan `docker-apps` | Backrest on houdini | Backs up `/home/houdini` to dumbledore |

The order on copperfield matters: Backrest must start after the dump and the export are done.

### Not moved to restic yet

Dropbox and Google Drive still use the old OMV jobs. Keep these until both folders are in Backrest on houdini:

| Time | Job | What it does |
|---|---|---|
| 03:30 | Rsnapshot | Saves versions of Dropbox and Google Drive on the NAS disk |
| 06:30 | Rsync `rsnapshot` → `ubuntu` | Copies the snapshots to dumbledore |

## What is left out

Backrest sees each home folder as `/userdata`. These are excluded in the plans:

| Host | Excluded | Why |
|---|---|---|
| copperfield | Immich `thumbs`, `encoded-video` | Immich can recreate them |
| copperfield | Immich `postgres`, Paperless `data` | Live databases. The dump and the export replace them |
| copperfield | `romm`, Stirling PDF's cache and database | |
| houdini | `immich` | Immich now runs on copperfield |
| houdini | Jellyfin's cache, subtitles, attachments and `library.*` | |
| houdini | `minecraft`, AdGuard Home's `work/data`, all logs | |

These are not in any backup job:

- `ebooks/` and `syncthing/` on the NAS disk
- Films, series and music
- Home Assistant itself on dumbledore

**Databases on houdini** are copied while the apps are running, so a copy can be damaged.
Sonarr, Radarr, Lidarr, Prowlarr and Bazarr are safe, because their own backup files are included.

All three hosts are on the same network. Apart from what already lives in Dropbox and Google Drive,
there is no copy in another location.

## Older versions

The server on dumbledore is append-only: houdini and copperfield can add backups but not delete them.
Old versions are therefore removed on dumbledore, not in Backrest.

## Is it working?

- **Uptime Kuma** monitors both Backrest jobs, the Paperless export and the Dropbox and Google Drive syncs.
- **ntfy:** `export_paperless.sh` sends ✅ or ❌ to the `scripts` topic.
- **Backrest** shows each run and its size. Run a check there now and then.

A green check is not proof that a restore works. Try one now and then.

## Restoring

You need the **restic repository password**. Without it the backups cannot be read, so keep it somewhere
other than on these three hosts.

In Backrest, open the plan, pick a snapshot, browse to the files and restore them to `/restore`.
The files end up in `backrest/restore` in the home folder on the host. `/userdata` is read-only.

- **Immich:** put the files back in Immich's library folder, then restore the database dump by following
  [Immich's guide](https://docs.immich.app/administration/backup-and-restore). Use the version in the dump's file name.
- **Paperless:** start an empty Paperless of the **same version** as the export, put the export in its `export` folder and run:
  ```bash
  docker exec paperless-webserver-1 document_importer ../export
  ```
- **Sonarr, Radarr, Lidarr, Prowlarr:** System → Backup → Restore in the app.
- **Bazarr:** System → Backups in the app.
- **Other apps:** stop the container, put its folder back and start it again.
- **Dropbox, Google Drive:** copy the files from `rsnapshot/` or `rclone-deleted/` on the NAS disk.
