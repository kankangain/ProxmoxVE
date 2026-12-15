
#!/usr/bin/env bash

# Copyright (c) 2021-2026 community-scripts ORG
# Author: bvdberg01
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://github.com/pterodactyl/panel

source /dev/stdin <<<"$FUNCTIONS_FILE_PATH"

color
verb_ip6
catch_errors
setting_up_container
network_check
update_os

# Pterodactyl Panel version
PANEL_VERSION="v2.0.0"
PANEL_URL="https://github.com/pterodactyl/panel/releases/download/${PANEL_VERSION}/panel.tar.gz"

# SHA-256 digest published with the official GitHub release asset.
PANEL_SHA256="54f265d39621602fd1135ce0498e173b4546102ec255b875102d6455c956c175"

msg_info "Installing Dependencies"

$STD apt install -y \
  redis-server \
  apache2 \
  cron \
  curl \
  tar \
  unzip

msg_ok "Installed Dependencies"

# Install MariaDB
setup_mariadb

# Install PHP 8.4 and required extensions
PHP_VERSION="8.4" PHP_APACHE="YES" PHP_FPM="YES" PHP_MODULE="mysql" setup_php

# Install Composer
setup_composer

# Enable Redis
$STD systemctl enable --now redis-server

# Create database
MARIADB_DB_NAME="panel" \
MARIADB_DB_USER="pterodactyl" \
MARIADB_DB_CREDS_FILE="$HOME/pterodactyl-panel.creds" \
setup_mariadb_db

# Admin information
if [[ -z "${var_pterodactyl_panel_admin_email:-}" ]]; then
  read -r -p "${TAB3}Provide an email address for admin login, this should be a valid email address: " var_pterodactyl_panel_admin_email || true
fi

ADMIN_EMAIL="${var_pterodactyl_panel_admin_email:-}"

[[ -n "$ADMIN_EMAIL" ]] || {
  msg_error "No admin email given; set var_pterodactyl_panel_admin_email or answer the prompt"
  exit 64
}

if [[ -z "${var_pterodactyl_panel_first_name:-}" ]]; then
  read -r -p "${TAB3}Enter your First Name [Admin]: " var_pterodactyl_panel_first_name || true
fi

NAME_FIRST="${var_pterodactyl_panel_first_name:-Admin}"

if [[ -z "${var_pterodactyl_panel_last_name:-}" ]]; then
  read -r -p "${TAB3}Enter your Last Name [User]: " var_pterodactyl_panel_last_name || true
fi

NAME_LAST="${var_pterodactyl_panel_last_name:-User}"

# Download and verify the official Panel release
msg_info "Downloading Pterodactyl Panel ${PANEL_VERSION}"

PANEL_ARCHIVE="/tmp/pterodactyl-panel-${PANEL_VERSION}.tar.gz"

$STD curl -fL --retry 3 --connect-timeout 20 \
  "$PANEL_URL" \
  -o "$PANEL_ARCHIVE"

msg_ok "Downloaded Pterodactyl Panel ${PANEL_VERSION}"

msg_info "Verifying Release Archive"

if ! printf '%s  %s\n' "$PANEL_SHA256" "$PANEL_ARCHIVE" | sha256sum --check --status; then
  rm -f "$PANEL_ARCHIVE"
  msg_error "Panel archive SHA-256 verification failed!"
  exit 1
fi

msg_ok "Release archive verified"

# Extract Panel
msg_info "Extracting Pterodactyl Panel"

mkdir -p /opt/pterodactyl-panel

$STD tar -xzf "$PANEL_ARCHIVE" -C /opt/pterodactyl-panel

rm -f "$PANEL_ARCHIVE"

cd /opt/pterodactyl-panel || exit 1

chmod -R 755 storage bootstrap/cache

msg_ok "Extracted Pterodactyl Panel ${PANEL_VERSION}"

# Install Panel
msg_info "Installing Pterodactyl Panel"

