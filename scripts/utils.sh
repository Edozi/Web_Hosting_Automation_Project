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

get_current_host() {

    case "$ROLE" in
        master)
            echo "$MASTER_HOST"
            ;;

        slave)
            echo "$SLAVE_HOST"
            ;;

        *)
            error_exit "Unable to determine current host: invalid role '$ROLE'."
            ;;
    esac
}

get_current_container() {

    local master_exists
    local slave_exists

    master_exists=$(docker ps -a --format '{{.Names}}' | grep -Fx "$MASTER_CONTAINER" || true)
    slave_exists=$(docker ps -a --format '{{.Names}}' | grep -Fx "$SLAVE_CONTAINER" || true)


    if [[ -n "$master_exists" && -n "$slave_exists" ]]; then
        error_exit "Both master and slave containers exist on this server. Unable to determine current container."
    fi

    if [[ -n "$master_exists" ]]; then
        echo "$MASTER_CONTAINER"
        return
    fi

    if [[ -n "$slave_exists" ]]; then
        echo "$SLAVE_CONTAINER"
        return
    fi

    error_exit "Unable to determine the current MySQL container."
}

## Apply role state to MySQL server ##
apply_role_state() {

    local container

    if [[ "$ROLE" == "master" ]]; then
        container="$MASTER_CONTAINER"

        run_sql "$container" "
            SET GLOBAL read_only = OFF;
            SET GLOBAL super_read_only = OFF;
        "

        success "MySQL configured as writable master."

    elif [[ "$ROLE" == "slave" ]]; then
        container="$SLAVE_CONTAINER"

        run_sql "$container" "
            SET GLOBAL read_only = ON;
            SET GLOBAL super_read_only = ON;
        "

        success "MySQL configured as read-only slave."

    else
        error_exit "Invalid role '$role'."
    fi
}

## Load environment variables from .env file ##
load_environment() {

    if [[ ! -f "$ENV_FILE" ]]; then
        error_exit "Environment file '$ENV_FILE' was not found."
    fi

    set -a
    source "$ENV_FILE"
    set +a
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