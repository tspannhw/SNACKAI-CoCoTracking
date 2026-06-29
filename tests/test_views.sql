-- ============================================================================
-- CoCo Usage Tracking System: View Validation Tests
-- ============================================================================
-- Run with: ./manage.sh test
-- Or directly: snow sql -f tests/test_views.sql -c "$SNOW_CONNECTION" --warehouse INGEST
--
-- Each test returns PASS/FAIL with a descriptive test name.
-- A healthy deployment should show all PASS results.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- TEST GROUP: Core Views - Data Existence
-- ----------------------------------------------------------------------------

-- Test: VW_COCO_USAGE_UNIFIED returns data
SELECT CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END AS test_result,
       'VW_COCO_USAGE_UNIFIED has data' AS test_name,
       COUNT(*) AS row_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED;

-- Test: VW_COCO_QUERY_ACTIVITY returns data
SELECT CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END AS test_result,
       'VW_COCO_QUERY_ACTIVITY has data' AS test_name,
       COUNT(*) AS row_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_QUERY_ACTIVITY;

-- Test: DT_DAILY_SUMMARY returns data
SELECT CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END AS test_result,
       'DT_DAILY_SUMMARY has data' AS test_name,
       COUNT(*) AS row_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_DAILY_SUMMARY;

-- Test: DT_USER_DAILY_METRICS returns data
SELECT CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END AS test_result,
       'DT_USER_DAILY_METRICS has data' AS test_name,
       COUNT(*) AS row_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_USER_DAILY_METRICS;

-- ----------------------------------------------------------------------------
-- TEST GROUP: Analytics Views - Data Existence
-- ----------------------------------------------------------------------------

-- Test: VW_COST_MODEL_BREAKDOWN returns data
SELECT CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END AS test_result,
       'VW_COST_MODEL_BREAKDOWN has data' AS test_name,
       COUNT(*) AS row_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COST_MODEL_BREAKDOWN;

-- Test: VW_USER_LEADERBOARD returns data
SELECT CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END AS test_result,
       'VW_USER_LEADERBOARD has data' AS test_name,
       COUNT(*) AS row_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_USER_LEADERBOARD;

-- Test: VW_WEEKLY_TRENDS returns data
SELECT CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END AS test_result,
       'VW_WEEKLY_TRENDS has data' AS test_name,
       COUNT(*) AS row_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_WEEKLY_TRENDS;

-- Test: VW_MONTHLY_ROLLUP returns data
SELECT CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END AS test_result,
       'VW_MONTHLY_ROLLUP has data' AS test_name,
       COUNT(*) AS row_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_MONTHLY_ROLLUP;

-- Test: VW_HOURLY_HEATMAP returns data
SELECT CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END AS test_result,
       'VW_HOURLY_HEATMAP has data' AS test_name,
       COUNT(*) AS row_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_HOURLY_HEATMAP;

-- Test: VW_SESSION_DURATION_STATS returns data
SELECT CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END AS test_result,
       'VW_SESSION_DURATION_STATS has data' AS test_name,
       COUNT(*) AS row_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_SESSION_DURATION_STATS;

-- Test: VW_ADOPTION_FUNNEL returns data
SELECT CASE WHEN COUNT(*) > 0 THEN 'PASS' ELSE 'FAIL' END AS test_result,
       'VW_ADOPTION_FUNNEL has data' AS test_name,
       COUNT(*) AS row_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_ADOPTION_FUNNEL;

-- ----------------------------------------------------------------------------
-- TEST GROUP: Unified View - Source Integrity
-- ----------------------------------------------------------------------------

-- Test: Unified view contains expected source values
SELECT CASE
         WHEN COUNT(DISTINCT source) >= 1 THEN 'PASS'
         ELSE 'FAIL'
       END AS test_result,
       'VW_COCO_USAGE_UNIFIED has valid source values' AS test_name,
       LISTAGG(DISTINCT source, ', ') WITHIN GROUP (ORDER BY source) AS sources_found
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED
WHERE source IN ('CLI', 'DESKTOP', 'SNOWSIGHT');

