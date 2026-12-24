# Scripts

All paths are relative to `deploy/`.

| File | Role |
|---|---|
| `project.conf` | **Project variables** (name, ports, database, URLs) |
| `deploy.env` | Server address, user, key (copy of `deploy.env.example`), **not in git** |
| `deploy.sh` / `deploy.cmd` | Your machine: **interactive menu** (build, send, install) |
| `send-release.sh` | Your machine: runs `local/` in order |
| `install-vm.sh` | The VM: runs `vm/` in order |

**`local/` (your machine)**

| Script | Does |
|---|---|
| `1_build_backend.sh` | Jar, with tests |
| `2_build_frontend.sh` | Angular, with lint and tests |
| `3_send_to_vm.sh` | Sends the release and the VM scripts over one connection |
| `setup_ssh.sh` | Creates a key if needed and adds it to the VM |
| `doctor.sh` | Checks this machine and the settings |

**`vm/` (the server, with `sudo`)**

| Script | Does |
|---|---|
| `00_preflight_check.sh` | Stops before any change if something would conflict |
| `01_create_project_folders.sh` | Service account, folders, access rights |
| `02_ask_server_settings.sh` | Server name, HTTPS type, certificate |
| `03_install_packages.sh` | Java, PostgreSQL, Nginx, tools |
| `04_system_security_config.sh` | Automatic updates, fail2ban, logs |
| `05_firewall_config.sh` | SSH, HTTP, HTTPS only |
| `06_env_secrets_config.sh` | Environment file and secrets |
| `07_db_config.sh` | PostgreSQL, database, user |
| `08_service_config.sh` | systemd service for the jar |
| `09_nginx_https_config.sh` | Nginx and HTTPS |
| `10_backup_config.sh` | Nightly backup |
| `11_install_release.sh` | Installs the newest upload |
| `12_check_install.sh` | OK / FAIL for each point |
| `rollback_release.sh` | Previous or chosen version |
| `status.sh` | State of each step, percentage |
| `versions.sh` | Installed versions |
| `restore.sh` | Restores a database backup |
| `clean.sh` | Deletes old releases |
| `report.sh` | State and logs in a file, secrets masked |
| `uninstall.sh` | Removes what the installation created |
| `harden_ssh.sh` | No SSH passwords, no root login (run last) |

`lib*.sh` hold shared code. To add a step, add a numbered script: it is picked up automatically.

## Reading the output

| Message | Meaning |
|---|---|
| `[OK]` / `[SUCCESS]` | A point / a whole script worked |
| `[WARNING]` | It continued, but read it: often something left for you to do |
| `[ERROR]` / `[FAILED]` / `[FAIL]` | Fix what it says, then run again |
| `Next:` | The script to run next (when you run them one by one) |

## Guided mode

A script that changes something explains the step (`tip` and `explain` in `messages.sh`) and asks: continue, skip, all, or stop. When you add a command:

```bash
if explain "What it does" "Why we need it" "the command"; then
  the command
fi
```

Define variables used later **outside** the `if`. `GUIDED=no` turns the questions off.

## Shared server

Set `SHARED_SERVER=yes` in `project.conf`, with a free `APP_PORT` and `WEB_PORT`. The scripts then install only
missing packages, change no system setting, and add their own Nginx site, firewall port and database.
The application is opened on `http://<server>:<WEB_PORT>`.
