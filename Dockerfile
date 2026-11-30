# Use PHP 8.1 FPM — avoids Apache MPM conflicts entirely
FROM php:8.1-fpm

# 1. Install system dependencies, nginx, supervisord, and PHP extensions
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        nginx \
        supervisor \
        libzip-dev \
        libpq-dev \
        unzip \
        git \
        ca-certificates \
        postgresql-client && \
    docker-php-ext-install zip pdo pdo_pgsql opcache && \
    docker-php-ext-enable opcache && \
    rm -rf /var/lib/apt/lists/*

# 2. Install Composer globally
RUN curl -sS https://getcomposer.org/installer | php -- --install-dir=/usr/local/bin --filename=composer

# 3. Configure PHP-FPM pool — override the default www.conf to raise pm.max_children
#    and tune worker counts so the pool doesn't exhaust under concurrent load
COPY fpm-pool.conf /usr/local/etc/php-fpm.d/www.conf

# 4. Copy custom php.ini configuration
COPY php.ini /usr/local/etc/php/conf.d/custom.ini

# 4.1 Copy nginx and supervisord configuration
COPY nginx.conf /etc/nginx/sites-available/default
# Remove the default enabled site and symlink our config into sites-enabled
RUN rm -f /etc/nginx/sites-enabled/default && \
    ln -s /etc/nginx/sites-available/default /etc/nginx/sites-enabled/default && \
    nginx -t
COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf

# 5. Set working directory
WORKDIR /var/www/html

# 6. Copy application files
COPY . /var/www/html

# 7. Install PHP dependencies
RUN if [ -f composer.json ]; then composer install --no-dev --optimize-autoloader; fi

# 8. Set permissions
RUN mkdir -p /var/www/html/uploads /var/www/html/public/uploads && \
    chown -R www-data:www-data /var/www/html && \
    find /var/www/html -type d -exec chmod 755 {} \; && \
    find /var/www/html -type f -exec chmod 644 {} \; && \
    chmod -R 775 /var/www/html/uploads /var/www/html/public/uploads

# 9. Expose ports 80 and 8080
EXPOSE 80 8080

# 10. Start nginx and PHP-FPM via supervisord (supports PORT env override)
CMD if [ -n "$PORT" ] && [ "$PORT" != "80" ] && [ "$PORT" != "8080" ]; then \
        sed -i "s/listen 8080;/listen ${PORT};/g" /etc/nginx/sites-available/default && \
        sed -i "s/listen \[::\]:8080;/listen [::]:${PORT};/g" /etc/nginx/sites-available/default; \
    fi && \
    /usr/bin/supervisord -c /etc/supervisor/conf.d/supervisord.conf
