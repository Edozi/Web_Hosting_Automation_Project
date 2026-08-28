## Cloudflare Configuration ##
CLOUDFLARE_IPV4_URL="https://www.cloudflare.com/ips-v4/"
CLOUDFLARE_IPV6_URL="https://www.cloudflare.com/ips-v6/"
CLOUDFLARE_ETAG_FILE="./nginx/cloudflare/cloudflare_ip_ranges.etag"

CLOUDFLARE_DIR="./nginx/cloudflare"
CLOUDFLARE_REAL_IP_CONFIG="${CLOUDFLARE_DIR}/cloudflare_real_ip.conf"


## Download Cloudflare IP ranges ##
download_cloudflare_ips() {

    info "Retrieving Cloudflare IP ranges..."

    local ipv4_response
    local ipv6_response

    ipv4_response=$(curl -fsSL "$CLOUDFLARE_IPV4_URL") || \
        error_exit "Failed to retrieve Cloudflare IPv4 ranges."

    ipv6_response=$(curl -fsSL "$CLOUDFLARE_IPV6_URL") || \
        error_exit "Failed to retrieve Cloudflare IPv6 ranges."

    if [[ -z "$ipv4_response" ]]; then
        error_exit "Cloudflare returned an empty IPv4 response."
    fi

    if [[ -z "$ipv6_response" ]]; then
        error_exit "Cloudflare returned an empty IPv6 response."
    fi

    CLOUDFLARE_IPV4_RESPONSE="$ipv4_response"
    CLOUDFLARE_IPV6_RESPONSE="$ipv6_response"

    success "Cloudflare IP ranges retrieved successfully."
}

##--- Cloudflare Real IP configuration ---##
generate_cloudflare_real_ip_configuration() {

    info "Generating Cloudflare NGINX real-IP configuration..."

    mkdir -p "$CLOUDFLARE_DIR" || \
        error_exit \
            "Failed to create Cloudflare configuration directory."

    if [[ -z "$CLOUDFLARE_IPV4_RESPONSE" && \
          -z "$CLOUDFLARE_IPV6_RESPONSE" ]]; then

        error_exit "No Cloudflare IP ranges were returned."

    fi

    cat > "$CLOUDFLARE_REAL_IP_CONFIG" <<'EOF'
# ============================================================
# Cloudflare Real IP Configuration
#
# Automatically generated.
# Do not edit manually.
# ============================================================

EOF

    while IFS= read -r ip; do

        [[ -z "$ip" ]] && continue

        echo "set_real_ip_from $ip;" \
            >> "$CLOUDFLARE_REAL_IP_CONFIG"

    done <<< "$CLOUDFLARE_IPV4_RESPONSE"


    while IFS= read -r ip; do

        [[ -z "$ip" ]] && continue

        echo "set_real_ip_from $ip;" \
            >> "$CLOUDFLARE_REAL_IP_CONFIG"

    done <<< "$CLOUDFLARE_IPV6_RESPONSE"


    cat >> "$CLOUDFLARE_REAL_IP_CONFIG" <<'EOF'

# Cloudflare sends the original visitor IP
# through the CF-Connecting-IP header.

real_ip_header CF-Connecting-IP;
real_ip_recursive on;
EOF


    if [[ ! -s "$CLOUDFLARE_REAL_IP_CONFIG" ]]; then

        error_exit \
            "Failed to generate Cloudflare real-IP configuration."

    fi


    success \
        "Cloudflare real-IP configuration generated: $CLOUDFLARE_REAL_IP_CONFIG"
}


## Configure Cloudflare ##
configure_cloudflare() {

    print_header "Cloudflare Integration"

    info "Checking Cloudflare dependencies..."

    validate_cloudflare_dependencies

    success "Cloudflare dependencies are satisfied."

    download_cloudflare_ips

    generate_cloudflare_real_ip_configuration

    setup_cloudflare_update_cron

    success "Cloudflare integration configured successfully."

}

## Validate Cloudflare dependencies ##
validate_cloudflare_dependencies() {

    if ! command -v curl >/dev/null 2>&1; then
        info "curl is not installed. Installing curl..."
        install_package "curl"
    fi

    check_command curl
}

