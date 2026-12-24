#!/usr/bin/env bash
# Asks the values specific to this server: name, HTTPS type, certificate.
# Kept in /etc/<app>/install.conf. Delete that file to be asked again.
# Run alone:  sudo bash vm/02_ask_server_settings.sh
. "$(dirname "$0")/lib.sh"

# Asks until the answer is an existing file
ask_file() { # variable, question
  local path
  while true; do
    ask path "$2"
    [[ $path = /* ]] || path=$START_DIR/$path
    [ -f "$path" ] && break
    echo "No such file: $path"
  done
  printf -v "$1" '%s' "$path"
}

# First run: ask and save. Later runs: read the saved answers
load_conf() {
  [ -f "$CONF" ] && . "$CONF" && return
  [ -t 0 ] || die "first run: start it in a terminal, it has questions to ask"
  tip "Nginx needs the name users type, and the HTTPS type decides how passwords are protected on the network."
  ask SERVER_NAME "DNS name of the application (or the VM IP for a test)"
  [[ $SERVER_NAME =~ ^[A-Za-z0-9.-]+$ ]] || die "invalid name: $SERVER_NAME"
  echo "HTTPS: letsencrypt = public DNS name, company = your own certificate, none = test VM only"
  ask TLS "letsencrypt / company / none"
  LE_EMAIL=""
  case $TLS in
    letsencrypt) ask LE_EMAIL "E-mail for Let's Encrypt expiry notices" ;;
    company)
      ask_file fullchain "Path of fullchain.pem"
      ask_file privkey "Path of privkey.pem"
      # /etc/pki has the SELinux label Nginx may read; the key is readable by root only
      install -d -o root -g root -m 755 "$CERT_DIR"
      install -o root -g root -m 644 "$fullchain" "$CERT_DIR/fullchain.pem"
      install -o root -g root -m 600 "$privkey" "$CERT_DIR/privkey.pem"
      restorecon -R /etc/pki/nginx
      echo "Certificate installed. Delete your copy of the private key: $privkey"
      ;;
    none) echo "WARNING: without HTTPS, passwords are readable on the network. Never for production." ;;
    *) die "answer letsencrypt, company or none" ;;
  esac
  printf 'SERVER_NAME=%q\nTLS=%q\nLE_EMAIL=%q\n' "$SERVER_NAME" "$TLS" "$LE_EMAIL" > "$CONF"
}

# --- Run ----------------------------------------------------------------------
intro "Asks the server name and the HTTPS type." \
  "The answers are saved in $CONF and not asked again."
load_conf
info "Server: $SERVER_NAME, HTTPS: $TLS  (delete $CONF to be asked again)"
if [ "$TLS" = none ]; then warn "No HTTPS: use this for a test VM only."; fi
finish "Server settings saved." "sudo bash vm/03_install_packages.sh"
