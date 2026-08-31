# Docker NGINX Multi-Domain Hosting Automation

A Bash-based automation system for deploying and managing a multi-domain PHP web hosting environment using **Docker, NGINX, PHP-FPM, Let's Encrypt, and Cloudflare**.

The project is designed to provide a reusable hosting environment where multiple PHP websites can be hosted on a single server while keeping domain configuration, SSL certificates, NGINX configuration, and Docker infrastructure separated and manageable.

---

## Table of Contents

1. [Project Overview](#project-overview)
2. [Architecture](#architecture)
3. [Main Features](#main-features)
4. [Technology Stack](#technology-stack)
5. [Project Structure](#project-structure)
6. [Installation](#installation)
7. [Installation Workflow](#installation-workflow)
8. [Domain Management](#domain-management)
9. [Adding Domains](#adding-domains)
10. [Removing Domains](#removing-domains)
11. [SSL/TLS Architecture](#ssltls-architecture)
12. [Let's Encrypt HTTP-01 Challenge](#lets-encrypt-http-01-challenge)
13. [Default NGINX Configuration](#default-nginx-configuration)
14. [Custom NGINX Configuration](#custom-nginx-configuration)
15. [Custom NGINX Mounts](#custom-nginx-mounts)
16. [Persistent Installation State](#persistent-installation-state)
17. [NGINX Validation](#nginx-validation)
18. [Docker Compose](#docker-compose)
19. [Cloudflare Integration](#cloudflare-integration)
20. [SSL Renewal](#ssl-renewal)
21. [Restarting the Server](#restarting-the-server)
22. [Configuration Scenarios](#configuration-scenarios)
23. [Troubleshooting](#troubleshooting)
24. [Design Principles](#design-principles)
25. [Future Improvements](#future-improvements)

---

# Project Overview

This project automates the deployment of a PHP web hosting environment using Docker.

The environment consists primarily of:

```text
                    Internet
                       │
                       ▼
                 Cloudflare
                 (optional)
                       │
                       ▼
                    NGINX
                       │
              ┌────────┴────────┐
              │                 │
              ▼                 ▼
          Domain A           Domain B
              │                 │
              └────────┬────────┘
                       ▼
                    PHP-FPM
```

NGINX acts as the public-facing web server and reverse proxy.

Each domain receives its own:

* Website directory
* NGINX configuration
* Optional custom domain NGINX configuration
* Let's Encrypt certificate
* SSL configuration

The infrastructure itself remains shared.

This makes it possible to host many PHP websites without creating a separate Docker stack for every domain.

---

# Architecture

The project follows a shared-container architecture.

```text
                     Docker Host
                         │
              ┌──────────┴──────────┐
              │                     │
              ▼                     ▼
       webserver_nginx       webserver_php
              │                     │
              │                     │
              │                 PHP-FPM
              │
              ├── Domain A
              ├── Domain B
              ├── Domain C
              └── Default site
```

NGINX receives requests and determines which domain configuration should handle the request.

For example:

```text
https://sanal.mobi
        │
        ▼
NGINX
        │
        ▼
sanal.mobi.conf
        │
        ▼
/var/www/domains/sanal.mobi
        │
        ▼
PHP-FPM
```

Another domain:

```text
https://example.com
        │
        ▼
NGINX
        │
        ▼
example.com.conf
        │
        ▼
/var/www/domains/example.com
        │
        ▼
PHP-FPM
```

---

# Main Features

## Multi-domain hosting

Multiple domains can be hosted using the same NGINX and PHP-FPM containers.

## Automated domain configuration

Domain-specific NGINX configuration files are generated automatically.

## PHP-FPM

PHP applications are executed through a shared PHP-FPM container.

## Let's Encrypt

The system supports automated HTTPS certificates using Certbot and Let's Encrypt and renewal of these certificates.

## HTTP-01 challenge

HTTP traffic remains available for the Let's Encrypt ACME challenge.

## Default HTTP catch-all

Unknown HTTP domains are handled by a default NGINX server.

## Default HTTPS catch-all

Once at least one certificate exists, the system can use an existing certificate for the HTTPS catch-all server.

## Cloudflare real IP support

NGINX can trust Cloudflare's IP ranges and use the `CF-Connecting-IP` header.

## Custom NGINX configurations

Users can provide custom NGINX server or domain configurations.

## Custom Docker mounts

Custom configurations can declare additional Docker mounts.

Existing mounts are persistent and new configurations only need to provide additional mounts.

## Configuration validation

NGINX configurations are tested using a temporary NGINX container before production reloads.

## Persistent certificates

Let's Encrypt certificates are stored outside the container so they survive container recreation.

## Server-only installation

The installation can be started with zero new domains.

This is useful when an existing installation already contains domains and certificates.

---

# Technology Stack

| Component               | Technology     |
| ----------------------- | -------------- |
| Operating System        | Linux          |
| Containerization        | Docker         |
| Container orchestration | Docker Compose |
| Web server              | NGINX          |
| Application server      | PHP-FPM        |
| SSL                     | Let's Encrypt  |
| Certificate management  | Certbot        |
| DNS / Proxy             | Cloudflare     |
| Automation              | Bash           |
| Configuration           | YAML / NGINX   |

---

# Project Structure

A typical installation looks like:

```text
.
├── install.sh
│
├── docker-compose.yml
├── Dockerfile.nginx
│
├── nginx/
│   ├── nginx.conf
│   ├── nginx_mounts.conf
│   │
│   ├── conf.d/
│   │   ├── default.conf
│   │   ├── example.com.conf
│   │   └── another.com.conf
│   │
│   ├── cloudflare/
│   │   └── cloudflare_real_ip.conf
│   │
│   └── custom/
│
├── domains/
│   ├── default/
│   │   └── index.php
│   │
│   ├── example.com/
│   │   └── index.php
│   │
│   └── another.com/
│       └── index.php
│
├── certbot-webroot/
│   └── .well-known/
│       └── acme-challenge/
│
├── letsencrypt/
│   ├── live/
│   ├── archive/
│   └── renewal/
│
├
│
└── scripts/
    ├── configuration.sh
    ├── validation.sh
    ├── docker.sh
    ├── domain.sh
    ├── cloudflare.sh
    ├── ssl.sh
    └── utils.sh
```

---

# Installation

The main installation command is:

```bash
bash install.sh --action install --php-version 8.3
```

The installation process is interactive.

The user is asked for:

1. Number of domains
2. Domain names
3. Server configuration
4. Domain configuration
5. SSL configuration
6. Cloudflare configuration

---

# Installation Workflow

The installation workflow is intentionally divided into phases.

```text
Validate arguments
        │
        ▼
Initialize logging
        │
        ▼
Collect domains
        │
        ▼
Collect server configuration
        │
        ▼
Detect existing SSL
        │
        ▼
Collect domain configurations
        │
        ▼
Collect SSL settings
        │
        ▼
Collect custom mounts
        │
        ▼
Configure Cloudflare
        │
        ▼
Prepare default NGINX
        │
        ▼
Generate environment
        │
        ▼
Install custom server config
        │
        ▼
Create domain configurations
        │
        ▼
Build Docker
        │
        ▼
Validate NGINX
        │
        ▼
Start containers
        │
        ▼
Configure SSL
        │
        ▼
Add HTTPS catch-all
        │
        ▼
Validate HTTPS
        │
        ▼
Reload NGINX
```

---

# Zero-Domain Installation

The installation supports:

```text
How many domains would you like to add? 0
```

This does not mean the installation is cancelled.

Instead, it creates a server-only installation.

This is useful when:

* Docker containers were previously stopped
* Existing domain directories remain
* Existing certificates remain
* The user wants to restore the server
* Domains will be added later

The server starts with the default NGINX configuration.

Later, domains can be added using the domain management command.

---

# Domain Management

Domains are stored independently.

Example:

```text
domains/
├── example.com/
├── api.example.com/
└── another.com/
```

Each domain also has its own NGINX configuration:

```text
nginx/conf.d/
├── example.com.conf
├── api.example.com.conf
└── another.com.conf
```

This separation allows individual domains to be modified without affecting other domains.

---

# Adding Domains

The system supports adding domains after installation.

Conceptually:

```bash
bash install.sh --action add-domain
```

The workflow is:

```text
Collect domain
      │
      ▼
Collect server configuration
      │
      ▼
Collect domain configuration
      │
      ▼
Collect SSL configuration
      │
      ▼
Load existing mounts
      │
      ▼
Collect additional mounts
      │
      ▼
Generate domain configuration
      │
      ▼
Validate NGINX
      │
      ▼
Start/reload NGINX
      │
      ▼
Request certificate
      │
      ▼
Add HTTPS configuration
      │
      ▼
Validate HTTPS
      │
      ▼
Reload NGINX
```

---

# Removing Domains

The project supports removing previously configured domains through the `remove-domain` operation.

The removal workflow first validates that each requested domain exists. A domain is considered to exist if either its website directory or its NGINX configuration file is present.

For each selected domain, the removal process:

* Removes the domain's NGINX configuration from `nginx/conf.d/`.
* Removes the domain's website directory from `domains/`.
* Leaves the domain's Let's Encrypt certificates untouched.

Keeping the certificates allows a domain to be added again later without unnecessarily discarding its existing certificate data.

### Example

Run:

```text
bash install.sh --action remove-domain
```

The script will ask how many domains should be removed and then request each domain name.

A removal operation with:

```text
0
```

is treated as a cancellation rather than an error.

### Example

```text
How many domains would you like to remove? 1
Enter domain 1/1: example.com
```

The corresponding:

```text
domains/example.com/
nginx/conf.d/example.com.conf
```

will be removed.

Any existing Let's Encrypt data for the domain remains under:

```text
letsencrypt/
```

This allows the domain to be configured again in the future while preserving its existing certificate data.

---

# SSL/TLS Architecture

SSL is intentionally separated from the initial HTTP configuration.

This is important because Let's Encrypt's HTTP-01 challenge requires HTTP access.

The architecture therefore follows:

```text
HTTP configuration
        │
        ▼
Start NGINX
        │
        ▼
ACME HTTP challenge
        │
        ▼
Let's Encrypt certificate
        │
        ▼
HTTPS configuration
        │
        ▼
NGINX validation
        │
        ▼
NGINX reload
```

The initial NGINX configuration does not require HTTPS certificates for new domains.

---

# Let's Encrypt HTTP-01 Challenge

The domain template contains:

```nginx
location /.well-known/acme-challenge/ {
    root /var/www/certbot;
    try_files $uri =404;
}
```

The directory is shared between the host and NGINX:

```text
certbot-webroot/
```

and the container:

```text
/var/www/certbot
```

This allows Certbot to create:

```text
.well-known/acme-challenge/<token>
```

which NGINX serves over HTTP.

The HTTP challenge therefore does not require HTTPS to already exist.

---

# Default NGINX Configuration

The system maintains:

```text
nginx/conf.d/default.conf
```

The default HTTP server acts as a catch-all:

```nginx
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
}
```

The default site can therefore provide a friendly status page instead of simply returning a raw `403`.

---

# Default HTTPS Catch-All

Once a valid Let's Encrypt certificate exists, the system can add:

```nginx
server {
    listen 443 ssl default_server;
    listen [::]:443 ssl default_server;

    server_name _;

    ssl_certificate /etc/letsencrypt/live/<certificate-domain>/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/<certificate-domain>/privkey.pem;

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
}
```

The certificate domain is dynamically selected from an existing usable Let's Encrypt certificate.

The system must never assume that a particular domain exists.

---

# Custom NGINX Configuration

There are two levels of custom configuration.

## Custom server configuration

This affects the main NGINX server configuration.

Example:

```text
custom/nginx.conf
```

The system validates that required includes are present before activating it.

## Custom domain configuration

A domain can also receive its own custom configuration.

For example:

```text
custom/example.conf
```

instead of using the built-in domain template.

---

# Custom NGINX Mounts

A custom NGINX configuration may require files or directories that are not part of the standard Docker environment.

Examples:

```text
custom/security.conf
custom/snippets/
custom/certificates/
custom/maps/
```

These can be mounted into the NGINX container.

The project maintains a persistent mount file:

```text
config/nginx_mounts.conf
```

Format:

```text
SOURCE|DESTINATION|MODE
```

Example:

```text
./custom/security.conf|/etc/nginx/security.conf|ro
./custom/snippets|/etc/nginx/snippets|ro
```

---

# Mount State Management

`nginx_mounts.conf` is treated as a **single source of truth**.

The system follows:

```text
New custom configuration?
        │
        ├── Yes
        │    │
        │    ▼
        │ Load existing mounts
        │    │
        │    ▼
        │ Ask only for additional mounts
        │    │
        │    ▼
        │ Merge mounts
        │    │
        │    ▼
        │ Save nginx_mounts.conf
        │
        └── No
             │
             ▼
       Load existing mounts
```

The user does **not** need to re-enter existing mounts.

For example, if the current file contains:

```text
./custom/security.conf|/etc/nginx/security.conf|ro
./custom/snippets|/etc/nginx/snippets|ro
```

and a new configuration requires:

```text
./custom/rate-limit.conf|/etc/nginx/rate-limit.conf|ro
```

the user only provides the new mount.

The final state becomes:

```text
./custom/security.conf|/etc/nginx/security.conf|ro
./custom/snippets|/etc/nginx/snippets|ro
./custom/rate-limit.conf|/etc/nginx/rate-limit.conf|ro
```

---

# Single Source of Truth

The mount architecture is designed around:

```text
                  nginx_mounts.conf
                         │
               ┌─────────┴─────────┐
               │                   │
               ▼                   ▼
        Docker Compose       NGINX validation
               │                   │
               ▼                   ▼
       Production NGINX      Temporary NGINX
```

This prevents a common configuration problem where:

* Docker Compose has one set of mounts
* Validation has another set of mounts

The same mount definitions should be used by both.

---

# NGINX Validation

The system validates NGINX using a temporary container.

Conceptually:

```bash
docker run --rm \
    ...mounts... \
    nginx:latest \
    nginx -t
```

This prevents an invalid configuration from being loaded into the production container.

---

# SSL-Aware Validation

NGINX validation has two modes:

```bash
validate_nginx_configuration false
```

and:

```bash
validate_nginx_configuration true
```

## HTTP validation

Used before certificates exist.

The Let's Encrypt directory does not need to be mounted.

This allows configurations containing only HTTP and ACME challenge locations to be validated.

## HTTPS validation

Used when existing SSL configuration must be validated.

The Let's Encrypt directory is mounted:

```text
./letsencrypt
        │
        ▼
/etc/letsencrypt
```

This allows NGINX to access:

```text
/etc/letsencrypt/live/<domain>/fullchain.pem
/etc/letsencrypt/live/<domain>/privkey.pem
```

---

# Existing Installation State

A key feature of the project is that destroying containers should not destroy the actual hosting state.

For example:

```bash
docker compose down
```

should not delete:

```text
domains/
letsencrypt/
nginx/conf.d/
config/nginx_mounts.conf
```

These directories are host-side persistent state.

Therefore:

```text
Docker container
      │
      │ can be destroyed
      ▼
Persistent host files
      │
      ├── domains
      ├── certificates
      ├── NGINX configs
      └── custom mounts
```

The installation process can then reconstruct the running environment.

---

# Restarting the Server

If containers were stopped:

```bash
docker compose down
```

the domain files and certificates remain available.

A subsequent installation/start operation should detect:

```text
Existing domains
       +
Existing NGINX configs
       +
Existing certificates
       +
Existing custom mounts
```

and restore the environment.

This is why the installation process checks for existing SSL configuration instead of assuming that every installation starts from an empty system.

---

# Important Docker Behavior

Running:

```bash
docker compose down
```

removes containers and networks created by Compose.

It does not normally delete host bind-mounted files such as:

```text
./domains
./letsencrypt
./nginx
./certbot-webroot
```

However:

```bash
docker compose down -v
```

removes Docker-managed named volumes.

It still does not inherently delete ordinary host bind-mounted directories.

The project intentionally uses host-side directories for important persistent state.

---

# Cloudflare Integration

Cloudflare integration is optional.

When enabled, NGINX receives Cloudflare's real visitor IP through:

```http
CF-Connecting-IP
```

NGINX trusts Cloudflare's published IP ranges through:

```text
nginx/cloudflare/cloudflare_real_ip.conf
```

The configuration uses:

```nginx
real_ip_header CF-Connecting-IP;
real_ip_recursive on;
```

This allows applications to see the original client IP instead of the Cloudflare proxy IP.

Cloudflare is not required for the core NGINX/PHP functionality.

---

# SSL Certificate Selection

The system should never hard-code a certificate domain such as:

```text
chidi.sanal.mobi
```

Instead, it uses:

```bash
find_available_certificate
```

to locate an existing usable certificate.

The resulting domain is then used dynamically:

```bash
certificate_domain="$(find_available_certificate)"
```

and:

```nginx
ssl_certificate /etc/letsencrypt/live/<certificate-domain>/fullchain.pem;
ssl_certificate_key /etc/letsencrypt/live/<certificate-domain>/privkey.pem;
```

This allows the same installation to work with different domains.

---

# SSL Renewal

Let's Encrypt certificates expire and therefore require renewal.

The project configures automated renewal through a scheduled task.

Conceptually:

```text
Cron
 │
 ▼
certbot renew
 │
 ▼
Certificate renewed?
 │
 ├── No → nothing changes
 │
 └── Yes
      │
      ▼
   Reload NGINX
```

The renewal process should not require manual certificate replacement.

---

# Domain Configuration Template

A normal HTTP domain configuration contains:

```nginx
server {
    listen 80;
    listen [::]:80;

    server_name example.com www.example.com;

    root /var/www/domains/example.com;
    index index.php index.html;

    location /.well-known/acme-challenge/ {
        root /var/www/certbot;
        try_files $uri =404;
    }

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
```

The domain name is substituted automatically.

---

# PHP-FPM Architecture

NGINX does not execute PHP directly.

Requests are passed to:

```text
php:9000
```

through FastCGI.

Example:

```nginx
location ~ \.php$ {
    try_files $uri =404;

    include fastcgi_params;
    fastcgi_pass php:9000;

    fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
}
```

The shared PHP container provides the PHP runtime.

---

# Important Shell-Script Consideration

When generating NGINX files using Bash heredocs, NGINX variables such as:

```nginx
$uri
$query_string
$document_root
```

must not accidentally be expanded by Bash.

For static NGINX configuration containing NGINX variables, use a quoted heredoc:

```bash
cat > "$default_config" <<'EOF'
...
try_files $uri $uri/ /index.php?$query_string;
...
EOF
```

If shell variables need to be substituted, use an unquoted heredoc and explicitly reference the Bash variable:

```bash
cat >> "$default_config" <<EOF
ssl_certificate /etc/letsencrypt/live/${certificate_domain}/fullchain.pem;
EOF
```

Do not use an unquoted heredoc for NGINX configuration containing `$uri`, `$query_string`, or `$document_root` unless those variables are intentionally escaped.

---

# Common Problem: Wrong Default HTTPS Server

NGINX selects a default server based on the server block that is marked:

```nginx
default_server
```

For HTTPS:

```nginx
listen 443 ssl default_server;
```

Therefore, if an unknown domain reaches the server over HTTPS, it should be handled by the HTTPS catch-all instead of an arbitrary domain configuration.

This is important when testing:

```bash
curl -k -I \
    --resolve unknown.example.com:443:127.0.0.1 \
    https://unknown.example.com/
```

The expected response from the default catch-all is the default site's response rather than the content of another domain.

---

# Testing Domain Routing

A domain can be tested locally without changing DNS using:

```bash
curl -k -I \
    --resolve example.com:443:127.0.0.1 \
    https://example.com/
```

For HTTP:

```bash
curl -I \
    --resolve example.com:80:127.0.0.1 \
    http://example.com/
```

This allows NGINX routing to be tested before public DNS is configured.

---

# Inspecting the Active NGINX Configuration

To inspect all active NGINX configuration:

```bash
docker exec webserver_nginx nginx -T
```

To inspect HTTPS server blocks:

```bash
docker exec webserver_nginx nginx -T 2>&1 | grep -A12 -B2 "listen 443"
```

To test the active configuration:

```bash
docker exec webserver_nginx nginx -t
```

To reload NGINX:

```bash
docker exec webserver_nginx nginx -s reload
```

---

# Troubleshooting

## NGINX cannot load certificate

Example:

```text
cannot load certificate
"/etc/letsencrypt/live/example.com/fullchain.pem"
```

Check that the certificate exists on the host:

```bash
ls -la ./letsencrypt/live/example.com/
```

Then check it inside the container:

```bash
docker exec webserver_nginx \
    ls -la /etc/letsencrypt/live/example.com/
```

If the host file exists but the container file does not, the Let's Encrypt directory is probably not mounted correctly.

---

## NGINX validation fails because of certificates

If the configuration contains:

```nginx
listen 443 ssl;
```

and references certificates, HTTPS validation must mount:

```text
./letsencrypt:/etc/letsencrypt:ro
```

This is why:

```bash
validate_nginx_configuration true
```

exists separately from:

```bash
validate_nginx_configuration false
```

---

## `try_files` has an invalid number of arguments

If the generated configuration contains:

```nginx
try_files  =404;
```

or:

```nginx
try_files  /index.php?;
```

the Bash heredoc expanded NGINX variables before writing the file.

Use:

```bash
cat > "$file" <<'EOF'
```

for configurations containing NGINX variables.

---

## Unknown domains display another domain's website

Inspect:

```bash
docker exec webserver_nginx nginx -T
```

and check which server is marked:

```nginx
default_server
```

For HTTPS, ensure that a valid catch-all exists:

```nginx
listen 443 ssl default_server;
```

For HTTP:

```nginx
listen 80 default_server;
```

Then reload NGINX:

```bash
docker exec webserver_nginx nginx -t
docker exec webserver_nginx nginx -s reload
```

---

## Configuration works only after manually reloading NGINX

Changing configuration files does not automatically change the running NGINX worker configuration.

After generating a configuration:

```bash
docker exec webserver_nginx nginx -t
docker exec webserver_nginx nginx -s reload
```

The automation workflow should perform this automatically after successful validation.

---

# Design Principles

The project follows several important principles.

## 1. Persistent state belongs on the host

Certificates, domain files, and configuration should survive container recreation.

## 2. Containers are disposable

The system should be able to recreate containers from persistent configuration.

## 3. HTTP and HTTPS are separate phases

HTTP must work before Let's Encrypt can complete the HTTP-01 challenge.

## 4. Validation happens before reload

Never blindly reload an untested NGINX configuration.

## 5. Existing state must be respected

Re-running installation should not assume an empty server.

## 6. No hard-coded domain names

Certificates and domain configurations must be discovered or generated dynamically.

## 7. Single source of truth

Custom Docker mounts should be stored in:

```text
config/nginx_mounts.conf
```

and consumed by both production and validation environments.

## 8. Additional configuration should be incremental

When adding another custom configuration, users should only provide the additional mounts required by that configuration.

Existing mounts remain active.

## 9. SSL should not be required for ACME validation

New domains must initially be able to operate over HTTP.

## 10. Production and validation environments should match

The temporary NGINX validation container should receive the same configuration dependencies as the production NGINX container.

---

# Complete Configuration Lifecycle

The complete lifecycle can be summarized as:

```text
                   User
                    │
                    ▼
             Installation CLI
                    │
                    ▼
          Configuration collection
                    │
          ┌─────────┼─────────┐
          │         │         │
          ▼         ▼         ▼
       Domains    SSL      Custom mounts
          │         │         │
          └─────────┼─────────┘
                    ▼
              Configuration
                    │
          ┌─────────┴─────────┐
          ▼                   ▼
    Docker Compose       NGINX validation
          │                   │
          ▼                   ▼
     Containers             nginx -t
          │
          ▼
        NGINX
          │
          ▼
       HTTP site
          │
          ▼
     Let's Encrypt
          │
          ▼
       Certificate
          │
          ▼
       HTTPS config
          │
          ▼
      Final validation
          │
          ▼
       NGINX reload
```

---

# Future Improvements

Possible future enhancements include:

## Per-domain PHP versions

Currently the architecture can use one global PHP version.

A future version could support:

```text
example.com       → PHP 8.3
legacy.example    → PHP 7.4
new.example       → PHP 8.4
```

with separate PHP-FPM containers.

## Database management

The architecture could be extended with:

* MySQL
* MariaDB
* PostgreSQL

and domain-specific database configuration.

## Backup automation

Persistent directories could be backed up automatically:

```text
domains/
letsencrypt/
nginx/
config/
```

## Health checks

The system could periodically verify:

* NGINX
* PHP-FPM
* SSL certificates
* Domain availability
* Certificate expiration

## Automatic certificate expiration warnings

The system could warn when certificates are approaching expiration.

## Domain status command

A future command could provide:

```text
Domain                 SSL       Status
------------------------------------------------
example.com             YES       Active
api.example.com         YES       Active
old.example.com         NO        HTTP only
```

---

# Summary

This project provides a reusable Docker-based PHP hosting environment designed around **persistent configuration and disposable containers**.

The most important architectural concept is:

```text
Persistent host configuration
            │
            ▼
      Docker Compose
            │
            ▼
        NGINX/PHP
```

Domains, certificates, NGINX configurations, and custom mount definitions remain on the host.

Containers can therefore be stopped, recreated, or rebuilt without losing the hosting configuration.

The system also separates HTTP and HTTPS setup so that new Let's Encrypt certificates can be obtained through the HTTP-01 challenge before HTTPS is enabled.

Finally, custom NGINX dependencies are maintained through a persistent `nginx_mounts.conf` file, allowing new configurations to add only the mounts they need while preserving existing infrastructure.
