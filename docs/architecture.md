# Architecture: CoCo Usage Tracking System

## Design Decisions

### Why This Stack?

| Decision | Choice | Rationale |
|---|---|---|
| Storage layer | Snowflake-native views + dynamic tables | Zero external dependencies; leverages ACCOUNT_USAGE directly |
| Aggregation | Dynamic Tables (not materialized views) | Automatic refresh, target lag control, incremental compute |
| Semantic layer | Semantic View | Native to Snowflake, works with Cortex Agent, no external BI tool needed |
| Agent | Cortex Agent | In-platform NL queries; uses skills + guardrails; no external LLM hosting |
| Search | Cortex Search | Instant indexing of documentation, low-latency retrieval for RAG patterns |
| Alerting | Snowflake Alerts | Serverless, no external scheduler, integrates with notification webhooks |
| Scheduling | Snowflake Tasks | Native CRON + DAG capabilities, no Airflow/external orchestrator needed |
| Dashboard | Streamlit in Snowflake | Deploys inside the platform, no egress, governed by RBAC |
| Deployment | Snow CLI + bash | Reproducible, scriptable, no Terraform/Pulumi dependency |

### Why NOT alternatives?

- **dbt**: Overkill for 6 SQL files. Adds dependency management overhead without proportional benefit at this scale.
- **External BI (Tableau/Looker)**: Adds licensing cost, data egress, and auth complexity. Streamlit in Snowflake is zero-cost and governed natively.
- **External alerting (PagerDuty/Opsgenie)**: Unnecessary for non-production monitoring. Slack webhook is sufficient for dev/SE usage.
- **Materialized Views**: No incremental refresh. Dynamic Tables give automatic incremental computation with configurable lag.
- **Stored Procedures for ETL**: Views are sufficient here (data is already in ACCOUNT_USAGE). Procedures add execution overhead for no benefit when the source is static.

---

## Data Flow

```
                    ┌─────────────────────────────┐
                    │     SNOWFLAKE.ACCOUNT_USAGE  │
                    │                             │
                    │  CORTEX_CODE_CLI_USAGE_HIST │
                    │  CORTEX_CODE_DESKTOP_USAGE  │
                    │  CORTEX_CODE_SNOWSIGHT_USAGE│
                    │  QUERY_HISTORY              │
                    └─────────┬───────────────────┘
                              │
                    ┌─────────▼───────────────────┐
                    │  VW_COCO_USAGE_UNIFIED       │  (UNION ALL + normalization)
                    │  VW_COCO_QUERY_ACTIVITY      │  (CoCo-tagged queries)
                    └─────────┬───────────────────┘
                              │
              ┌───────────────┼───────────────────┐
              ▼               ▼                   ▼
   ┌──────────────┐  ┌───────────────┐  ┌────────────────┐
   │DT_DAILY_     │  │DT_USER_DAILY_ │  │ Analytics      │
   │SUMMARY       │  │METRICS        │  │ Views (7)      │
   │              │  │               │  │                │
   │ target_lag:  │  │ target_lag:   │  │ - cost model   │
   │ 1 hour       │  │ 1 hour        │  │ - leaderboard  │
   └──────┬───────┘  └───────┬───────┘  │ - weekly       │
          │                   │          │ - monthly      │
          │                   │          │ - hourly       │
          │                   │          │ - sessions     │
          │                   │          │ - adoption     │
          │                   │          └────────┬───────┘
          │                   │                   │
          └───────────────────┴───────────────────┘
                              │
              ┌───────────────┼───────────────────┐
              ▼               ▼                   ▼
   ┌──────────────┐  ┌───────────────┐  ┌────────────────┐
   │ Semantic View│  │ Cortex Agent  │  │ Streamlit      │
   │ SV_COCO_     │  │ COCO_USAGE_   │  │ Dashboard      │
   │ USAGE        │  │ AGENT         │  │                │
   └──────────────┘  └───────────────┘  └────────────────┘
                              │
              ┌───────────────┼───────────────────┐
              ▼               ▼                   ▼
   ┌──────────────┐  ┌───────────────┐  ┌────────────────┐
   │ ALERT:       │  │ ALERT:        │  │ ALERT:         │
   │ Budget       │  │ Stale Data    │  │ Anomaly        │
   │ Overrun      │  │               │  │                │
   └──────────────┘  └───────────────┘  └────────────────┘
          │                   │                   │
          └───────────────────┴───────────────────┘
                              │
                              ▼
                    ┌─────────────────────┐
                    │  Slack #edge-alerts  │
                    └─────────────────────┘
```

