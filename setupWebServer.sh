#!/bin/bash
set -e
set -x

APP_DIR="/var/www/laravel"
REPO_URL="https://github.com/hardevsanghera/new_laravel_tasks.git"
COMPOSER_BIN="/usr/local/bin/composer"

sudo dnf clean all
sudo dnf upgrade -y
sudo setenforce 0 || true
sudo sed -i 's/enforcing/disabled/g' /etc/selinux/config

sudo systemctl stop firewalld || true
sudo systemctl disable firewalld || true

#Setup epel
sudo dnf install -y epel-release
sudo dnf install -y dnf-plugins-core
sudo dnf config-manager --set-enabled crb

# Enable the PHP 7.4 Remi stream for Rocky 9
sudo dnf install -y \
  https://rpms.remirepo.net/enterprise/remi-release-9.rpm

sudo dnf module reset php -y
sudo dnf module enable php:remi-7.4 -y

# Switch an existing PHP installation from PHP 8 to PHP 7.4
if rpm -q php >/dev/null 2>&1; then
    sudo dnf module switch-to php:remi-7.4 -y
fi

# Install required packages
sudo dnf install -y \
  nginx \
  php \
  php-cli \
  php-fpm \
  php-mysqlnd \
  php-mbstring \
  php-xml \
  git \
  curl \
  unzip

sudo mkdir -p /var/www

# Remove incomplete previous deployment
if [ -e "$APP_DIR" ] && [ ! -d "$APP_DIR/.git" ]; then
    sudo rm -rf -- "$APP_DIR"
fi

# Clone or update the application
if [ -d "$APP_DIR/.git" ]; then
    sudo chown -R rocky:nginx "$APP_DIR"
    sudo -u rocky -H git -C "$APP_DIR" pull --ff-only
else
    sudo git clone "$REPO_URL" "$APP_DIR"
    sudo chown -R rocky:nginx "$APP_DIR"
fi

DB_CONFIG="$APP_DIR/config/database.php"
mysql_config=$(sed -n "/'mysql' => \[/,/^[[:space:]]*],/p" "$DB_CONFIG")
if [ -z "$mysql_config" ]; then
    echo "MySQL connection configuration not found in $DB_CONFIG" >&2
    exit 1
fi

if ! printf '%s\n' "$mysql_config" | grep -q "'port'[[:space:]]*=>"; then
    sudo sed -i "
    /'mysql' => \[/,/^[[:space:]]*],/ {
        /'host'[[:space:]]*=>/a\\
            'port' => env('DB_PORT', '3306'),
    }" "$DB_CONFIG"
fi

sudo mkdir -p "$APP_DIR/public"

# Install Composer
if [ ! -x "$COMPOSER_BIN" ]; then
    curl -fsSL https://getcomposer.org/installer | php
    sudo install -o root -g root -m 0755 composer.phar "$COMPOSER_BIN"
    rm -f composer.phar
fi

#Fix for no .env (as would be the case for a fresh clone from the "new' repo
if [ ! -f "$APP_DIR/.env" ]; then
    sudo -u rocky -H cp "$APP_DIR/.env.example" "$APP_DIR/.env"
fi

sudo sed -i \
  's|^DB_HOST=.*|DB_HOST=127.0.0.1|' \
  "$APP_DIR/.env"
echo 'DB_PORT=5555' | sudo tee -a "$APP_DIR/.env"

#sudo sed -i 's/DB_HOST=.*/DB_HOST=127.0.0.1/' /var/www/laravel/.env
#echo 'DB_PORT=5555' | sudo tee -a /var/www/laravel/.env

if ! grep -q '^DB_PASSWORD=' "$APP_DIR/.env"; then
    echo "DB_PASSWORD is missing from $APP_DIR/.env" >&2
    exit 1
fi

set +x
escaped_password=$(printf '%s' "$1" | sed 's/[\\&|]/\\&/g')
sudo sed -i \
  "s|^DB_PASSWORD=.*$|DB_PASSWORD=$escaped_password|" \
  "$APP_DIR/.env"
set -x



# Install legacy Laravel dependencies using PHP 7.4
sudo -u rocky -H "$COMPOSER_BIN" \
    --working-dir="$APP_DIR" install \
    --no-dev \
    --no-interaction \
    --prefer-dist \
    --optimize-autoloader

if [ $2 == "0" ]; then
    echo "Waiting for the database tunnel at 127.0.0.1:5555"
    tunnel_ready=false
    for attempt in {1..60}; do
        if timeout 2 bash -c 'exec 3<>/dev/tcp/127.0.0.1/5555' 2>/dev/null; then
            tunnel_ready=true
            break
        fi
        sleep 5
    done

    if [ "$tunnel_ready" != true ]; then
        echo "Database tunnel did not become available at 127.0.0.1:5555 within 5 minutes" >&2
        exit 1
    fi

    sudo -u rocky -H php "$APP_DIR/artisan" migrate --force
fi

# Configure PHP-FPM to run as nginx
sudo sed -i \
  -e 's/^user = .*/user = nginx/' \
  -e 's/^group = .*/group = nginx/' \
  /etc/php-fpm.d/www.conf

sudo rm -f /etc/nginx/conf.d/default.conf

sudo tee /etc/nginx/conf.d/laravel.conf >/dev/null <<'NGINX'
server {
    listen 80 default_server;
    listen [::]:80 default_server;

    root /var/www/laravel/public;
    index index.php index.html;

    location / {
        try_files $uri $uri/ /index.php?$query_string;
    }

    location ~ \.php$ {
        try_files $uri =404;

        include /etc/nginx/fastcgi_params;
        fastcgi_param SCRIPT_FILENAME $document_root$fastcgi_script_name;
        fastcgi_pass unix:/run/php-fpm/www.sock;
        fastcgi_index index.php;
    }
}
NGINX

# Preserve Rocky ownership for Git and Composer
sudo chown -R rocky:nginx "$APP_DIR"

sudo find "$APP_DIR" -type d -exec chmod 755 {} \;
sudo find "$APP_DIR" -type f -exec chmod 644 {} \;

sudo chmod -R 775 \
  "$APP_DIR/storage" \
  "$APP_DIR/bootstrap/cache" 2>/dev/null || true

sudo systemctl enable --now php-fpm
sudo nginx -t
sudo systemctl enable --now nginx
sudo systemctl restart nginx

set +x