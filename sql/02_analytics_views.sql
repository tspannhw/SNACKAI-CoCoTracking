-- =============================================================================
-- Cortex Code (CoCo) Usage Tracking - Analytics Views
-- =============================================================================
-- Seven analytical views for hourly/daily/weekly/monthly rollups, user
-- leaderboard, model cost breakdown, and CoCo-executed query activity.
-- Credit rate: $2.00/credit (flat AI credit pricing effective 2026-04-01)
-- =============================================================================

USE WAREHOUSE INGEST;
USE SCHEMA ANALYTICS_DEV_DB.COCO_TRACKING;

-- -----------------------------------------------------------------------------
-- 1. VW_USAGE_HOURLY - Hourly aggregation of CoCo usage
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW ANALYTICS_DEV_DB.COCO_TRACKING.VW_USAGE_HOURLY
    COMMENT = 'Hourly usage aggregation with day-of-week and hour-of-day for pattern analysis'
AS
SELECT
    usage_hour,
    usage_date,
    HOUR(usage_time)                AS hour_of_day,
    DAYNAME(usage_time)             AS day_of_week,
    source,
    user_name,
    COUNT(*)                        AS request_count,
    SUM(token_credits)              AS total_credits,
    SUM(tokens)                     AS total_tokens,
    SUM(token_credits) * 2.00       AS cost_usd,
    COUNT(DISTINCT user_id)         AS unique_users
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED
GROUP BY 1, 2, 3, 4, 5, 6;

-- -----------------------------------------------------------------------------
-- 2. VW_USAGE_DAILY - Daily rollup by source, user, and model
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW ANALYTICS_DEV_DB.COCO_TRACKING.VW_USAGE_DAILY
    COMMENT = 'Daily usage rollup by source, user, and model with first/last request times'
AS
SELECT
    usage_date,
    source,
    user_name,
    model_name,
    COUNT(*)                        AS request_count,
    SUM(token_credits)              AS total_credits,
    SUM(tokens)                     AS total_tokens,
    SUM(token_credits) * 2.00       AS cost_usd,
    MIN(usage_time)                 AS first_request,
    MAX(usage_time)                 AS last_request
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED
GROUP BY 1, 2, 3, 4;

-- -----------------------------------------------------------------------------
-- 3. VW_USAGE_WEEKLY - Weekly summary with week-over-week change
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW ANALYTICS_DEV_DB.COCO_TRACKING.VW_USAGE_WEEKLY
    COMMENT = 'Weekly usage summary with WoW credit change percentage'
AS
WITH weekly_agg AS (
    SELECT
        DATE_TRUNC('week', usage_date)::DATE    AS week_start,
        source,
        COUNT(*)                                AS request_count,
        SUM(token_credits)                      AS total_credits,
        SUM(token_credits) * 2.00               AS cost_usd,
        COUNT(DISTINCT user_name)               AS unique_users,
        COUNT(DISTINCT usage_date)              AS active_days
    FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED
    GROUP BY 1, 2
)
SELECT
    week_start,
    source,
    request_count,
    total_credits,
    cost_usd,
    unique_users,
    active_days,
    LAG(total_credits) OVER (PARTITION BY source ORDER BY week_start) AS prev_week_credits,
    ROUND(
        (total_credits - LAG(total_credits) OVER (PARTITION BY source ORDER BY week_start))
        / NULLIF(LAG(total_credits) OVER (PARTITION BY source ORDER BY week_start), 0)
        * 100,
        1
    ) AS wow_change_pct
FROM weekly_agg;

-- -----------------------------------------------------------------------------
-- 4. VW_USAGE_MONTHLY - Monthly summary with average daily credits
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW ANALYTICS_DEV_DB.COCO_TRACKING.VW_USAGE_MONTHLY
    COMMENT = 'Monthly usage summary with average daily credits and per-request cost'
AS
SELECT
    DATE_TRUNC('month', usage_date)::DATE       AS usage_month,
    source,
    COUNT(*)                                    AS total_requests,
    COUNT(DISTINCT user_name)                   AS unique_users,
    SUM(token_credits)                          AS total_credits,
    SUM(tokens)                                 AS total_tokens,
    SUM(token_credits) * 2.00                   AS cost_usd,
    SUM(token_credits) / GREATEST(
        DATEDIFF('day',
            DATE_TRUNC('month', usage_date)::DATE,
            LEAST(DATEADD('month', 1, DATE_TRUNC('month', usage_date)::DATE), CURRENT_DATE())
        ), 1
    )                                           AS avg_daily_credits,
    SUM(token_credits) / NULLIF(COUNT(*), 0)    AS avg_credits_per_request
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED
GROUP BY 1, 2;

