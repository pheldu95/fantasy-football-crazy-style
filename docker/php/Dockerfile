# syntax=docker/dockerfile:1

FROM php:8.3-fpm-alpine AS php_base

# Runtime libraries + build deps for PHP extensions
RUN apk add --no-cache \
        acl \
        fcgi \
        git \
        icu-libs \
        libpq \
        libzip \
        unzip \
    && apk add --no-cache --virtual .build-deps \
        $PHPIZE_DEPS \
        icu-dev \
        libpq-dev \
        libzip-dev \
        linux-headers \
    && docker-php-ext-install -j"$(nproc)" \
        intl \
        opcache \
        pdo_pgsql \
        zip \
    && pecl install apcu \
    && docker-php-ext-enable apcu \
    && apk del .build-deps

COPY --from=composer:2 /usr/bin/composer /usr/bin/composer
ENV COMPOSER_ALLOW_SUPERUSER=1

COPY docker/php/conf.d/app.ini $PHP_INI_DIR/conf.d/zz-app.ini

WORKDIR /var/www/app

# ---------------------------------------------------------------------------
# Development image: source is bind-mounted, runs as host UID/GID so files
# created by bin/console / composer are owned by you, not root.
# ---------------------------------------------------------------------------
FROM php_base AS php_dev

ARG UID=1000
ARG GID=1000

RUN apk add --no-cache --virtual .build-deps $PHPIZE_DEPS linux-headers \
    && pecl install xdebug \
    && docker-php-ext-enable xdebug \
    && apk del .build-deps \
    && mv "$PHP_INI_DIR/php.ini-development" "$PHP_INI_DIR/php.ini" \
    && apk add --no-cache shadow \
    && usermod -u "${UID}" www-data \
    && groupmod -g "${GID}" www-data \
    && apk del shadow

COPY docker/php/conf.d/app.dev.ini $PHP_INI_DIR/conf.d/zz-app.dev.ini

USER www-data
