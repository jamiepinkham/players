# Claude Context - BMPL Players App

## Project Overview

This is a fantasy baseball league management application for the **Billy Martin Players League (BMPL)**. It manages players, teams, contracts, trades, and free agency bidding.

### Core Functionality
- Team roster management with contract system
- Free agency bidding system with automated leading bid conversion
- Trade proposals between teams
- Season management with annual transitions
- Real MLB player stats integration
- Commissioner admin tools

## Critical Rules

- **Don't over-engineer** — only change what's requested (see Coding Conventions)
- **Don't commit secrets** — `.env` is gitignored; `.env.example` is safe
- **Don't run destructive rake tasks** without explicit instruction (`season:switch`, `free_agents:recalculate`, `cache:clear`)
- **Don't modify production** (`fenway`) — read-only access only (see Guardrails)
- **Always flag deployment repo impacts** in PRs (see Changes That Require Deployment Repo Updates)

## Tech Stack

### Backend
- **Ruby 3.3.7**, **Rails 8.1.2**
- **PostgreSQL 16** database
- **GraphQL** API (with GraphiQL in dev)
- **Devise + JWT** authentication
- **RailsAdmin** for administration
- **Redis** for caching stats

### Frontend
- **React 18** with **React Router 6**
- **esbuild** for bundling
- **styled-components** for CSS
- **Node 20.x**

### Infrastructure
- **Docker + Docker Compose** for development
- **GitHub Actions** CI/CD → **GHCR** (GitHub Container Registry)
- **Portainer** for production deployment

