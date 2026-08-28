#!/bin/bash


## Global Paths ##
DOMAINS_DIR="./domains"
NGINX_DIR="./nginx"
NGINX_CONF_DIR="${NGINX_DIR}/conf.d"
NGINX_TEMPLATE="${NGINX_DIR}/domain_template.conf"

CUSTOM_DIR="./custom"
CUSTOM_DOMAIN_DIR="${CUSTOM_DIR}/domains"

DEFAULT_NGINX_CONF="${NGINX_DIR}/nginx.conf"
CUSTOM_NGINX_CONF="${CUSTOM_DIR}/nginx.conf"

declare -A DOMAIN_CONFIGS
SERVER_CONFIG=""



##--- Create Domain ---##
create_domain() {

    local domain="$1"
    info "Creating domain '$domain'..."
    local domain_directory="${DOMAINS_DIR}/${domain}"

    ##--- Check if domain already exists ---##
    if [[ -d "$domain_directory" ]]; then
        error_exit "Domain directory already exists: $domain_directory"
    fi


    ##--- Validate required dependencies ---##
    validate_dependencies

    ##--- Create domain directory ---##
    mkdir -p "$domain_directory" || \
        error_exit "Failed to create domain directory: $domain_directory"

    success "Domain directory created: $domain_directory"


    ##--- Create PHP entry point ---##
    cat > "${domain_directory}/index.php" <<'EOF'
<?php
$domain_name = htmlspecialchars($_SERVER['HTTP_HOST'] ?? 'Your Application');

$remote_addr = htmlspecialchars($_SERVER['REMOTE_ADDR'] ?? 'Not available');
$cf_connecting_ip = htmlspecialchars($_SERVER['HTTP_CF_CONNECTING_IP'] ?? 'Not present');
$x_forwarded_for = htmlspecialchars($_SERVER['HTTP_X_FORWARDED_FOR'] ?? 'Not present');
$server_public_ip = htmlspecialchars(getenv('SERVER_PUBLIC_IP') ?: 'Not configured');
$request_method = htmlspecialchars($_SERVER['REQUEST_METHOD'] ?? 'Not available');
?>
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Welcome to <?php echo $domain_name; ?></title>
    <script src="https://cdn.tailwindcss.com"></script>
</head>
<body class="bg-slate-900 text-slate-100 min-h-screen flex flex-col justify-between font-sans">

    <header class="border-b border-slate-800 bg-slate-900/50 backdrop-blur">
        <div class="max-w-6xl mx-auto px-6 py-4 flex justify-between items-center">
            <div class="flex items-center space-x-2">
                <div class="w-8 h-8 rounded-lg bg-indigo-500 flex items-center justify-center font-bold text-white shadow-lg shadow-indigo-500/30">
                    <?php echo strtoupper(substr($domain_name, 0, 1)); ?>
                </div>
                <span class="font-semibold text-lg tracking-tight"><?php echo $domain_name; ?></span>
            </div>

            <span class="inline-flex items-center gap-x-1.5 rounded-full bg-emerald-500/10 px-3 py-1 text-xs font-medium text-emerald-400 ring-1 ring-inset ring-emerald-500/20">
                <span class="h-1.5 w-1.5 rounded-full bg-emerald-400"></span>
                Online
            </span>
        </div>
    </header>

    <main class="max-w-4xl mx-auto px-6 py-20 text-center">

        <div class="inline-flex items-center gap-2 px-3 py-1 rounded-full bg-indigo-500/10 border border-indigo-500/20 text-indigo-400 text-sm font-medium mb-8">
            <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24">
                <path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M5 13l4 4L19 7"></path>
            </svg>
            Environment Configured Successfully
        </div>

        <h1 class="text-4xl sm:text-6xl font-extrabold tracking-tight text-white mb-6">
            Welcome to
            <span class="text-transparent bg-clip-text bg-gradient-to-r from-indigo-400 to-violet-400">
                <?php echo $domain_name; ?>
            </span>
        </h1>

        <p class="text-lg text-slate-400 max-w-2xl mx-auto mb-10 leading-relaxed">
            Your domain setup and web server environment are live.
            Replace this default index file with your application's source files to get started.
        </p>

        <div class="grid grid-cols-1 md:grid-cols-3 gap-6 text-left max-w-3xl mx-auto mb-12">

            <div class="p-5 rounded-xl bg-slate-800/50 border border-slate-800">
                <div class="text-indigo-400 mb-2 font-mono text-xs uppercase tracking-wider font-semibold">
                    Web Server
                </div>
                <div class="text-white font-medium text-sm">
                    <?php echo $_SERVER['SERVER_SOFTWARE'] ?? 'NGINX'; ?>
                </div>
            </div>

            <div class="p-5 rounded-xl bg-slate-800/50 border border-slate-800">
                <div class="text-indigo-400 mb-2 font-mono text-xs uppercase tracking-wider font-semibold">
                    PHP Engine
                </div>
                <div class="text-white font-medium text-sm">
                    PHP v<?php echo phpversion(); ?>
                </div>
            </div>

            <div class="p-5 rounded-xl bg-slate-800/50 border border-slate-800">
                <div class="text-indigo-400 mb-2 font-mono text-xs uppercase tracking-wider font-semibold">
                    Document Root
                </div>
                <div class="text-slate-300 font-mono text-xs truncate"
                     title="<?php echo $_SERVER['DOCUMENT_ROOT']; ?>">
                    <?php echo $_SERVER['DOCUMENT_ROOT']; ?>
                </div>
            </div>

        </div>

        <div class="grid grid-cols-1 md:grid-cols-2 gap-6 text-left max-w-3xl mx-auto">

            <div class="p-5 rounded-xl bg-slate-800/50 border border-slate-800">
                <div class="text-indigo-400 mb-2 font-mono text-xs uppercase tracking-wider font-semibold">
                    Remote Address
                </div>
                <div class="text-white font-medium text-sm font-mono break-all">
                    <?php echo $remote_addr; ?>
                </div>
            </div>

            <div class="p-5 rounded-xl bg-slate-800/50 border border-slate-800">
                <div class="text-indigo-400 mb-2 font-mono text-xs uppercase tracking-wider font-semibold">
                    CF-Connecting-IP
                </div>
                <div class="text-white font-medium text-sm font-mono break-all">
                    <?php echo $cf_connecting_ip; ?>
                </div>
            </div>

            <div class="p-5 rounded-xl bg-slate-800/50 border border-slate-800">
                <div class="text-indigo-400 mb-2 font-mono text-xs uppercase tracking-wider font-semibold">
                    X-Forwarded-For
                </div>
                <div class="text-white font-medium text-sm font-mono break-all">
                    <?php echo $x_forwarded_for; ?>
                </div>
            </div>

            <div class="p-5 rounded-xl bg-slate-800/50 border border-slate-800">
                <div class="text-indigo-400 mb-2 font-mono text-xs uppercase tracking-wider font-semibold">
                    Server Address
                </div>
                <div class="text-white font-medium text-sm font-mono break-all">
                    <?php echo $server_public_ip; ?>
                </div>
            </div>

        </div>

    </main>

    <footer class="border-t border-slate-800 py-6 text-center text-slate-500 text-sm">
        <p>
            &copy; <?php echo date('Y'); ?> Sanal Yazilim Ltd. All rights reserved.
        </p>
    </footer>

</body>
</html>
EOF

    if [[ ! -f "${domain_directory}/index.php" ]]; then
        rm -rf "$domain_directory"
        error_exit \
            "Failed to create index.php for '$domain'."
    fi

    success "PHP entry point created."


    ##--- Generate NGINX configuration ---##
    if ! generate_domain_configuration "$domain"; then
        rm -rf "$domain_directory"
        error_exit \
            "Failed to generate NGINX configuration for '$domain'."

    fi

    success "Domain '$domain' created successfully."
}


