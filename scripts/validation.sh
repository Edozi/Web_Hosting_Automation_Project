

require_argument() {
    if [[ $# -lt 2 || -z "$2" || "$2" == --* ]]; then
        error_exit "Option '$1' requires a value."
    fi
}

## Parse command-line arguments ##
parse_arguments() {
    

    if [[ $# -eq 0 ]]; then
        usage
        error_exit "No arguments were provided."
    fi

    while [[ $# -gt 0 ]]; do

        case "$1" in

            --action)
                require_argument "$@"
                ACTION="$2"
                shift 2
                ;;

            --php-version)
                require_argument "$@"
                PHP_VERSION="$2"
                shift 2
                ;;

            --domain-name)
                require_argument "$@"
                DOMAIN_NAME="$2"
                shift 2
                ;;

            -h|--help)
                usage
                exit 0
                ;;

            *)
                usage
                error_exit "Unknown argument: $1"
                ;;

        esac

    done

}

## Generate .env file ##
generate_env() {

    info "Generating .env file..."

    local env_file

    env_file="$ENV_FILE"

cat > "$env_file" <<EOF
PHP_VERSION=$PHP_VERSION
DOMAIN_NAME=$DOMAIN_NAME

EOF

    success ".env file generated successfully."

}

## Initialize audit log ##
initialize_installation_log() {

    local client_source="LOCAL"

    if [[ -n "$SSH_CONNECTION" ]]; then
        client_source=$(awk '{print $1}' <<< "$SSH_CONNECTION")
    fi

    local server_ip

    if command -v hostname >/dev/null 2>&1; then
        server_ip=$(hostname -I 2>/dev/null | awk '{print $1}')
    fi

    # Fallback for systems where hostname -I is unavailable
    if [[ -z "$server_ip" ]]; then
        server_ip=$(ip route get 1.1.1.1 2>/dev/null | awk '/src/ {print $7}')
    fi

    # Final fallback
    [[ -z "$server_ip" ]] && server_ip="UNKNOWN"

    cat >> "$LOG_FILE" <<EOF

================================================================================
Operation ID      : $OPERATION_ID
Timestamp         : $(date '+%Y-%m-%d %H:%M:%S %Z')
Action            : $ACTION
Status            : STARTED

Executed By       : $(whoami)
Hostname          : $(hostname)

Client Source     : $client_source
Server IP         : $server_ip

PHP Version       : $PHP_VERSION
Domain Name       : $DOMAIN_NAME

--------------------------------------------------------------------------------
EOF

}