-- Test: Unified view has no NULL user names
SELECT CASE
         WHEN COUNT(*) = 0 THEN 'PASS'
         ELSE 'FAIL'
       END AS test_result,
       'VW_COCO_USAGE_UNIFIED has no NULL user_name' AS test_name,
       COUNT(*) AS null_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED
WHERE user_name IS NULL;

-- Test: Unified view has no NULL timestamps
SELECT CASE
         WHEN COUNT(*) = 0 THEN 'PASS'
         ELSE 'FAIL'
       END AS test_result,
       'VW_COCO_USAGE_UNIFIED has no NULL event_timestamp' AS test_name,
       COUNT(*) AS null_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED
WHERE event_timestamp IS NULL;

-- Test: Unified view has no negative credits
SELECT CASE
         WHEN COUNT(*) = 0 THEN 'PASS'
         ELSE 'FAIL'
       END AS test_result,
       'VW_COCO_USAGE_UNIFIED has no negative credits' AS test_name,
       COUNT(*) AS negative_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED
WHERE credits_used < 0;

-- ----------------------------------------------------------------------------
-- TEST GROUP: Aggregation Consistency
-- ----------------------------------------------------------------------------

-- Test: Daily summary credits match unified view totals (within 1% tolerance)
SELECT CASE
         WHEN ABS(COALESCE(dt.total_credits, 0) - COALESCE(vw.total_credits, 0)) 
              <= GREATEST(COALESCE(vw.total_credits, 0) * 0.01, 0.001)
         THEN 'PASS'
         ELSE 'FAIL'
       END AS test_result,
       'DT_DAILY_SUMMARY credits match unified view (last 7 days)' AS test_name,
       COALESCE(dt.total_credits, 0) AS dt_credits,
       COALESCE(vw.total_credits, 0) AS vw_credits
FROM (
    SELECT SUM(credits_used) AS total_credits
    FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_DAILY_SUMMARY
    WHERE usage_date >= DATEADD('day', -7, CURRENT_DATE())
) dt
CROSS JOIN (
    SELECT SUM(credits_used) AS total_credits
    FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED
    WHERE event_timestamp >= DATEADD('day', -7, CURRENT_DATE())
) vw;

-- Test: Model breakdown credits sum matches unified total (last 7 days)
SELECT CASE
         WHEN ABS(COALESCE(model.total_credits, 0) - COALESCE(unified.total_credits, 0))
              <= GREATEST(COALESCE(unified.total_credits, 0) * 0.01, 0.001)
         THEN 'PASS'
         ELSE 'FAIL'
       END AS test_result,
       'VW_COST_MODEL_BREAKDOWN credits sum matches unified total' AS test_name,
       COALESCE(model.total_credits, 0) AS model_credits,
       COALESCE(unified.total_credits, 0) AS unified_credits
FROM (
    SELECT SUM(total_credits) AS total_credits
    FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COST_MODEL_BREAKDOWN
) model
CROSS JOIN (
    SELECT SUM(credits_used) AS total_credits
    FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED
) unified;

-- ----------------------------------------------------------------------------
-- TEST GROUP: Leaderboard Integrity
-- ----------------------------------------------------------------------------

-- Test: User leaderboard has rank values
SELECT CASE
         WHEN MIN(rank) = 1 AND MAX(rank) = COUNT(*)
         THEN 'PASS'
         ELSE 'FAIL'
       END AS test_result,
       'VW_USER_LEADERBOARD has contiguous ranks starting at 1' AS test_name,
       MIN(rank) AS min_rank,
       MAX(rank) AS max_rank,
       COUNT(*) AS user_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_USER_LEADERBOARD;

