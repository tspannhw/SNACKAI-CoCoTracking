/*
 * 05_semantic_view.sql
 * CoCo Usage Analytics Semantic View
 *
 * Enables natural language queries via Cortex Analyst against CoCo usage data.
 * Covers daily aggregates and per-user metrics with verified queries, synonyms,
 * and pre-built filters for common time ranges and source breakdowns.
 *
 * Dependencies:
 *   - ANALYTICS_DEV_DB.COCO_TRACKING.DT_DAILY_SUMMARY
 *   - ANALYTICS_DEV_DB.COCO_TRACKING.DT_USER_DAILY_METRICS
 *
 * Credit rate: $2.00/credit
 */

-- =============================================================================
-- Semantic View: SV_COCO_USAGE_ANALYTICS
-- =============================================================================
CREATE OR REPLACE SEMANTIC VIEW ANALYTICS_DEV_DB.COCO_TRACKING.SV_COCO_USAGE_ANALYTICS
  COMMENT = 'Cortex Code usage analytics - tracks credits, costs, requests, and user activity across CLI, Desktop, and Snowsight'
  AS $$
tables:
  - name: daily_summary
    base_table:
      database: ANALYTICS_DEV_DB
      schema: COCO_TRACKING
      table: DT_DAILY_SUMMARY
    primary_key:
      columns:
        - usage_date
        - source
    dimensions:
      - name: usage_date
        expr: "usage_date"
        description: "Date of aggregated usage metrics"
        synonyms:
          - "date"
          - "day"
          - "report date"
        data_type: DATE
      - name: source
        expr: "source"
        description: "CoCo access channel: CLI (command line), DESKTOP (CoCo Desktop app), or SNOWSIGHT (browser UI)"
        synonyms:
          - "channel"
          - "interface"
          - "client"
          - "access method"
        data_type: VARCHAR
    time_dimensions:
      - name: usage_date
        expr: "usage_date"
        description: "Usage date for time-based analysis"
        data_type: DATE
        type: date
        granularities:
          - day
          - week
          - month
          - quarter
          - year
    measures:
      - name: total_requests
        expr: "total_requests"
        description: "Total number of CoCo requests (prompts sent)"
        synonyms:
          - "requests"
          - "prompts"
          - "queries"
          - "interactions"
        aggregation: SUM
        data_type: NUMBER
      - name: unique_users
        expr: "unique_users"
        description: "Count of distinct users active on a given day (DAU)"
        synonyms:
          - "DAU"
          - "daily active users"
          - "active users"
          - "user count"
        aggregation: SUM
        data_type: NUMBER
      - name: total_credits
        expr: "total_credits"
        description: "Total Cortex credits consumed"
        synonyms:
          - "credits"
          - "credit usage"
          - "consumption"
        aggregation: SUM
        data_type: NUMBER
      - name: total_tokens
        expr: "total_tokens"
        description: "Total LLM tokens processed (input + output)"
        synonyms:
          - "tokens"
          - "token count"
        aggregation: SUM
        data_type: NUMBER
      - name: total_cost_usd
        expr: "total_cost_usd"
        description: "Cost in USD at $2.00/credit"
        synonyms:
          - "cost"
          - "spend"
          - "expense"
          - "dollars"
          - "USD"
          - "money spent"
        aggregation: SUM
        data_type: NUMBER
      - name: avg_credits_per_request
        expr: "avg_credits_per_request"
        description: "Average credits consumed per individual request"
        synonyms:
          - "credits per request"
          - "cost per request"
          - "efficiency"
        aggregation: AVG
        data_type: NUMBER
      - name: max_single_request_credits
        expr: "max_single_request_credits"
        description: "Maximum credits consumed by a single request in the period"
        synonyms:
          - "max request cost"
          - "largest request"
          - "most expensive request"
        aggregation: MAX
        data_type: NUMBER

  - name: user_metrics
    base_table:
      database: ANALYTICS_DEV_DB
      schema: COCO_TRACKING
      table: DT_USER_DAILY_METRICS
    primary_key:
      columns:
        - usage_date
        - user_name
        - source
    dimensions:
      - name: usage_date
        expr: "usage_date"
        description: "Date of user-level usage metrics"
        synonyms:
          - "date"
          - "day"
        data_type: DATE
      - name: user_name
        expr: "user_name"
        description: "Snowflake username of the CoCo user"
        synonyms:
          - "user"
          - "username"
          - "person"
          - "team member"
          - "developer"
        data_type: VARCHAR
      - name: source
        expr: "source"
        description: "CoCo access channel: CLI, DESKTOP, or SNOWSIGHT"
        synonyms:
          - "channel"
          - "interface"
          - "client"
        data_type: VARCHAR
    time_dimensions:
      - name: usage_date
        expr: "usage_date"
        description: "Usage date for user-level time-based analysis"
        data_type: DATE
        type: date
        granularities:
          - day
          - week
          - month
          - quarter
          - year
    measures:
      - name: request_count
        expr: "request_count"
        description: "Number of CoCo requests made by this user"
        synonyms:
          - "requests"
          - "prompts"
          - "user requests"
        aggregation: SUM
        data_type: NUMBER
      - name: total_credits
        expr: "total_credits"
        description: "Credits consumed by this user"
        synonyms:
          - "credits"
          - "user credits"
          - "consumption"
        aggregation: SUM
        data_type: NUMBER
      - name: total_tokens
        expr: "total_tokens"
        description: "Tokens processed for this user"
        synonyms:
          - "tokens"
          - "user tokens"
        aggregation: SUM
        data_type: NUMBER
      - name: cost_usd
        expr: "cost_usd"
        description: "Cost in USD for this user at $2.00/credit"
        synonyms:
          - "user cost"
          - "user spend"
          - "dollars"
        aggregation: SUM
        data_type: NUMBER
      - name: session_hours
        expr: "session_hours"
        description: "Total hours spent in CoCo sessions by this user"
        synonyms:
          - "hours"
          - "time spent"
          - "session time"
          - "usage hours"
        aggregation: SUM
        data_type: NUMBER

