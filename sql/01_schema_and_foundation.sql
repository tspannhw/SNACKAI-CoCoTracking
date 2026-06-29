-- =============================================================================
-- Cortex Code (CoCo) Usage Tracking - Schema & Foundation
-- =============================================================================
-- Creates the COCO_TRACKING schema, notification integrations, unified usage
-- view, resource monitor, and budget/alert tables.
-- Credit rate: $2.00/credit (flat AI credit pricing effective 2026-04-01)
-- =============================================================================

USE WAREHOUSE INGEST;

-- -----------------------------------------------------------------------------
-- 1. Schema
-- -----------------------------------------------------------------------------
CREATE OR REPLACE SCHEMA ANALYTICS_DEV_DB.COCO_TRACKING
    COMMENT = 'Cortex Code usage tracking - credits, costs, alerts, budgets, and reporting';

USE SCHEMA ANALYTICS_DEV_DB.COCO_TRACKING;

-- -----------------------------------------------------------------------------
-- 2. Notification Integrations
-- -----------------------------------------------------------------------------
CREATE OR REPLACE NOTIFICATION INTEGRATION COCO_EMAIL_NOTIFICATION
    TYPE = EMAIL
    ENABLED = TRUE
    COMMENT = 'Email notifications for CoCo usage alerts and reports';

CREATE OR REPLACE NOTIFICATION INTEGRATION COCO_SLACK_NOTIFICATION
    TYPE = WEBHOOK
    ENABLED = TRUE
    WEBHOOK_URL = '<SLACK_WEBHOOK_URL>'  -- Set via: ALTER NOTIFICATION INTEGRATION ... SET WEBHOOK_URL = '...'
    COMMENT = 'Slack webhook for CoCo usage alerts (#edge-alerts)';

-- -----------------------------------------------------------------------------
-- 3. Unified Usage View (CLI + Desktop + Snowsight)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED
    COMMENT = 'Union of all three CoCo usage sources with derived cost and time columns'
AS
WITH raw_usage AS (
    SELECT
        USER_ID,
        USER_NAME,
        USER_TAGS,
        REQUEST_ID,
        PARENT_REQUEST_ID,
        USAGE_TIME,
        TOKEN_CREDITS,
        TOKENS,
        TOKENS_GRANULAR,
        CREDITS_GRANULAR,
        METADATA,
        'CLI' AS source
    FROM SNOWFLAKE.ACCOUNT_USAGE.CORTEX_CODE_CLI_USAGE_HISTORY

    UNION ALL

    SELECT
        USER_ID,
        USER_NAME,
        USER_TAGS,
        REQUEST_ID,
        PARENT_REQUEST_ID,
        USAGE_TIME,
        TOKEN_CREDITS,
        TOKENS,
        TOKENS_GRANULAR,
        CREDITS_GRANULAR,
        METADATA,
        'DESKTOP' AS source
    FROM SNOWFLAKE.ACCOUNT_USAGE.CORTEX_CODE_DESKTOP_USAGE_HISTORY

    UNION ALL

    SELECT
        USER_ID,
        USER_NAME,
        USER_TAGS,
        REQUEST_ID,
        PARENT_REQUEST_ID,
        USAGE_TIME,
        TOKEN_CREDITS,
        TOKENS,
        TOKENS_GRANULAR,
        CREDITS_GRANULAR,
        METADATA,
        'SNOWSIGHT' AS source
    FROM SNOWFLAKE.ACCOUNT_USAGE.CORTEX_CODE_SNOWSIGHT_USAGE_HISTORY
)
SELECT
    USER_ID,
    USER_NAME,
    USER_TAGS,
    REQUEST_ID,
    PARENT_REQUEST_ID,
    USAGE_TIME,
    TOKEN_CREDITS,
    TOKENS,
    TOKENS_GRANULAR,
    CREDITS_GRANULAR,
    METADATA,
    source,
    TOKEN_CREDITS * 2.00 AS cost_usd,
    DATE_TRUNC('day', USAGE_TIME)::DATE AS usage_date,
    DATE_TRUNC('hour', USAGE_TIME) AS usage_hour,
    COALESCE(OBJECT_KEYS(TOKENS_GRANULAR)[0]::VARCHAR, 'unknown') AS model_name,
    METADATA:inference_region::VARCHAR AS inference_region,
    METADATA:role_id::VARCHAR AS role_id,
    METADATA:role_name::VARCHAR AS role_name
