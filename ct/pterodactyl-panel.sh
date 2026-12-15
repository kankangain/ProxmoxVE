
#!/usr/bin/env bash

_cs_boot="${COMMUNITY_SCRIPTS_CORE_DIR:-$(dirname "${BASH_SOURCE[0]}")/../../core}/core/build.func"
source "$_cs_boot" 2>/dev/null || source <(curl -fsSL "${COMMUNITY_SCRIPTS_CORE_URL:-https://raw.githubusercontent.com/community-scripts/core/main}/core/build.func")

# Copyright (c) 2021-2026 community-scripts ORG
# Author: bvdberg01
# License: MIT | https://github.com/community-scripts/ProxmoxVE/raw/main/LICENSE
# Source: https://github.com/pterodactyl/panel

APP="Pterodactyl-Panel"

# Only stable Pterodactyl Panel 2.x releases
PANEL_RELEASE_PREFIX="v2."

PANEL_INSTALL_DIR="/opt/pterodactyl-panel"
PANEL_VERSION_FILE="$HOME/.pterodactyl-panel"
LEGACY_VERSION_FILE="/opt/${APP}_version.txt"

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

  if [[ ! -d "$PANEL_INSTALL_DIR" ]]; then
    msg_error "No ${APP} Installation Found!"
    exit 1
  fi

  # Migrate the version stamp from older Community Scripts versions.
  if [[ ! -f "$PANEL_VERSION_FILE" && -f "$LEGACY_VERSION_FILE" ]]; then
    mv "$LEGACY_VERSION_FILE" "$PANEL_VERSION_FILE"
  fi

  # Verify the currently installed version.
  if [[ ! -s "$PANEL_VERSION_FILE" ]]; then
    msg_error "Cannot determine installed Panel version."
    msg_error "Refusing an automatic major-version update."
    exit 1
  fi

  CURRENT_PANEL_VERSION="$(<"$PANEL_VERSION_FILE")"
  CURRENT_PANEL_VERSION="${CURRENT_PANEL_VERSION#v}"

  # Never overwrite a 1.x installation with 2.x files.
  if [[ "$CURRENT_PANEL_VERSION" =~ ^1\. ]]; then
    msg_error "Detected Pterodactyl Panel ${CURRENT_PANEL_VERSION} (1.x)."
    msg_error "A direct 1.x to 2.x file replacement is not supported."

    msg_info "Follow the official side-by-side upgrade procedure:"
    echo -e "${INFO}${YW}https://docs.pterodactyl.io/v2/upgrading/upgrading-from-v1${CL}"

    exit 1
  fi

  if [[ ! "$CURRENT_PANEL_VERSION" =~ ^2\. ]]; then
    msg_error "Unsupported Panel version: ${CURRENT_PANEL_VERSION}"
    exit 1
  fi

  # Only check stable v2.x releases.
  if check_for_gh_release \
    "pterodactyl-panel" \
    "pterodactyl/panel" \
    "" \
    "" \
    "$PANEL_RELEASE_PREFIX"; then

    setup_mariadb

    PHP_VERSION="8.4" \
    PHP_APACHE="YES" \
    PHP_FPM="YES" \
    PHP_MODULE="mysql" \
    setup_php

    setup_composer

    msg_info "Entering Maintenance Mode"

    cd "$PANEL_INSTALL_DIR"
    $STD php artisan down

    msg_ok "Panel is in maintenance mode"

    create_backup "$PANEL_INSTALL_DIR/.env"

    # Deploy the exact stable v2 release detected by check_for_gh_release.
    # Do not use CLEAN_INSTALL=1: preserve extension assets and custom files.
    if ! fetch_and_deploy_gh_release \
      "pterodactyl-panel" \
      "pterodactyl/panel" \
      "prebuild" \
      "$CHECK_UPDATE_RELEASE" \
      "$PANEL_INSTALL_DIR" \
      "panel.tar.gz" \
      "$PANEL_RELEASE_PREFIX"; then

      restore_backup
      $STD php artisan up || true

      msg_error "Failed to deploy Panel ${CHECK_UPDATE_RELEASE}."
      exit 1
    fi

    restore_backup

    msg_info "Updating ${APP}"

    cd "$PANEL_INSTALL_DIR"

    COMPOSER_ALLOW_SUPERUSER=1 $STD composer install \
      --no-dev \
      --optimize-autoloader \
      --no-interaction

    $STD php artisan view:clear
    $STD php artisan config:clear

    $STD php artisan migrate --seed --force --no-interaction

    chown -R www-data:www-data "$PANEL_INSTALL_DIR"

    chmod -R 755 \
      "$PANEL_INSTALL_DIR/storage" \
      "$PANEL_INSTALL_DIR/bootstrap/cache"

    msg_ok "Updated ${APP} to ${CHECK_UPDATE_RELEASE}"

    msg_info "Starting Service"

    $STD php artisan queue:restart
    $STD php artisan up

    msg_ok "Started Service"
    msg_ok "Updated successfully!"
  fi

  exit
}

start
build_container
description

msg_ok "Completed successfully!\n"

echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"
echo -e "${INFO}${YW}Access it using the following URL:${CL}"
echo -e "${GATEWAY}${BGN}http://${IP}${CL}"
