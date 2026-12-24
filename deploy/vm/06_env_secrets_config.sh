#!/usr/bin/env bash
# Writes the application environment file and generates the secrets.
# An existing file is never overwritten.
# Run alone:  sudo bash vm/06_env_secrets_config.sh
. "$(dirname "$0")/lib.sh"

setup_env() {
  step "Configuration and secrets"
  if [ -f "$ENV_FILE" ]; then
    if explain "Update the application port in $ENV_FILE" \
        "sed replaces one line, so your passwords stay as they are" \
        "sed -i SERVER_PORT=$APP_PORT"; then
      # the port is the only value taken again from project.conf
      sed -i "s/^SERVER_PORT=.*/SERVER_PORT=$APP_PORT/" "$ENV_FILE"
    fi
    echo "$ENV_FILE exists, kept as it is (edit it by hand, then restart)"
    return
  fi
  [ -t 0 ] || die "first run: start it in a terminal"

  if explain "Write $ENV_FILE with new secrets" \
      "secrets are created on the server, never stored in git; openssl rand makes them unguessable" \
      "openssl rand; file readable by root and the application only"; then
    # The password is typed twice and never shown
    local admin="" password="" again=""
    if [ -n "$ADMIN_USER_VAR" ]; then
      ask admin "Login of the first administrator"
      while true; do
        read -r -s -p "Password of $admin (8 to 72 characters, no quote): " password; echo
        read -r -s -p "Again: " again; echo
        [ "$password" = "$again" ] && [ ${#password} -ge 8 ] && [ ${#password} -le 72 ] && [[ $password != *\'* ]] && break
        echo "Not accepted, try again"
      done
    fi

    # Readable by root and by the application only
    install -o root -g "$APP_NAME" -m 640 /dev/null "$ENV_FILE"
    {
      echo "SPRING_PROFILES_ACTIVE=$SPRING_PROFILE"
      echo "SERVER_ADDRESS=127.0.0.1"
      echo "SERVER_PORT=$APP_PORT"
      echo "DB_URL=jdbc:postgresql://127.0.0.1:5432/$DB_NAME"
      echo "DB_USER=$DB_USER"
      echo "DB_PASSWORD='$(openssl rand -hex 24)'"
      if [ -n "$JWT_SECRET_VAR" ]; then echo "$JWT_SECRET_VAR='$(openssl rand -base64 48 | tr -d '\n')'"; fi
      if [ -n "$STORAGE_DIR_VAR" ]; then echo "$STORAGE_DIR_VAR=$DATA_DIR/uploads"; fi
      if [ -n "$ADMIN_USER_VAR" ]; then
        echo "# First start only, then delete these two lines"
        echo "$ADMIN_USER_VAR=$admin"
        echo "$ADMIN_PASSWORD_VAR='$password'"
      fi
    } > "$ENV_FILE"
    echo "Secrets generated in $ENV_FILE. Copy them to your password manager."
  fi
}

# --- Run ----------------------------------------------------------------------
intro "Writes $ENV_FILE and generates the database password and token secret." \
  "Asks the first administrator. An existing file is left unchanged."
setup_env
warn "Copy the secrets to your password manager: sudo cat $ENV_FILE"
finish "Application configuration is ready." "sudo bash vm/07_db_config.sh"
