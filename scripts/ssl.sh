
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

    local mode="${1:-install}"
    local existing_email=""
    local email_choice


    ########################################
    # SSL is always enabled
    ########################################

    SSL_ENABLED=true


    ########################################
    # Adding domains
    ########################################

    if [[ "$mode" == "add" ]]; then

        ########################################
        # Load existing SSL email
        ########################################

        if [[ -f ".env" ]]; then

            existing_email="$(
                grep '^SSL_EMAIL=' .env \
                | cut -d '=' -f2-
            )"

        fi


        ########################################
        # Existing email found
        ########################################

        if [[ -n "$existing_email" ]]; then

            info "SSL/TLS is enabled."
            info "Current Let's Encrypt email: ${existing_email}"

            echo

            read -rp \
                "Would you like to use this email for the new domain? [Y/n]: " \
                email_choice


            case "$email_choice" in

                n|N|no|NO)

                    SSL_EMAIL=""

                    while true; do

                        read -rp \
                            "Enter a new email address for Let's Encrypt: " \
                            SSL_EMAIL

                        if [[ -z "$SSL_EMAIL" ]]; then

                            warning \
                                "Email address cannot be empty."

                            continue

                        fi


                        if [[ ! "$SSL_EMAIL" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]]; then

                            warning \
                                "Please enter a valid email address."

                            continue

                        fi

                        break

                    done

                    info \
                        "Using new Let's Encrypt email: ${SSL_EMAIL}"

                    ;;


                *)

                    SSL_EMAIL="$existing_email"

                    info \
                        "Using existing Let's Encrypt email: ${SSL_EMAIL}"

                    ;;

            esac


        ########################################
        # No existing email
        ########################################

        else

            warning \
                "No existing Let's Encrypt email was found."

            SSL_EMAIL=""

            while true; do

                read -rp \
                    "Enter email address for Let's Encrypt: " \
                    SSL_EMAIL

                if [[ -z "$SSL_EMAIL" ]]; then

                    warning \
                        "Email address cannot be empty."

                    continue

                fi


                if [[ ! "$SSL_EMAIL" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]]; then

                    warning \
                        "Please enter a valid email address."

                    continue

                fi

                break

            done

        fi

        update_env_variable "SSL_ENABLED" "true"
        update_env_variable "SSL_EMAIL" "$SSL_EMAIL"


        initialize_ssl_directories

        return 0

    fi


    ########################################
    # Initial installation
    ########################################

    info "SSL/TLS will be enabled for hosted domains."

    while true; do

        read -rp \
            "Enter email address for Let's Encrypt: " \
            SSL_EMAIL


        if [[ -z "$SSL_EMAIL" ]]; then

            warning \
                "Email address cannot be empty."

            continue

        fi


        if [[ ! "$SSL_EMAIL" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]]; then

            warning \
                "Please enter a valid email address."

            continue

        fi

        break

    done


    ########################################
    # Initialize SSL directories
    ########################################

    initialize_ssl_directories


    success "SSL/TLS enabled."
    info "Let's Encrypt email: ${SSL_EMAIL}"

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


    ##--- Ensure cron is available ---##

    validate_cron

    ensure_cron_service


    ##--- Configure certificates ---##

    for domain in "${DOMAINS[@]}"; do

        info "Checking SSL certificate for '$domain'..."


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


        ##--- Generate HTTPS configuration ---##

        if ! generate_ssl_domain_configuration "$domain"; then

            error_exit \
                "Failed to generate HTTPS configuration for '$domain'."

        fi

    done


    ##--- Validate HTTPS configuration ---##

    info "Validating HTTPS NGINX configuration..."

    if ! validate_nginx_configuration true; then

        error_exit \
            "HTTPS NGINX configuration validation failed."

    fi


    ##--- Reload NGINX ---##

    info "Reloading NGINX..."

    if ! MSYS_NO_PATHCONV=1 docker compose exec -T nginx \
        nginx -s reload; then

        error_exit \
            "Failed to reload NGINX after SSL configuration."

    fi

    success "SSL/TLS configuration completed successfully."

    return 0
}


setup_ssl_renewal_cron() {

    info "Configuring automatic SSL certificate renewal..."


    ########################################
    # Determine project directory
    ########################################

    local project_directory

    project_directory="$(pwd)"


    ########################################
    # Define cron command
    ########################################

    local cron_command

    cron_command="0 3 * * * cd ${project_directory} && docker compose exec -T nginx certbot renew --quiet --deploy-hook \"nginx -s reload\""


    ########################################
    # Check whether cron job already exists
    ########################################

    if crontab -l 2>/dev/null | grep -Fq \
        "docker compose exec -T nginx certbot renew"; then

        info "SSL renewal cron job already exists."

        return 0

    fi


    ########################################
    # Add cron job
    ########################################

    (
        crontab -l 2>/dev/null
        echo "$cron_command"
    ) | crontab -


    ########################################
    # Verify cron job
    ########################################

    if crontab -l 2>/dev/null | grep -Fq \
        "docker compose exec -T nginx certbot renew"; then

        success "Automatic SSL certificate renewal configured."
        info "Certbot will check certificates daily at 03:00."

        return 0

    fi


    error_exit \
        "Failed to configure automatic SSL certificate renewal."

}