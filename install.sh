#!/bin/bash

source scripts/utils.sh
source scripts/validation.sh
source scripts/docker.sh
source scripts/domain.sh
source scripts/configuration.sh
source scripts/ssl.sh
source scripts/cloudflare.sh


## Global Variables ##
readonly OPERATION_ID="$(date '+%Y%m%d-%H%M%S')"
LOG_FILE="./logs/webserver_hosting.log"
ENV_FILE=".env"
NGINX_CONTAINER="webserver_nginx"

# Install workflow ##
install_workflow() {

    validate_install_arguments
    initialize_installation_log


    ########################################
    # Collect installation configuration
    ########################################

    collect_domains "add"
    collect_server_configuration


    ########################################
    # Existing installation state
    ########################################

    local existing_ssl=false

    if has_existing_ssl_configuration; then
        existing_ssl=true
        info "Existing SSL configuration detected."
    else
        info "No existing SSL configuration detected."
    fi


    ########################################
    # Domain-specific configuration
    ########################################

    if [[ ${#DOMAINS[@]} -gt 0 ]]; then

        collect_domain_configurations
        collect_ssl_settings "install"

    else

        info "No new domains configured."

    fi


    ########################################
    # Cloudflare
    ########################################

    configure_cloudflare


    ########################################
    # Prepare default NGINX configuration
    ########################################

    ensure_default_nginx_configuration


    ########################################
    # Environment configuration
    ########################################

    generate_env

    install_custom_server_configuration


    ########################################
    # Create new domains
    ########################################

    if [[ ${#DOMAINS[@]} -gt 0 ]]; then

        add_installation_domains

    else

        info "No new domain configurations to create."

    fi


    ########################################
    # Docker preparation
    ########################################

    check_docker
    wait_for_docker
    build_images


    ########################################
    # Initial validation
    ########################################

    if [[ "$existing_ssl" == true ]]; then

        info "Existing HTTPS configuration detected."
        add_default_https_configuration
        validate_nginx_configuration true

    else

        validate_nginx_configuration false

    fi


    ########################################
    # Start containers
    ########################################

    start_containers
    validate_nginx


    ########################################
    # Configure new domains / SSL
    ########################################

    if [[ ${#DOMAINS[@]} -gt 0 ]]; then

        setup_ssl_for_domains

        setup_ssl_renewal_cron

        add_default_https_configuration

        ########################################
        # Final HTTPS validation
        ########################################

        validate_nginx_configuration true

        reload_nginx

        validate_nginx

    elif [[ "$existing_ssl" == true ]]; then

        ########################################
        # Existing HTTPS installation
        ########################################

        info "Restoring existing HTTPS configuration."

        validate_nginx_configuration true

        reload_nginx

        validate_nginx

    else

        info "No domains or existing SSL configuration."
        info "Server started with HTTP configuration only."

    fi


    ########################################
    # Complete installation
    ########################################

    echo "Operation Result : SUCCESS" >> "$LOG_FILE"
    echo "================================================================================" >> "$LOG_FILE"
    echo >> "$LOG_FILE"

    success "Installation completed successfully."
}


# Main ##
main() {

    create_log_file

    # Parse CLI arguments first so we know the action.
    parse_arguments "$@"

    [[ -z "$ACTION" ]] && error_exit "--action is required."

    case "$ACTION" in

        install)
            install_workflow
            ;;

        add-domain)
            collect_domains "add"
            collect_server_configuration
            collect_domain_configurations
            collect_ssl_settings "add"
            ensure_default_nginx_configuration
            add_installation_domains
            validate_nginx_configuration
            reload_nginx
            setup_ssl_for_domains

            success "Domain addition completed successfully."
            ;;

        remove-domain)
            collect_domains "remove"
            remove_domains
            ;;

        list-domains)
            list_domains
            ;;

        update-cloudflare)
            update_cloudflare_configuration
            ;;

        build)
            check_docker
            wait_for_docker
            build_images
            ;;

        start)
            check_docker
            wait_for_docker
            start_containers
            wait_for_mysql
            apply_role_state
            ;;

        stop)
            stop_containers
            ;;

        restart)
            restart_containers
            wait_for_mysql
            apply_role_state
            ;;

        status)
            show_container_status
            ;;

        remove)
            remove_domains
            remove_containers_and_volumes
            ;;

        rebuild)
            check_docker
            wait_for_docker
            rebuild_containers
            wait_for_mysql
            apply_role_state
            ;;

        *)
            error_exit "Unknown action '$ACTION'. Valid actions are : install, add-domain, remove-domain, list-domains, build, start, stop, restart, status, remove, rebuild"
            ;;

    esac

}

main "$@"