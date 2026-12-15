
#!/usr/bin/env bash

_cs_boot="${COMMUNITY_SCRIPTS_CORE_DIR:-$(dirname "${BASH_SOURCE[0]}")/../../core}/core/build.func"
source "$_cs_boot" 2>/dev/null || source <(curl -fsSL "${COMMUNITY_SCRIPTS_CORE_URL:-https://raw.githubusercontent.com/community-scripts/core/main}/core/build.func")

# Copyright (c) 2021-2026 community-scripts ORG
# Author: bvdberg01
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://github.com/pterodactyl/panel

APP="Pterodactyl-Panel"
PANEL_VERSION="v2.0.0"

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

  local PANEL_DIR="/opt/pterodactyl-panel"

  if [[ ! -f "${PANEL_DIR}/artisan" || ! -f "${PANEL_DIR}/.env" ]]; then
    msg_error "No valid ${APP} installation found!"
    exit 1
  fi

  cd "$PANEL_DIR" || exit 1

  # Require Panel 2.x. p:upgrade cannot migrate Panel 1.x to 2.0.
  if ! php artisan list --raw 2>/dev/null |
    awk '$1 == "p:upgrade" { found = 1 } END { exit !found }'; then
    msg_error "The Pterodactyl 2.x updater was not found."
    msg_error "Panel 1.x cannot be upgraded using this script."
    msg_error "Follow the official v1-to-v2 migration procedure:"
    msg_error "https://docs.pterodactyl.io/v2/upgrading/upgrading-from-v1"
    exit 1
  fi

  setup_mariadb

  PHP_VERSION="8.4" PHP_APACHE="YES" PHP_FPM="YES" PHP_MODULE="mysql" setup_php
  setup_composer

  # Preserve the current environment configuration.
  msg_info "Backing Up Panel Configuration"

  local ENV_BACKUP="/root/pterodactyl-panel.env.$(date +%Y%m%d_%H%M%S)"

  cp -p "${PANEL_DIR}/.env" "$ENV_BACKUP"
  chmod 600 "$ENV_BACKUP"

  msg_ok "Panel configuration backed up"

  msg_warn "Make sure you have a recent MariaDB database backup."

  # IMPORTANT:
  # Explicitly pin the updater to v2.0.0.
  # Never remove the --release argument.
  msg_info "Updating ${APP} to ${PANEL_VERSION}"

  if ! COMPOSER_ALLOW_SUPERUSER=1 $STD php artisan p:upgrade \
    --release="${PANEL_VERSION}" \
    --user=www-data \
    --group=www-data; then
    msg_error "Failed to update ${APP} to ${PANEL_VERSION}"
    msg_error "Environment backup: ${ENV_BACKUP}"
    exit 1
  fi

  msg_ok "Updated ${APP} to ${PANEL_VERSION}"
  msg_ok "Update completed successfully!"

  exit 0
}

start
build_container
description

msg_ok "Completed successfully!\n"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"
echo -e "${INFO}${YW}Access it using the following URL:${CL}"
echo -e "${GATEWAY}${BGN}http://${IP}${CL}"
