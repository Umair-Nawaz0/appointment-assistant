#!/bin/sh
set -eu

echo "Waiting for PostgreSQL..."
until pg_isready -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$PGDATABASE" >/dev/null 2>&1; do
  sleep 2
done

schema_exists="$(psql -X -tA -v ON_ERROR_STOP=1 -c "SELECT to_regclass('public.businesses') IS NOT NULL")"
if [ "$schema_exists" != "t" ]; then
  echo "Applying database schema..."
  psql -X -v ON_ERROR_STOP=1 -f /database/schema.sql
else
  echo "Database schema already exists; skipping schema creation."
fi

echo "Applying idempotent demo seed..."
psql -X -v ON_ERROR_STOP=1 -f /database/seed.sql
echo "Database initialization complete."
