
## Display script usage ##
usage() {

cat <<EOF

Installation Process
    Usage:
        ./install.sh --action install --php-version 8.0 --domain-name example.com


Domain Management Process
    Usage:
        ./scripts/domain.sh <action> [domain]

    Actions:
        add <domain>       Add a new domain
        remove <domain>    Remove an existing domain
        list               List configured domains

    Examples:
        ./scripts/domain.sh add example.com
        ./scripts/domain.sh remove example.com
        ./scripts/domain.sh list


EOF

}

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

## Validate require install action arguments ##
validate_install_arguments() {
    if [[ -z "$PHP_VERSION" ]]; then
        error_exit "--php-version is required for the install action."
    fi
}


## Validate domain name format ##
validate_domain() {

    # Basic domain validation.
    #
    # This intentionally does not attempt to implement the
    # entire DNS/domain specification. It validates the format
    # expected by this project.

    local domain="$1"

    if [[ ! "$domain" =~ ^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,}$ ]]; then
        error_exit "Invalid domain name: $domain"
    fi

    success "Domain name '$domain' is valid."
}

## Dependency Validation ##
validate_dependencies() {

    if [[ ! -f "$NGINX_TEMPLATE" ]]; then
        error_exit "NGINX template not found:"
        echo "        $NGINX_TEMPLATE"
    fi

    if [[ ! -d "$DOMAINS_DIR" ]]; then
        error_exit "Domains directory not found:"
        echo "        $DOMAINS_DIR"
    fi

    if [[ ! -d "$NGINX_CONF_DIR" ]]; then
        error_exit "NGINX configuration directory not found:"
        echo "        $NGINX_CONF_DIR"
    fi

    # if ! docker inspect "$NGINX_CONTAINER" >/dev/null 2>&1; then
    #     error_exit "NGINX container '$NGINX_CONTAINER' does not exist."
    # fi

    success "All dependencies are satisfied."
}


## NGINX Validation ##
validate_nginx() {

    info "Testing NGINX configuration..."

    if ! docker exec "$NGINX_CONTAINER" nginx -t; then
        error_exit "NGINX configuration test failed."
    fi

    success "NGINX configuration is valid."
}


has_existing_ssl_configuration() {

    local nginx_conf_dir
    local letsencrypt_dir
    local config_file
    local certificate_domain

    nginx_conf_dir="$(realpath ./nginx/conf.d)"
    letsencrypt_dir="$(realpath ./letsencrypt)"

    [[ -d "$letsencrypt_dir/live" ]] || return 1

    while IFS= read -r config_file; do

        [[ "$(basename "$config_file")" == "default.conf" ]] && continue

        while IFS= read -r certificate_domain; do

            [[ -z "$certificate_domain" ]] && continue

            if [[ -f "$letsencrypt_dir/live/$certificate_domain/fullchain.pem" ]] &&
               [[ -f "$letsencrypt_dir/live/$certificate_domain/privkey.pem" ]]; then

                return 0
            fi

        done < <(
            sed -n \
                's|^[[:space:]]*ssl_certificate[[:space:]]\+/etc/letsencrypt/live/\([^/]\+\)/fullchain\.pem;.*|\1|p' \
                "$config_file"
        )

    done < <(
        find "$nginx_conf_dir" \
            -maxdepth 1 \
            -type f \
            -name "*.conf"
    )

    return 1
}