relationships:
  - left_table: daily_summary
    right_table: user_metrics
    join_type: one_to_many
    relationship_columns:
      - left_column: usage_date
        right_column: usage_date
      - left_column: source
        right_column: source

filters:
  - name: source_is_cli
    expr: "source = 'CLI'"
    description: "Filter to CLI usage only"
    synonyms:
      - "CLI only"
      - "command line"
  - name: source_is_snowsight
    expr: "source = 'SNOWSIGHT'"
    description: "Filter to Snowsight (browser UI) usage only"
    synonyms:
      - "Snowsight only"
      - "browser"
      - "web UI"
  - name: source_is_desktop
    expr: "source = 'DESKTOP'"
    description: "Filter to CoCo Desktop app usage only"
    synonyms:
      - "Desktop only"
      - "desktop app"
  - name: last_7_days
    expr: "usage_date >= DATEADD('day', -7, CURRENT_DATE())"
    description: "Last 7 days of usage data"
    synonyms:
      - "past week"
      - "this week"
      - "recent"
  - name: last_30_days
    expr: "usage_date >= DATEADD('day', -30, CURRENT_DATE())"
    description: "Last 30 days of usage data"
    synonyms:
      - "past month"
      - "last month"
  - name: this_month
    expr: "usage_date >= DATE_TRUNC('month', CURRENT_DATE())"
    description: "Current calendar month"
    synonyms:
      - "MTD"
      - "month to date"
  - name: this_quarter
    expr: "usage_date >= DATE_TRUNC('quarter', CURRENT_DATE())"
    description: "Current calendar quarter"
    synonyms:
      - "QTD"
      - "quarter to date"

