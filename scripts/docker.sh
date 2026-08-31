#!/bin/bash

########################################
# Verify Docker is installed
########################################
check_docker() {

    print_header "Checking Docker..."

    check_command docker

    success "Docker is installed."

}

########################################
# Wait for Docker daemon
########################################
wait_for_docker() {

    print_header "Waiting for Docker..."

    if docker info >/dev/null 2>&1; then
        success "Docker is ready."
    else
        error_exit "Docker has failed to start. Please start the docker service."
    fi
}

########################################
# Build Docker images
########################################
build_images() {

    print_header "Building Docker images..."

    if docker compose \
        --env-file "$(get_env_file)" \
        build; then

        success "Docker images built successfully."
    else
        error_exit "Failed to build Docker images."
    fi
}

## Start Docker containers ##
start_containers() {

    print_header "Starting Web Hosting Automation container..."

    if docker compose \
        --env-file "$(get_env_file)" \
        up -d; then

        success "Web Hosting Automation container created and started successfully."
    else
        error_exit "Failed to create and start Web Hosting Automation container."
    fi
}


## Restart Docker containers ##
restart_containers() {

    print_header "Restarting Web Hosting Automation container..."

    if docker restart >/dev/null 2>&1; then
        success "Container restarted successfully."
    else
        error_exit "Failed to restart container."
    fi
}


## Stop Docker containers ##
stop_containers() {

    print_header "Stopping Web Hosting Automation container..."

    if docker stop >/dev/null 2>&1; then
        success "Container stopped successfully."
    else
        error_exit "Failed to stop container."
    fi
}


## Remove containers and volumes ##
remove_containers_and_volumes() {

    print_header "Removing containers, volumes, and networks..."

    if docker compose --env-file "$(get_env_file)" down -v; then
        success "Containers and volumes removed."
    else
        error_exit "Failed to remove containers and volumes."
    fi
}

########################################
# Rebuild everything
########################################
rebuild_containers() {

    print_header "Rebuilding Docker environment..."

    print_header "Rebuilding Docker environment..."

    remove_containers_and_volumes

    build_images

    start_containers

    success "Docker environment rebuilt successfully."
}

########################################
# Show container status
########################################
show_container_status() {
    print_header "Container Status"

    if docker compose --env-file "$(get_env_file)" ps; then
        success "Container status displayed."
    else
        error_exit "Failed to display container status."
    fi
}
