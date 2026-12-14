#!/usr/bin/env bash
# Vault secrets for pg_cron -> pg_net -> send-reminders (the database container calls the API gateway).
set -euo pipefail
cd "$(dirname "$0")/.."
key=$(npx supabase status -o env 2>/dev/null | grep -E '^SERVICE_ROLE_KEY=' | cut -d= -f2- | tr -d '"')
docker exec -i supabase_db_flutter-salon-booking psql -U postgres -v ON_ERROR_STOP=1 -q <<SQL
delete from vault.secrets where name in ('functions_url', 'service_role_key');
select vault.create_secret('http://supabase_kong_flutter-salon-booking:8000/functions/v1', 'functions_url');
select vault.create_secret('$key', 'service_role_key');
SQL
echo "cron secrets set"