---

## Schema Design Rationale

### Why a Dedicated Schema?

`ANALYTICS_DEV_DB.COCO_TRACKING` isolates all CoCo monitoring objects:
- Clean namespace avoids collision with other analytics
- Single `DROP SCHEMA CASCADE` removes everything cleanly
- Permissions can be scoped to this schema alone
- Object discovery is trivial (`SHOW OBJECTS IN SCHEMA`)

### Unified View Pattern

The three ACCOUNT_USAGE CoCo views have slightly different schemas. `VW_COCO_USAGE_UNIFIED` normalizes them into a common structure:

| Column | Source Mapping | Purpose |
|---|---|---|
| `EVENT_TIMESTAMP` | Respective timestamp column from each view | Consistent time axis |
| `USER_NAME` | Direct mapping | Attribution |
| `SOURCE` | Literal 'CLI', 'DESKTOP', 'SNOWSIGHT' | Channel identification |
| `TOKENS_INPUT` | Direct or derived | Cost input |
| `TOKENS_OUTPUT` | Direct or derived | Cost input |
| `CREDITS_USED` | Computed from token totals | Cost metric |
| `MODEL_NAME` | Direct mapping | Model-level analysis |
| `SESSION_ID` | Direct or generated | Session grouping |

This abstraction means all downstream objects query a single stable interface regardless of upstream schema changes.

---

## Dynamic Tables vs Materialized Views

| Criteria | Dynamic Table | Materialized View |
|---|---|---|
| Incremental refresh | Yes (automatic) | No (full recompute) |
| Target lag control | Yes (configurable) | No |
| Dependency chain | Supports DT-on-DT DAGs | Limited |
| Cost model | Pay for incremental compute only | Pay for full recompute |
| Monitoring | Built-in refresh history | Manual |

**Decision**: Dynamic Tables are the correct choice here because:
1. ACCOUNT_USAGE data arrives with 45-minute to 3-hour latency naturally
2. A 1-hour target lag matches the source freshness characteristics
3. Daily aggregation over millions of rows benefits from incremental processing
4. The DT refresh pipeline is fully managed — no task scheduling needed for the aggregation layer

---

## Semantic View Design Choices

The semantic view (`SV_COCO_USAGE`) is designed for:

1. **Self-service analysts** who want to query CoCo usage without writing SQL
2. **Cortex Agent** which uses it as its primary data access layer
3. **Future BI integrations** that support Snowflake's semantic layer

Key design principles:
- **Verified queries**: Every common question has a pre-tested SQL pattern
- **Synonyms**: "spend" = "cost" = "credits" = "dollars"; "users" = "people" = "accounts"
- **Guardrails**: Only exposes non-sensitive aggregated metrics (no raw query text)
- **Documentation**: Every fact and dimension has a description and example values
- **Time intelligence**: Built-in calendar handling (today, this week, last month, YTD)

---

## Agent Orchestration Strategy

```
User Question
      │
      ▼
┌─────────────┐
│ Cortex Agent│
│             │
│ Skills:     │
│  - SQL Gen  │  ← Generates SQL from semantic view
│  - Search   │  ← Retrieves docs from CS_COCO_DOCS
│  - Budget   │  ← Checks user budget table
│             │
│ Guardrails: │
│  - Content  │  ← Blocks inappropriate content
│  - PII      │  ← Prevents leaking user details beyond aggregates
│             │
│ Budget:     │
│  - 50K tok  │  ← Per-request resource limit
│  - 5 calls  │  ← Max tool invocations per turn
└─────────────┘
      │
      ▼
 Natural Language Response + Optional Chart
```