-- -----------------------------------------------------------------------------
-- 5. VW_USER_LEADERBOARD - Per-user totals with rank and primary source
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW ANALYTICS_DEV_DB.COCO_TRACKING.VW_USER_LEADERBOARD
    COMMENT = 'User leaderboard ranked by total credits consumed with primary source identification'
AS
WITH user_source_credits AS (
    SELECT
        user_name,
        source,
        SUM(token_credits) AS source_credits
    FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED
    GROUP BY 1, 2
    QUALIFY ROW_NUMBER() OVER (PARTITION BY user_name ORDER BY source_credits DESC) = 1
),
user_totals AS (
    SELECT
        u.user_name,
        COUNT(*)                        AS total_requests,
        SUM(u.token_credits)            AS total_credits,
        SUM(u.tokens)                   AS total_tokens,
        SUM(u.token_credits) * 2.00     AS total_cost_usd,
        MIN(u.usage_time)               AS first_usage,
        MAX(u.usage_time)               AS last_usage,
        COUNT(DISTINCT u.usage_date)    AS active_days
    FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED u
    GROUP BY 1
)
SELECT
    ut.user_name,
    su.email                            AS user_email,
    usc.source                          AS primary_source,
    ut.total_requests,
    ut.total_credits,
    ut.total_tokens,
    ut.total_cost_usd,
    ut.first_usage,
    ut.last_usage,
    ut.active_days,
    ut.total_credits / NULLIF(ut.active_days, 0) AS avg_daily_credits,
    RANK() OVER (ORDER BY ut.total_credits DESC) AS rank
FROM user_totals ut
LEFT JOIN user_source_credits usc
    ON ut.user_name = usc.user_name
LEFT JOIN SNOWFLAKE.ACCOUNT_USAGE.USERS su
    ON ut.user_name = su.name;

-- -----------------------------------------------------------------------------
-- 6. VW_MODEL_COST_BREAKDOWN - Model-level token and credit breakdown
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW ANALYTICS_DEV_DB.COCO_TRACKING.VW_MODEL_COST_BREAKDOWN
    COMMENT = 'Per-model token and credit breakdown from granular usage objects'
AS
SELECT
    DATE_TRUNC('day', u.usage_time)::DATE   AS usage_date,
    c.key::VARCHAR                          AS model_name,
    u.source,
    COUNT(*)                                AS request_count,
    SUM(t.value:input::NUMBER)              AS tokens_input,
    SUM(t.value:output::NUMBER)             AS tokens_output,
    SUM(t.value:cache_read_input::NUMBER)   AS tokens_cache_read,
    SUM(t.value:cache_write_input::NUMBER)  AS tokens_cache_write,
    SUM(c.value:input::NUMBER)              AS credits_input,
    SUM(c.value:output::NUMBER)             AS credits_output,
    SUM(c.value:cache_read_input::NUMBER)   AS credits_cache_read,
    SUM(c.value:cache_write_input::NUMBER)  AS credits_cache_write,
    SUM(
        COALESCE(c.value:input::NUMBER, 0)
        + COALESCE(c.value:output::NUMBER, 0)
        + COALESCE(c.value:cache_read_input::NUMBER, 0)
        + COALESCE(c.value:cache_write_input::NUMBER, 0)
    )                                       AS total_credits,
    SUM(
        COALESCE(c.value:input::NUMBER, 0)
        + COALESCE(c.value:output::NUMBER, 0)
        + COALESCE(c.value:cache_read_input::NUMBER, 0)
        + COALESCE(c.value:cache_write_input::NUMBER, 0)
    ) * 2.00                                AS cost_usd
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED u,
    LATERAL FLATTEN(input => u.credits_granular) c,
    LATERAL FLATTEN(input => u.tokens_granular) t
WHERE c.key = t.key
GROUP BY 1, 2, 3;

-- -----------------------------------------------------------------------------
-- 7. VW_COCO_QUERY_ACTIVITY - Queries executed by CoCo (via query_tag)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_QUERY_ACTIVITY
    COMMENT = 'Queries executed by Cortex Code identified via query_tag metadata'
AS
SELECT
    DATE(start_time)                                        AS query_date,
    user_name,
    TRY_PARSE_JSON(query_tag):app::VARCHAR                  AS coco_app,
    TRY_PARSE_JSON(query_tag):APP_VERSION::VARCHAR          AS coco_version,
    TRY_PARSE_JSON(query_tag):request_id::VARCHAR           AS request_id,
    query_type,
    execution_status,
    total_elapsed_time                                      AS total_elapsed_time_ms,
    rows_produced,
    warehouse_name,
    LEFT(query_text, 500)                                   AS query_text_preview
FROM SNOWFLAKE.ACCOUNT_USAGE.QUERY_HISTORY
WHERE QUERY_TAG LIKE '%cortex_code%'
    AND START_TIME >= DATEADD('day', -90, CURRENT_TIMESTAMP())
ORDER BY start_time DESC;
