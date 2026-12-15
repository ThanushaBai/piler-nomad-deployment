# Piler Email Archive on HashiCorp Nomad

## Project Overview
This repository contains a complete Nomad deployment of **Piler**, an open-source email archive. The upstream Docker Compose configuration was translated into a unified Nomad job (`piler-stack.nomad`) comprising four distinct task groups that run concurrently.

## Architecture & Service Breakdown
The deployment runs four services that communicate over the host network to bypass WSL Docker networking limitations. The `piler-stack.nomad` file breaks these down into four `group` blocks:

1. **MariaDB (`mariadb` group):**
   * **Role:** Stores all metadata, including user accounts, email headers, audit logs, and pointers to the physical email files.
   * **Storage:** Persistent host volume `mariadb_data` mounted at `/var/lib/mysql`.
   * **Exposure:** Exposed internally on port `3306`. Not exposed to the public internet.
2. **Manticore Search (`manticore` group):**
   * **Role:** The search engine that indexes the actual content of the emails (subject, body, attachments). Piler writes to this via SphinxQL.
   * **Storage:** Persistent host volume `manticore_data` mounted at `/var/lib/manticore`.
   * **Exposure:** Exposed internally on port `9306` (SphinxQL). Port `9307` is mapped but this Manticore image only listens on `9306`; Piler is configured to use `9306` for both normal and read-only queries. Not exposed to the public internet.
3. **Memcached (`memcached` group):**
   * **Role:** Caches PHP session data and user preferences for the web UI.
   * **Storage:** Ephemeral (RAM only). No persistent volume required.
   * **Exposure:** Exposed internally on port `11211`. Not exposed to the public internet.
4. **Piler (`piler` group):**
   * **Role:** The core application — SMTP daemon for mail ingestion, archiver daemon for processing/encrypting emails, and the PHP/Nginx web interface.
   * **Storage:** Persistent host volumes `piler_etc` mounted at `/etc/piler` (holds the encryption key and generated configs) and `piler_store` mounted at `/var/piler/store` (encrypted email files).
   * **Exposure:** Exposed on **Port 25 (SMTP)** and **Port 8080 (HTTP)**.

### Why Port 25 and Port 8080? (Exposure Risks)
* **SMTP Port 25:** Piler acts as a mail sink — your primary mail server forwards copies of emails here. If exposed to the internet without firewall rules, anyone can inject spam or malicious payloads into the archive. In production, restrict this to known MTA IPs.
* **HTTP Port 8080:** Serves the unencrypted web UI. In production, place this behind a reverse proxy with TLS (HTTPS) to prevent credential sniffing. Port 80 is held by k3s/Traefik on this WSL host, so Piler's UI was moved to 8080.

## Deployment Design (Nomad & Consul)
* **Single Job, Multiple Groups:** All services run under one Nomad job (`piler-stack.nomad`) using `group` blocks.
* **Dynamic Consul Lookups:** The Piler task uses a Nomad `template` with `{{ range service "piler-db" }}`, `{{ range service "piler-manticore" }}`, and `{{ range service "piler-memcached" }}` to inject backend addresses dynamically into `/local/env`. No hardcoded host IPs in the job file.
* **Secret Management:** The DB password is stored in a Nomad Variable (`nomad/jobs/piler-stack`, key `MYSQL_PASSWORD`). Both MariaDB and Piler tasks read it via `nomadVar` in a template — no plaintext password in the job file.
* **Pinned Image:** Manticore is pinned to `manticoresearch/manticore:25.0.0`.
* **Health Checks:** TCP checks on MariaDB (`3306`), Manticore (`9306`), Memcached (`11211`), and Piler SMTP (`25`); HTTP check on Piler web (`/` on `8080`).
* **Wrapper Script:** `/etc/piler-config/piler-wrapper.sh` is bind-mounted into the Piler container as `/usr/local/bin/piler-wrapper.sh` and set as the `entrypoint`. It waits for the Consul-provided env vars, runs `/start.sh`, rewrites `/etc/piler/config-site.php` with the correct `DB_HOSTNAME`, `DB_PASSWORD`, `SPHINX_HOSTNAME`, `SPHINX_HOSTNAME_READONLY`, and `$memcached_server` values, switches Nginx to listen on 8080, reloads php-fpm, and keeps the container alive with `sleep infinity`.
* **Networking:** All groups use `mode = "host"` to bypass WSL2 Docker bridge DNS issues.