validate_nginx_configuration() {

    local ssl_validation="${1:-false}"

    info "Validating NGINX configuration..."


    ########################################
    # Define paths
    ########################################

    local nginx_config
    local nginx_conf_dir
    local domains_dir
    local cloudflare_dir
    local certbot_webroot
    local letsencrypt_dir

    nginx_config="$(realpath ./nginx/nginx.conf)"
    nginx_conf_dir="$(realpath ./nginx/conf.d)"
    domains_dir="$(realpath ./domains)"
    cloudflare_dir="$(realpath ./nginx/cloudflare)"
    certbot_webroot="$(realpath ./certbot-webroot)"
    letsencrypt_dir="$(realpath ./letsencrypt)"


    ########################################
    # Validate required files/directories
    ########################################

    if [[ ! -f "$nginx_config" ]]; then
        error_exit \
            "NGINX configuration not found: $nginx_config"
    fi


    if [[ ! -d "$nginx_conf_dir" ]]; then
        error_exit \
            "NGINX configuration directory not found: $nginx_conf_dir"
    fi


    if [[ ! -d "$domains_dir" ]]; then
        error_exit \
            "Domains directory not found: $domains_dir"
    fi


    if [[ ! -d "$cloudflare_dir" ]]; then
        error_exit \
            "Cloudflare configuration directory not found: $cloudflare_dir"
    fi


    if [[ ! -d "$certbot_webroot" ]]; then
        error_exit \
            "Certbot webroot directory not found: $certbot_webroot"
    fi


    ########################################
    # Validate Cloudflare configuration
    ########################################

    local cloudflare_config

    cloudflare_config="$cloudflare_dir/cloudflare_real_ip.conf"

    if [[ ! -f "$cloudflare_config" ]]; then
        error_exit \
            "Cloudflare real-IP configuration not found: $cloudflare_config"
    fi


    ########################################
    # Validate Let's Encrypt directory
    ########################################

    if [[ "$ssl_validation" == true ]]; then

        if [[ ! -d "$letsencrypt_dir" ]]; then
            error_exit \
                "Let's Encrypt directory not found: $letsencrypt_dir"
        fi

        docker_args+=(
            -v "$letsencrypt_dir:/etc/letsencrypt:ro"
        )

        info "Let's Encrypt certificates mounted for HTTPS validation."

    else

        info "HTTP-only NGINX validation."
        info "Skipping Let's Encrypt certificate mount."

    fi


    ########################################
    # Start temporary NGINX validation
    # container
    ########################################

    info "Starting temporary NGINX validation container..."


    local docker_args=(
        docker run --rm
        --name nginx-config-test
        --add-host php:127.0.0.1

        -v "$nginx_config:/etc/nginx/nginx.conf:ro"
        -v "$nginx_conf_dir:/etc/nginx/conf.d:ro"
        -v "$domains_dir:/var/www/domains:ro"
        -v "$cloudflare_dir:/etc/nginx/cloudflare:ro"
        -v "$certbot_webroot:/var/www/certbot:ro"
    )

    ########################################
    # Mount custom NGINX dependencies
    ########################################

    load_custom_nginx_mounts
    validate_custom_nginx_mounts

    local mount
    local source
    local destination
    local mode

    for mount in "${CUSTOM_NGINX_MOUNTS[@]}"; do

        IFS='|' read -r source destination mode <<< "$mount"

        docker_args+=(
            -v "$source:$destination:$mode"
        )

    done


    ########################################
    # Mount existing SSL certificates
    ########################################

    if has_existing_ssl_configuration; then

        docker_args+=(
            -v "$letsencrypt_dir:/etc/letsencrypt:ro"
        )

        info "Existing domain and SSL certificate detected."
        info "Mounting Let's Encrypt certificates for NGINX validation."

    else

        info "No existing SSL configuration detected."
        info "Skipping Let's Encrypt certificate mount."

    fi


    ########################################
    # Run NGINX validation
    ########################################

    docker_args+=(
        nginx:latest
        nginx -t
    )


    if "${docker_args[@]}"; then

        success "NGINX configuration validation passed."

        return 0

    fi


    ########################################
    # Validation failed
    ########################################

    error_exit \
        "NGINX configuration validation failed."

    return 1
}

validate_custom_nginx_mounts() {

    local mount
    local source
    local destination
    local mode

    load_custom_nginx_mounts

    for mount in "${CUSTOM_NGINX_MOUNTS[@]}"; do

        IFS='|' read -r source destination mode <<< "$mount"

        if [[ -z "$source" || -z "$destination" ]]; then
            error_exit \
                "Invalid custom NGINX mount definition: $mount"
        fi

        if [[ ! -e "$source" ]]; then
            error_exit \
                "Custom NGINX mount source does not exist: $source"
        fi

        if [[ "$mode" != "ro" && "$mode" != "rw" ]]; then
            error_exit \
                "Invalid mount mode '$mode' for: $source"
        fi

    done
}


## NGINX Reload ##
reload_nginx() {

    info "Reloading NGINX..."

    if ! docker exec "$NGINX_CONTAINER" nginx -s reload; then
        error_exit "Failed to reload NGINX."
    fi

    success "NGINX reloaded successfully."
}


## Generate .env file ##
generate_env() {

    info "Generating .env file..."

    local env_file

    env_file="$ENV_FILE"

cat > "$env_file" <<EOF
PHP_VERSION=${PHP_VERSION}
SSL_ENABLED=${SSL_ENABLED}
SSL_EMAIL=${SSL_EMAIL}

EOF

    success ".env file generated successfully."

}

update_env_variable() {

    local key="$1"
    local value="$2"

    if [[ ! -f ".env" ]]; then
        touch .env
    fi

    if grep -q "^${key}=" .env; then

        sed -i \
            "s|^${key}=.*|${key}=${value}|" \
            .env

    else

        echo "${key}=${value}" >> .env

    fi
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