##--- Remove Domain ---##
remove_domains() {

    if ! collect_domains "remove"; then
        return 0
    fi

    confirm_domain_removal

    local domain
    for domain in "${DOMAINS[@]}"; do
        remove_domain "$domain"
    done

    if ! validate_nginx; then
        error_exit "NGINX configuration validation failed after domain removal."
    fi

    reload_nginx
    success "Selected domains removed successfully."
}

remove_domain() {

    local domain="$1"

    local domain_directory="${DOMAINS_DIR}/${domain}"
    local domain_config="${NGINX_CONF_DIR}/${domain}.conf"

    ##--- Check if domain exists ---##
    if [[ ! -d "$domain_directory" && ! -f "$domain_config" ]]; then
        error_exit "Domain '$domain' does not exist."
    fi

    ##--- Remove domain configuration ---##
    if [[ -f "$domain_config" ]]; then

        rm -f "$domain_config" || \
            error_exit "Failed to remove NGINX configuration: $domain_config"

        success "NGINX configuration removed."
    fi

    ##--- Remove domain files ---##
    if [[ -d "$domain_directory" ]]; then

        rm -rf "$domain_directory" || \
            error_exit "Failed to remove domain directory: $domain_directory"

        success "Domain directory removed."
    fi

    success "Domain '$domain' removed successfully."
}


