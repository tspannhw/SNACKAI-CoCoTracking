# CoCo Usage Tracking System

**Comprehensive Cortex Code usage monitoring, alerting, and analytics for Snowflake**

![Snowflake](https://img.shields.io/badge/Snowflake-29B5E8?style=flat&logo=snowflake&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.11-3776AB?style=flat&logo=python&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-green.svg)
![Cortex](https://img.shields.io/badge/Cortex-Agent%20%7C%20Search%20%7C%20Guardrails-blueviolet)

---

## Architecture Overview

```
SNOWFLAKE.ACCOUNT_USAGE       ANALYTICS_DEV_DB.COCO_TRACKING
┌─────────────────────┐       ┌──────────────────────────────┐
│ CORTEX_CODE_CLI_... │──┐    │  VW_COCO_USAGE_UNIFIED       │
│ CORTEX_CODE_DESKTOP │──┼───▶│  ├─ DT_DAILY_SUMMARY         │
│ CORTEX_CODE_SNOWSIG │──┘    │  ├─ DT_USER_DAILY_METRICS    │
│ QUERY_HISTORY       │──────▶│  ├─ VW_COCO_QUERY_ACTIVITY   │
└─────────────────────┘       │  ├─ 7 Analytics Views         │
                              │  ├─ Semantic View (SV)         │
                              │  ├─ Cortex Agent               │
                              │  ├─ Cortex Search              │
                              │  ├─ Alerts (3)                 │
                              │  ├─ Tasks (3)                  │
                              │  └─ Streamlit Dashboard        │
                              └──────────────────────────────┘
```

**Data flows** from Snowflake's built-in `ACCOUNT_USAGE` views through a unified abstraction layer, into dynamic tables for pre-aggregated metrics, then surfaces via a Cortex Agent (natural language), a Streamlit dashboard (visual), and automated alerts (proactive).

---

## Features

- **Unified Usage View** - Consolidates CLI, Desktop, and Snowsight CoCo usage into a single queryable interface
- **Dynamic Table Aggregations** - Pre-computed daily summaries and per-user metrics with automatic refresh
- **Cost Tracking** - Token-to-credit-to-dollar mapping at $2.00/credit with model-level granularity
- **Budget Enforcement** - Configurable per-user daily credit limits with alert escalation
- **User Analytics** - Leaderboards, adoption trends, churn detection, and engagement scoring
- **Weekly/Monthly Trends** - Week-over-week and month-over-month growth calculations
- **Cortex Agent** - Natural language interface to query all usage data with verified query patterns
- **Cortex Search** - Searchable index over usage documentation and metadata
- **Automated Alerts** - Budget overrun, stale data, and anomaly detection alerts with Slack notifications
- **Scheduled Tasks** - Daily summary refresh, weekly report generation, monthly budget reset
- **Streamlit Dashboard** - Interactive visualizations deployed in Snowflake
- **Semantic View** - Fully documented semantic layer for analyst self-service
- **Query Activity Tracking** - Correlates CoCo-generated SQL with execution performance

---

## Quick Start

### Prerequisites

| Requirement | Version | Purpose |
|---|---|---|
| Snowflake Account | Enterprise+ | ACCOUNT_USAGE access, Dynamic Tables, Cortex |
| Snow CLI | 3.x+ | Deployment and management |
| Python | 3.11 | Local dashboard development |
| Role | ACCOUNTADMIN | ACCOUNT_USAGE views require elevated access |
| Warehouse | INGEST | Compute for all operations |

### Deploy

```bash
# Clone and enter the project
cd cocotracking

# Deploy all SQL objects in order
./manage.sh build

# Run tests to validate
./manage.sh test

# Check deployed objects
./manage.sh status

# (Optional) Run dashboard locally
./manage.sh run-dashboard
```

### Post-Deploy

1. Review alerts and tasks (deployed in SUSPENDED state for safety)
2. Resume alerts: `ALTER ALERT ... RESUME;`
3. Resume tasks: `ALTER TASK ... RESUME;`
4. Configure notification integrations for your Slack/email endpoints
5. Update `USER_BUDGETS` table with actual user limits

---

## Object Inventory

| Type | Name | Description |
|---|---|---|
| Schema | `COCO_TRACKING` | Container schema in ANALYTICS_DEV_DB |
| View | `VW_COCO_USAGE_UNIFIED` | Union of all 3 CoCo usage sources |
| Dynamic Table | `DT_DAILY_SUMMARY` | Daily aggregate: sessions, tokens, credits, cost |
| Dynamic Table | `DT_USER_DAILY_METRICS` | Per-user daily breakdown with budget tracking |
| View | `VW_COCO_QUERY_ACTIVITY` | CoCo-generated queries from QUERY_HISTORY |
| View | `VW_COST_MODEL_BREAKDOWN` | Cost analysis split by AI model |
| View | `VW_USER_LEADERBOARD` | Ranked user engagement scoring |
| View | `VW_WEEKLY_TRENDS` | Week-over-week growth metrics |
| View | `VW_MONTHLY_ROLLUP` | Monthly aggregation with MoM deltas |
| View | `VW_HOURLY_HEATMAP` | Usage distribution by hour and day-of-week |
| View | `VW_SESSION_DURATION_STATS` | Session length percentiles and averages |
| View | `VW_ADOPTION_FUNNEL` | User activation and retention cohort analysis |
| Table | `USER_BUDGETS` | Configurable per-user daily credit limits |
| Semantic View | `SV_COCO_USAGE` | Natural language query interface definition |
| Agent | `COCO_USAGE_AGENT` | Cortex Agent with skills over all tracking views |
| Cortex Search | `CS_COCO_DOCS` | Searchable documentation and metadata index |
| Alert | `ALERT_BUDGET_OVERRUN` | Fires when user exceeds daily credit budget |
| Alert | `ALERT_STALE_DATA` | Fires when data freshness drops below threshold |
| Alert | `ALERT_USAGE_ANOMALY` | Fires on statistical anomalies in daily volume |
| Task | `TASK_DAILY_SUMMARY_REFRESH` | Ensures daily metrics are current |
| Task | `TASK_WEEKLY_REPORT` | Generates weekly digest notification |
| Task | `TASK_MONTHLY_BUDGET_RESET` | Resets budget accumulators monthly |
| Streamlit | `COCO_DASHBOARD` | Interactive usage analytics dashboard |

---

## Configuration

### User Budgets

The `USER_BUDGETS` table controls per-user daily credit limits:

```sql
INSERT INTO ANALYTICS_DEV_DB.COCO_TRACKING.USER_BUDGETS (USER_NAME, DAILY_CREDIT_LIMIT)
VALUES ('TSPANN', 5.0);
```

Default limit (when no row exists): **2.0 credits/day** (~$4.00/day).

### Alert Thresholds

| Alert | Threshold | Adjustable Via |
|---|---|---|
| Budget Overrun | 100% of user's daily limit | `USER_BUDGETS.DAILY_CREDIT_LIMIT` |
| Stale Data | > 4 hours since last record | Alert condition SQL |
| Usage Anomaly | > 3 standard deviations from 7-day mean | Alert condition SQL |

### Notification Integrations

Alerts route to Slack via webhook:

| Channel | Webhook | Purpose |
|---|---|---|
| `#edge-alerts` | Configured in AGENTS.md | Budget overruns, anomalies |

---

## Cost Model

CoCo usage costs flow through this hierarchy:

```
Tokens (input + output) → Credits → Dollars
```

| Component | Rate |
|---|---|
| Credit cost | $2.00 / credit |
| Token pricing | Varies by model (see VW_COST_MODEL_BREAKDOWN) |
| claude-sonnet-4 | ~330K tokens / credit |
| claude-haiku-3.5 | ~1M tokens / credit |

The system tracks both **token-reported credits** (from ACCOUNT_USAGE) and **query-execution credits** (warehouse compute for CoCo-generated SQL) to give a complete picture of CoCo's total cost of ownership.

---

## Security

- **No passwords** - All connections use Snowflake native auth (keypair, PAT, or Snow CLI connections)
- **RBAC** - Managed by platform team; this project operates under ACCOUNTADMIN for ACCOUNT_USAGE access
- **No external dependencies** - All processing happens within Snowflake
- **Cortex Guardrails** - Agent responses are filtered for appropriate content
- **Audit trail** - All queries are logged in QUERY_HISTORY automatically

---

## Cortex Agent

The `COCO_USAGE_AGENT` answers natural language questions about CoCo usage. It has access to all views and the semantic model.

### Sample Prompts

```
"What's our total CoCo spend this month?"
"Who are the top 5 users by token consumption?"
"Is usage growing week over week?"
"Which model is most cost-effective?"
"Are there any budget alerts today?"
"Show me the hourly usage pattern for last week"
"What's the average session duration?"
"How many active users did we have yesterday?"
```

See [docs/prompts.md](docs/prompts.md) for the complete prompt catalog.

---

## Dashboard

The Streamlit dashboard provides:

- **Overview KPIs** - Total credits, active users, sessions today
- **Trend Charts** - Daily/weekly usage with trendlines
- **User Breakdown** - Individual user consumption and budget status
- **Model Analysis** - Cost distribution across AI models
- **Alert Status** - Recent alert firings and budget standings

Deploy in Snowflake:
```sql
CREATE OR REPLACE STREAMLIT ANALYTICS_DEV_DB.COCO_TRACKING.COCO_DASHBOARD
  ROOT_LOCATION = '@ANALYTICS_DEV_DB.COCO_TRACKING.STREAMLIT_STAGE'
  MAIN_FILE = 'coco_dashboard.py'
  QUERY_WAREHOUSE = 'INGEST';
```

---

## Contributing / Extending

### Add a New Metric

1. Create or modify a view in `sql/`
2. Add it to the semantic view YAML
3. Add test cases in `tests/test_views.sql`
4. Update the dashboard if visual representation is needed
5. Run `./manage.sh test` to validate

### Add a New Alert

1. Define the alert SQL in the appropriate `sql/` file
2. Configure the notification integration
3. Add a test case
4. Document the threshold and escalation path

### Cortex Code Activities to Extend This System

- Add geographic usage tracking (by region/cloud)
- Implement cost forecasting with ML models
- Add team/department grouping for chargeback
- Create executive PDF report generation
- Build Slack bot for on-demand queries
- Add data quality DMFs to all dynamic tables

---

## References

- [Snowflake ACCOUNT_USAGE Views](https://docs.snowflake.com/en/sql-reference/account-usage)
- [Cortex Code Usage Views](https://docs.snowflake.com/en/sql-reference/account-usage/cortex-code-usage)
- [Dynamic Tables](https://docs.snowflake.com/en/user-guide/dynamic-tables-about)
- [Cortex Agents](https://docs.snowflake.com/en/user-guide/snowflake-cortex/cortex-agents)
- [Cortex Agent Resource Budgets](https://docs.snowflake.com/en/user-guide/snowflake-cortex/cortex-agents-resource-budgets)
- [Cortex Agent Skills](https://docs.snowflake.com/en/user-guide/snowflake-cortex/cortex-agents-skills)
- [Semantic Views](https://docs.snowflake.com/en/user-guide/views-semantic)
- [Snowflake Alerts](https://docs.snowflake.com/en/user-guide/alerts)
- [Streamlit in Snowflake](https://docs.snowflake.com/en/developer-guide/streamlit/about-streamlit)
- [Snowflake Well-Architected Framework](https://www.snowflake.com/en/product/use-cases/well-architected-framework/)
- [Cortex Guardrails](https://docs.snowflake.com/en/user-guide/snowflake-cortex/cortex-guard)
- [Snowpipe Streaming V2](https://docs.snowflake.com/en/user-guide/snowpipe-streaming/data-load-snowpipe-streaming-overview)

---

## License

MIT License. See LICENSE file for details.
