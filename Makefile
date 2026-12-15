DC = docker compose
PHP = $(DC) exec php

.PHONY: up down build sh console composer migrate test logs

up: ## Build (if needed) and start the stack
	HOST_UID=$$(id -u) HOST_GID=$$(id -g) $(DC) up -d --build
	$(PHP) composer install

down: ## Stop the stack
	$(DC) down

build: ## Rebuild images
	HOST_UID=$$(id -u) HOST_GID=$$(id -g) $(DC) build

sh: ## Shell into the PHP container
	$(PHP) sh

console: ## Run bin/console, e.g. make console c="debug:router"
	$(PHP) bin/console $(c)

composer: ## Run composer, e.g. make composer c="require foo/bar"
	$(PHP) composer $(c)

migrate: ## Run Doctrine migrations
	$(PHP) bin/console doctrine:migrations:migrate --no-interaction

test: ## Run PHPUnit
	$(PHP) bin/phpunit

logs: ## Tail logs
	$(DC) logs -f
