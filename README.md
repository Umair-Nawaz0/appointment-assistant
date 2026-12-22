# AI Appointment Assistant — Backend, Database & n8n Automation

[![FastAPI](https://img.shields.io/badge/FastAPI-Python-009688.svg?logo=fastapi&logoColor=white)](https://fastapi.tiangolo.com/)
[![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-4169E1.svg?logo=postgresql&logoColor=white)](https://www.postgresql.org/)
[![n8n](https://img.shields.io/badge/n8n-2.49.8-FF6D5A.svg?logo=n8n&logoColor=white)](https://n8n.io/)
[![Docker Compose](https://img.shields.io/badge/Docker-Compose-2496ED.svg?logo=docker&logoColor=white)](https://docs.docker.com/compose/)
[![License](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

A multi-tenant appointment-booking engine for clinics and service businesses.
It combines a FastAPI backend, a PostgreSQL database, and two n8n workflows:
an AI booking workflow and a confirmation-email workflow.

> **Scope of this repository:** backend, database, and n8n automation only.
> The former React frontend was intentionally removed so a separate platform
> can provide the user interface and call this API. There is no bundled web UI
> in this repository; use the API docs, an API client, or your own frontend.

![System architecture diagram](docs/images/architecture.svg)

*Architecture diagram generated from the repository structure. It is a diagram,
not a screenshot.*

## What it does

- Registers and authenticates businesses with email verification, password
  reset, scrypt password hashing, and revocable database sessions.
- Separates every tenant by `business_id` in the API and database.
- Stores business hours, holiday/special-hour overrides, settings, customers,
  conversations, messages, AI conversation state, and appointments.
- Validates appointment dates, opening hours, booking windows, conflicts, and
  daily capacity before booking.
- Accepts public customer registration, chat, and direct booking requests.
- Forwards chat to n8n, where a Gemini agent can call backend tools to validate
  dates, check availability, book, and cancel appointments.
- Falls back to a built-in backend assistant if n8n or Gemini is unavailable.
- Generates confirmation email content and `.ics` calendar invitations.
- Ships with demo seed data, Docker Compose, backend tests, and GitHub Actions CI.

## One-command quick start

Requirements:

- Docker with Docker Compose v2
- `curl`
- `openssl` or Python 3 for local secret generation

Clone and start everything:

```bash
git clone https://github.com/Umair-Nawaz0/appointment-assistant.git
cd appointment-assistant
bash start.sh
```

`bash start.sh` will:

1. Check Docker, Compose, and the Docker daemon.
2. Create `.env` from `.env.example` if needed.
3. Replace placeholder database/backend/n8n secrets with locally generated
   values without printing them.
4. Build and start PostgreSQL, the database initializer, FastAPI, and n8n.
5. Apply the schema on first database creation and the idempotent demo seed on
   every start.
6. Import the Gemini credential template and both n8n workflows, then publish
   the workflows.
7. Wait for backend and n8n health checks and print the local URLs.

Direct Compose startup also works with local development defaults:

```bash
docker compose up -d --build
```

Prefer `bash start.sh` for a first run because it generates local secrets instead
of using the Compose development defaults.

### Local URLs

| Service | URL |
|---|---|
| API root | <http://localhost:4000/> |
| Swagger API docs | <http://localhost:4000/docs> |
| ReDoc | <http://localhost:4000/redoc> |
| Health check | <http://localhost:4000/api/health> |
| n8n editor | <http://localhost:5678> |
| PostgreSQL | `localhost:5433` |

All published ports are bound to `127.0.0.1` by default.

### Demo business login

Use this only for local API testing:

```text
Email:    owner@example.com
Password: Password123!
```

Example login request:

```bash
curl -i -c cookies.txt \
  -H 'Content-Type: application/json' \
  -d '{"email":"owner@example.com","password":"Password123!"}' \
  http://localhost:4000/api/auth/login
```

Then call an authenticated endpoint:

```bash
curl -b cookies.txt http://localhost:4000/api/dashboard/summary
```

### Stop the stack

```bash
bash stop.sh
```

Delete the local PostgreSQL and n8n volumes as well:

```bash
bash stop.sh --volumes
```

> `--volumes` permanently deletes the local demo database and n8n state.

## Architecture

```text
External platform / API client
              |
              | HTTP JSON
              v
       FastAPI backend :4000
          |             |
          |             +---- webhook ----> n8n :5678
          |                                  |
          |                                  +--> Gemini agent
          |                                  +--> backend /api/v1 tools
          |                                  +--> confirmation-email workflow
          v
    PostgreSQL 16 :5433
```

Compose services:

| Service | Purpose |
|---|---|
| `db` | PostgreSQL 16 database |
| `db-init` | One-shot schema creation and idempotent demo seed |
| `backend` | FastAPI API on container port 4000 |
| `n8n` | Workflow engine on container port 5678; imports/publishes repository workflows before startup |

Inside the Compose network, the backend reaches PostgreSQL at `db:5432` and
n8n at `http://n8n:5678`. n8n reaches the backend at `http://backend:4000`.
Those service names are internal; your browser uses the localhost URLs above.

## Repository structure

```text
appointment-assistant/
├── backend/
│   ├── app/
│   │   ├── routers/          # auth, business, appointments, customers,
│   │   │                     # conversations, dashboard, public, v1 tools
│   │   ├── config.py         # environment-backed settings
│   │   ├── db.py             # asyncpg PostgreSQL pool
│   │   ├── mail.py           # SMTP/Gmail and console email delivery
│   │   ├── scheduling.py     # availability and conflict validation
│   │   └── security.py       # password, session, and auth-code hashing
│   ├── tests/                # backend integration tests
│   ├── Dockerfile
│   └── requirements.txt
├── credentials/
│   └── google-gemini-api.json  # environment-variable template, no real key
├── database/
│   ├── schema.sql            # authoritative PostgreSQL schema
│   ├── seed.sql              # idempotent local demo data
│   ├── migrations/           # historical migration
│   └── erd/                  # entity-relationship diagram files
├── docs/images/              # architecture and workflow diagrams
├── scripts/
│   ├── db-init.sh            # schema + seed initializer
│   ├── n8n-bootstrap.sh      # workflow/credential import and publish
│   ├── configure-gmail.py    # optional Gmail SMTP helper
│   └── setup-gmail.sh
├── workflow/
│   ├── website-workflow.json       # AI booking workflow, 23 nodes
│   └── send-email-workflow.json    # confirmation email workflow, 11 nodes
├── docker-compose.yml
├── start.sh
└── stop.sh
```

## n8n workflows

The repository workflows are the source of truth. On every n8n container start,
`scripts/n8n-bootstrap.sh` imports the credential templates that exist,
imports both workflows, and publishes them. Edits made only inside the n8n
editor can therefore be overwritten on restart; export intentional changes
back into `workflow/*.json`.

### 1. AI booking workflow

File: [`workflow/website-workflow.json`](workflow/website-workflow.json)

![n8n website workflow diagram](docs/images/n8n-website-workflow.svg)

*Workflow diagram redrawn from the actual 23-node workflow JSON. It is not a
screenshot.*

Flow:

1. FastAPI forwards a public chat message to the n8n `chat` webhook.
2. n8n validates the chat session through FastAPI `/api/v1`.
3. n8n loads business context and saved conversation state.
4. The Gemini agent replies or calls backend tools:
   `validate_appointment_date`, `check_availability`, `book_appointment`, and
   `cancel_appointment`.
5. n8n saves the updated conversation state through FastAPI.
6. After a confirmed booking, n8n calls the confirmation-email workflow.

### 2. Confirmation-email workflow

File: [`workflow/send-email-workflow.json`](workflow/send-email-workflow.json)

![n8n confirmation email workflow diagram](docs/images/n8n-email-workflow.svg)

*Workflow diagram redrawn from the actual 11-node workflow JSON. It is not a
screenshot.*

Flow:

1. Receives appointment details by webhook or sub-workflow execution.
2. Validates and normalizes customer, business, date, time, and timezone data.
3. Generates an RFC 5545 `.ics` calendar invitation.
4. Builds a branded HTML confirmation email.
5. Sends it through the n8n Gmail node after a Gmail OAuth2 credential is
   connected and selected in n8n.

## Optional provider setup

The stack starts without real provider keys. Public booking and the backend
fallback can still be tested locally, and email defaults to console mode.

### Gemini

Add a key to `.env`:

```dotenv
GEMINI_API_KEY=your-key-here
```

Then restart:

```bash
bash stop.sh
bash start.sh
```

The tracked `credentials/google-gemini-api.json` is only a template that reads
`GEMINI_API_KEY` from the n8n container environment. It contains no real key.

### Gmail / SMTP email

For backend email delivery, set these values in `.env`:

```dotenv
MAIL_MODE=smtp
GMAIL_SENDER_EMAIL=you@example.com
GMAIL_APP_PASSWORD=your-google-app-password
MAIL_FROM=Appointment Assistant <you@example.com>
```

Use a Google App Password, not the normal Google account password. The helper
script can test Gmail SMTP and prepare an n8n SMTP credential file:

```bash
./scripts/setup-gmail.sh
```

The n8n confirmation workflow uses a Gmail OAuth2 node. Connect a Gmail OAuth2
credential in the n8n editor and select it on the
`Send Client Confirmation via Gmail` node. Generated credential exports belong
in `credentials/gmail-oauth2.json` or `credentials/gmail-smtp.json`; those files
are gitignored and must never be committed.

## Environment variables

`bash start.sh` creates `.env`. Important values:

| Variable | Purpose |
|---|---|
| `PGDATABASE`, `PGUSER`, `PGPASSWORD` | PostgreSQL database, user, and password |
| `PG_HOST_PORT` | Host PostgreSQL port, default `5433` |
| `BACKEND_HOST_PORT` | Host API port, default `4000` |
| `N8N_HOST_PORT` | Host n8n port, default `5678` |
| `BACKEND_API_KEY` | Shared secret for n8n calls to `/api/v1` |
| `N8N_ENCRYPTION_KEY` | Encrypts credentials stored by n8n; keep stable |
| `CLIENT_ORIGINS` | Comma-separated browser origins allowed by CORS |
| `GEMINI_API_KEY` | Optional Gemini key |
| `MAIL_MODE` | `console` for local logs or `smtp` for real delivery |
| `GMAIL_SENDER_EMAIL`, `GMAIL_APP_PASSWORD` | Optional Gmail SMTP sender |
| `GENERIC_TIMEZONE`, `TZ` | n8n timezone, default `Asia/Karachi` |

Never commit `.env`. If you change `PGPASSWORD` after the database volume has
been created, PostgreSQL will still expect the old password until you update
the role password or delete the local volume with `bash stop.sh --volumes`.

## API overview

Interactive documentation is available at <http://localhost:4000/docs>.

| Area | Examples |
|---|---|
| System | `GET /`, `GET /api/health` |
| Public | `GET /api/public/businesses`, `GET /api/public/clinic-info`, `POST /api/public/customers/register`, `POST /api/public/chat`, `POST /api/public/book` |
| Auth | `POST /api/auth/signup`, `POST /api/auth/verify-email`, `POST /api/auth/login`, `POST /api/auth/forgot-password`, `POST /api/auth/reset-password`, `GET /api/auth/me`, `POST /api/auth/logout` |
| Business | `GET/PUT /api/business`, `GET/PUT /api/business/settings`, `GET/PUT /api/business/hours`, `PUT/DELETE /api/business/overrides/{date}` |
| Operations | `/api/appointments`, `/api/customers`, `/api/conversations`, `GET /api/dashboard/summary` |
| n8n tools | `POST /api/v1/chat/sessions/validate`, `GET /api/v1/businesses/{id}/context`, `GET /api/v1/appointments/check-availability`, `POST /api/v1/appointments/book`, `POST /api/v1/appointments/cancel` |

`/api/v1` requires the `X-API-Key` header to match `BACKEND_API_KEY`.
Authenticated business endpoints use an HttpOnly session cookie.

## Database

PostgreSQL contains 11 operational tables:

| Table | Purpose |
|---|---|
| `businesses` | Tenant and login root |
| `business_settings` | Booking duration, window, capacity, and policies |
| `business_hours` | Weekly opening hours |
| `business_schedule_overrides` | Holidays and special hours |
| `customers` | Tenant-owned customer profiles |
| `business_auth_codes` | Hashed verification/reset codes |
| `business_sessions` | Hashed revocable sessions |
| `conversations` | Customer chat streams |
| `conversation_messages` | Individual messages |
| `conversation_state` | Current AI booking state |
| `appointments` | Booked appointments and contact snapshots |

Authoritative schema: [`database/schema.sql`](database/schema.sql)
Demo seed: [`database/seed.sql`](database/seed.sql)
Database notes: [`database/README.md`](database/README.md)

## Tests and CI

GitHub Actions validates shell scripts, Compose configuration, workflow JSON,
schema loading, running the seed twice, and the backend test suite against
PostgreSQL.

Run backend tests locally against a test PostgreSQL database with the schema
and seed loaded:

```bash
python3 -m venv backend/.venv
backend/.venv/bin/pip install -r backend/requirements.txt
backend/.venv/bin/pytest backend/tests -q
```

## Troubleshooting

### Docker is not running

Start Docker Desktop or the Docker daemon, then run `bash start.sh` again.

### A localhost port is already in use

Change `BACKEND_HOST_PORT`, `N8N_HOST_PORT`, or `PG_HOST_PORT` in `.env`, then
restart. Update `APP_URL`, `CLIENT_ORIGINS`, `N8N_EDITOR_BASE_URL`, and
`WEBHOOK_URL` if you change the API or n8n port.

### Backend cannot connect to PostgreSQL

Check the initializer and database logs:

```bash
docker compose logs db db-init backend
```

If the database password was changed after the volume was created, either
restore the old password in `.env`, update the PostgreSQL role password, or
reset local data with `bash stop.sh --volumes` and start again.

### n8n workflow cannot call the backend

Confirm both containers are running and that `BACKEND_API_KEY` is the same for
the backend and n8n services. Inside Compose, n8n must use
`http://backend:4000`, not `http://localhost:4000`.

### Gemini or Gmail does not work

The stack intentionally starts without provider credentials. Add
`GEMINI_API_KEY` for Gemini. For email, configure SMTP values or connect a
Gmail OAuth2 credential in n8n and select it on the Gmail node.

### View logs

```bash
docker compose logs -f backend n8n db db-init
```

## Security notes

- Keep `.env` and generated credential exports out of Git.
- Rotate any API key that was ever committed or shared. Removing a secret from
  the current tree does not remove it from Git history.
- Keep `N8N_ENCRYPTION_KEY` stable and private.
- The demo login is for local testing only.
- Published Compose ports bind to localhost. Put a reverse proxy, HTTPS,
  stronger rate limiting, backups, monitoring, and secret management in front
  of this stack before exposing it publicly.
- `N8N_BLOCK_ENV_ACCESS_IN_NODE=false` is required by the current workflows so
  they can read `BACKEND_API_KEY`, service URLs, and provider settings from the
  container environment. Only import workflows you trust.

## Current limitations and roadmap

- No bundled frontend or admin UI in this repository.
- No WhatsApp, Instagram, CRM, Google Calendar sync, Zoom, payments, or
  subscription billing integration.
- No staff/resource calendars or service catalogue yet.
- Reminder/no-show automation is not implemented as a scheduler.
- Public cancel/reschedule links are not complete.
- Production deployment, backups, monitoring, and migration tooling still need
  to be added before multi-client production use.

## Author

**Umair Nawaz**
GitHub: [@Umair-Nawaz0](https://github.com/Umair-Nawaz0)

## License

MIT. See [LICENSE](LICENSE).
