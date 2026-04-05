#!/usr/bin/env bash
# =============================================================================
# setup-supabase.sh
#
# Sets up the Supabase database for this project.
# Run this once after cloning the repo.
#
# Usage:
#   ./scripts/setup-supabase.sh          # local Docker-based instance
#   ./scripts/setup-supabase.sh --cloud  # link & push to a Supabase cloud project
# =============================================================================

set -euo pipefail

CLOUD=${1:-}

# ---------------------------------------------------------------------------
# 1. Prerequisites check
# ---------------------------------------------------------------------------
command -v npx >/dev/null 2>&1 || { echo "Error: Node.js / npx is required."; exit 1; }

if [[ "$CLOUD" != "--cloud" ]]; then
  command -v docker >/dev/null 2>&1 || { echo "Error: Docker is required for local setup."; exit 1; }
fi

# ---------------------------------------------------------------------------
# 2a. LOCAL — start local Supabase, run migrations, print credentials
# ---------------------------------------------------------------------------
if [[ "$CLOUD" != "--cloud" ]]; then
  echo "==> Starting local Supabase instance..."
  npx supabase start

  echo ""
  echo "==> Local Supabase is running. Copy the values below into .env.local:"
  echo ""
  npx supabase status

  echo ""
  echo "==> Creating .env.local from example (if it doesn't exist)..."
  if [[ ! -f .env.local ]]; then
    cp .env.local.example .env.local

    # Auto-fill Supabase values from `supabase status`
    API_URL=$(npx supabase status --output json 2>/dev/null | grep -o '"API URL":"[^"]*"' | cut -d'"' -f4 || true)
    ANON_KEY=$(npx supabase status --output json 2>/dev/null | grep -o '"anon key":"[^"]*"' | cut -d'"' -f4 || true)
    SERVICE_KEY=$(npx supabase status --output json 2>/dev/null | grep -o '"service_role key":"[^"]*"' | cut -d'"' -f4 || true)

    if [[ -n "$API_URL" ]]; then
      sed -i "s|NEXT_PUBLIC_SUPABASE_URL=.*|NEXT_PUBLIC_SUPABASE_URL=$API_URL|" .env.local
    fi
    if [[ -n "$ANON_KEY" ]]; then
      sed -i "s|NEXT_PUBLIC_SUPABASE_ANON_KEY=.*|NEXT_PUBLIC_SUPABASE_ANON_KEY=$ANON_KEY|" .env.local
    fi
    if [[ -n "$SERVICE_KEY" ]]; then
      sed -i "s|SUPABASE_SERVICE_ROLE_KEY=.*|SUPABASE_SERVICE_ROLE_KEY=$SERVICE_KEY|" .env.local
    fi

    echo "==> .env.local created. Fill in the remaining values (OPENROUTER_API_KEY, etc.)."
  else
    echo "==> .env.local already exists, skipping."
  fi

  echo ""
  echo "Done! Run 'npm run dev' to start the app."
  exit 0
fi

# ---------------------------------------------------------------------------
# 2b. CLOUD — link to an existing or new Supabase project, push migrations
# ---------------------------------------------------------------------------
echo "==> Cloud setup"
echo ""
echo "You will need:"
echo "  - A Supabase personal access token (supabase.com/dashboard/account/tokens)"
echo "  - Your project reference ID  (supabase.com/dashboard/project/<ref>/settings/general)"
echo ""

read -rp "Supabase access token: " SUPABASE_ACCESS_TOKEN
export SUPABASE_ACCESS_TOKEN

read -rp "Project reference ID:   " PROJECT_REF

echo ""
echo "==> Linking project..."
npx supabase link --project-ref "$PROJECT_REF"

echo ""
echo "==> Pushing migrations to cloud database..."
npx supabase db push

echo ""
echo "==> Fetching project credentials..."
npx supabase status --linked

echo ""
echo "==> Creating .env.local from example (if it doesn't exist)..."
if [[ ! -f .env.local ]]; then
  cp .env.local.example .env.local
  echo "==> Fill in .env.local with the values shown above, then run 'npm run dev'."
else
  echo "==> .env.local already exists, skipping."
fi

echo ""
echo "Done! Your cloud database is ready."