-- Test: Leaderboard ranks are unique (no ties without handling)
SELECT CASE
         WHEN COUNT(*) = COUNT(DISTINCT rank) THEN 'PASS'
         ELSE 'FAIL'
       END AS test_result,
       'VW_USER_LEADERBOARD has unique ranks' AS test_name,
       COUNT(*) AS total_rows,
       COUNT(DISTINCT rank) AS distinct_ranks
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_USER_LEADERBOARD;

-- ----------------------------------------------------------------------------
-- TEST GROUP: Weekly Trends Calculations
-- ----------------------------------------------------------------------------

-- Test: Weekly trends has WoW (week-over-week) calculations
SELECT CASE
         WHEN COUNT(*) > 0 THEN 'PASS'
         ELSE 'FAIL'
       END AS test_result,
       'VW_WEEKLY_TRENDS has WoW growth data' AS test_name,
       COUNT(*) AS weeks_with_wow
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_WEEKLY_TRENDS
WHERE wow_growth_pct IS NOT NULL;

-- Test: Weekly trends dates are aligned to week boundaries
SELECT CASE
         WHEN COUNT(*) = 0 THEN 'PASS'
         ELSE 'FAIL'
       END AS test_result,
       'VW_WEEKLY_TRENDS week_start is always a Monday' AS test_name,
       COUNT(*) AS non_monday_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_WEEKLY_TRENDS
WHERE DAYOFWEEK(week_start) != 1;

-- ----------------------------------------------------------------------------
-- TEST GROUP: Data Freshness
-- ----------------------------------------------------------------------------

-- Test: Most recent data is within expected latency (4 hours)
SELECT CASE
         WHEN DATEDIFF('hour', MAX(event_timestamp), CURRENT_TIMESTAMP()) <= 4
         THEN 'PASS'
         ELSE 'WARN'
       END AS test_result,
       'VW_COCO_USAGE_UNIFIED data is fresh (within 4 hours)' AS test_name,
       MAX(event_timestamp) AS latest_record,
       DATEDIFF('minute', MAX(event_timestamp), CURRENT_TIMESTAMP()) AS minutes_stale
FROM ANALYTICS_DEV_DB.COCO_TRACKING.VW_COCO_USAGE_UNIFIED;

-- Test: Daily summary covers today or yesterday
SELECT CASE
         WHEN MAX(usage_date) >= DATEADD('day', -1, CURRENT_DATE())
         THEN 'PASS'
         ELSE 'WARN'
       END AS test_result,
       'DT_DAILY_SUMMARY covers recent dates' AS test_name,
       MAX(usage_date) AS latest_date,
       DATEDIFF('day', MAX(usage_date), CURRENT_DATE()) AS days_behind
FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_DAILY_SUMMARY;

-- ----------------------------------------------------------------------------
-- TEST GROUP: Budget Table
-- ----------------------------------------------------------------------------

-- Test: USER_BUDGETS table exists and has schema
SELECT CASE
         WHEN COUNT(*) >= 0 THEN 'PASS'
         ELSE 'FAIL'
       END AS test_result,
       'USER_BUDGETS table is accessible' AS test_name,
       COUNT(*) AS configured_users
FROM ANALYTICS_DEV_DB.COCO_TRACKING.USER_BUDGETS;

-- Test: Budget limits are positive values
SELECT CASE
         WHEN COUNT(*) = 0 THEN 'PASS'
         ELSE 'FAIL'
       END AS test_result,
       'USER_BUDGETS has no zero/negative limits' AS test_name,
       COUNT(*) AS invalid_count
FROM ANALYTICS_DEV_DB.COCO_TRACKING.USER_BUDGETS
WHERE daily_credit_limit <= 0;

-- ============================================================================
-- SUMMARY
-- ============================================================================
-- Expected: All tests return PASS
-- WARN results indicate data latency (acceptable for ACCOUNT_USAGE sources)
-- FAIL results indicate a deployment or data issue that needs investigation
-- ============================================================================
