#!/usr/bin/env bash
# Initialises PostgreSQL, creates the database and its user, tests the login.
# Needs steps 03 and 06. Tables are created by the application (Flyway).
# Run alone:  sudo bash vm/07_db_config.sh
. "$(dirname "$0")/lib.sh"

setup_database() {
  step "Database"
  if [[ $(env_value DB_URL) != *//127.0.0.1:* ]]; then
    echo "DB_URL points to another server: nothing to create here"
    return
  fi
  if [ "$PG_SERVICE" = postgresql ]; then
    if explain "Prepare and start PostgreSQL" \
        "initdb creates the storage once; scram-sha-256 allows encrypted password logins" \
        "postgresql-setup --initdb; edit pg_hba.conf; systemctl enable --now"; then
      [ -f "$PG_DATA/PG_VERSION" ] || postgresql-setup --initdb
      # AlmaLinux refuses password logins over TCP by default ("ident"): use scram-sha-256
      sed -ri 's/^(host\s.*)\sident$/\1 scram-sha-256/' "$PG_DATA/pg_hba.conf"
      systemctl enable --now postgresql
      systemctl reload postgresql
    fi
  else
    warn "Using the PostgreSQL already running here ($PG_SERVICE). Its configuration and data are not changed."
    if explain "Disable the unused AlmaLinux PostgreSQL" \
        "two servers cannot share port 5432: $PG_SERVICE stays the only one" \
        "systemctl disable --now postgresql"; then
      # the AlmaLinux server must not try to take the same port at the next boot
      systemctl disable --now postgresql 2> /dev/null || true
      systemctl reset-failed postgresql 2> /dev/null || true
    fi
  fi

  local password verb=CREATE
  password=$(env_value DB_PASSWORD)
  [ "$(sudo -u postgres psql -tAc "select 1 from pg_roles where rolname='$DB_USER'")" = 1 ] && verb=ALTER
  if explain "Create or update the database user $DB_USER" \
      "the application gets its own user without superuser rights" \
      "psql: $verb ROLE $DB_USER"; then
    # Sent on standard input so that the password does not show in the process list
    printf "%s ROLE %s LOGIN PASSWORD '%s';\n" "$verb" "$DB_USER" "${password//\'/\'\'}" | sudo -u postgres psql -q -v ON_ERROR_STOP=1
    if [ "$verb" = CREATE ]; then record dbuser "$DB_USER"; fi
  fi
  if explain "Create the database $DB_NAME if absent" \
      "a separate database keeps its data apart from the other applications" \
      "createdb --owner=$DB_USER $DB_NAME"; then
    if ! database_exists "$DB_NAME"; then
      sudo -u postgres createdb --owner="$DB_USER" --encoding=UTF8 "$DB_NAME"
      record database "$DB_NAME"
    fi
  fi
  # Verify now rather than discover it in the application logs
  PGPASSWORD=$password psql "host=127.0.0.1 dbname=$DB_NAME user=$DB_USER" -tAc 'select 1' > /dev/null
  echo "Database login works"
}

# --- Run ----------------------------------------------------------------------
intro "Starts PostgreSQL and creates the database '$DB_NAME' and its user '$DB_USER'." \
  "Existing data is kept. The tables are created later by the application."
setup_database
finish "Database is ready." "sudo bash vm/08_service_config.sh"
