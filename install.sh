#!/bin/bash

source scripts/utils.sh
source scripts/validation.sh
source scripts/docker.sh

## Global Variables ##
readonly OPERATION_ID="$(date '+%Y%m%d-%H%M%S')"
LOG_FILE="./logs/webserver_hosting.log"
ENV_FILE=".env"
ROLE_CONFIG_FILE="./config/role.cnf"

# Install workflow ##
install_workflow() {

    generate_env 

    initialize_installation_log

    check_docker

    wait_for_docker

    build_images

    start_containers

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
            remove_containers_and_volumes
            ;;

        rebuild)
            check_docker
            wait_for_docker
            rebuild_containers
            wait_for_mysql
            apply_role_state
            ;;

        promote)
            promote_workflow
            ;;

        login)
            login_mysql
            ;;

        create-replication)
            create_replication_workflow
            ;;

        rejoin)
            rejoin_workflow
            ;;

        *)
            error_exit "Unknown action '$ACTION'. Valid actions are : install, build, start, stop, restart, status, remove, rebuild, promote, login, create-replication, rejoin."
            ;;

    esac

}

main "$@"