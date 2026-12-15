# CLAUDE.md

Fantasy football with roguelike items. Players draft NFL players, set a lineup each week, and score from real NFL stats. Each week they also earn **items**: modifiers applied on top of those scores (multipliers, curses, sabotage on opponents, team-wide effects, and so on).

## Stack

| Layer      | Tech                                           |
|------------|------------------------------------------------|
| Language   | PHP 8.3 (FPM)                                  |
| Framework  | Symfony 7.4 (LTS)                              |
| ORM        | Doctrine ORM 3 + Doctrine Migrations           |
| Database   | PostgreSQL 16                                  |
| Web server | nginx → php-fpm (fastcgi on `php:9000`)        |
| Frontend   | Twig + Symfony UX (Turbo, Stimulus), AssetMapper (no Node build step) |
| Real-time  | Mercure hub (`dunglas/mercure`) + Turbo Streams |

## Running locally

Everything runs in Docker Compose. Run commands inside the `php` container, not on the host.

```bash
make up                          # build + start, then composer install
make sh                          # shell into php container
make console c="debug:router"    # bin/console
make composer c="require x/y"    # composer
make migrate                     # doctrine:migrations:migrate
make test                        # phpunit
```

- App: http://localhost:8080 (change with the `HTTP_PORT` env var)
- Mercure debugger: http://localhost:8080/.well-known/mercure/debug/
- Postgres: `localhost:5432`, user/pass/db `app`/`app`/`app`

### Services (`compose.yaml`)

- **php**: built from `docker/php/Dockerfile` (target `php_dev`). The repo is bind-mounted at `/var/www/app`. It runs as your host UID/GID, so generated files are owned by you. Xdebug is installed but off; enable it with `XDEBUG_MODE=debug`.
- **nginx**: serves `public/` and forwards `index.php` to php-fpm. It also **proxies `/.well-known/mercure` to the hub**, so the browser subscribes on the same origin (no CORS, and the auth cookie works).
- **database**: Postgres 16 with a healthcheck; data is kept in the `database_data` volume.
- **mercure**: the hub (`dunglas/mercure:v1.1`, Mercure protocol 1.0), plain HTTP inside the network. The app publishes to `http://mercure/.well-known/mercure`. Three settings in `compose.yaml` matter here:
  - `MERCURE_TRUSTED_ISSUERS` must match the bundle's `iss` claim (`MERCURE_JWT_ISSUER`).
  - `resource_identifier` is pinned to the public URL, because the bundle signs `aud` with that URL. Without the pin, the hub derives the audience from the request Host (`mercure`), and publishes get rejected.
  - `protocol_version_compatibility 8` is needed because ux-turbo's stream controller still subscribes with the pre-1.0 `?topic=` param. Remove it once ux-turbo uses `match`.

Env: `.env` holds host-side defaults (`localhost`). `compose.yaml` overrides `DATABASE_URL` and `MERCURE_*` with container hostnames. Put personal overrides in `.env.local` (gitignored). Flex's Docker recipe integration is turned off (`extra.symfony.docker: false`) so packages don't rewrite `compose.yaml`.

## Domain model (planned; no entities exist yet)

Core loop, each NFL week:

1. **Draft**: league members draft NFL players onto fantasy teams.
2. **Lineup**: each manager sets a starting lineup before the week locks.
3. **Base scoring**: real NFL stats are ingested, and each player's base fantasy points are computed from the league's scoring rules.
4. **Item resolution**: active items modify the base scores to give final scores.
5. **Rewards**: managers earn new items for the next week.
6. **Live updates**: score changes go out over Mercure as Turbo Streams.

### Architectural rules

- **Keep base scoring and item effects separate.** Base points come only from NFL stats and scoring rules, and are stored as they are. Items are a separate layer that produces final scores. Never overwrite base points with modified values. Always be able to answer "what did this player score before items?"
- **Items are data plus strategy, not one class per item.** Each item definition has a type/effect key and parameters (e.g. `multiplier: 1.5`, `target: opponent`, `scope: team`). Each effect key maps to an effect handler service (a tagged-services pattern). New items should mostly need a new definition row, or one new handler.
- **Resolve items in a deterministic order.** Several items can stack on one player or team. Resolution order (e.g. flat additions → multipliers → curses/sabotage → team-wide) must be explicit and covered by tests. The same inputs must always give the same final score.
- **Keep an audit trail.** Every modification records which item changed which score, and by how much. Users will want to see why their score is what it is.
- **Scoring is idempotent.** Stat corrections happen, so recomputing a week from stored stats and items must reproduce the same result.
- **Real-time is a side effect.** Scoring services emit domain events. A listener or subscriber publishes Mercure updates. Scoring logic must not depend on Mercure.

### Suggested layout under `src/`

```
Entity/        Doctrine entities (attribute mapping)
Repository/
Scoring/       base fantasy-point calculation from NFL stats
Item/          item definitions, effect handlers, resolver pipeline
Nfl/           stat ingestion from external data provider(s)
Controller/
Twig/Components/  Twig/Live components as needed
EventSubscriber/  domain events → Mercure publishes
```

## Conventions

- Doctrine mapping uses PHP attributes. Every schema change goes through a migration (`make console c="make:migration"`). Never use `doctrine:schema:update` against a real DB.
- Write the scoring and item resolution logic as plain services that can be unit-tested without the DB or HTTP. Most of the tests should be there.
- Front-end JS goes through AssetMapper and importmap (`importmap.php`). There is no Node or webpack.
- `lcobucci/jwt` (via the Mercure bundle) has a medium advisory affecting ECDSA verification only. We sign with HS256, so it doesn't apply. Bump it when a fix is released.
