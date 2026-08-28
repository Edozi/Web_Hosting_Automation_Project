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

validate_cron() {

    info "Checking cron availability..."

    if command -v crontab >/dev/null 2>&1; then

        success "crontab is already installed."

        return 0
    fi


    info "crontab not found. Installing cron package..."


    if command -v apt-get >/dev/null 2>&1; then

        install_package "cron"

    elif command -v dnf >/dev/null 2>&1; then

        install_package "cronie"

    elif command -v yum >/dev/null 2>&1; then

        install_package "cronie"

    elif command -v apk >/dev/null 2>&1; then

        install_package "dcron"

    else

        error_exit \
            "Unable to determine the appropriate cron package."

    fi


    if ! command -v crontab >/dev/null 2>&1; then

        error_exit \
            "Cron installation completed, but crontab is still unavailable."

    fi


    success "Cron is available."

}

ensure_cron_service() {

    info "Ensuring cron service is running..."


    if command -v systemctl >/dev/null 2>&1; then

        if sudo systemctl enable --now cron >/dev/null 2>&1; then

            success "Cron service is enabled and running."

            return 0

        fi

        error_exit \
            "Failed to enable and start cron service."

    fi


    info \
        "systemctl is unavailable. Assuming cron service is managed externally."

}

find_available_certificate() {
    local letsencrypt_dir="./letsencrypt/live"
    local domain
    local cert_path
    local key_path

    if [[ ! -d "$letsencrypt_dir" ]]; then
        return 1
    fi

    for domain_dir in "$letsencrypt_dir"/*; do
        [[ -d "$domain_dir" ]] || continue

        domain="$(basename "$domain_dir")"

        cert_path="$domain_dir/fullchain.pem"
        key_path="$domain_dir/privkey.pem"

        if [[ -f "$cert_path" && -f "$key_path" ]]; then
            echo "$domain"
            return 0
        fi
    done

    return 1
}