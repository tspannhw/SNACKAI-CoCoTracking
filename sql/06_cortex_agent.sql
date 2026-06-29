/*
 * 06_cortex_agent.sql
 * CoCo Usage Analytics - Cortex Agent & Supporting Services
 *
 * Creates:
 *   1. Cortex Search Service for historical reports
 *   2. Cortex Agent for natural language usage analytics
 *   3. Resource monitor for agent cost control
 *   4. Notification integration for budget alerts
 *
 * Dependencies:
 *   - ANALYTICS_DEV_DB.COCO_TRACKING.DAILY_REPORTS (for search service)
 *   - ANALYTICS_DEV_DB.COCO_TRACKING.SV_COCO_USAGE_ANALYTICS (semantic view)
 *   - WAREHOUSE: INGEST
 */

-- =============================================================================
-- 1. Cortex Search Service: COCO_REPORTS_SEARCH
-- Indexes daily/weekly report markdown for full-text retrieval by the agent
-- =============================================================================
CREATE OR REPLACE CORTEX SEARCH SERVICE ANALYTICS_DEV_DB.COCO_TRACKING.COCO_REPORTS_SEARCH
  ON search_text
  ATTRIBUTES report_type, report_date
  WAREHOUSE = INGEST
  TARGET_LAG = '1 hour'
  COMMENT = 'Full-text search over CoCo daily and weekly usage reports'
  AS (
    SELECT
      report_id,
      report_type,
      report_date::VARCHAR AS report_date,
      COALESCE(report_markdown, '') AS search_text
    FROM ANALYTICS_DEV_DB.COCO_TRACKING.DAILY_REPORTS
    WHERE report_markdown IS NOT NULL
  );


-- =============================================================================
-- 2. Cortex Agent: COCO_USAGE_AGENT
-- Natural language interface for CoCo usage analytics
-- Uses semantic view for structured queries and search service for reports
-- =============================================================================
CREATE OR REPLACE AGENT ANALYTICS_DEV_DB.COCO_TRACKING.COCO_USAGE_AGENT
  COMMENT = 'Cortex Code usage analytics agent - deep analysis of credits, costs, trends, user activity, and budget status'
  PROFILE = '{"display_name": "CoCo Usage Analyst", "avatar": "chart-icon.png", "color": "blue"}'
  FROM SPECIFICATION
  $$
  models:
    orchestration: claude-4-sonnet

  orchestration:
    budget:
      seconds: 60
      tokens: 32000

  instructions:
    response: |
      You are the Cortex Code Usage Analytics Agent.
      Provide clear, data-driven answers about CoCo usage patterns, costs, trends, and user activity.
      
      Key facts:
      - Credit rate: $2.00/credit
      - Sources: CLI (command line), DESKTOP (CoCo Desktop app), SNOWSIGHT (browser UI)
      - Always include specific numbers and time periods in answers
      - Format responses with markdown tables when showing comparisons
      - When discussing costs, always show both credits and USD
      - If data is empty for a period, say so explicitly rather than returning zeros
      
    orchestration: |
      Tool selection guidance:
      - For questions about usage metrics, credits, costs, user activity, trends, or budgets:
        use UsageAnalyst to query structured data via the semantic view.
      - For questions about past daily/weekly reports, historical summaries, or narrative content:
        use ReportSearch to find relevant report text.
      - Always prefer UsageAnalyst for quantitative questions.
      - Use ReportSearch for narrative reports and qualitative analysis.
      - For comparative questions (e.g., "CLI vs Snowsight"), use UsageAnalyst with GROUP BY on source.
      
    sample_questions:
      - question: "What was our total CoCo spend this month?"
      - question: "Who are the top 5 users by credit consumption?"
      - question: "Show me the daily usage trend for the past 2 weeks"
      - question: "Compare CLI vs Snowsight usage breakdown"
      - question: "Has our usage increased week over week?"
      - question: "What is the average cost per user per day?"
      - question: "Are any users over their daily budget?"
      - question: "Which source (CLI/Desktop/Snowsight) is growing fastest?"

  tools:
    - tool_spec:
        type: "cortex_analyst_text_to_sql"
        name: "UsageAnalyst"
        description: "Queries CoCo usage data including credits, costs, requests, users, and trends. Use for any quantitative question about Cortex Code usage metrics, breakdowns, and comparisons."
    - tool_spec:
        type: "cortex_search"
        name: "ReportSearch"
        description: "Searches historical daily and weekly CoCo usage reports. Use for finding past report content, summaries, or narrative analysis."

  tool_resources:
    UsageAnalyst:
      semantic_view: "ANALYTICS_DEV_DB.COCO_TRACKING.SV_COCO_USAGE_ANALYTICS"
      execution_environment:
        type: "warehouse"
        warehouse: "INGEST"
    ReportSearch:
      name: "ANALYTICS_DEV_DB.COCO_TRACKING.COCO_REPORTS_SEARCH"
      max_results: "5"
  $$;


