# Backups

houdini and copperfield each run [Backrest](https://github.com/garethgeorge/backrest), a web UI for
[restic](https://restic.net/). Every night they send an encrypted backup straight to dumbledore.

| Host | Role |
|---|---|
| **houdini** | Runs most apps. Backrest backs up its app folders, Dropbox and Google Drive. |
| **copperfield** | Runs Immich and Paperless. Backrest backs up its app folders. |
| **dumbledore** | Receives the backups. Runs Home Assistant OS with the Restic Server app. |

## Overview

```mermaid
flowchart LR
    subgraph cloud["Internet"]
        gdrive["Google Drive"]
        dropbox["Dropbox"]
    end

    subgraph home["Home network"]
        fw{{"🔥 Firewall"}}

        subgraph houdini["houdini"]
            nas["Copies on<br/>the NAS disk"]
            dumps1["04:15 SQLite copies"]
            apps1["App folders<br/>and .env files"]
            backrest1["Backrest"]
        end

        subgraph copperfield["copperfield"]
            dumps["02:00 Immich dump<br/>03:00 Paperless export<br/>03:15 SQLite copies"]
            apps2["App folders<br/>and .env files"]
            backrest2["Backrest"]
        end

        subgraph dumbledore["dumbledore"]
            rest[("Restic Server<br/>one repo per host")]
            ha["Home Assistant"]
        end
    end

    gdrive -->|04:05 rclone| fw
    dropbox -->|04:00 rclone| fw
    fw --> nas
    nas -->|04:45 cloud-apps| backrest1
    apps1 -->|04:30 docker-apps| backrest1
    dumps1 --> apps1
    dumps --> apps2
    apps2 -->|03:30 docker-apps| backrest2
    backrest1 --> rest
    backrest1 ~~~ ha
    backrest2 --> rest
    ha -->|own backup, via add-on| fw
    fw -->|Home Assistant backup| gdrive

    style home fill:transparent,stroke:#3fb950,stroke-width:2px,stroke-dasharray:6 4
    style fw stroke:#f85149,stroke-width:2px
```

## Nightly schedule

| Time | Job | Runs in | What it does |
|---|---|---|---|
| 02:00 | Immich's own database dump | Immich on copperfield | Writes a dump to Immich's `backups` folder |
| 03:00 | `export_paperless.sh` | `copperfield`'s crontab | Exports documents and database to `paperless/export` |
| 03:15 | `export_databases.sh` | root's crontab on copperfield | Copies all SQLite databases to `db-dumps`, checks that Immich's dump is fresh |
| 03:30 | Plan `docker-apps` | Backrest on copperfield | Backs up `/home/copperfield` to dumbledore |
| 04:00 | `syncdropbox.sh` | `houdini`'s crontab | Fetches Dropbox to the NAS disk |
| 04:05 | `syncgoogledrive.sh` | `houdini`'s crontab | Fetches Google Drive to the NAS disk |
| 04:15 | `export_databases.sh` | root's crontab on houdini | Copies all SQLite databases to `db-dumps` |
| 04:30 | Plan `docker-apps` | Backrest on houdini | Backs up `/home/houdini` to dumbledore |
| 04:45 | Plan `cloud-apps` | Backrest on houdini | Backs up Dropbox and Google Drive to dumbledore |

The order matters: Backrest must start after the dumps, the export and the syncs are done.

restic cannot read from Dropbox or Google Drive directly, so rclone fetches the files first. rclone keeps no
older versions, restic does that. The cloud drives have their own plan, because `docker-apps` skips logs and
would leave out files such as `*.log` from Dropbox too.

**Home Assistant** on dumbledore has its own backup. An add-on sends it to Google Drive, in the folder
`Home Assistant Snapshots`. It is fetched together with the rest of Google Drive. If several
backups have the same name, only one of them is fetched. All of them remain in Google Drive.

## What is left out

Backrest sees each home folder as `/userdata`, and Dropbox and Google Drive as `/nas/Dropbox` and `/nas/GoogleDrive`. These are excluded in the `docker-apps` plans. `cloud-apps` has no exclusions:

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

## Databases

A database file that is copied while its app is writing can be damaged. `export_databases.sh` therefore makes
a safe, checked copy of every SQLite database in the home folder first. It finds them by itself, so new apps
are included automatically. The copies are in `db-dumps`, with the same path as the original:
`pocket-id/pocket-id.db` becomes `db-dumps/pocket-id/pocket-id.db`. Only root can read them, because they
contain secrets.

**When restoring, use the copy in `db-dumps`**, not the file in the app's folder.

The script skips Syncthing's index, the arr apps' logs and old copies made by the apps. Immich is the only
app with Postgres, and makes its own dump. Paperless is covered by its export.

All three hosts are on the same network. Apart from what already lives in Dropbox and Google Drive,
including Home Assistant's backup, there is no copy in another location.

## Older versions

The server on dumbledore is append-only: houdini and copperfield can add backups but not delete them.
Old versions are therefore removed on dumbledore, not in Backrest.

## Is it working?

- **Uptime Kuma** monitors the Backrest plans, the database copies, the Paperless export and the Dropbox and Google Drive syncs.
- **ntfy:** `export_databases.sh`, `export_paperless.sh`, `syncdropbox.sh` and `syncgoogledrive.sh` send ✅ or ❌ to the `scripts` topic.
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
- **Other apps:** stop the container and put its folder back. Replace each database with its copy from `db-dumps`,
  with the same owner as the original, and delete any `-wal` and `-shm` files next to it. Start the container again.
- **Dropbox, Google Drive:** restore the files and upload them again. Files put back only on the NAS disk are removed by the next sync.
- **Home Assistant:** restore the backup from Google Drive with the add-on. If that is not possible, use the
  copy in `GoogleDrive/Home Assistant Snapshots` on the NAS disk, or an older version from restic. If it is encrypted, you need its password.
