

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
    local had_https=false

    info "Preparing default NGINX configuration..."

    ########################################
    # Preserve existing HTTPS catch-all
    ########################################

    if [[ -f "$default_config" ]] && \
       grep -q "listen 443 ssl default_server;" "$default_config"; then

        had_https=true
        info "Existing HTTPS catch-all detected."
    fi


    ########################################
    # Create HTTP catch-all
    ########################################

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


    ########################################
    # Restore HTTPS catch-all if necessary
    ########################################

    if [[ "$had_https" == true  ]] && has_existing_https_configuration_file; then

        info "Restoring existing HTTPS catch-all..."

        add_default_https_configuration

    fi


    success "Default NGINX catch-all configuration created."
}

has_existing_https_configuration_file() {

    local nginx_conf_dir
    local config_file

    nginx_conf_dir="$(realpath ./nginx/conf.d)"

    while IFS= read -r config_file; do

        [[ "$(basename "$config_file")" == "default.conf" ]] && continue

        # Found a .conf file other than default.conf
        return 0

    done < <(
        find "$nginx_conf_dir" \
            -maxdepth 1 \
            -type f \
            -name "*.conf"
    )

    return 1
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


has_custom_domain_configuration() {

    local domain
    for domain in "${DOMAINS[@]}"; do

        if [[ -n "${DOMAIN_CONFIGS[$domain]:-}" ]]; then
            return 0
        fi

    done
    return 1
}


collect_custom_nginx_mounts() {

    local mounts_file="./config/nginx_mounts.conf"

    local answer
    local source
    local destination
    local mode
    local mount

    mkdir -p "./config"

    ########################################
    # Load existing mounts first
    ########################################

    CUSTOM_NGINX_MOUNTS=()

    if [[ -f "$mounts_file" ]]; then

        while IFS= read -r mount; do

            [[ -z "$mount" ]] && continue
            [[ "$mount" =~ ^[[:space:]]*# ]] && continue

            CUSTOM_NGINX_MOUNTS+=("$mount")

        done < "$mounts_file"

        if [[ ${#CUSTOM_NGINX_MOUNTS[@]} -gt 0 ]]; then
            info \
                "Loaded ${#CUSTOM_NGINX_MOUNTS[@]} existing custom mount(s)."
        fi

    fi


    ########################################
    # Only ask for additional mounts when
    # a new custom configuration is supplied
    ########################################

    if [[ -z "$SERVER_CONFIG" ]]; then
        return 0
    fi


    echo

    read -rp \
        "Does the new custom NGINX configuration require additional Docker mounts? [y/N]: " \
        answer

    case "$answer" in
        y|Y|yes|YES)
            ;;

        *)
            info "No additional custom NGINX mounts requested."
            return 0
            ;;
    esac


    ########################################
    # Collect additional mounts
    ########################################

    while true; do

        echo

        read -rp "Enter mount source path: " source

        if [[ ! -e "$source" ]]; then
            warning "Mount source does not exist: $source"
            continue
        fi

        read -rp "Enter mount destination path: " destination

        if [[ -z "$destination" ]]; then
            warning "Mount destination cannot be empty."
            continue
        fi

        read -rp "Enter mount mode [ro/rw] (default: ro): " mode

        mode="${mode:-ro}"

        if [[ "$mode" != "ro" && "$mode" != "rw" ]]; then
            warning "Mount mode must be 'ro' or 'rw'."
            continue
        fi


        ########################################
        # Prevent duplicate mount definitions
        ########################################

        local new_mount="${source}|${destination}|${mode}"

        if [[ " ${CUSTOM_NGINX_MOUNTS[*]} " == *" $new_mount "* ]]; then
            warning "This mount already exists."
            continue
        fi


        CUSTOM_NGINX_MOUNTS+=("$new_mount")

        success \
            "Custom mount added: $source -> $destination ($mode)"


        read -rp \
            "Add another custom mount? [y/N]: " \
            answer

        case "$answer" in
            y|Y|yes|YES)
                continue
                ;;

            *)
                break
                ;;
        esac

    done


    ########################################
    # Persist merged mount configuration
    ########################################

    write_custom_nginx_mounts
}


write_custom_nginx_mounts() {

    local mounts_file="${NGINX_DIR}/nginx_mounts.conf"
    local mount
    local source
    local destination
    local mode

    mkdir -p "./config"

    cat > "$mounts_file" <<'EOF'
# Custom Docker mounts required by NGINX configurations.
#
# Format:
# SOURCE|DESTINATION|MODE
EOF

    for mount in "${CUSTOM_NGINX_MOUNTS[@]}"; do

        IFS='|' read -r source destination mode <<< "$mount"

        printf '%s|%s|%s\n' \
            "$source" \
            "$destination" \
            "$mode" \
            >> "$mounts_file"

    done

    success \
        "Custom NGINX mount configuration updated: $mounts_file"
}

load_custom_nginx_mounts() {

    local mounts_file="${NGINX_DIR}/nginx_mounts.conf"
    local line

    CUSTOM_NGINX_MOUNTS=()

    if [[ ! -f "$mounts_file" ]]; then
        return 0
    fi

    while IFS= read -r line; do

        [[ -z "$line" ]] && continue
        [[ "$line" =~ ^[[:space:]]*# ]] && continue

        CUSTOM_NGINX_MOUNTS+=("$line")

    done < "$mounts_file"
}

generate_custom_nginx_compose_mounts() {

    local mount
    local source
    local destination
    local mode

    load_custom_nginx_mounts

    for mount in "${CUSTOM_NGINX_MOUNTS[@]}"; do

        IFS='|' read -r source destination mode <<< "$mount"

        printf \
            "      - %s:%s:%s\n" \
            "$source" \
            "$destination" \
            "$mode"

    done
}