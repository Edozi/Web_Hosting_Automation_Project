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

    collect_domains "add"
    collect_server_configuration

    local existing_ssl=false
    local existing_mounts=false

    if has_existing_ssl_configuration; then
        existing_ssl=true
        info "Existing SSL configuration detected."
    else
        info "No existing SSL configuration detected."
    fi

    if [[ -f "$NGINX_MOUNTS_CONF" ]]; then
        existing_mounts=true
        info "Existing custom NGINX mounts detected."
    else
        info "No existing custom NGINX mounts detected."
    fi

 
    ### Domain-specific configuration ###
    if [[ ${#DOMAINS[@]} -gt 0 ]]; then
        collect_domain_configurations
        collect_ssl_settings "install"

    else
        info "No new domains configured."
    fi


    ### Custom NGINX mount configuration ###
    if [[ -n "$SERVER_CONFIG" ]] || \
       has_custom_domain_configuration; then

        info "Custom NGINX configuration detected."

        collect_custom_nginx_mounts
        generate_custom_nginx_compose_mounts  

    elif [[ "$existing_mounts" == true ]]; then
        info "Using existing custom NGINX mounts."
        # The existing nginx_mounts.conf remains unchanged.
    else
        info "No custom NGINX mounts required."
    fi

    # Cloudflare Configuration
    configure_cloudflare

    ### Default NGINX configuration ###
    ensure_default_nginx_configuration
    generate_env
    install_custom_server_configuration


    ### Create new domains ###
    if [[ ${#DOMAINS[@]} -gt 0 ]]; then
        add_installation_domains
    else
        info "No new domain configurations to create."
    fi


    check_docker
    wait_for_docker
    build_images

    ## Initial NGINX validation ##
    if [[ "$existing_ssl" == true ]]; then
        info "Validating existing HTTPS configuration."
        validate_nginx_configuration true
    else
        info "Validating HTTP configuration."
        validate_nginx_configuration false
    fi

    start_containers
    validate_nginx

    ### Configure SSL for new domains ###
    if [[ ${#DOMAINS[@]} -gt 0 ]]; then
        setup_ssl_for_domains
        setup_ssl_renewal_cron

        add_default_https_configuration

        ### Final HTTPS validation ###
        validate_nginx_configuration true
        reload_nginx
        validate_nginx

    elif [[ "$existing_ssl" == true ]]; then
        ### Restore existing HTTPS installation ###

        info "Restoring existing HTTPS configuration."
        validate_nginx_configuration true
        reload_nginx
        validate_nginx
    else
        # HTTP-only installation #
        info "No domains or existing SSL configuration."
        info "Server started with HTTP configuration only."

    fi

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
            validate_nginx_configuration false
            reload_nginx

            setup_ssl_for_domains "add"
            setup_ssl_renewal_cron
            add_default_https_configuration
            validate_nginx_configuration true


            reload_nginx
            validate_nginx

            success "Domain addition completed successfully."
            ;;

        remove-domain)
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