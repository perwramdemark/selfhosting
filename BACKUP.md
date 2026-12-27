# Backups

Everything is collected on houdini's NAS disk during the night and then copied to dumbledore.

| Host | Role |
|---|---|
| **houdini** | Runs most apps, OpenMediaVault (OMV) and the NAS disk. All backup jobs start here. |
| **copperfield** | Runs Immich and Paperless. houdini fetches their data over SSH. |
| **dumbledore** | Holds the second copy. Mounted on houdini as an SMB/CIFS share. |

## Overview

```mermaid
flowchart LR
    cloud["Dropbox<br/>Google Drive"]
    copper["copperfield<br/>Immich, Paperless"]
    apps["houdini<br/>Sonarr, Radarr<br/>Lidarr, Prowlarr<br/>Bazarr"]

    subgraph nas["NAS disk on houdini"]
        files["Synced files"]
        backups["houdini/backups"]
        snap["rsnapshot<br/>older versions"]
    end

    dumbledore[("dumbledore<br/>second copy")]

    cloud -->|every hour| files
    copper -->|02:30 Immich| files
    copper -->|04:00 Paperless| backups
    apps -->|05:00| backups
    files -->|03:30| snap
    files -->|05:00 Immich database| backups
    backups -->|05:30| dumbledore
    snap -->|06:30| dumbledore
```

## Nightly schedule

| Time | Job | Runs in | What it does |
|---|---|---|---|
| Hourly | `syncdropbox.sh`, `syncgoogledrive.sh` | `houdini`'s crontab | Copies both cloud drives to the NAS disk |
| 02:00 | Immich's own database dump | Immich on copperfield | Writes a dump to Immich's `backups` folder |
| 02:30 | `sync_immich_to_nas.sh` | root's crontab | Copies photos and database dumps to `immich/` |
| 03:30 | Rsnapshot | OMV | Saves versions of Dropbox, Google Drive and Immich's `library` and `upload` |
| 04:00 | `sync_paperless_to_nas.sh` | root's crontab | Exports Paperless and copies the export to `houdini/backups/paperless` |
| 05:00 | `copy_backups_to_nas.sh` | `houdini`'s crontab | Collects the apps' own backups and Immich's database dumps in `houdini/backups` |
| 05:30 | Rsync `backups` → `ubuntu` | OMV | Copies `houdini/backups` to dumbledore |
| 06:30 | Rsync `rsnapshot` → `ubuntu` | OMV | Copies the snapshots to dumbledore |

The order matters: each job uses what an earlier one produced.

## Where things are

Paths on the NAS disk start with `/srv/dev-disk-by-uuid-0690e9fe-6a27-4996-832c-be833cab6446/`,
and dumbledore is mounted at `/srv/remotemount/ubuntu/`.

| Data | NAS disk | dumbledore | Older versions |
|---|---|---|---|
| Dropbox, Google Drive | `Dropbox/`, `GoogleDrive/` | `srv/<disk>/Dropbox`, `srv/<disk>/GoogleDrive` | Daily, weekly and monthly |
| Immich photos | `immich/` | `srv/<disk>/immich` | One snapshot, plus deleted files for 30 days |
| Immich database | `immich/backups/` | `immich/` | One dump per night |
| Paperless | `houdini/backups/paperless/` | `paperless/` | Latest export, plus deleted files for 30 days |
| Sonarr, Radarr, Lidarr, Prowlarr, Bazarr | `houdini/backups/<app>/` | `<app>/` | The apps' own backup files |

Files that disappear from the source are not lost straight away. They are moved to
`rclone-deleted/`, `immich-deleted/` or `paperless-deleted/` on the NAS disk, in a folder named after the date.

## Is it working?

- **ntfy:** the Immich, Paperless and app backup scripts send ✅ or ❌ to the `scripts` topic. No message at all also means something is wrong.
- **Uptime Kuma:** the Dropbox and Google Drive monitors go down if a sync fails.
- **OMV's jobs** are not covered by either, so check now and then that dumbledore has fresh files:

```bash
sudo ls -lt /srv/remotemount/ubuntu/immich | head -3
sudo ls -lt /srv/remotemount/ubuntu/srv/*/Dropbox | head -3
```

Logs are in `/home/houdini/scripts/`: `rclone.log`, `immich_sync.log`, `paperless_sync.log` and `backup_copy.log`.

## Restoring

Try a restore now and then. A backup that has never been restored is only a guess.

- **Single files** from Dropbox, Google Drive or Immich: copy them from `rsnapshot/` or one of the `-deleted` folders.
- **Immich:** put the files back in Immich's library folder on copperfield, then restore the database dump by following [Immich's guide](https://docs.immich.app/administration/backup-and-restore). Use the version in the dump's file name.
- **Paperless:** start an empty Paperless of the **same version** as the export, put the export in its `export` folder and run:
  ```bash
  docker exec paperless-webserver-1 document_importer ../export
  ```
- **Sonarr, Radarr, Lidarr, Prowlarr:** System → Backup → Restore in the app.
- **Bazarr:** System → Backups in the app.

## Not backed up

- `ebooks/` and `syncthing/` on the NAS disk
- App data for Pocket ID, Tinyauth, Nginx Proxy Manager, AdGuard Home, Seerr, FreshRSS, CrossPoint Sync, Uptime Kuma, Beszel and ntfy
- The `.env` files, which are not in this repo either
- Films, series and music in `/mnt/data/media`

houdini, copperfield and dumbledore are on the same network. Apart from what already lives in Dropbox and
Google Drive, there is no copy in another location.

## Setting up access to copperfield

The Immich and Paperless scripts use SSH keys in `/root/.ssh/` on houdini. Each key can do only one thing,
which is set in `/home/copperfield/.ssh/authorized_keys` on copperfield:

```
command="/usr/bin/rrsync -ro /home/copperfield/immich/library",restrict ssh-ed25519 … immich-backup
command="docker exec paperless-webserver-1 document_exporter ../export --delete --compare-json --no-progress-bar",restrict ssh-ed25519 … paperless_export
command="/usr/bin/rrsync -ro /home/copperfield/paperless/export",restrict ssh-ed25519 … paperless_backup
```

The `copperfield` user must be in the `_ssh` group, because OMV only allows SSH logins for that group and `root`.