## Update Cloudflare real-IP configuration ##
update_cloudflare_configuration() {

    print_header "Updating Cloudflare Configuration"

    validate_cloudflare_dependencies

    info "Retrieving current Cloudflare IP ranges..."

    local ipv4_ranges
    local ipv6_ranges

    ipv4_ranges=$(curl -fsSL "$CLOUDFLARE_IPV4_URL") || \
        error_exit "Failed to retrieve Cloudflare IPv4 ranges."

    ipv6_ranges=$(curl -fsSL "$CLOUDFLARE_IPV6_URL") || \
        error_exit "Failed to retrieve Cloudflare IPv6 ranges."


    if [[ -z "$ipv4_ranges" ]]; then
        error_exit "Cloudflare returned an empty IPv4 response."
    fi

    if [[ -z "$ipv6_ranges" ]]; then
        error_exit "Cloudflare returned an empty IPv6 response."
    fi


    ## Create temporary configuration ##

    local temporary_config

    temporary_config=$(mktemp) || \
        error_exit "Failed to create temporary Cloudflare configuration."

    trap 'rm -f "$temporary_config"' RETURN


    info "Generating updated Cloudflare configuration..."


    cat > "$temporary_config" <<'EOF'
# ============================================================
# Cloudflare Real IP Configuration
#
# Automatically generated.
# Do not edit manually.
# ============================================================

EOF


    ########################################
    # IPv4 ranges
    ########################################

    while IFS= read -r ip; do

        [[ -z "$ip" ]] && continue

        echo "set_real_ip_from $ip;" \
            >> "$temporary_config"

    done <<< "$ipv4_ranges"


    ########################################
    # IPv6 ranges
    ########################################

    while IFS= read -r ip; do

        [[ -z "$ip" ]] && continue

        echo "set_real_ip_from $ip;" \
            >> "$temporary_config"

    done <<< "$ipv6_ranges"


    ########################################
    # Real IP configuration
    ########################################

    cat >> "$temporary_config" <<'EOF'

# Cloudflare sends the original visitor IP
# through the CF-Connecting-IP header.

real_ip_header CF-Connecting-IP;
real_ip_recursive on;
EOF


    ########################################
    # Check whether configuration changed
    ########################################

    if [[ -f "$CLOUDFLARE_REAL_IP_CONFIG" ]] && \
       cmp -s "$temporary_config" "$CLOUDFLARE_REAL_IP_CONFIG"; then

        info "Cloudflare IP ranges have not changed."

        return 0
    fi


    info "Cloudflare IP ranges have changed."


    ########################################
    # Backup current configuration
    ########################################

    local backup_config

    backup_config="${CLOUDFLARE_REAL_IP_CONFIG}.bak"

    if [[ -f "$CLOUDFLARE_REAL_IP_CONFIG" ]]; then

        cp "$CLOUDFLARE_REAL_IP_CONFIG" "$backup_config" || \
            error_exit \
                "Failed to backup current Cloudflare configuration."

    fi


    ########################################
    # Install temporary configuration
    ########################################

    cp "$temporary_config" "$CLOUDFLARE_REAL_IP_CONFIG" || \
        error_exit \
            "Failed to install updated Cloudflare configuration."


    ########################################
    # Validate NGINX configuration
    ########################################

    info "Validating updated NGINX configuration..."

    if ! validate_nginx_configuration; then

        warning \
            "Updated Cloudflare configuration failed NGINX validation."

        ########################################
        # Restore previous configuration
        ########################################

        if [[ -f "$backup_config" ]]; then

            mv "$backup_config" "$CLOUDFLARE_REAL_IP_CONFIG" || \
                error_exit \
                    "Failed to restore previous Cloudflare configuration."

            info "Previous Cloudflare configuration restored."

        else

            rm -f "$CLOUDFLARE_REAL_IP_CONFIG"

        fi

        error_exit \
            "Cloudflare configuration was not updated."

    fi


    ########################################
    # Reload NGINX
    ########################################

    if ! reload_nginx; then

        warning "NGINX reload failed."

        ########################################
        # Restore previous configuration
        ########################################

        if [[ -f "$backup_config" ]]; then

            mv "$backup_config" "$CLOUDFLARE_REAL_IP_CONFIG" || \
                error_exit \
                    "Failed to restore previous Cloudflare configuration."

            info "Previous Cloudflare configuration restored."

            # Try to restore NGINX to the previous configuration.
            reload_nginx || true

        fi

        error_exit \
            "Cloudflare configuration was not updated."

    fi


    ########################################
    # Cleanup
    ########################################

    rm -f "$backup_config"


    success "Cloudflare configuration updated successfully."

}

setup_cloudflare_update_cron() {

    info "Configuring automatic Cloudflare IP range updates..."

    local project_directory
    project_directory="$(pwd)"

    local cron_command
    cron_command="0 2 * * * cd ${project_directory} && bash install.sh --action update-cloudflare"

    if crontab -l 2>/dev/null | grep -Fq \
        "bash install.sh --action update-cloudflare"; then

        info "Cloudflare update cron job already exists."

        return 0
    fi

    (
        crontab -l 2>/dev/null
        echo "$cron_command"
    ) | crontab -

    success "Automatic Cloudflare IP update configured."
    info "Cloudflare IP ranges will be checked daily at 02:00."
}