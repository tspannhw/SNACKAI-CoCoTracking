#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SQL_DIR="$PROJECT_DIR/sql"
CONNECTION="${SNOW_CONNECTION:-default}"

usage() {
    echo "Usage: ./manage.sh <command>"
    echo ""
    echo "Commands:"
    echo "  build           Execute all SQL scripts in order"
    echo "  test            Run SQL tests and validation"
    echo "  run-dashboard   Run Streamlit dashboard locally"
    echo "  deploy          Deploy to Snowflake"
    echo "  validate        Validate semantic view"
    echo "  status          Show current object status"
    echo ""
}

cmd_build() {
    echo "=== Building CoCo Tracking System ==="
    for f in "$SQL_DIR"/[0-9]*.sql; do
        echo "  Executing: $(basename "$f")"
        snow sql -f "$f" -c "$CONNECTION" --warehouse INGEST
    done
    echo "=== Build complete ==="
}

cmd_test() {
    echo "=== Running Tests ==="
    for f in "$PROJECT_DIR/tests"/*.sql; do
        [ -f "$f" ] || continue
        echo "  Testing: $(basename "$f")"
        snow sql -f "$f" -c "$CONNECTION" --warehouse INGEST
    done
    echo "=== Tests complete ==="
}

cmd_run_dashboard() {
    echo "=== Starting Streamlit Dashboard ==="
    streamlit run "$PROJECT_DIR/dashboard/coco_dashboard.py"
}

cmd_deploy() {
    echo "=== Deploying to Snowflake ==="
    bash "$PROJECT_DIR/scripts/deploy.sh"
}

cmd_validate() {
    echo "=== Validating Semantic View ==="
    cortex reflect "$SQL_DIR/06_semantic_view.yaml" --target-schema ANALYTICS_DEV_DB.COCO_TRACKING
}

cmd_status() {
    echo "=== CoCo Tracking Object Status ==="
    snow sql -q "SELECT TABLE_TYPE, TABLE_NAME FROM ANALYTICS_DEV_DB.INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = 'COCO_TRACKING' ORDER BY TABLE_TYPE, TABLE_NAME;" -c "$CONNECTION" --warehouse INGEST
}

case "${1:-}" in
    build)         cmd_build ;;
    test)          cmd_test ;;
    run-dashboard) cmd_run_dashboard ;;
    deploy)        cmd_deploy ;;
    validate)      cmd_validate ;;
    status)        cmd_status ;;
    *)             usage ;;
esac
