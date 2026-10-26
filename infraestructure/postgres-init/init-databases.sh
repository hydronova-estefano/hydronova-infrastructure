#!/bin/bash
set -e

create_database() {
    local database=$1
    echo "  Creating database '$database' if it does not exist..."
    psql -v ON_ERROR_STOP=1 --username "$POSTGRES_USER" --dbname "$POSTGRES_DB" <<-EOSQL
        SELECT 'CREATE DATABASE "$database"'
        WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = '$database')\gexec
EOSQL
}

if [ -n "$DEVICE_DB_NAME" ]; then
    create_database "$DEVICE_DB_NAME"
else
    create_database "devices_db"
fi

if [ -n "$TELEMETRY_DB_NAME" ]; then
    create_database "$TELEMETRY_DB_NAME"
else
    create_database "telemetry_db"
fi