verified_queries:
  - name: "total_cost_this_month"
    question: "What is the total CoCo cost this month?"
    sql: "SELECT SUM(total_cost_usd) AS total_cost FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_DAILY_SUMMARY WHERE usage_date >= DATE_TRUNC('month', CURRENT_DATE())"
    verified_at: "2026-06-25"
    verified_by: "tspann"
  - name: "daily_requests_this_week"
    question: "How many requests per day this week?"
    sql: "SELECT usage_date, SUM(total_requests) AS requests FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_DAILY_SUMMARY WHERE usage_date >= DATE_TRUNC('week', CURRENT_DATE()) GROUP BY 1 ORDER BY 1"
    verified_at: "2026-06-25"
    verified_by: "tspann"
  - name: "top_users_by_credits"
    question: "Who are the top users by credits?"
    sql: "SELECT user_name, SUM(total_credits) AS credits, SUM(cost_usd) AS cost_usd FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_USER_DAILY_METRICS GROUP BY 1 ORDER BY 2 DESC LIMIT 10"
    verified_at: "2026-06-25"
    verified_by: "tspann"
  - name: "weekly_trends"
    question: "Show weekly usage trends"
    sql: "SELECT DATE_TRUNC('week', usage_date)::DATE AS week, SUM(total_requests) AS requests, SUM(total_credits) AS credits, SUM(total_cost_usd) AS cost_usd FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_DAILY_SUMMARY GROUP BY 1 ORDER BY 1"
    verified_at: "2026-06-25"
    verified_by: "tspann"
  - name: "cli_vs_snowsight"
    question: "Compare CLI vs Snowsight usage"
    sql: "SELECT source, SUM(total_requests) AS requests, SUM(total_credits) AS credits, SUM(total_cost_usd) AS cost_usd, SUM(unique_users) AS user_days FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_DAILY_SUMMARY WHERE source IN ('CLI', 'SNOWSIGHT') GROUP BY 1"
    verified_at: "2026-06-25"
    verified_by: "tspann"
  - name: "avg_cost_per_user_per_day"
    question: "What is the average cost per user per day?"
    sql: "SELECT user_name, ROUND(AVG(cost_usd), 2) AS avg_daily_cost FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_USER_DAILY_METRICS GROUP BY 1 ORDER BY 2 DESC"
    verified_at: "2026-06-25"
    verified_by: "tspann"
  - name: "source_breakdown_this_month"
    question: "What is the usage breakdown by source this month?"
    sql: "SELECT source, SUM(total_requests) AS requests, SUM(total_credits) AS credits, SUM(total_cost_usd) AS cost_usd, SUM(unique_users) AS user_days FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_DAILY_SUMMARY WHERE usage_date >= DATE_TRUNC('month', CURRENT_DATE()) GROUP BY 1 ORDER BY 3 DESC"
    verified_at: "2026-06-25"
    verified_by: "tspann"
  - name: "user_session_hours"
    question: "How many hours are users spending in CoCo?"
    sql: "SELECT user_name, SUM(session_hours) AS total_hours, COUNT(DISTINCT usage_date) AS active_days, ROUND(SUM(session_hours) / NULLIF(COUNT(DISTINCT usage_date), 0), 1) AS avg_hours_per_day FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_USER_DAILY_METRICS GROUP BY 1 ORDER BY 2 DESC LIMIT 15"
    verified_at: "2026-06-25"
    verified_by: "tspann"

synonyms:
  - base_synonym: "Cortex Code"
    synonyms:
      - "CoCo"
      - "Coco"
      - "cortex code"
      - "coding assistant"
  - base_synonym: "total_cost_usd"
    synonyms:
      - "spend"
      - "cost"
      - "expense"
      - "money"
      - "dollars"
      - "bill"
  - base_synonym: "unique_users"
    synonyms:
      - "DAU"
      - "daily active users"
      - "active users"
      - "users"
  - base_synonym: "total_credits"
    synonyms:
      - "credits"
      - "consumption"
      - "credit usage"
  - base_synonym: "total_requests"
    synonyms:
      - "requests"
      - "prompts"
      - "queries"
      - "interactions"
      - "calls"
  - base_synonym: "source"
    synonyms:
      - "channel"
      - "interface"
      - "client type"
      - "access method"
  $$;


-- =============================================================================
-- Verification View: VW_SV_COCO_VERIFICATION
-- Validates semantic view queries produce expected results
-- =============================================================================
CREATE OR REPLACE VIEW ANALYTICS_DEV_DB.COCO_TRACKING.VW_SV_COCO_VERIFICATION
  COMMENT = 'Verification queries for SV_COCO_USAGE_ANALYTICS semantic view - run periodically to confirm data alignment'
AS
WITH cost_this_month AS (
    SELECT
        'total_cost_this_month' AS test_name,
        SUM(total_cost_usd) AS result
    FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_DAILY_SUMMARY
    WHERE usage_date >= DATE_TRUNC('month', CURRENT_DATE())
),
requests_today AS (
    SELECT
        'requests_today' AS test_name,
        SUM(total_requests) AS result
    FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_DAILY_SUMMARY
    WHERE usage_date = CURRENT_DATE()
),
total_users_last_7d AS (
    SELECT
        'unique_users_last_7d' AS test_name,
        COUNT(DISTINCT user_name) AS result
    FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_USER_DAILY_METRICS
    WHERE usage_date >= DATEADD('day', -7, CURRENT_DATE())
),
credits_last_30d AS (
    SELECT
        'total_credits_last_30d' AS test_name,
        SUM(total_credits) AS result
    FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_DAILY_SUMMARY
    WHERE usage_date >= DATEADD('day', -30, CURRENT_DATE())
),
source_count AS (
    SELECT
        'distinct_sources' AS test_name,
        COUNT(DISTINCT source) AS result
    FROM ANALYTICS_DEV_DB.COCO_TRACKING.DT_DAILY_SUMMARY
)
SELECT * FROM cost_this_month
UNION ALL SELECT * FROM requests_today
UNION ALL SELECT * FROM total_users_last_7d
UNION ALL SELECT * FROM credits_last_30d
UNION ALL SELECT * FROM source_count;
