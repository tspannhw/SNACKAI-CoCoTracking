#!/usr/bin/env bash
set -euo pipefail

# ============================================================================
# CoCo Usage Tracking System - Deployment Script
# ============================================================================
# Deploys all SQL objects to ANALYTICS_DEV_DB.COCO_TRACKING
#
# Usage: ./scripts/deploy.sh
# Or:    ./manage.sh deploy
#
# Prerequisites:
#   - Snow CLI installed and configured (set SNOW_CONNECTION env var)
#   - ACCOUNTADMIN role (for ACCOUNT_USAGE access)
#   - Warehouse INGEST available
#
# Safety:
#   - Alerts and Tasks are deployed SUSPENDED (resume manually after verification)
#   - Uses CREATE OR REPLACE (idempotent, safe to re-run)
#   - Never touches ANALYTICS_PROD_DB
# ============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
SQL_DIR="$PROJECT_DIR/sql"

CONNECTION="${SNOW_CONNECTION:-default}"
WAREHOUSE="INGEST"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

log_info()  { echo -e "${BLUE}[INFO]${NC}  $1"; }
log_ok()    { echo -e "${GREEN}[OK]${NC}    $1"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC}  $1"; }
log_error() { echo -e "${RED}[ERROR]${NC} $1"; }

# ----------------------------------------------------------------------------
# Pre-flight checks
# ----------------------------------------------------------------------------

echo ""
echo "============================================"
echo "  CoCo Usage Tracking System - Deployment"
echo "============================================"
echo ""

# Check snow CLI is available
if ! command -v snow &> /dev/null; then
    log_error "Snow CLI not found. Install from: https://docs.snowflake.com/en/developer-guide/snowflake-cli/installation"
    exit 1
fi
log_ok "Snow CLI found: $(snow --version 2>/dev/null || echo 'version unknown')"

# Check connection works
log_info "Testing connection '$CONNECTION'..."
if ! snow sql -q "SELECT CURRENT_ROLE(), CURRENT_WAREHOUSE()" -c "$CONNECTION" --warehouse "$WAREHOUSE" > /dev/null 2>&1; then
    log_error "Cannot connect using connection '$CONNECTION'. Check 'snow connection list'."
    exit 1
fi
log_ok "Connection '$CONNECTION' is active"

# Check SQL directory exists and has files
if [ ! -d "$SQL_DIR" ]; then
    log_error "SQL directory not found: $SQL_DIR"
    exit 1
fi

SQL_FILES=($(ls "$SQL_DIR"/[0-9]*.sql 2>/dev/null || true))
if [ ${#SQL_FILES[@]} -eq 0 ]; then
    log_error "No SQL files found in $SQL_DIR (expected files like 01_*.sql, 02_*.sql, ...)"
    exit 1
fi
log_ok "Found ${#SQL_FILES[@]} SQL files to deploy"

echo ""
log_info "Deployment plan:"
for f in "${SQL_FILES[@]}"; do
    echo "         $(basename "$f")"
done
echo ""

# ----------------------------------------------------------------------------
# Execute SQL files in order
# ----------------------------------------------------------------------------

DEPLOY_START=$(date +%s)
FAILED=0

for sql_file in "${SQL_FILES[@]}"; do
    filename=$(basename "$sql_file")
    log_info "Executing: $filename"

    # Execute SQL file
    if snow sql -f "$sql_file" -c "$CONNECTION" --warehouse "$WAREHOUSE" 2>&1 | tail -5; then
        log_ok "  $filename deployed successfully"
    else
        log_warn "  $filename had errors (check output above)"
        FAILED=$((FAILED + 1))
    fi
done

DEPLOY_END=$(date +%s)
DEPLOY_DURATION=$((DEPLOY_END - DEPLOY_START))

# ----------------------------------------------------------------------------
# Summary
# ----------------------------------------------------------------------------

echo ""
echo "============================================"
echo "  Deployment Summary"
echo "============================================"
echo ""

if [ $FAILED -eq 0 ]; then
    log_ok "All ${#SQL_FILES[@]} files deployed successfully (${DEPLOY_DURATION}s)"
else
    log_error "$FAILED of ${#SQL_FILES[@]} files failed"
fi

echo ""
log_info "Database: ANALYTICS_DEV_DB"
log_info "Schema:   COCO_TRACKING"
log_info "Duration: ${DEPLOY_DURATION} seconds"
echo ""

# Remind about suspended objects
log_warn "Alerts and Tasks are deployed SUSPENDED for safety."
log_warn "To activate, run:"
echo ""
echo "  snow sql -q \"ALTER ALERT ANALYTICS_DEV_DB.COCO_TRACKING.ALERT_COCO_DAILY_BUDGET RESUME;\" -c $CONNECTION"
echo "  snow sql -q \"ALTER ALERT ANALYTICS_DEV_DB.COCO_TRACKING.ALERT_COCO_USAGE_SPIKE RESUME;\" -c $CONNECTION"
echo "  snow sql -q \"ALTER ALERT ANALYTICS_DEV_DB.COCO_TRACKING.ALERT_COCO_STALE_DATA RESUME;\" -c $CONNECTION"
echo "  snow sql -q \"ALTER TASK ANALYTICS_DEV_DB.COCO_TRACKING.TASK_DAILY_COCO_REPORT RESUME;\" -c $CONNECTION"
echo "  snow sql -q \"ALTER TASK ANALYTICS_DEV_DB.COCO_TRACKING.TASK_WEEKLY_SUMMARY RESUME;\" -c $CONNECTION"
echo "  snow sql -q \"ALTER TASK ANALYTICS_DEV_DB.COCO_TRACKING.TASK_HOURLY_BUDGET_CHECK RESUME;\" -c $CONNECTION"
echo ""

# Show deployed objects
log_info "Deployed objects:"
snow sql -q "SELECT TABLE_TYPE, TABLE_NAME FROM ANALYTICS_DEV_DB.INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = 'COCO_TRACKING' ORDER BY TABLE_TYPE, TABLE_NAME;" -c "$CONNECTION" --warehouse "$WAREHOUSE" 2>/dev/null || true

echo ""
log_info "Run tests with: ./manage.sh test"
echo ""

exit $FAILED
