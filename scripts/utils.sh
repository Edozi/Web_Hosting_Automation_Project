#!/bin/bash

print_header() {
    echo
    echo "========================================"
    echo "$1"
    echo "========================================"
}

info() {
    echo "[INFO] $1"
}

success() {
    echo "[SUCCESS] $1"
    log_action "SUCCESS" "$1"
}

warning() {
    echo "[WARNING] $1"
    log_action "WARNING" "$1"
}

error_exit() {

    local message="$1"

    log_action "ERROR" "$message"

    {
        echo
        echo "Operation Result : FAILED"
        echo "================================================================================"
        echo
    } >> "$LOG_FILE"

    echo "[ERROR] $*" >&2

    exit 1
}

check_command() {

    command -v "$1" >/dev/null 2>&1 || \
        error_exit "$1 is not installed."

}

## Get specific .env file based on the role ##
get_env_file() {

    echo "$ENV_FILE"
}

## Create audit log file ##
create_log_file() {

    mkdir -p "$(dirname "$LOG_FILE")"

}

########################################
# Log audit entry
########################################
log_action() {

    local level="$1"
    shift

    local message="$*"

    printf "[%s] [%s] [%s] %s\n" \
        "$(date '+%Y-%m-%d %H:%M:%S')" \
        "$OPERATION_ID" \
        "$level" \
        "$message" \
        >> "$LOG_FILE"

}

##--- Required Package Installer ---##
install_package() {

    local package="$1"

    if [[ -z "$package" ]]; then
        error_exit "No package specified for installation."
    fi

    info "Installing required package: $package"

    if command -v apt-get >/dev/null 2>&1; then

        sudo apt-get update || \
            error_exit "Failed to update package repositories."

        sudo apt-get install -y "$package" || \
            error_exit "Failed to install package: $package"

    elif command -v dnf >/dev/null 2>&1; then

        sudo dnf install -y "$package" || \
            error_exit "Failed to install package: $package"

    elif command -v yum >/dev/null 2>&1; then

        sudo yum install -y "$package" || \
            error_exit "Failed to install package: $package"

    elif command -v apk >/dev/null 2>&1; then

        sudo apk add "$package" || \
            error_exit "Failed to install package: $package"

    else

        error_exit \
            "Unsupported package manager. Please install $package manually."

    fi

    success "Package installed successfully: $package"
}