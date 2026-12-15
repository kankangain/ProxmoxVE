
#!/usr/bin/env bash

_cs_boot="${COMMUNITY_SCRIPTS_CORE_DIR:-$(dirname "${BASH_SOURCE[0]}")/../../core}/core/build.func"
source "$_cs_boot" 2>/dev/null || source <(curl -fsSL "${COMMUNITY_SCRIPTS_CORE_URL:-https://raw.githubusercontent.com/community-scripts/core/main}/core/build.func")

# Copyright (c) 2021-2026 community-scripts ORG
# Author: bvdberg01
# License: MIT
# Source: https://github.com/pterodactyl/wings

APP="Pterodactyl-Wings"

# Pterodactyl Panel 2.0 compatible Wings release
WINGS_VERSION="${WINGS_VERSION:-v1.13.4}"

var_tags="${var_tags:-gaming}"
var_cpu="${var_cpu:-2}"
var_ram="${var_ram:-4096}"
var_disk="${var_disk:-8}"
var_os="${var_os:-debian}"
var_version="${var_version:-13}"
var_arm64="${var_arm64:-yes}"
var_unprivileged="${var_unprivileged:-1}"

header_info "$APP"
variables
color
catch_errors

function update_script() {
  header_info
  check_container_storage
  check_container_resources

  if [[ ! -x /usr/local/bin/wings ]]; then
    msg_error "No ${APP} Installation Found!"
    exit 1
  fi

  if check_for_gh_release \
    "wings" \
    "pterodactyl/wings" \
    "$WINGS_VERSION" \
    "Pinned to a Wings release tested with Pterodactyl Panel 2.0"; then

    msg_info "Stopping Wings Service"
    systemctl stop wings || {
      msg_error "Failed to stop Wings"
      exit 1
    }
    msg_ok "Stopped Wings Service"

    msg_info "Downloading Wings ${WINGS_VERSION}"

    if ! fetch_and_deploy_gh_release \
      "wings" \
      "pterodactyl/wings" \
      "singlefile" \
      "$CHECK_UPDATE_RELEASE" \
      "/usr/local/bin" \
      "wings_linux_$(arch_resolve)"; then

      msg_error "Wings download failed. Attempting to restore service."
      systemctl start wings || true
      exit 1
    fi

    msg_ok "Installed Wings ${WINGS_VERSION}"

    msg_info "Restarting Wings Service"

    if ! systemctl restart wings; then
      msg_error "Failed to restart Wings. Check journalctl -u wings."
      exit 1
    fi

    msg_ok "Wings Service restarted"
    msg_ok "Updated successfully!"
  fi

  exit
}

start
build_container
description

msg_ok "Completed successfully!\n"
echo -e "${CREATING}${GN}${APP} setup has been successfully initialized!${CL}"
