# 🏡 My Homelab Setup

This repository documents the containers running in my personal homelab. It includes services for media management, networking, security, notifications, and user interface improvements. All services are containerized and orchestrated using Docker.

<p>This is my home screen in mobile view with most of my apps running.</p>
<p align="center">
<img src="https://github.com/user-attachments/assets/70499eab-b4f1-49d5-a276-51b291e4b4bd" alt="Mobile Home Screen" width="300">
</p>

---

## 🔧 Infrastructure & Management Tools

### **[Dockge](https://github.com/louislam/dockge)**

* **Image**: `louislam/dockge`
* **Purpose**: A web-based Docker Compose stack manager. Helps visualize and control multiple Docker stacks easily.

### **[Tugtainer](https://github.com/quenary/tugtainer)**

* **Image**: `ghcr.io/quenary/tugtainer`
* **Purpose**: Checks for and applies container image updates.

### **[Cloudflared](https://developers.cloudflare.com/cloudflare-one/connections/connect-apps/)**

* **Image**: `cloudflare/cloudflared`
* **Purpose**: Exposes internal services to the public securely using Cloudflare Tunnel, bypassing the need for port forwarding.

---

## 🔐 Network & Security

### **[AdGuard Home](https://github.com/AdguardTeam/AdGuardHome)**

* **Image**: `adguard/adguardhome`
* **Purpose**: DNS-level ad and tracker blocking. Acts as a local DNS server and provides privacy filtering.

### **[AdGuard Home sync](https://github.com/bakito/adguardhome-sync)**

* **Image**: `lscr.io/linuxserver/adguardhome-sync`
* **Purpose**: Replicates the AdGuard Home configuration to a second instance.

### **[Pocket ID](https://pocket-id.org/)**

* **Image**: `ghcr.io/pocket-id/pocket-id`
* **Purpose**: OIDC provider with passkey login.

### **[Tinyauth](https://github.com/steveiliop56/tinyauth)**

* **Image**: `ghcr.io/steveiliop56/tinyauth`
* **Purpose**: Login gate in front of proxied services, using Pocket ID.

### **[Tailscale](https://tailscale.com/)**

* **Image**: `tailscale/tailscale`
* **Purpose**: VPN mesh client and subnet router.

---

## 📬 Notifications & Messaging

### **[ntfy](https://ntfy.sh/)**

* **Image**: `binwiederhier/ntfy`
* **Purpose**: Push notification service for sending messages to devices using simple HTTP.

---

## 🗣️ Monitoring

### **[Beszel](https://github.com/henrygd/beszel)**

* **Image**: `henrygd/beszel` & `henrygd/beszel-agent`
* **Purpose**: Monitoring tool for all your servers and docker containers. Great graphs!

### **[Uptime Kuma](https://uptime.kuma.pet)**

* **Image**: `louislam/uptime-kuma`
* **Purpose**: Self-hosted monitoring tool with great abilities for notifications and alerting.

---

## 🎬 Media & Entertainment Stack

### **[Jellyfin](https://jellyfin.org/)**

* **Image**: `jellyfin/jellyfin`
* **Purpose**: Media server for streaming movies, TV shows, music, and more.

### **[Immich](https://immich.app/)**

* **Image**: `ghcr.io/immich-app/immich-server`
* **Purpose**: Photo and video management.

### **[Calibre-Web](https://github.com/janeczku/calibre-web)**

* **Image**: `lscr.io/linuxserver/calibre-web`
* **Purpose**: E-book library.

### **[Seerr](https://github.com/seerr-team/seerr)**

* **Image**: `ghcr.io/seerr-team/seerr`
* **Purpose**: Request management for Jellyfin users. Allows family/friends to request new content.

### **[Radarr](https://radarr.video/)**

* **Image**: `lscr.io/linuxserver/radarr`
* **Purpose**: Automated movie downloading via BitTorrent or Usenet.

### **[Sonarr](https://sonarr.tv/)**

* **Image**: `lscr.io/linuxserver/sonarr`
* **Purpose**: TV series management and automated downloading.

### **[Bazarr](https://www.bazarr.media/)**

* **Image**: `lscr.io/linuxserver/bazarr`
* **Purpose**: Automatically downloads subtitles for use with Radarr and Sonarr.

### **[Prowlarr](https://github.com/Prowlarr/Prowlarr)**

* **Image**: `lscr.io/linuxserver/prowlarr`
* **Purpose**: Indexer manager that integrates with Radarr, Sonarr, and others.

### **[Transmission with OpenVPN](https://github.com/haugene/docker-transmission-openvpn)**

* **Image**: `haugene/transmission-openvpn`
* **Purpose**: Torrent client with built-in VPN support for secure downloads.

---

## 🌐 Web & Proxy

### **[Nginx Proxy Manager](https://nginxproxymanager.com/)**

* **Image**: `jc21/nginx-proxy-manager`
* **Purpose**: Reverse proxy with a simple web UI for managing proxy hosts and SSL certs.

---

## 📊 Dashboard

### **[Glance](https://github.com/glanceapp/glance)**

* **Image**: `glanceapp/glance`
* **Purpose**: Dashboard for all services, configured in `glance/config/`.

---

## 💾 Backups

Data is collected on houdini's NAS disk every night and copied to a second machine. See **[BACKUP.md](BACKUP.md)** for a diagram, the schedule and how to restore.

---

## 📁 Notes

* All services are designed to be accessible securely and locally.
* Port mappings are configured to avoid conflicts and expose services as needed.
* Copy `.env.example` to `.env` in each stack, and in `scripts/`, and fill in the values.

---
