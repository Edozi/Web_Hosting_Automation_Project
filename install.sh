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
# install_workflow() {

#     validate_install_arguments

#     generate_env 

#     initialize_installation_log

#     check_docker

#     wait_for_docker

#     build_images

#     start_containers

#     collect_domains "add"

#     add_installation_domains

#     echo "Operation Result : SUCCESS" >> "$LOG_FILE"
#     echo "================================================================================" >> "$LOG_FILE"
#     echo >> "$LOG_FILE"

#     success "Installation completed successfully."

# }

install_workflow() {

    validate_install_arguments

    initialize_installation_log

    ##--- Collect installation configuration ---##

    collect_domains "add"

    collect_server_configuration

    collect_domain_configurations

    ##--- SSL configuration ---##
    collect_ssl_settings

    ## Cloud flare integration
    configure_cloudflare

    ## Prepare NGINX configuration ##
    ensure_default_nginx_configuration


    ##--- Generate environment configuration ---##

    generate_env

    install_custom_server_configuration

    ##--- Create domains and NGINX configurations ---##

    add_installation_domains


    ##--- Docker validation ---##

    check_docker

    wait_for_docker


    ##--- Build Docker environment ---##

    build_images


    ##--- Validate generated NGINX configuration ---##

    validate_nginx_configuration


    ##--- Start containers ---##

    start_containers


    ##--- Validate running NGINX ---##

    validate_nginx


    ##--- Configure SSL ---##
    setup_ssl_for_domains


    ##--- Final NGINX validation ---##
    validate_nginx_configuration true
    validate_nginx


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
            ensure_default_nginx_configuration
            add_installation_domains
            validate_nginx_configuration
            reload_nginx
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