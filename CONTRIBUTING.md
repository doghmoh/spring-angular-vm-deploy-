# Changing the scripts

- Project values belong in `project.conf`. A script never hardcodes a name, port or path.
- No password, token or server address in git, including in examples and documents.
- Every script must be safe to run again.
- A step that creates something on the server calls `record`, only when it did not exist before, and
  `uninstall.sh` and `status.sh` learn about it.
- A command that deletes supports `DRY_RUN` and asks for a typed confirmation.
- A step that changes something is explained first:

  ```bash
  if explain "What it does" "Why we need it" "the command"; then
    the command
  fi
  ```

- On a shared server, only add: never change what another application uses.
- Add a server step as a numbered file in `vm/`: it is picked up automatically.
- Use LF line endings.

## Before a pull request

```bash
for f in deploy/*.sh deploy/*/*.sh; do bash -n "$f" || echo "$f"; done
shellcheck --severity=error deploy/*.sh deploy/*/*.sh
```

Then try the change on a throwaway VM: syntax checks do not prove that an installation works.
Work on a branch, use [Conventional Commits](https://www.conventionalcommits.org/) and ask for a review.
