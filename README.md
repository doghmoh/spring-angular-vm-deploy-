# spring-angular-vm-deploy

Scripts that build a Spring Boot backend and an Angular frontend on your machine, send them to an
AlmaLinux VM over SSH and run them behind Nginx with PostgreSQL.

- One settings file per project: [`deploy/project.conf`](deploy/project.conf)
- Tests must pass before anything is sent
- Secrets are generated on the server, never stored in git
- One folder per release, a database backup before each upgrade, rollback in one command
- Guided mode: each step explains what it does and why, then asks

## Add it to your project

1. Copy `deploy/` to the root of your backend repository.
2. Add the lines of this repository's [`.gitignore`](.gitignore) and [`.gitattributes`](.gitattributes) to yours.
   Without the second one, Windows line endings break the scripts on the server.
3. Check that your application meets the [requirements](docs/APPLICATION_REQUIREMENTS.md).
4. Edit `deploy/project.conf`.
5. `cp deploy/deploy.env.example deploy/deploy.env` and set your server.
6. Follow the [deployment guide](docs/DEPLOYMENT.md).

## Daily use

| Task | Command |
|---|---|
| Menu: test, build, send, install | `deploy\deploy.cmd` (Windows) or `bash deploy/deploy.sh` |
| New version | Menu `4`, then `r` |
| Check the server | Menu `9`, then `check` |
| Previous version | Menu `9`, then `rollback` |

## Documentation

| Read | For |
|---|---|
| [docs/APPLICATION_REQUIREMENTS.md](docs/APPLICATION_REQUIREMENTS.md) | What your application must provide |
| [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) | First installation, new version, rollback |
| [docs/TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md) | Common errors |
| [docs/SCRIPTS.md](docs/SCRIPTS.md) | What each script does |
| [CONTRIBUTING.md](CONTRIBUTING.md) | Changing the scripts |

## Scope

These scripts deploy from a developer machine, which suits test and demonstration servers.
**Production deployments should go through a CI/CD pipeline, after approval.** The pipeline can run the same scripts.

Not covered: CI/CD, monitoring, copying backups off the VM, zero-downtime upgrades.

## License

[MIT](LICENSE): free to use, change and share, including commercially. Keep the copyright notice. No warranty.
