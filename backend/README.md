# FastAPI backend

This directory contains the Appointment Assistant API. It provides business
authentication, tenant-scoped appointment/customer/conversation APIs, public
booking/chat endpoints, and the `/api/v1` tool endpoints used by n8n.

The supported local setup is the repository root one-command stack:

```bash
bash start.sh
```

That starts PostgreSQL, initializes the schema and demo seed, starts this API
on <http://localhost:4000>, and starts n8n on <http://localhost:5678>.

For backend-only development against an existing PostgreSQL database:

```bash
python3 -m venv backend/.venv
backend/.venv/bin/pip install -r backend/requirements.txt
backend/.venv/bin/uvicorn backend.app.main:app --reload --host 127.0.0.1 --port 4000
```

Health: <http://127.0.0.1:4000/api/health>
API docs: <http://127.0.0.1:4000/docs>

Run tests against a test PostgreSQL database with the schema and seed loaded:

```bash
backend/.venv/bin/pytest backend/tests -q
```