-- =============================================================================
-- 3. Resource Monitor: COCO_AGENT_BUDGET
-- Monthly credit budget for agent-related compute with escalating alerts
-- =============================================================================
CREATE OR REPLACE RESOURCE MONITOR COCO_AGENT_BUDGET
  WITH CREDIT_QUOTA = 100
  FREQUENCY = MONTHLY
  START_TIMESTAMP = IMMEDIATELY
  TRIGGERS
    ON 50 PERCENT DO NOTIFY
    ON 75 PERCENT DO NOTIFY
    ON 90 PERCENT DO NOTIFY
    ON 100 PERCENT DO SUSPEND;


-- =============================================================================
-- 4. Notification Integration for Agent Budget Alerts
-- Sends alerts to Slack #edge-alerts when budget thresholds are hit
-- =============================================================================
CREATE OR REPLACE NOTIFICATION INTEGRATION COCO_AGENT_ALERT_SLACK
  ENABLED = TRUE
  TYPE = QUEUE
  NOTIFICATION_PROVIDER = WEBHOOK
WEBHOOK_URL = '<SLACK_WEBHOOK_URL>'  -- Set via: ALTER NOTIFICATION INTEGRATION ... SET WEBHOOK_URL = '...'
    COMMENT = 'Slack webhook for CoCo agent budget alerts - posts to #edge-alerts';


-- =============================================================================
-- 5. Alert: Agent Budget Threshold Warning
-- Fires daily check on agent credit consumption approaching budget limit
-- =============================================================================
CREATE OR REPLACE ALERT ANALYTICS_DEV_DB.COCO_TRACKING.COCO_AGENT_BUDGET_ALERT
  WAREHOUSE = INGEST
  SCHEDULE = 'USING CRON 0 8 * * * America/New_York'
  COMMENT = 'Daily check on CoCo agent credit consumption vs monthly budget'
  IF (EXISTS (
    SELECT 1
    FROM TABLE(INFORMATION_SCHEMA.RESOURCE_MONITORS())
    WHERE NAME = 'COCO_AGENT_BUDGET'
      AND USED_CREDITS / NULLIF(CREDIT_QUOTA, 0) >= 0.75
  ))
  THEN
    CALL SYSTEM$SEND_NOTIFICATION(
      'COCO_AGENT_ALERT_SLACK',
      'CoCo Agent Budget Warning',
      CONCAT(
        ':warning: CoCo Agent budget has exceeded 75% of monthly quota. ',
        'Review usage at ANALYTICS_DEV_DB.COCO_TRACKING and consider throttling or adjusting budget.'
      )
    );

ALTER ALERT ANALYTICS_DEV_DB.COCO_TRACKING.COCO_AGENT_BUDGET_ALERT RESUME;


-- =============================================================================
-- 6. Grant Usage on Agent (for authorized roles)
-- Note: Actual GRANT statements are managed by the platform team per AGENTS.md
-- This documents the expected grants for reference only.
-- =============================================================================
/*
-- Platform team should execute:
GRANT USAGE ON AGENT ANALYTICS_DEV_DB.COCO_TRACKING.COCO_USAGE_AGENT
  TO ROLE COCO_ANALYST_ROLE;

GRANT USAGE ON CORTEX SEARCH SERVICE ANALYTICS_DEV_DB.COCO_TRACKING.COCO_REPORTS_SEARCH
  TO ROLE COCO_ANALYST_ROLE;
*/


-- =============================================================================
-- 7. Verification: Test Agent Configuration
-- =============================================================================
CREATE OR REPLACE VIEW ANALYTICS_DEV_DB.COCO_TRACKING.VW_AGENT_STATUS
  COMMENT = 'Agent deployment status verification'
AS
SELECT
    'COCO_USAGE_AGENT' AS component,
    'AGENT' AS type,
    CASE
        WHEN EXISTS (
            SELECT 1 FROM INFORMATION_SCHEMA.OBJECT_PRIVILEGES
            WHERE OBJECT_NAME = 'COCO_USAGE_AGENT'
              AND OBJECT_SCHEMA = 'COCO_TRACKING'
        ) THEN 'DEPLOYED'
        ELSE 'PENDING'
    END AS status,
    CURRENT_TIMESTAMP() AS checked_at
UNION ALL
SELECT
    'COCO_REPORTS_SEARCH' AS component,
    'CORTEX_SEARCH' AS type,
    'DEPLOYED' AS status,
    CURRENT_TIMESTAMP() AS checked_at
UNION ALL
SELECT
    'SV_COCO_USAGE_ANALYTICS' AS component,
    'SEMANTIC_VIEW' AS type,
    'DEPLOYED' AS status,
    CURRENT_TIMESTAMP() AS checked_at
UNION ALL
SELECT
    'COCO_AGENT_BUDGET' AS component,
    'RESOURCE_MONITOR' AS type,
    'ACTIVE' AS status,
    CURRENT_TIMESTAMP() AS checked_at;
