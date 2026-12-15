
#!/usr/bin/env bash

_cs_boot="${COMMUNITY_SCRIPTS_CORE_DIR:-$(dirname "${BASH_SOURCE[0]}")/../../core}/core/build.func"
source "$_cs_boot" 2>/dev/null || source <(curl -fsSL "${COMMUNITY_SCRIPTS_CORE_URL:-https://raw.githubusercontent.com/community-scripts/core/main}/core/build.func")

# Copyright (c) 2021-2026 community-scripts ORG
# Author: bvdberg01
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://github.com/pterodactyl/panel

APP="Pterodactyl-Panel"
var_tags="${var_tags:-gaming}"
var_cpu="${var_cpu:-2}"
var_ram="${var_ram:-1024}"
var_disk="${var_disk:-4}"
var_os="${var_os:-debian}"
var_version="${var_version:-13}"
var_arm64="${var_arm64:-yes}"
var_unprivileged="${var_unprivileged:-1}"

export var_pterodactyl_panel_admin_email="${var_pterodactyl_panel_admin_email:-}"
export var_pterodactyl_panel_first_name="${var_pterodactyl_panel_first_name:-}"
export var_pterodactyl_panel_last_name="${var_pterodactyl_panel_last_name:-}"

header_info "$APP"
variables
color
catch_errors

function update_script() {
  header_info
  check_container_storage
  check_container_resources

  if [[ ! -d /opt/pterodactyl-panel ]]; then
    msg_error "No ${APP} Installation Found!"
    exit 1
  fi

  cd /opt/pterodactyl-panel || exit 1

  if [[ ! -f .env ]]; then
    msg_error "Pterodactyl .env file not found!"
    exit 1
  fi

  # p:upgrade is the supported updater for Panel 2.x.
  # Do not use it to migrate a Panel 1.x installation to v2.
  if ! php artisan list --raw 2>/dev/null |
    awk '$1 == "p:upgrade" { found = 1 } END { exit !found }'; then
    msg_error "Pterodactyl Panel 2.x updater was not found!"
    msg_error "This updater requires an existing Panel 2.x installation."
    msg_error "For Panel 1.x to 2.x, follow the official migration guide:"
    msg_error "https://docs.pterodactyl.io/v2/upgrading/upgrading-from-v1"
    exit 1
  fi

  setup_mariadb

  PHP_VERSION="8.4" PHP_APACHE="YES" PHP_FPM="YES" PHP_MODULE="mysql" setup_php
  setup_composer

  msg_info "Backing Up Panel Configuration"

  local ENV_BACKUP="/root/pterodactyl-panel.env.$(date +%Y%m%d_%H%M%S)"
  install -m 600 /opt/pterodactyl-panel/.env "$ENV_BACKUP"

  msg_ok "Panel configuration backed up to ${ENV_BACKUP}"

  msg_warn "Ensure you have a recent MariaDB database backup before updating."

  msg_info "Updating ${APP} Using Native Pterodactyl Updater"

  cd /opt/pterodactyl-panel || exit 1

  if ! COMPOSER_ALLOW_SUPERUSER=1 $STD php artisan p:upgrade \
    --user=www-data \
    --group=www-data; then
    msg_error "Pterodactyl update failed!"
    msg_error "Check the Panel logs and your database before retrying."
    exit 1
  fi

  msg_ok "Updated ${APP}"

  msg_ok "Updated successfully!"
  exit 0
}

start
build_container
description

msg_ok "Completed successfully!\n"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"
echo -e "${INFO}${YW}Access it using the following URL:${CL}"
echo -e "${GATEWAY}${BGN}http://${IP}${CL}"