##--- List Domains ---##
list_domains() {

    print_header "Configured Domains"

    if [[ ! -d "$DOMAINS_DIR" ]]; then
        warning "Domains directory does not exist: $DOMAINS_DIR"
        return 0
    fi

    local found=false

    for domain_directory in "$DOMAINS_DIR"/*; do

        if [[ -d "$domain_directory" ]]; then

            local domain

            domain="$(basename "$domain_directory")"

            echo " - $domain"

            found=true
        fi

    done

    if [[ "$found" == false ]]; then
        info "No domains are currently configured."
    fi

}

##--- Receive Domains from the users ---##
collect_domains() {

    local operation="$1"
    local domain_count
    local domain

    if [[ "$operation" != "add" && "$operation" != "remove" ]]; then
        error_exit "Invalid domain operation: '$operation'."
    fi

    echo
    read -rp "How many domains would you like to ${operation}? " domain_count

    ##--- Validate domain count ---##
    if ! [[ "$domain_count" =~ ^[0-9]+$ ]]; then
        error_exit "Domain count must be a positive integer."
    fi


    ##--- Allow 0 only for removal ---##
    if [[ "$domain_count" -eq 0 ]]; then

        if [[ "$operation" == "remove" ]]; then
            warning "Domain removal cancelled."
            return 1
        fi

        error_exit "Domain count must be greater than 0."
    fi


    DOMAINS=()


    ##--- Collect domains ---##
    for ((i=1; i<=domain_count; i++)); do
        while true; do
            read -rp "Enter domain $i/$domain_count: " domain
            ##--- Validate domain format ---##
            if ! validate_domain "$domain"; then
                warning "Please enter a valid domain."
                continue
            fi

            ##--- Removal-specific validation ---##
            if [[ "$operation" == "remove" ]]; then

                if ! domain_exists "$domain"; then
                    warning "Domain '$domain' does not exist."
                    continue
                fi
            fi

            ##--- Prevent duplicate domains ---##
            if domain_already_selected "$domain"; then
                warning "Domain '$domain' has already been selected."
                continue
            fi

            DOMAINS+=("$domain")
            break
        done
    done
    return 0
}

###--- Add Domains to the Installation ---##
add_installation_domains() {

    local domain

    for domain in "${DOMAINS[@]}"; do

        info "Adding domain: $domain"

        create_domain "$domain"

    done

}

###--- Check if domain exists ---##
domain_exists() {

    local domain="$1"

    local domain_directory="${DOMAINS_DIR}/${domain}"
    local domain_config="${NGINX_CONF_DIR}/${domain}.conf"

    [[ -d "$domain_directory" || -f "$domain_config" ]]
}

##--- Check if domain is already selected ---##
domain_already_selected() {

    local domain="$1"
    local existing

    for existing in "${DOMAINS[@]}"; do
        if [[ "$existing" == "$domain" ]]; then
            return 0
        fi
    done

    return 1
}

###--- Confirm Domain Removal ---##
confirm_domain_removal() {

    echo
    echo "The following domains will be removed:"

    for domain in "${DOMAINS[@]}"; do
        echo "  - $domain"
    done

    echo

    local confirmation

    read -rp "Are you sure you want to remove these domains? [y/N]: " confirmation

    case "$confirmation" in
        y|Y|yes|YES)
            return 0
            ;;

        *)
            warning "Domain removal cancelled."
            return 1
            ;;
    esac
}





########################################
# Domain Management Workflow
########################################

# domain_workflow() {

#     case "$ACTION" in

#         add-domain)

#             create_domain
#             ;;

#         remove-domain)

#             remove_domain
#             ;;

#         list-domains)

#             list_domains
#             ;;

#         *)

#             error_exit "Invalid domain action: '$ACTION'."

#             ;;

#     esac

# }