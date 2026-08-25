#!/bin/bash

source scripts/utils.sh
source scripts/validation.sh
source scripts/docker.sh
source scripts/domain.sh

## Global Variables ##
readonly OPERATION_ID="$(date '+%Y%m%d-%H%M%S')"
LOG_FILE="./logs/webserver_hosting.log"
ENV_FILE=".env"
ROLE_CONFIG_FILE="./config/role.cnf"
NGINX_CONTAINER="webserver_nginx"

# Install workflow ##
install_workflow() {

    validate_install_arguments

    generate_env 

    initialize_installation_log

    check_docker

    wait_for_docker

    build_images

    start_containers

    collect_domains "add"

    add_installation_domains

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
            add_installation_domains
            ;;

        remove-domain)
            collect_domains "remove"
            remove_domains
            ;;

        list-domains)
            list_domains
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