cp .env.example .env

ADMIN_PASS=$(random_password 13)

COMPOSER_ALLOW_SUPERUSER=1 $STD composer install \
  --no-dev \
  --optimize-autoloader \
  --no-interaction

# Verify PHP platform requirements
COMPOSER_ALLOW_SUPERUSER=1 $STD composer check-platform-reqs --no-dev

# Generate application key.
# This is a fresh installation, so key generation is required.
$STD php artisan key:generate --force

# Configure Panel environment
$STD php artisan p:environment:setup \
  --no-interaction \
  --author "$ADMIN_EMAIL" \
  --url "http://$LOCAL_IP"

$STD php artisan p:environment:database \
  --no-interaction \
  --database panel \
  --username pterodactyl \
  --password "$MARIADB_DB_PASS"

# Database migrations and default eggs
$STD php artisan migrate --seed --force --no-interaction

# Create administrator
$STD php artisan p:user:make \
  --no-interaction \
  --admin=1 \
  --email "$ADMIN_EMAIL" \
  --password "$ADMIN_PASS" \
  --name-first "$NAME_FIRST" \
  --name-last "$NAME_LAST" \
  --username "admin"

# Scheduler
echo "* * * * * php /opt/pterodactyl-panel/artisan schedule:run >> /dev/null 2>&1" |
  crontab -u www-data -

# Permissions
chown -R www-data:www-data /opt/pterodactyl-panel

chmod -R 755 \
  /opt/pterodactyl-panel/storage \
  /opt/pterodactyl-panel/bootstrap/cache

# Compatibility symlink
if [[ ! -e /var/www/pterodactyl && ! -L /var/www/pterodactyl ]]; then
  ln -s /opt/pterodactyl-panel /var/www/pterodactyl
fi

# Save credentials
cat <<EOF >>"$HOME/pterodactyl-panel.creds"

Pterodactyl Panel Version: ${PANEL_VERSION}
Pterodactyl Admin Username: admin
Pterodactyl Admin Email: ${ADMIN_EMAIL}
Pterodactyl Admin Password: ${ADMIN_PASS}
EOF

rm -rf "/tmp/debsuryorg-archive-keyring.deb"

msg_ok "Installed Pterodactyl Panel ${PANEL_VERSION}"

# Queue worker
msg_info "Creating Queue Worker Service"

cat <<'EOF' >/etc/systemd/system/pteroq.service
[Unit]
Description=Pterodactyl Queue Worker
After=redis-server.service

[Service]
User=www-data
Group=www-data
Restart=always
ExecStart=/usr/bin/php /opt/pterodactyl-panel/artisan queue:work --queue=high,standard,low --sleep=3 --tries=3
StartLimitInterval=180
StartLimitBurst=30
RestartSec=5s

[Install]
WantedBy=multi-user.target
EOF

$STD systemctl daemon-reload
$STD systemctl enable --now pteroq

msg_ok "Created Queue Worker Service"

# Apache configuration
msg_info "Configuring Apache"

cat <<'EOF' >/etc/apache2/sites-available/pterodactyl.conf
<VirtualHost *:80>
    ServerName pterodactyl
    DocumentRoot /opt/pterodactyl-panel/public

    AllowEncodedSlashes On

    php_value upload_max_filesize 100M
    php_value post_max_size 100M

    <Directory /opt/pterodactyl-panel/public>
        Options Indexes FollowSymLinks
        AllowOverride All
        Require all granted
    </Directory>

    ErrorLog /var/log/apache2/pterodactyl_error.log
    CustomLog /var/log/apache2/pterodactyl_access.log combined
</VirtualHost>
EOF

$STD a2ensite pterodactyl
$STD a2enmod rewrite
$STD a2dissite 000-default.conf

$STD systemctl enable --now apache2
$STD systemctl reload apache2

msg_ok "Configured Apache"

motd_ssh
customize
cleanup_lxc