FROM raw_usage;

-- -----------------------------------------------------------------------------
-- 4. Resource Monitor
-- -----------------------------------------------------------------------------
CREATE OR REPLACE RESOURCE MONITOR COCO_AI_CREDIT_MONITOR
    WITH
        CREDIT_QUOTA = 500
        FREQUENCY = MONTHLY
        START_TIMESTAMP = IMMEDIATELY
        NOTIFY_USERS = ('TSPANN')
    TRIGGERS
        ON 50 PERCENT DO NOTIFY
        ON 75 PERCENT DO NOTIFY
        ON 90 PERCENT DO NOTIFY
        ON 100 PERCENT DO SUSPEND;

-- -----------------------------------------------------------------------------
-- 5. User Budgets Table
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE ANALYTICS_DEV_DB.COCO_TRACKING.USER_BUDGETS (
    user_name               VARCHAR         NOT NULL PRIMARY KEY,
    daily_credit_limit      NUMBER(10,2)    DEFAULT 50,
    weekly_credit_limit     NUMBER(10,2)    DEFAULT 250,
    monthly_credit_limit    NUMBER(10,2)    DEFAULT 1000,
    alert_threshold_pct     NUMBER(5,2)     DEFAULT 80,
    is_active               BOOLEAN         DEFAULT TRUE,
    created_at              TIMESTAMP_LTZ   DEFAULT CURRENT_TIMESTAMP(),
    updated_at              TIMESTAMP_LTZ   DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Per-user credit budget limits and alert thresholds';

-- -----------------------------------------------------------------------------
-- 6. Cost Alerts Log Table
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE ANALYTICS_DEV_DB.COCO_TRACKING.COST_ALERTS_LOG (
    alert_id        NUMBER          AUTOINCREMENT,
    alert_type      VARCHAR         NOT NULL,
    alert_level     VARCHAR         NOT NULL,
    user_name       VARCHAR,
    source          VARCHAR,
    threshold_value NUMBER(10,4),
    actual_value    NUMBER(10,4),
    alert_message   VARCHAR,
    notified_slack  BOOLEAN         DEFAULT FALSE,
    notified_email  BOOLEAN         DEFAULT FALSE,
    created_at      TIMESTAMP_LTZ   DEFAULT CURRENT_TIMESTAMP()
)
COMMENT = 'Audit log of all CoCo cost alerts triggered';

-- -----------------------------------------------------------------------------
-- 7. Daily Reports Table
-- -----------------------------------------------------------------------------
CREATE OR REPLACE TABLE ANALYTICS_DEV_DB.COCO_TRACKING.DAILY_REPORTS (
    report_id               NUMBER              AUTOINCREMENT,
    report_date             DATE                NOT NULL,
    report_type             VARCHAR             NOT NULL,
    total_requests          NUMBER,
    total_credits           NUMBER(12,6),
    total_tokens            NUMBER,
    total_cost_usd          NUMBER(10,2),
    unique_users            NUMBER,
    report_html             VARCHAR(16777216),
    report_markdown         VARCHAR(16777216),
    top_users_json          VARIANT,
    model_breakdown_json    VARIANT,
    source_breakdown_json   VARIANT,
    generated_at            TIMESTAMP_LTZ       DEFAULT CURRENT_TIMESTAMP(),
    sent_at                 TIMESTAMP_LTZ,
    sent_to                 VARCHAR
)
COMMENT = 'Generated daily/weekly/monthly usage reports';

-- -----------------------------------------------------------------------------
-- 8. Default Budget Rows
-- -----------------------------------------------------------------------------
INSERT INTO ANALYTICS_DEV_DB.COCO_TRACKING.USER_BUDGETS
    (user_name, daily_credit_limit, weekly_credit_limit, monthly_credit_limit, alert_threshold_pct, is_active)
VALUES
    ('TSPANN',    100, 500, 2000, 80, TRUE),
    ('KAFKAGUY',  100, 500, 2000, 80, TRUE);
