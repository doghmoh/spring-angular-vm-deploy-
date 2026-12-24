# Troubleshooting

| Message or symptom | Cause | What to do |
|---|---|---|
| `npm error EPERM ... unlink` | `ng serve` or the IDE holds a file | Stop it, build again |
| `no such folder: BACKEND_DIR=...` | A file or output folder in `deploy.env` | Leave `BACKEND_DIR=` and `FRONTEND_DIR=` empty |
| `... not found: check project.conf` after the frontend build | Wrong `FRONTEND_DIST` or `FRONTEND_INDEX` | Compare with the content of `dist/` |
| `port ... is used by` | Another program has the port | Change `APP_PORT` or `WEB_PORT` |
| `nothing in .../upload/<APP_NAME>` | Nothing sent, or sent as another user | Send again, install as the same user |
| `$'\r': command not found` | Windows line endings in a script | Add the `.gitattributes` rule, check the files out again |
| The password is asked several times | No SSH key | `bash deploy/deploy.sh setup-ssh` |
| `unknown command` from the VM | Old scripts on the VM | `bash deploy/deploy.sh update-scripts` |
| Not sure what is installed | | `bash deploy/deploy.sh status` |
| `502 Bad Gateway` | Application stopped or still starting | `journalctl -u <APP_NAME> -n 60` |
| Application does not start after a release | Missing variable or failed migration | Read the log, then `rollback` |
| Another site on the VM stops answering | Nginx sites in conflict | See below |

## Another site stops answering

Set this application's site aside, which leaves the others as they were:

```bash
sudo mv /etc/nginx/conf.d/<APP_NAME>.conf /etc/nginx/conf.d/<APP_NAME>.conf.disabled
sudo nginx -t && sudo systemctl reload nginx
```

## Rules for a shared server

- Keep `SHARED_SERVER=yes`.
- Do not run a plain `dnf upgrade`: it can restart services other applications depend on.
- Do not add a second Nginx site on the same port and server name as an existing one.