### Stats System
- **Development**: Mock stats (automatic, no external service needed)
- **Production/Staging**: Real MLB stats via [`bmpl-stats` microservice](https://github.com/jamiepinkham/players-stats)
  - Fetches from MLB Stats API
  - Three-tier caching: Redis → PostgreSQL → MLB API
  - First request triggers async fetch (~5-10s), subsequent requests instant

## Key Domain Models

### Core Models

```ruby
Player
  - MLB players with stats
  - has_one :contract (active contract)
  - has_many :contracts (historical)
  - Fields: name, bbrefid (Baseball Reference ID), positions, is_free_agent
  - Stats fetched on-demand via StatsClient

Team
  - Fantasy league teams
  - has_many :contracts
  - has_many :players (through contracts)
  - has_many :users (owners)
  - has_many :team_emails

Season
  - BMPL seasons (e.g., "BMPL 2026")
  - target_stat_year: MLB season used for eligibility (e.g., 2025 stats)
  - belongs_to :next_season (linked list for progression)
  - has_one :free_agency_period

Contract
  - Player-Team relationship
  - belongs_to :player, :team, :season (start/end)
  - Fields: salary, active, created_at (for trade eligibility)
  - Trade eligibility: must be >3 months old

Bid
  - Free agency bids from teams
  - belongs_to :player, :team, :free_agency_period
  - Fields: salary, years, is_leading, is_active
  - Auto-converts to Contract if leading >24 hours (nightly job)

Trade
  - Trade proposals between teams
  - has_many :contract_trades (join table)
  - Fields: proposing_team, receiving_team, status (pending/accepted/rejected)

FreeAgencyPeriod
  - Bidding windows
  - belongs_to :season
  - Fields: is_active (toggles bidding availability)
```

### Relationships

```
Season
  └── FreeAgencyPeriod
  └── Contracts (start_season, last_season)

Team
  └── Contracts
      └── Player
  └── Users (owners)
  └── Bids
  └── Trades (proposing/receiving)

Player
  └── Contract (active)
  └── Bids
  └── Stats (via StatsClient, cached in Redis)
```

## Project Structure

```
rails/
├── app/
│   ├── models/           # Player, Team, Season, Contract, Trade, Bid, etc.
│   ├── graphql/          # GraphQL schema, types, queries, mutations
│   │   ├── types/        # GraphQL type definitions
│   │   ├── queries/      # Fetch operations
│   │   └── mutations/    # Create/update operations
│   ├── controllers/      # API and admin controllers
│   ├── javascript/       # React frontend (components, pages)
│   ├── mailers/          # Email notifications (bids, trades)
│   └── services/         # StatsClient, etc.
├── config/
│   ├── initializers/     # App config (requires restart on change)
│   ├── routes.rb         # URL routing
│   └── crontab           # Scheduled tasks (convert_bids)
├── db/
│   ├── migrate/          # Database migrations
│   └── schema.rb         # Current DB structure
├── lib/tasks/            # Rake tasks (season management, stats, etc.)
├── Gemfile               # Ruby dependencies
├── package.json          # JS dependencies
└── Procfile              # Dev processes (Rails + asset watchers)

Root files:
├── docker-compose.yml                  # Local development
├── docker-compose.with-stats.yml       # Optional: real stats API locally
├── Dockerfile                          # Multi-stage build
├── web-entrypoint.sh                   # Container startup
├── README.md                           # Full setup docs
└── COMMISSIONER_RUNBOOK.md             # Season management guide

Note: Production deployment configs are in a separate repo:
https://github.com/jamiepinkham/players-deployment
```

## Development Workflow

### Starting the App

```bash
docker-compose up              # Start app (auto-uses mock stats)
# Access: http://localhost:3000
# GraphiQL: http://localhost:3000/graphiql
# Admin: http://localhost:3000/admin
```

### When Changes Auto-Reload

**No restart needed:**
- Ruby code (models, controllers, GraphQL, lib)
- JavaScript/CSS (watchers auto-rebuild via Procfile)
- Database migrations (just run `db:migrate`)
- Routes

**Restart required:**
- After `bundle install` (new gems)
- After `yarn add` (new packages)
- Changes to `config/initializers/*`
- Changes to `Procfile`

```bash
docker-compose restart players     # Quick restart
docker-compose down && docker-compose up  # Full restart
```

### Common Commands

```bash
# Rails console
docker-compose exec players bundle exec rails console

# Database
docker-compose exec players bundle exec rails db:migrate
docker-compose exec players bundle exec rails db:rollback

# Tests
docker-compose exec players bundle exec rails test

# View logs
docker-compose logs -f players

# Exec into container
docker-compose exec players bash

# Add Ruby gem
# 1. Edit rails/Gemfile
# 2. docker-compose exec players bundle install
# 3. docker-compose restart players

# Add JS package
docker-compose exec players yarn add <package>
docker-compose restart players
```

## Important Files & Patterns

### Stats System

```ruby
# rails/app/services/stats_client.rb
# Fetches player stats from mock or real API based on environment

# Development (automatic):
STATS_API_MOCK=true  # Returns consistent mock data

# Production:
# Calls bmpl-stats microservice → MLB API
# First call returns {}, triggers async fetch
# Subsequent calls return cached data
```

#### Stats API Response Format

The real stats API (and mock) return **different keys depending on player type**:

**Hitters** return batting stats only:
```json
{"G": "152", "PA": "679", "AB": "550", "R": "98", "H": "165", "2B": "35", "3B": "2", "HR": "53", "RBI": "120", "SB": "10", "BB": "100", "SO": "150", "BA": ".290", "OBP": ".380", "SLG": ".560", "OPS": ".940"}
```

**Pitchers** return pitching stats only:
```json
{"G": "32", "GS": "32", "W": "15", "L": "7", "SV": "0", "IP": "200.1", "H": "160", "R": "70", "ER": "65", "HR": "20", "BB": "50", "SO": "220", "ERA": "2.92", "WHIP": "1.05"}
```

**Two-way players** (e.g., Ohtani) return both sets combined.

The frontend displays stats by position:
- **SP**: IP, ERA, W, L
- **RP**: IP, ERA, W, L, SV
- **Hitters**: PA, HR, R, RBI, AVG (key: `BA`), OPS

The mock stats service (`StatsClient.mock_stats`) returns both batting and pitching
keys for every player. This is fine for development since the frontend only displays
the keys relevant to each position. When adding new stat displays, use the key names
above — they match MLB Stats API conventions.

### Scheduled Jobs

```ruby
# config/crontab
# Runs in production via scheduler sidecar container

# Nightly at midnight ET:
# - Converts leading bids >24hrs to contracts
# - Updates bid statuses
bin/rails convert_bids:convert_leading
```

### Commissioner Tasks

```bash
# Season management (see COMMISSIONER_RUNBOOK.md)
bin/rails season:status              # Current season info
bin/rails season:preview             # Preview season switch
bin/rails season:switch              # Switch to next season

# Free agent management
bin/rails free_agents:recalculate    # Recalc all FA statuses
bin/rails free_agents:stats          # Show counts

# Stats cache
bin/rails cache:warmup_quick         # Top 100 FAs (fast)
bin/rails cache:warmup               # All players (slow)
bin/rails cache:clear                # Clear Redis
```

### Dev Testing Helpers

```bash
# Trade testing (contracts must be >3 months old)
bin/rails dev:age_contracts          # Make contracts trade-eligible
bin/rails dev:reset_passwords        # Set all passwords to 'password'
bin/rails dev:list_users             # Show users and teams
```

## GraphQL API

### Endpoints
- **Production**: `/graphql`
- **Development**: `/graphiql` (browser UI)

### Authentication

```bash
# Sign in
POST /users/sign_in
{
  "user": {
    "email": "user@example.com",
    "password": "password"
  }
}
# Returns JWT in Authorization header

# Use JWT
Authorization: Bearer <token>
```

### Key Queries

```graphql
query {
  fetchCurrentUser { ... }
  fetchSeasons { ... }
  fetchTeams { ... }
  fetchTrades { ... }
}
```

### Key Mutations

```graphql
mutation {
  createBid(input: { ... })
  createTrade(input: { ... })
  acceptTrade(input: { ... })
  rejectTrade(input: { ... })
}
```

## Important Patterns & Gotchas

### Free Agency System

1. **Free Agent Eligibility**:
   - Player must have NO active contract
   - Player must have stats in current season's `target_stat_year`
   - Check via: `bin/rails free_agents:recalculate`

2. **Bidding Flow**:
   - FreeAgencyPeriod must be `is_active: true`
   - Teams place bids via GraphQL mutation
   - Highest bid becomes `is_leading: true`
   - Nightly job converts bids >24 hours old to contracts

### Trade System

1. **Eligibility Rules**:
   - Contracts must be >3 months old (checks `created_at`)
   - Users must be team owner
   - UI disables ineligible players (red "No")

2. **Trade Flow**:
   - Team A proposes trade (selects contracts)
   - Trade status: `pending`
   - Team B accepts/rejects
   - On accept: contracts swap teams, trade status: `accepted`

### Season Management

1. **Annual Workflow** (see COMMISSIONER_RUNBOOK.md):
   ```
   Create Next Season → Import Stats → Switch Season → Activate Free Agency
   ```

2. **Season Switch Effects**:
   - Deactivates expiring contracts
   - Deactivates current FA period
   - Deactivates all bids
   - Marks new season active
   - Creates new FA period (INACTIVE)

3. **Target Stat Year**:
   - Each BMPL season uses the previous MLB season's stats (e.g., BMPL 2027 uses `target_stat_year: 2026`)
   - Used for FA eligibility checks
   - Check current value: `Season.current.target_stat_year`

### Stats Caching

- **Cache key format**: `stats:#{bbrefid}:#{year}`
- **TTL**: 24 hours in Redis
- **Warmup**: Run after container restart or cache clear
- **Production**: Cached in bmpl-stats service (Redis + PostgreSQL)

### Database Backups

```bash
# Create backup (local)
docker-compose exec db pg_dump -Fc --no-acl --no-owner \
  -U postgres -d players_development > backup.dump

# Restore from file (development)
# 1. Place backup at db-restore/db.restore
# 2. docker-compose down -v
# 3. docker-compose up (auto-restores)
```

### Pulling Production Database for Local Testing

The production server hostname is `fenway`. The production database container
is `players-db` and the database name is `players_production`.

**SSH key authentication is required.** Never use password-based SSH login — passwords
end up in shell history, process listings, and agent conversation logs. If you
don't have a key set up yet:

```bash
# 1. Generate a key (skip if you already have one at ~/.ssh/id_ed25519)
ssh-keygen -t ed25519 -C "your_email@example.com"

# 2. Copy your public key to fenway (you'll be prompted for your password once)
ssh-copy-id <user>@fenway

# 3. Verify key-based login works (should not prompt for a password)
ssh <user>@fenway "hostname"
```

Once your key is set up:

```bash
# 1. Dump production database over SSH
ssh <user>@fenway "docker exec players-db pg_dump -Fc --no-acl --no-owner \
  -U postgres players_production" > /tmp/players_prod.dump

# 2. Copy dump into local database container and restore
docker cp /tmp/players_prod.dump players-db-1:/tmp/players_prod.dump
docker-compose exec -T db pg_restore --clean --if-exists --no-acl --no-owner \
  -U postgres -d players_development /tmp/players_prod.dump

# 3. Reset passwords so you can log in locally
docker-compose exec players bin/rails dev:reset_passwords
```

After restoring, all user passwords are set to `password` by step 3.
Stats will come from the mock service, not production — this is expected.

The real stats API is also on `fenway` at `http://localhost:3001` if you need
to spot-check stat values:
```bash
ssh <user>@fenway "curl -s http://localhost:3001/api/v1/stats/<bbrefid>/<year>"
```

## Deployment

### ⚠️ DEPLOYMENT REPO COORDINATION ⚠️

**Deployment configs**: https://github.com/jamiepinkham/players-deployment

Portainer deployment configuration (docker-compose, environment vars) is managed in a separate repo.

**IMPORTANT**: Always check if changes require updates to the deployment repo!

### Changes That Require Deployment Repo Updates

**Always call out when making these changes:**

1. **New Environment Variables**
   - Add to `stack.env.txt` or equivalent in deployment repo
   - Document required vs optional
   - Provide example values

2. **New Required Services**
   - New containers (Redis, background workers, etc.)
   - External service dependencies
   - Update docker-compose in deployment repo

3. **Port or Networking Changes**
   - Exposed ports changed
   - Internal service communication ports
   - Network configuration changes

4. **New Volumes or Persistent Storage**
   - Database volumes
   - File uploads
   - Cache directories

5. **Database Migrations**
   - Major schema changes may need manual intervention
   - New migrations need to run on deploy
   - Data migrations or backfill scripts

6. **Scheduled Tasks/Cron Changes**
   - New cron jobs in `config/crontab`
   - Changed schedules
   - Scheduler container config updates

7. **Health Check Endpoints**
   - Changes to `/health`, `/health/ready`, `/health/live`
   - New health check requirements

8. **Secret Management**
   - New API keys needed
   - Certificate requirements
   - Authentication tokens

9. **Build Process Changes**
   - Changes to Dockerfile that affect deployment
   - New build args needed
   - Multi-stage build changes

### CI/CD Pipeline
- **Trigger**: Push to any branch
- **Builds**: Multi-arch Docker image (amd64, arm64)
- **Publishes**: GitHub Container Registry
  - `ghcr.io/jamiepinkham/players:main`
  - `ghcr.io/jamiepinkham/players:branch-name`
  - `ghcr.io/jamiepinkham/players:sha-abc123`

### Production Stack
- `players` - Rails web app
- `scheduler` - Cron sidecar (nightly bid conversion)
- `db` - PostgreSQL
- `stats-api` - Shared microservice (separate stack)

### Key Environment Variables
```bash
DATABASE_PASSWORD           # PostgreSQL password
SECRET_KEY_BASE            # Rails secret (openssl rand -hex 64)
DEVISE_SECRET_KEY          # Auth secret
DEVISE_JWT_SECRET_KEY      # JWT secret
MAILGUN_SMTP_PASSWORD      # Email delivery
STATS_API_URL              # Stats service URL
STATS_API_MOCK             # true/false (dev only)
DISABLE_FORCE_SSL          # true if using reverse proxy SSL
RAILS_ENV                  # production/development
```

## RailsAdmin

**URL**: `/admin`
**Auth**: User must have `is_admin: true`

**Common Tasks**:
- Edit player positions, FA status
- View/deactivate contracts
- Activate free agency periods
- Import summer draft picks
- Reset passwords
- Manage users and teams

## Common Issues

### Stats not showing
```bash
# Check if Redis is running
docker-compose ps redis

# Warm cache from database
bin/rails cache:warmup_quick

# Clear and rebuild (last resort)
bin/rails cache:clear
bin/rails cache:warmup_quick
```

### Assets not rebuilding
```bash
# Check watchers are running
docker-compose logs players | grep "yarn watch"

# Manual rebuild
docker-compose exec players yarn build
docker-compose exec players yarn build:css
docker-compose restart players
```

### Port 3000 in use
```bash
lsof -ti:3000 | xargs kill -9
# Or change port in docker-compose.yml
```

## Testing Guidelines

### Framework and Tools

- **Minitest** (Rails default), not RSpec
- **FactoryBot** for test data (`rails/test/factories/`)
- Factories exist for: Player, Team, Season, Contract, Bid, Trade, User
- Some factories use **Faker** for generated names

### Running Tests

```bash
# All tests
docker-compose exec players bundle exec rails test

# Specific file
docker-compose exec players bundle exec rails test test/models/player_test.rb

# Specific test by line number
docker-compose exec players bundle exec rails test test/models/player_test.rb:15
```

### Test File Locations

```
rails/test/
├── models/        # Unit tests for models (best coverage)
├── graphql/       # GraphQL query/mutation tests
├── controllers/   # Controller tests
├── integration/   # End-to-end tests
├── mailers/       # Mailer tests
├── factories/     # FactoryBot factory definitions
└── fixtures/      # Minimal fixtures (most tests use factories or inline creates)
```

### Writing Tests

- Model tests extend `ActiveSupport::TestCase`
- GraphQL tests also extend `ActiveSupport::TestCase` and execute queries directly:
  ```ruby
  result = BmplFinancesSchema.execute(query, variables: variables, context: {})
  ```
- Use `setup do ... end` blocks for test data, not `before` (that's RSpec)
- Both factories (`create(:player, :free_agent)`) and inline creates
  (`Player.create!(name: 'Test', ...)`) are used — either is fine
- When testing GraphQL queries that use `Season.current`, make sure your
  test creates a season with `is_active: true`

## Coding Conventions

### Ruby

- **Models, mailers, services**: 2-space indentation (standard Ruby)
- **GraphQL queries and mutations**: 4-space indentation (established pattern in this codebase)
- **GraphQL types**: 2-space indentation
- Follow whichever style the file you're editing already uses

### GraphQL Structure

- **Queries** go in `rails/app/graphql/queries/` — one file can contain multiple related query classes (e.g., `fetch_players.rb` has `FetchPlayers`, `FetchPlayer`, `SearchPlayers`, `ActivePlayersPaginated`)
- **Mutations** go in `rails/app/graphql/mutations/` — one class per file, named `*_mutation.rb`
- **Types** go in `rails/app/graphql/types/` — one class per file, named `*_type.rb`
- Types can use inheritance to share fields (e.g., `PaginatedPlayersType < PlayersListType`)
- Use `context[:key]` for request-scoped caching to avoid N+1 queries when resolving fields across many objects (see `context[:stats_prefetch]`, `context[:leading_bids_prefetch]` in `fetch_players.rb` and `player_type.rb`)

#### Error Handling in Mutations

All mutations inherit from `Mutations::BaseMutation` (Relay classic). The established
error handling pattern:

```ruby
class Mutations::ExampleMutation < Mutations::BaseMutation
    field :thing, Types::ThingType, null: true
    field :errors, [String], null: false

    def resolve(...)
        current_user = context[:current_user]

        # Auth/validation errors — raise immediately
        unless current_user&.team
            raise GraphQL::ExecutionError, "You must be part of a team"
        end

        # Model save failures — raise with full_messages
        if thing.save
            { thing: thing, errors: [] }
        else
            raise GraphQL::ExecutionError, thing.errors.full_messages.join(", ")
        end
    end
end
```

Key points:
- Auth via `context[:current_user]` (set by Devise/JWT middleware)
- Validation failures: `raise GraphQL::ExecutionError, "message"`
- Model save failures: `raise GraphQL::ExecutionError, model.errors.full_messages.join(", ")`
- Return shape: `{ object:, errors: [] }` on success

### React / Frontend

- Functional components with hooks, no class components
- `graphql-hooks` for data fetching (not Apollo)
- `grommet` component library for UI
- GraphQL queries defined as template strings at the top of the component file
- Components organized by feature in subdirectories: `bidding/`, `trades/`, `teams/`, `commissioner/`, `players/`, `auth/`, `common/`

#### Frontend Data Flow

**Auth hook** (`hooks/use_auth.jsx`): `useAuth()` provides `teamId`, `isAdmin`,
`isSignedIn`, `isValidating`, `token`, plus auth methods (`signIn`, `signOut`,
`changePassword`, `changeUsername`). `teamId` comes from the JWT claim `tm`,
`isAdmin` from `adm` — no separate team context needed.

**Standard page pattern:**
```jsx
const MyPage = () => {
  const auth = useAuth();
  const { data, loading, error } = useQuery(MY_QUERY, {
    variables: { teamId: auth.teamId },
    skip: !auth.teamId,
  });
  if (loading) return <LoadingState />;
  if (!data) return <EmptyState title="No data" />;
  return <Box>...</Box>;
};
```

**Shared components:**
- `<PrivateRoute>` — redirects to `/sign_in` if not authenticated
- `<AdminRoute>` — redirects if not authenticated, shows "Access Denied" if not admin
- `<LoadingState message="..." />` — spinner with message
- `<EmptyState icon={Icon} title="..." message="..." />` — empty content placeholder

**Responsive design:** `useBreakpoint()` from `utils/responsive.js` wraps Grommet's
`ResponsiveContext`. Helper functions `isMobile(size)`, `isTablet(size)`,
`isDesktop(size)` and `getResponsiveValue(size, { mobile, tablet, desktop })`.

**GraphQL client** (`application.jsx`): `GraphQLClient` from `graphql-hooks`,
configured with a custom `fetchWithAuth` wrapper that injects the JWT `Bearer`
token and auto-clears auth + redirects to login on 401 responses. The client is
provided via `ClientContext.Provider` at the app root.

## Performance Patterns

### N+1 Awareness in GraphQL

GraphQL type resolvers run once per object in a list. A resolver that queries the
database will produce N+1 queries when returning N players. This matters most on
the bidding page, which can return 400+ players at once.

### Request-Scoped Caching via `context`

The established pattern for avoiding N+1s is to **prefetch data in the query
resolver** and store it in the GraphQL `context` hash, then **consume it in the
type resolver** with a fallback for when the type is resolved outside that query.

Active prefetch keys:
- `context[:stats_prefetch]` — stats fetched for sorting, reused by `PlayerType#stats`
- `context[:leading_bids_prefetch]` — leading bids loaded in bulk, reused by `PlayerType#contract_minimums`
- `context[:contract_minimums_setup]` — season/FA period lookups shared across all players

**How the fallback works:** Type resolvers must work both with and without prefetched
data (a player might be loaded via `FetchPlayer` which doesn't prefetch). Use this
pattern:

```ruby
# In the type resolver:
prefetched = context[:some_prefetch]
value = if prefetched&.key?(object.id)
  prefetched[object.id]        # use prefetched (nil is a valid cached value)
else
  :lookup                      # sentinel meaning "not prefetched, query it yourself"
end
```

The `:lookup` sentinel is necessary because `nil` is a valid prefetched value
(meaning "this player has no leading bid"). Using `nil` as the default would skip
the database lookup for players that genuinely have no data.

### ActiveRecord Includes

Use `.includes()` on queries that will access associations to avoid N+1s at the
database level:

```ruby
# Good — loads contracts and teams in 3 queries total
players_query.includes(:leading_bid, contract: [:last_season, :team])

# Bad — each player.contract.team triggers a separate query
players_query.to_a
```

### Stats Client

`StatsClient.fetch` makes an HTTP call (or returns mock data). It is not cached
within a request by default. When calling it for many players (e.g., sorting),
store results in `context[:stats_prefetch]` so `PlayerType#stats` doesn't call
it a second time for every player.

## Guardrails

### Never commit secrets

`.env` is gitignored. Never commit `.env`, credentials, API keys, or JWT secrets.
`.env.example` is safe — it contains placeholder values only.

### Production server (`fenway`)

SSH access to `fenway` is **read-only in intent** and **scoped to the players
application only**.

The only commands you should run on `fenway` are:

```bash
# Allowed — pulling a database dump
ssh <user>@fenway "docker exec players-db pg_dump -Fc --no-acl --no-owner -U postgres players_production"

# Allowed — reading stats API
ssh <user>@fenway "curl -s http://localhost:3001/api/v1/stats/<bbrefid>/<year>"

# Allowed — reading container logs
ssh <user>@fenway "docker logs --tail=100 players-web"
```

**Never** do any of the following on `fenway`:

- Run `docker exec players-web` with `rails console`, `rails runner`, rake
  tasks, or any command that writes data
- Run `docker exec`, `docker stop`, `docker restart`, or `docker rm` against
  any container other than `players-db` and `players-web`
- Run `pg_restore`, `psql`, or any write operation against any database
- Access, read, or modify files on the host filesystem — no `ls`, `cat`,
  `find`, or any filesystem commands outside of `docker exec`
- Run `sudo` or attempt to escalate privileges

The server hosts other services beyond this application. Only interact with
`players-db` (for `pg_dump`) and `players-web` (for `docker logs`). Do not
explore or interact with anything else on the host.

If you need to perform a production operation, tell the user what needs to be
done and let them decide whether to run it.

### Destructive rake tasks

These tasks modify production-critical data. Never run them without explicit
instruction from the user:

- `season:switch` — deactivates contracts, bids, and FA periods. Irreversible.
- `free_agents:recalculate` — bulk-updates `is_free_agent` flags on all players
- `cache:clear` — wipes the Redis stats cache (recoverable but slow to rebuild)

The `dev:*` tasks (age_contracts, reset_passwords) are safe — they only affect
development data and have no effect in production.

### Deployment coordination

See "Changes That Require Deployment Repo Updates" under Deployment above.
Flag deployment impacts in PR descriptions.

### Database migrations

- Always test migrations with `docker-compose exec players bundle exec rails db:migrate`
  and `db:rollback` locally before pushing
- Destructive migrations (dropping columns/tables) need extra care — the production
  container may still be running old code during deploy

### Don't modify config/initializers without noting it

Changes to `config/initializers/*` require a container restart to take effect.
This is easy to miss during development and will definitely be missed in review
if not called out.

## Git Workflow

### Branch Naming

Use kebab-case with a prefix:
- `feature/description` — new features (e.g., `feature/bidding-console-name-search`)
- `fix/description` — bug fixes (e.g., `fix/scheduler-environment-variables`)
- `hotfix/description` — urgent production fixes

```bash
# Main branch: main
# Deployment: Push to main → GitHub Actions → GHCR → Portainer

# Creating commits
git status
git add <files>  # Prefer specific files over git add .
git commit -m "Descriptive message

Co-Authored-By: <model name> <noreply@anthropic.com>"
# Use your actual model identifier (e.g., Claude Opus 4.6, Claude Sonnet 4.5)

# Creating PRs
gh pr create --title "Short title" --body "## Summary
- Bullet points

## Test plan
- Testing steps"
```

## Adding a New Feature

Typical layer progression for a full-stack feature:

1. **Database migration** (if needed) — `rails/db/migrate/`
   ```bash
   docker-compose exec players bundle exec rails generate migration AddFieldToModel
   docker-compose exec players bundle exec rails db:migrate
   ```
2. **Model** — `rails/app/models/` (associations, validations, scopes)
3. **GraphQL type** — `rails/app/graphql/types/` (expose new fields)
4. **GraphQL query or mutation** — `rails/app/graphql/queries/` or `mutations/`
5. **React component** — `rails/app/javascript/components/<feature>/`
   - Define GraphQL query string at top of file
   - Use `useAuth()` for team/admin context
   - Use `useQuery()` / `useMutation()` from `graphql-hooks`
6. **Route** — add to `App.jsx`, wrap with `<PrivateRoute>` or `<AdminRoute>`
7. **Tests** — `rails/test/` (model tests, GraphQL tests)

Not every feature needs all layers. A backend-only change might stop at step 4;
a UI tweak might only touch step 5.

## Quick Reference

### Model Associations Cheat Sheet
```ruby
# Find active contracts for a team
team.contracts.where(active: true)

# Find team's players
team.players  # via active contracts

# Check if player is under contract
player.contract.present?  # active contract
player.is_free_agent      # boolean flag

# Get current season
Season.current

# Get active free agency period
FreeAgencyPeriod.find_by(is_active: true)

# Leading bids for a player
player.bids.where(is_leading: true, is_active: true)
```

### File Locations Cheat Sheet
- **Models**: `rails/app/models/*.rb`
- **GraphQL Types**: `rails/app/graphql/types/*_type.rb`
- **GraphQL Queries**: `rails/app/graphql/queries/fetch_*.rb`
- **GraphQL Mutations**: `rails/app/graphql/mutations/*_mutation.rb`
- **React Components**: `rails/app/javascript/components/*.jsx`
- **Rake Tasks**: `rails/lib/tasks/*.rake`
- **Services**: `rails/app/services/*.rb` (StatsClient, etc.)
- **Mailers**: `rails/app/mailers/*.rb`
- **Routes**: `rails/config/routes.rb`
- **Schema**: `rails/db/schema.rb`

### URLs
- **Local App**: http://localhost:3000
- **GraphiQL**: http://localhost:3000/graphiql
- **Admin Panel**: http://localhost:3000/admin
- **Health Check**: http://localhost:3000/health

## Additional Documentation

- **Full setup guide**: `README.md`
- **Season management**: `COMMISSIONER_RUNBOOK.md`
- **CI/CD**: `.github/workflows/`
- **Docker configs**:
  - `docker-compose.yml` (local development)
  - `docker-compose.with-stats.yml` (optional: test with real stats API)
- **Environment template**: `.env.example`
- **Production deployment**: https://github.com/jamiepinkham/players-deployment
