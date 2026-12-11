# Piler Email Archive on HashiCorp Nomad

## Project Overview
This repository contains a complete Nomad deployment of **Piler**, an open-source email archive. The upstream Docker Compose configuration was translated into a unified Nomad job (`piler-stack.nomad`) comprising four distinct task groups that run concurrently.

## Architecture & Service Breakdown
The deployment runs four services that communicate over the host network to bypass WSL Docker networking limitations. The `piler-stack.nomad` file breaks these down into four `group` blocks:

1. **MariaDB (`mariadb` group):** 
   * **Role:** Stores all metadata, including user accounts, email headers, audit logs, and pointers to the physical email files.
   * **Storage:** Requires persistent storage for `/var/lib/mysql`.
   * **Exposure:** Exposed internally on port `3306`. It is not exposed to the public internet.
2. **Manticore Search (`manticore` group):**
   * **Role:** The search engine that indexes the actual content of the emails (subject, body, attachments). Piler writes to this via SphinxQL.
   * **Storage:** Requires persistent storage for the index files.
   * **Exposure:** Exposed internally on port `9306` (SphinxQL) and `9307` (Read-Only). It is not exposed to the public internet.
3. **Memcached (`memcached` group):**
   * **Role:** Caches PHP session data and user preferences for the web UI.
   * **Storage:** Ephemeral (RAM only). No persistent volume required.
   * **Exposure:** Exposed internally on port `11211`. It is not exposed to the public internet.
4. **Piler (`piler` group):**
   * **Role:** The core application. It includes the SMTP daemon for ingesting emails, the archiver daemon for processing/encrypting them, and the PHP/Nginx web interface.
   * **Storage:** Requires persistent storage for `/var/piler/store` (the encrypted email files) and `/etc/piler` (encryption keys).
   * **Exposure:** Exposed on **Port 25 (SMTP)** and **Port 8080 (HTTP)**.

### Why Port 25 and Port 8080? (Exposure Risks)
*   **SMTP Port 25:** Piler acts as a mail sink. Your primary mail server forwards copies of emails here. If exposed to the internet without firewall rules, anyone can inject spam or malicious payloads into the archive. In production, restrict this to known MTA IPs.
*   **HTTP Port 8080:** Serves the unencrypted web UI. In production, this must be placed behind a reverse proxy with TLS (HTTPS) to prevent credential sniffing.

## Deployment Design (Nomad & Consul)
*   **Single Job, Multiple Groups:** As per requirements, all services run under one Nomad job (`piler-stack.nomad`) using `group` blocks.
*   **Networking Challenge:** The deployment environment (WSL2) presented severe Docker bridge networking bugs where containers could not resolve each other's Consul DNS names (`*.service.consul`) or reach exposed host ports. 
*   **The Fix:** All groups were configured to use `mode = "host"`. The `piler-stack.nomad` file includes a custom `template` script that injects Nginx routing rules and forces the PHP `SITE_URL` to the host IP, ensuring the UI functions correctly and survives restarts.
*   **Passwords:** No default upstream passwords are used. The password `temporary-test-password-123` is used for MariaDB.

## Verification & Testing
*   **Mail Ingestion:** A test email was injected via `swaks` into port 25. The web UI (Screenshot 04) successfully indexed and displayed the email.
*   **Persistence:** The Nomad job was stopped and restarted (Screenshot 06 shows the restart verification via terminal). After the restart, the test email remained searchable in the UI, proving MariaDB and the Piler store survived the restart.

## Production Readiness (What must change for real company mail)
Before this archive can hold real company data, the following gaps must be addressed:
1.  **DNS & MX Records:** Piler does not replace your primary mail server. You must configure your primary mail server (Exchange/Postfix) to journal/BCC all inbound/outbound mail to this Piler instance on port 25.
2.  **TLS/SSL:** Port 8080 must be secured with HTTPS. Port 25 must be configured with STARTTLS to encrypt mail in transit.
3.  **Retention Policies:** Legal retention rules (e.g., 7 years) must be defined in the Piler Admin UI.
4.  **Access Control:** The default `admin@local` credentials must be changed immediately. Integration with LDAP/Active Directory is highly recommended.
5.  **Backups:** 
    *   **Did I test a backup?** No.
    *   **What is missing?** A production backup script must be created to run `mysqldump` for MariaDB, copy the Manticore index directory, backup the Piler store (`/var/piler/store`), and crucially, backup the encryption key (`/etc/piler/piler.key`). Without the key, archived emails cannot be decrypted.

## Screenshots

### 01. Piler Login
![Piler Login](screenshots/01-piler-login.png)

### 02. Health Monitor
![Health Monitor](screenshots/02-health-monitor.png)

### 03. Audit Log
![Audit Log](screenshots/03-audit-log.png)

### 04. Search Result
![Search Result](screenshots/04-search-result.png)

### 05. Nomad UI - Combined Job Healthy
![Nomad UI Healthy](screenshots/05-nomad-ui-healthy.png)

### 06. Restart Verification
![Restart Verification](screenshots/06-restart-verification.png)

### 07. Combined Stack Terminal Output
![Combined Stack Terminal](screenshots/07-combined-stack-terminal.png)

## License
Piler Open Source Edition is licensed under the **GPL (GNU General Public License)**. It allows free internal use for a single server. For enterprise features (S3 storage, multi-node scaling, clustering), a commercial license must be purchased.
