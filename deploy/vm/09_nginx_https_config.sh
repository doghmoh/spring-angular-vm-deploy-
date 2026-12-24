#!/usr/bin/env bash
# Configures Nginx (web files + API) and HTTPS.
# Needs steps 02 and 03. SELinux stays enforcing.
# Run alone:  sudo bash vm/09_nginx_https_config.sh
. "$(dirname "$0")/lib.sh"

setup_nginx() {
  step "Nginx and HTTPS"
  local snippet=/etc/nginx/snippets/$APP_NAME-proxy.conf zone=${APP_NAME//-/_}_login
  # SELinux stays enforcing: allow just what is needed, Nginx connecting to the application
  if explain "Let Nginx call the application" \
      "SELinux blocks this by default (502 error); only this one permission is added" \
      "setsebool -P httpd_can_network_connect 1"; then
    setsebool -P httpd_can_network_connect 1
  fi
  if explain "Write the proxy settings" \
      "the application receives the real address and protocol of each user" \
      "/etc/nginx/snippets/$APP_NAME-proxy.conf"; then
    mkdir -p /etc/nginx/snippets
    # The application learns the real client address and protocol from these headers
    cat > "$snippet" <<EOF
proxy_pass http://127.0.0.1:$APP_PORT;
proxy_set_header Host \$http_host;
proxy_set_header X-Real-IP \$remote_addr;
proxy_set_header X-Forwarded-For \$remote_addr;
proxy_set_header X-Forwarded-Proto \$scheme;
proxy_read_timeout 60s;
EOF
  fi

  # HTTP only here; for Let's Encrypt, certbot adds HTTPS afterwards
  local port=${WEB_PORT:-80}
  local listen="    listen $port;
    listen [::]:$port;"
  local redirect=""
  if [ "$TLS" = letsencrypt ] && [ "$SHARED_SERVER" = yes ]; then
    die "Let's Encrypt is not supported on a shared server: delete $CONF and answer company or none"
  fi
  if [ "$TLS" = company ]; then
    port=${WEB_PORT:-443}
    listen="    listen $port ssl;
    listen [::]:$port ssl;
    ssl_certificate     $CERT_DIR/fullchain.pem;
    ssl_certificate_key $CERT_DIR/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;
    add_header Strict-Transport-Security \"max-age=31536000\" always;"
    # port 80 belongs to another site on a shared server
    if [ "$SHARED_SERVER" != yes ]; then
      redirect="server {
    listen 80;
    listen [::]:80;
    server_name $SERVER_NAME;
    return 301 https://\$host\$request_uri;
}"
    fi
  fi

  # Slows down password guessing
  local rate_zone="" login=""
  if [ -n "$LOGIN_PATH" ]; then
    rate_zone="limit_req_zone \$binary_remote_addr zone=$zone:10m rate=$LOGIN_RATE;"
    login="    location = $LOGIN_PATH {
        limit_req zone=$zone burst=5 nodelay;
        limit_req_status 429;
        include $snippet;
    }"
  fi

  if explain "Write and test the Nginx site on port $port" \
      "Nginx serves the web pages and forwards the API; nginx -t refuses a broken file before it is used" \
      "/etc/nginx/conf.d/$APP_NAME.conf; nginx -t"; then
    cat > "/etc/nginx/conf.d/$APP_NAME.conf" <<EOF
# Written by install-vm.sh: changes made by hand are overwritten
$rate_zone

server {
$listen
    server_name $SERVER_NAME;

    root $WEB_DIR/current;
    server_tokens off;
    client_max_body_size $MAX_UPLOAD_SIZE;

    # Browser protections
    add_header X-Content-Type-Options nosniff always;
    add_header X-Frame-Options DENY always;
    add_header Referrer-Policy strict-origin-when-cross-origin always;

    gzip on;
    gzip_types text/css application/javascript application/json image/svg+xml;

$login

    location $API_PREFIX {
        include $snippet;
    }

    # Angular files with a hash in their name never change: cache them for a year
    location ~ "^/(main|chunk|styles|polyfills|scripts)-[^/]+\.(js|css)\$" {
        expires 1y;
    }

    # Every other address is a page of the Angular router; the entry page is never cached
    location / {
        expires -1;
        try_files \$uri /$FRONTEND_INDEX;
    }
}
$redirect
EOF

    # A broken file would stop every site at the next restart: set ours aside if the test fails
    if ! nginx -t; then
      mv "/etc/nginx/conf.d/$APP_NAME.conf" "/etc/nginx/conf.d/$APP_NAME.conf.disabled"
      die "Nginx refused the configuration: it was disabled, other sites are not affected"
    fi
  fi
  if explain "Apply the Nginx configuration" \
      "reload takes the new settings without cutting the connections of other sites" \
      "systemctl enable --now nginx; systemctl reload nginx"; then
    systemctl enable --now nginx
    systemctl reload nginx
  fi

  if [ "$TLS" = letsencrypt ]; then
    if explain "Get the HTTPS certificate" \
        "certbot asks a free certificate and renews it automatically" \
        "certbot --nginx -d $SERVER_NAME"; then
      dnf install -y certbot python3-certbot-nginx
      # Gets the certificate, or installs the existing one again
      certbot --nginx -d "$SERVER_NAME" --redirect --hsts --non-interactive --agree-tos -m "$LE_EMAIL" --keep-until-expiring
      systemctl enable --now certbot-renew.timer
    fi
  fi
}

require_settings
# --- Run ----------------------------------------------------------------------
intro "Configures Nginx to serve the web pages and forward the API." \
  "Sets up HTTPS according to your answer of step 02."
setup_nginx
warn "/etc/nginx/conf.d/$APP_NAME.conf is rewritten on each run: do not edit it by hand."
finish "Nginx configured." "sudo bash vm/10_backup_config.sh"