The agent is configured with:
- **Resource budget**: Max 50K tokens per request (prevents runaway costs)
- **Tool limit**: 5 tool calls per turn (prevents infinite loops)
- **Model**: Smallest capable model (claude-haiku-3.5 for cost efficiency)
- **Fallback**: Graceful "I don't have data for that" responses

---

## Alert Escalation Flow

```
Condition Met → Alert Fires → Notification Integration → Slack Webhook → #edge-alerts
```

| Alert | Check Frequency | Condition | Severity |
|---|---|---|---|
| Budget Overrun | Every 5 minutes | User daily credits > limit | HIGH |
| Stale Data | Every 30 minutes | No new records in 4+ hours | MEDIUM |
| Usage Anomaly | Every 1 hour | Daily count > 3σ from 7-day mean | LOW |

Alerts are deployed SUSPENDED. Operators must explicitly resume them after validating the notification integration is configured correctly.

---

## Cost Tracking Methodology

### What We Track

1. **Direct CoCo token costs** — Reported in ACCOUNT_USAGE per-model token pricing
2. **Warehouse compute costs** — Credits consumed executing CoCo-generated SQL
3. **Dynamic Table refresh costs** — Compute for maintaining aggregations
4. **Agent invocation costs** — Credits consumed when users query the agent

### Token-to-Dollar Conversion

```
Total Cost = (Token Credits from ACCOUNT_USAGE) × $2.00/credit
           + (Query Credits from QUERY_HISTORY where query_tag LIKE 'CORTEX_CODE%') × $2.00/credit
```

### Budget Accounting

Per-user budgets accumulate credits throughout the day. The system:
1. Sums credits from `DT_USER_DAILY_METRICS` for the current day
2. Compares against `USER_BUDGETS.DAILY_CREDIT_LIMIT`
3. Fires `ALERT_BUDGET_OVERRUN` when threshold crossed
4. Resets daily (no persistent accumulator to manage)

---

## Monitoring and Observability

### Self-Monitoring

This system monitors CoCo usage but also monitors itself:

| What | How |
|---|---|
| Dynamic Table health | `INFORMATION_SCHEMA.DYNAMIC_TABLE_REFRESH_HISTORY` |
| Alert firing history | `INFORMATION_SCHEMA.ALERT_HISTORY` |
| Task execution | `INFORMATION_SCHEMA.TASK_HISTORY` |
| Query performance | `QUERY_HISTORY` filtered on this schema |

### Data Freshness SLA

- Source data: 45 min to 3 hours (Snowflake ACCOUNT_USAGE latency)
- Dynamic Tables: + 1 hour target lag
- **End-to-end**: Expect 2-4 hours from event to dashboard visibility

---

## Performance Considerations

### Query Patterns

All analytics views are designed to be:
- **Partition-pruned on date** — Every query should include a date filter
- **Clustered on (DATE, USER_NAME)** — Common query patterns hit the cluster key
- **Bounded** — Default to 30-day lookback to prevent full-scan costs

### Warehouse Sizing

| Operation | Recommended Size | Frequency |
|---|---|---|
| Ad-hoc dashboard queries | XS | On-demand |
| Dynamic Table refresh | XS | Every 1 hour |
| Alert evaluation | XS (serverless) | Every 5-30 min |
| Task execution | XS | Daily/weekly/monthly |

Total expected steady-state cost: **< 0.5 credits/day** for the monitoring system itself.

---

## Security Model

```
ACCOUNTADMIN (required for ACCOUNT_USAGE)
      │
      ├── Schema Owner: ANALYTICS_DEV_DB.COCO_TRACKING
      │     ├── All views, DTs, alerts, tasks
      │     └── Agent, Search, Semantic View
      │
      └── Grants (managed by platform team):
            ├── USAGE on warehouse INGEST
            ├── SELECT on ACCOUNT_USAGE views
            └── CREATE STREAMLIT (for dashboard deployment)
```

- No service accounts with passwords
- Snow CLI connection (configured via SNOW_CONNECTION env var) uses keypair or browser-based auth
- No cross-account sharing (all data stays in one account)
- Agent responses filtered by Cortex Guardrails (no raw SQL or PII exposure)
