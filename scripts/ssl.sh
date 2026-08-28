
CERTBOT_WEBROOT="./certbot-webroot"
LETSENCRYPT_DIR="./letsencrypt"
NGINX_SSL_TEMPLATE="${NGINX_DIR}/domain_ssl_template.conf"

SSL_ENABLED=false
SSL_EMAIL=""

initialize_ssl_directories() {

    info "Preparing SSL directories..."

    mkdir -p "$CERTBOT_WEBROOT/.well-known/acme-challenge" || \
        error_exit \
            "Failed to create Certbot webroot directory."

    mkdir -p "$LETSENCRYPT_DIR" || \
        error_exit \
            "Failed to create Let's Encrypt directory."

    success "SSL directories prepared."
}

collect_ssl_settings() {
    SSL_ENABLED=false
    SSL_EMAIL=""

    while true; do
        read -rp "Enable SSL/TLS for the domains? (y/n): " ssl_choice

        case "$ssl_choice" in
            y|Y)
                SSL_ENABLED=true
                break
                ;;

            n|N)
                SSL_ENABLED=false
                return 0
                ;;

            *)
                echo "[ERROR] Please enter 'y' or 'n'."
                ;;
        esac
    done

    while true; do
        read -rp "Enter email address for Let's Encrypt: " SSL_EMAIL

        if [[ -z "$SSL_EMAIL" ]]; then
            echo "[ERROR] Email address cannot be empty."
            continue
        fi

        if [[ ! "$SSL_EMAIL" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]]; then
            echo "[ERROR] Please enter a valid email address."
            continue
        fi
        

        break
    done

    initialize_ssl_directories

    echo "[SUCCESS] SSL/TLS enabled."
    echo "[INFO] Let's Encrypt email: ${SSL_EMAIL}"
    
}


request_ssl_certificate() {

    local domain="$1"

    info "Requesting SSL certificate for '$domain'..."

    if MSYS_NO_PATHCONV=1 docker compose exec -T nginx certbot certonly \
        --webroot \
        --webroot-path=/var/www/certbot \
        --non-interactive \
        --agree-tos \
        --email "$SSL_EMAIL" \
        -d "$domain"; then

        success "SSL certificate obtained for '$domain'."
        return 0
    fi

    error_exit "Failed to obtain SSL certificate for '$domain'."

    return 1
}

certificate_exists() {

    local domain="$1"

    if MSYS_NO_PATHCONV=1 docker compose exec -T nginx \
        test -f "/etc/letsencrypt/live/${domain}/fullchain.pem" &&
       MSYS_NO_PATHCONV=1 docker compose exec -T nginx \
        test -f "/etc/letsencrypt/live/${domain}/privkey.pem"; then

        return 0
    fi

    return 1
}

generate_ssl_domain_configuration() {

    local domain="$1"
    local output="${NGINX_CONF_DIR}/${domain}.conf"

    if [[ ! -f "$NGINX_SSL_TEMPLATE" ]]; then
        error_exit \
            "SSL NGINX domain template not found: $NGINX_SSL_TEMPLATE"
    fi

    info "Generating SSL NGINX configuration for '$domain'."

    if ! sed \
        "s/{{DOMAIN}}/${domain}/g" \
        "$NGINX_SSL_TEMPLATE" \
        > "$output"; then

        error_exit \
            "Failed to generate SSL NGINX configuration for '$domain'."
    fi

    success \
        "SSL NGINX configuration generated: $output"

    return 0
}

setup_ssl_for_domains() {

    if [[ "$SSL_ENABLED" != true ]]; then

        info "SSL/TLS is disabled. Skipping SSL configuration."

        return 0
    fi


    info "Configuring SSL/TLS for domains..."


    for domain in "${DOMAINS[@]}"; do

        info "Checking SSL certificate for '$domain'..."


        ########################################
        # Check existing certificate
        ########################################

        if certificate_exists "$domain"; then

            success \
                "SSL certificate already exists for '$domain'."

        else

            info \
                "No SSL certificate found for '$domain'."

            if ! request_ssl_certificate "$domain"; then
                error_exit \
                    "Failed to obtain SSL certificate for '$domain'."
            fi

        fi


        ########################################
        # Generate HTTPS configuration
        ########################################

        if ! generate_ssl_domain_configuration "$domain"; then

            error_exit \
                "Failed to generate HTTPS configuration for '$domain'."

        fi

    done


    ########################################
    # Validate HTTPS configuration
    ########################################

    info "Validating HTTPS NGINX configuration..."

    if ! validate_nginx_configuration true; then

        error_exit \
            "HTTPS NGINX configuration validation failed."

    fi


    ########################################
    # Reload NGINX
    ########################################

    info "Reloading NGINX..."

    if ! MSYS_NO_PATHCONV=1 docker compose exec -T nginx \
        nginx -s reload; then

        error_exit \
            "Failed to reload NGINX after SSL configuration."

    fi


    success "SSL/TLS configuration completed successfully."

    return 0
}
