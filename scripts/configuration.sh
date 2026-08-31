

##--- Geting NGINX Server Configuration ---##
collect_server_configuration() {

    local answer
    local config_path

    echo
    print_header "NGINX Server Configuration"
    read -rp \
        "Do you have a custom NGINX server configuration? [y/N]: " \
        answer

    case "$answer" in
        y|Y|yes|YES)
            read -rp \
                "Enter path to custom NGINX server configuration: " \
                config_path

            if [[ ! -f "$config_path" ]]; then
                error_exit \
                    "Custom NGINX configuration not found: $config_path"
            fi

            SERVER_CONFIG="$config_path"

            ;;

        *)
            SERVER_CONFIG=""
            info "Using default NGINX server configuration."
            ;;
    esac
}

##--- Geting Domain Configurations ---##
collect_domain_configurations() {

    local domain
    local answer
    local config_path

    declare -gA DOMAIN_CONFIGS

    if [[ ${#DOMAINS[@]} -eq 0 ]]; then
        info "No domains provided. Skipping domain configuration collection."
        return 0
    fi

    for domain in "${DOMAINS[@]}"; do

        echo

        read -rp \
            "Do you have a custom NGINX configuration for '$domain'? [y/N]: " \
            answer

        case "$answer" in
            y|Y|yes|YES)

                read -rp \
                    "Enter path to custom configuration for '$domain': " \
                    config_path

                if [[ ! -f "$config_path" ]]; then
                    error_exit \
                        "Custom NGINX configuration not found: $config_path"
                fi

                DOMAIN_CONFIGS["$domain"]="$config_path"
                ;;

            *)

                DOMAIN_CONFIGS["$domain"]=""

                info "Using default configuration for '$domain'."
                ;;
        esac

    done
}

##--- Install Custom Server Configurations ---##
install_custom_server_configuration() {

    if [[ -z "$SERVER_CONFIG" ]]; then
        info "Using default NGINX server configuration."
        return 0
    fi

    if [[ ! -f "$SERVER_CONFIG" ]]; then
        error_exit \
            "NGINX server configuration not found: $SERVER_CONFIG"
    fi

    ##--- Validate structure before installation ---##
    validate_server_configuration "$SERVER_CONFIG"

    mkdir -p "$CUSTOM_DIR"

    ##--- Store custom configuration ---##
    cp "$SERVER_CONFIG" "$CUSTOM_NGINX_CONF" || \
        error_exit \
            "Failed to copy custom NGINX server configuration."

    success "Custom NGINX server configuration stored."

    ##--- Activate custom configuration ---##
    cp "$CUSTOM_NGINX_CONF" "$DEFAULT_NGINX_CONF" || \
        error_exit \
            "Failed to activate custom NGINX server configuration."

    success \
        "Custom NGINX server configuration activated."
}

##--- Install Custom Domain Configurations ---##
install_custom_domain_configuration() {

    local domain="$1"
    local source="${DOMAIN_CONFIGS[$domain]}"
    local destination="${CUSTOM_DOMAIN_DIR}/${domain}.conf"

    mkdir -p "$CUSTOM_DOMAIN_DIR"

    if [[ -z "$source" ]]; then
        return 0
    fi

    cp "$source" "$destination" || \
        error_exit \
            "Failed to copy custom configuration for '$domain'."

    success \
        "Custom NGINX domain configuration installed for '$domain'."
}

##--- Generate NGINX Configuration for Domain ---##
generate_domain_configuration() {

    local domain="$1"
    local output="${NGINX_CONF_DIR}/${domain}.conf"
    local custom_config="${DOMAIN_CONFIGS[$domain]}"
    local domain_config="${NGINX_CONF_DIR}/${domain}.conf"

    mkdir -p "$NGINX_CONF_DIR"

    ##--- Custom configuration ---##
    if [[ -n "$custom_config" ]]; then
        info "Using custom NGINX configuration for '$domain'."
        install_custom_domain_configuration "$domain"
        cp \
            "${CUSTOM_DOMAIN_DIR}/${domain}.conf" \
            "$output" || \
            error_exit \
                "Failed to activate custom configuration for '$domain'."

        success \
            "Custom NGINX domain configuration activated for '$domain'."

        return 0
    fi


    ##--- Default configuration ---##
    info "Using default NGINX configuration for '$domain'."
    if [[ ! -f "$NGINX_TEMPLATE" ]]; then
        error_exit "NGINX domain template not found: $NGINX_TEMPLATE"
    fi

    if ! sed \
        "s/{{DOMAIN}}/${domain}/g" \
        "$NGINX_TEMPLATE" \
        > "$domain_config"; then

        rm -f "$domain_config"

        error_exit \
            "Failed to generate NGINX configuration for '$domain'."
    fi

    success \
        "Default NGINX configuration generated: $domain_config"

    return 0
}

##-- An important check for the addition of the custom server-based configuration file--##
validate_server_configuration() {

    local config_file="$1"

    if [[ ! -f "$config_file" ]]; then
        error_exit "NGINX server configuration not found: $config_file"
    fi

    info "Validating NGINX server configuration structure..."

    if ! grep -Eq \
        '^[[:space:]]*include[[:space:]]+["'\'']?/etc/nginx/conf\.d/\*\.conf["'\'']?[[:space:]]*;' \
        "$config_file"; then

        error_exit \
            "Custom NGINX server configuration must include /etc/nginx/conf.d/*.conf."
    fi

    success "Required NGINX domain configuration include found."
}

ensure_default_nginx_configuration() {

    local default_config="${NGINX_CONF_DIR}/default.conf"

    info "Preparing default NGINX configuration..."

    cat > "$default_config" <<'EOF'
server {
    listen 80 default_server;
    listen [::]:80 default_server;

    server_name _;

    root /var/www/domains/default;
    index index.php;

    location / {
        try_files $uri $uri/ /index.php?$query_string;
    }

    location ~ \.php$ {
        try_files $uri =404;

        include fastcgi_params;
        fastcgi_pass php:9000;

        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
    }

    location ~ /\.ht {
        deny all;
    }
}
EOF

    success "Default NGINX catch-all configuration created."
}


add_default_https_configuration() {

    local default_config="${NGINX_CONF_DIR}/default.conf"
    local certificate_domain=""

    if [[ ! -f "$default_config" ]]; then
        error_exit "Default NGINX configuration not found."
    fi

    # Do not add the HTTPS catch-all twice.
    if grep -q "listen 443 ssl default_server;" "$default_config"; then
        info "Default HTTPS configuration already exists."
        return 0
    fi

    certificate_domain="$(find_available_certificate)"

    if [[ -z "$certificate_domain" ]]; then
        info "No Let's Encrypt certificate available."
        info "Skipping default HTTPS configuration."
        return 0
    fi

    info "Using certificate from domain: $certificate_domain"

    cat >> "$default_config" <<'EOF'

# Default HTTPS server
server {
    listen 443 ssl default_server;
    listen [::]:443 ssl default_server;

    server_name _;

EOF

    cat >> "$default_config" <<EOF
    ssl_certificate /etc/letsencrypt/live/${certificate_domain}/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/${certificate_domain}/privkey.pem;
EOF

    cat >> "$default_config" <<'EOF'

    root /var/www/domains/default;
    index index.php;

    location / {
        try_files $uri $uri/ /index.php?$query_string;
    }

    location ~ \.php$ {
        try_files $uri =404;

        include fastcgi_params;
        fastcgi_pass php:9000;

        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
    }

    location ~ /\.ht {
        deny all;
    }
}
EOF

    success \
        "Default HTTPS NGINX configuration added using certificate: $certificate_domain"
}