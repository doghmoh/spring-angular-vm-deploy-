# Deployment guide

## 1. What you need

| Where | What |
|---|---|
| Your machine | The JDK and Node versions of your project, Git with Git Bash (Windows) |
| VM | AlmaLinux 9 or 10, a sudo user, access to the package mirrors |
| Network | From your machine to the VM: SSH (22) and the web port |

## 2. Prepare SSH (once)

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

Menu `9`, then `rollback`.

A rollback restarts the previous jar and web files. It does **not** undo database migrations.
Prefer migrations that the previous version can live with (add first, remove in a later release).
Otherwise restore the backup made before the upgrade:

```bash
sudo systemctl stop <APP_NAME>
sudo -u postgres dropdb <DB_NAME>
sudo -u postgres createdb --owner=<DB_USER> --encoding=UTF8 <DB_NAME>
# the backup folder is readable by root only, hence "sudo cat"
sudo cat /var/backups/<APP_NAME>/db-<date>.dump | sudo -u postgres pg_restore --exit-on-error -d <DB_NAME>
sudo systemctl start <APP_NAME>
```

This **deletes the current database** and replaces it with the backup: everything written after that backup is
lost. Check the file name and the database name before running it, and try the procedure on a test server first.

## 8. Daily commands on the VM

```bash
systemctl status <APP_NAME> --no-pager     # is it running
journalctl -u <APP_NAME> -f                # live log
sudo systemctl restart <APP_NAME>          # restart
nginx -t                                   # check Nginx files before a reload
```
