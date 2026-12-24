# Deployment guide

## 1. What you need

| Where | What |
|---|---|
| Your machine | The JDK and Node versions of your project, Git with Git Bash (Windows) |
| VM | AlmaLinux 9 or 10, a sudo user, access to the package mirrors |
| Network | From your machine to the VM: SSH (22) and the web port |

## 2. Prepare SSH (once)

After step 5 of the [README](../README.md), one command does it, and the VM password is typed one last time:

```bash
bash deploy/deploy.sh setup-ssh
bash deploy/deploy.sh doctor       # check everything before the first build
```

By hand:

```bash
ssh-keygen -t ed25519
ssh-copy-id deploy@<VM_IP>
ssh deploy@<VM_IP>        # must not ask for the account password
```

PowerShell has no `ssh-copy-id`:

```powershell
type $env:USERPROFILE\.ssh\id_ed25519.pub | ssh deploy@<VM_IP> "mkdir -p .ssh && cat >> .ssh/authorized_keys"
```

## 3. Choose dedicated or shared server

| `SHARED_SERVER` | Use when | Effect |
|---|---|---|
| `yes` | The VM already runs something | Adds its own Nginx site, port and database, changes nothing else. `WEB_PORT` is required |
| `no` | The VM is only for this application | Also configures updates, fail2ban and the firewall, uses ports 80/443 |

When in doubt, use `yes`. A preflight check stops the installation before any change if a port is taken.

## 4. First installation

1. On your machine, open the menu: `deploy\deploy.cmd` or `bash deploy/deploy.sh`.
2. Choose `4` (build and send), then `f` (full installation).
3. Answer the questions: server name, HTTPS type (`letsencrypt`, `company` or `none`), first administrator.
   Let's Encrypt is not supported on a shared server.

The installation is safe to run again after an error. Without a menu, on the VM:

```bash
sudo bash deploy-<APP_NAME>/install-vm.sh
```

## 5. After the first sign-in

1. Open the application **from your machine**: checks made on the VM do not prove the port is reachable.
2. Change the administrator password.
3. Delete the two administrator lines in `/etc/<APP_NAME>/<APP_NAME>.env`, then `sudo systemctl restart <APP_NAME>`.
4. Store the other secrets of that file in a password manager.
5. Copy `/var/backups/<APP_NAME>` to another machine, and test a restore.
6. Once the SSH key works: `sudo bash deploy-<APP_NAME>/install-vm.sh harden-ssh`
   (not on a shared server without asking its administrator).

`TLS=none` sends passwords unencrypted: test servers only.

## 6. New version

Commit first, so that the version name (date and commit) matches what runs. Then menu `4`, then `r`.
The server makes a backup, installs into a new folder, switches to it and restarts.
The application is unavailable during the restart.

## 7. Rollback

`bash deploy/deploy.sh rollback` returns to the previous version. `versions` lists all of them, and
`rollback <version>` goes to the one you choose.

A rollback restarts the previous jar and web files. It does **not** undo database migrations.
Prefer migrations that the previous version can live with (add first, remove in a later release).
Otherwise restore the backup made before the upgrade:

```bash
bash deploy/deploy.sh restore                                  # lists the backups
bash deploy/deploy.sh restore db-20260131-013000.dump --dry-run
bash deploy/deploy.sh restore db-20260131-013000.dump
```

The backup is first loaded next to the live database, so a damaged file changes nothing. The data being
replaced is kept as a database named `<DB_NAME>_before_<date>` (and the files as `uploads.before-<date>`):
delete them once everything is verified, they use disk space. Everything written after the backup is no
longer visible in the application.

## 8. Status, uninstall, cleaning

```bash
bash deploy/deploy.sh status
```

Checks each step on the real VM and changes nothing: `OK`, `PARTIAL`, `MISSING`, a percentage and the next step.

```bash
bash deploy/deploy.sh uninstall --dry-run      # read this list first
bash deploy/deploy.sh uninstall                # removes the application, keeps the data
bash deploy/deploy.sh uninstall --purge        # also deletes database, files, backups and secrets
```

The installation records in `/etc/<APP_NAME>/installed.list` what it really created. Uninstall backs up first,
asks you to type the application name, then verifies what is gone. It never removes packages, PostgreSQL,
Nginx, SELinux settings, SSH hardening or a Let's Encrypt certificate.
An application installed before this record existed: only what carries its name is removed, and the database,
database user and firewall port are listed for you to check by hand.

`clean` keeps the running version, the previous one and the `KEEP_RELEASES` newest.

The server commands need the scripts of this repository on the VM: after updating the kit, run
`bash deploy/deploy.sh update-scripts`.

## 9. Daily commands on the VM

```bash
systemctl status <APP_NAME> --no-pager     # is it running
journalctl -u <APP_NAME> -f                # live log
sudo systemctl restart <APP_NAME>          # restart
nginx -t                                   # check Nginx files before a reload
```