## Verification & Testing
* **Mail Ingestion:** A test email (`Subject: archive test 1`, from `sender@example.com`) was injected via `swaks` into Port 25. The server returned `250 OK`. The email was archived in MariaDB (`metadata` id `1`) and indexed in Manticore (`piler1` count `1`).
* **Root Cause Fixed:** The web UI originally returned `SQLSTATE[HY000] [2002] Connection refused`. The root cause was Manticore only listening on `9306` while Piler's generated config pointed the read-only SphinxQL host to `9307`. Fixed by pointing both `SPHINX_HOSTNAME` and `SPHINX_HOSTNAME_READONLY` to `9306`, and enabling `ADMIN_CAN_POWER_SEARCH = 1` so the admin account can search the archive.
* **Search Before Restart:** In the UI, searching for `archive test` returned the message `archive test 1` (see `screenshots/08-search-before-restart.png`).
* **Full-Stack Restart Test:** The entire job was stopped and restarted:

```bash
nomad job stop piler-stack
nomad job run piler-stack.nomad
```

All four groups returned to `Healthy = 1` after the restart (`screenshots/06-restart-verification.png`, `screenshots/07-combined-stack-terminal.png`).

* **Search After Restart (Persistence):** After logging in again, the archived message `archive test 1` was still present in the search list, confirming that MariaDB, Manticore, and the Piler store all persisted across the full-stack restart (see `screenshots/09-search-after-restart.png`).

## Production Readiness (What must change for real company mail)
Before this archive can hold real company data, the following gaps must be addressed:
1. **DNS & MX Records:** Piler does not replace the primary mail server. Configure the primary mail server (Exchange/Postfix) to journal/BCC all inbound/outbound mail to this Piler instance on port 25.
2. **TLS/SSL:** Port 8080 must be secured with HTTPS (reverse proxy with TLS). Port 25 must be configured with STARTTLS to encrypt mail in transit.
3. **Retention Policies:** Legal retention rules (e.g. 7 years) must be defined in the Piler Admin UI.
4. **Access Control:** The default `admin@local` credentials must be changed immediately. Integration with LDAP/Active Directory is recommended.
5. **Backups:**
   * **Did I test a backup?** No.
   * **What is missing?** A production backup script must run `mysqldump` for MariaDB, copy the Manticore index directory, back up the Piler store (`/var/piler/store`), and back up the encryption key (`/etc/piler/piler.key`). Without the key, archived emails cannot be decrypted.

## Screenshots

### 01. Piler Login
![Piler Login](screenshots/01-piler-login.png)

### 02. Health Monitor
![Health Monitor](screenshots/02-health-monitor.png)

### 03. Audit Log
![Audit Log](screenshots/03-audit-log.png)

### 04. Search Result
![Search Result](screenshots/04-search-result.png)

### 05. Nomad UI - Combined Job Healthy (4/4 Running, Volumes Enabled)
![Nomad UI Healthy](screenshots/05-nomad-ui-healthy.png)

### 06. Restart Verification (Full Stack)
![Restart Verification](screenshots/06-restart-verification.png)

### 07. Combined Stack Terminal Output
![Combined Stack Terminal](screenshots/07-combined-stack-terminal.png)

### 08. Search Before Restart
![Search Before Restart](screenshots/08-search-before-restart.png)

### 09. Search After Restart (Persistence Proven)
![Search After Restart](screenshots/09-search-after-restart.png)

## License
Piler Open Source Edition is licensed under the **GPL (GNU General Public License)**. It allows free internal use for a single server. For enterprise features (S3 storage, multi-node scaling, clustering), a commercial license must be purchased.
