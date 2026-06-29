/*=============================================================================
  03_dynamic_tables.sql
  CoCo Usage Tracking - Aggregated Views (DT prefix for semantic view compat)
  
  Schema: ANALYTICS_DEV_DB.COCO_TRACKING
  Warehouse: INGEST
  Source: ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED
  
  NOTE: These are implemented as views rather than Dynamic Tables because
  ACCOUNT_USAGE views are secure views that cannot be referenced by DTs.
  The DT_ prefix is retained for API compatibility with the semantic view
  and agent that reference these objects.
=============================================================================*/

USE SCHEMA ANALYTICS_DEV_DB.COCO_TRACKING;

-------------------------------------------------------------------------------
-- DT_DAILY_SUMMARY
-- Aggregates daily usage by source (CLI, Desktop, Snowsight).
-------------------------------------------------------------------------------
CREATE OR REPLACE VIEW ANALYTICS_DEV_DB.COCO_TRACKING.DT_DAILY_SUMMARY
    COMMENT = 'Daily aggregated CoCo usage metrics by source'
AS
SELECT
    usage_date,
    source,
    COUNT(*)                                                    AS total_requests,
    COUNT(DISTINCT user_name)                                   AS unique_users,
    SUM(token_credits)                                          AS total_credits,
    SUM(tokens)                                                 AS total_tokens,
    SUM(cost_usd)                                               AS total_cost_usd,
    ROUND(SUM(token_credits) / NULLIF(COUNT(*), 0), 6)          AS avg_credits_per_request,
    MAX(token_credits)                                          AS max_single_request_credits
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED
GROUP BY usage_date, source;

-------------------------------------------------------------------------------
-- DT_USER_DAILY_METRICS
-- Per-user daily metrics including session duration estimation.
-------------------------------------------------------------------------------
CREATE OR REPLACE VIEW ANALYTICS_DEV_DB.COCO_TRACKING.DT_USER_DAILY_METRICS
    COMMENT = 'Per-user daily CoCo usage metrics with session duration estimation'
AS
SELECT
    usage_date,
    user_name,
    source,
    COUNT(*)                                                    AS request_count,
    SUM(token_credits)                                          AS total_credits,
    SUM(tokens)                                                 AS total_tokens,
    SUM(cost_usd)                                               AS cost_usd,
    MIN(usage_time)                                             AS first_request_time,
    MAX(usage_time)                                             AS last_request_time,
    ROUND(
        DATEDIFF('second', MIN(usage_time), MAX(usage_time)) / 3600.0,
        2
    )                                                           AS session_hours
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED
GROUP BY usage_date, user_name, source;
