# Prompt Catalog: CoCo Usage Tracking System

Curated prompts for interacting with the CoCo Usage Agent and for extending the system via Cortex Code CLI.

---

## Section 1: Agent Prompts (for COCO_USAGE_AGENT)

These prompts are designed to work with the deployed Cortex Agent. Ask them in natural language through the agent interface or the Streamlit dashboard.

---

### Cost & Budget

| # | Prompt | Expected Output |
|---|---|---|
| 1 | "What's our total CoCo spend this month in dollars?" | Monthly total credits × $2.00 |
| 2 | "Project next month's cost at current usage rate" | Linear projection based on daily average × days remaining |
| 3 | "Which users exceeded their daily budget today?" | List of users where actual > limit from USER_BUDGETS |
| 4 | "What's the cost per user this week?" | Per-user credit breakdown for current week |
| 5 | "How much did we spend on CoCo yesterday vs the day before?" | Day-over-day comparison with delta |
| 6 | "What percentage of our CoCo cost comes from output tokens vs input tokens?" | Token direction split with percentages |
| 7 | "What's the most expensive single session in the last 7 days?" | Max credits for a single session_id |
| 8 | "Show me daily spend trend for the last 30 days" | Time series of daily credit totals |
| 9 | "What would it cost to add 10 more users at average usage?" | Current average credits/user × 10 × $2.00 |
| 10 | "Are we on track to stay under $X this month?" | Projection vs budget comparison |

---

### User Analytics

| # | Prompt | Expected Output |
|---|---|---|
| 1 | "Who are the top 5 power users by total tokens consumed?" | Ranked user list with token counts |
| 2 | "Show the user adoption curve over the last 90 days" | Cumulative distinct users over time |
| 3 | "Which users stopped using CoCo in the last 2 weeks?" | Users active 2-4 weeks ago but not in last 14 days |
| 4 | "What's the average number of sessions per user per day?" | Mean sessions/user/day |
| 5 | "How many users are active daily vs weekly vs monthly?" | DAU/WAU/MAU counts |
| 6 | "Who are the newest CoCo users (first seen in last 7 days)?" | Users with min(event_timestamp) in last week |
| 7 | "What's the distribution of usage across users? Is it concentrated?" | Gini-like analysis: top 20% account for X% of usage |
| 8 | "Which users use CLI vs Desktop vs Snowsight?" | Source breakdown per user |
| 9 | "Show me users who use CoCo on weekends" | Users with Saturday/Sunday activity |
| 10 | "What's the user retention rate month over month?" | Returning users / previous month's active users |

---

### Trends

| # | Prompt | Expected Output |
|---|---|---|
| 1 | "Is CoCo usage growing or declining week over week?" | WoW growth percentage |
| 2 | "What day of the week has the highest usage?" | Day-of-week ranking by sessions/tokens |
| 3 | "Show me the hourly usage pattern — when do people use CoCo most?" | Hour-of-day distribution |
| 4 | "Compare this week's usage to the same week last month" | Week-aligned comparison |
| 5 | "What's the trend in average session length over time?" | Session duration trend |
| 6 | "Is Desktop or CLI usage growing faster?" | Source-level growth rate comparison |
| 7 | "Are there any usage spikes in the last 30 days? When?" | Anomaly detection: days > 2σ from mean |
| 8 | "What's the 7-day rolling average of daily sessions?" | Moving average calculation |
| 9 | "How does Monday usage compare to Friday usage?" | Weekday comparison |
| 10 | "Show the month-over-month growth rate for the last 6 months" | MoM percentage changes |

---

### Model Analysis

| # | Prompt | Expected Output |
|---|---|---|
| 1 | "Which AI model costs the most in total?" | Model ranking by total credits |
| 2 | "What's the token efficiency (output/input ratio) by model?" | Ratio comparison across models |
| 3 | "Has model usage shifted over time?" | Model share trend (e.g., sonnet gaining vs haiku) |
| 4 | "What's the average cost per session by model?" | Credits/session grouped by model |
| 5 | "Which model has the highest cache hit ratio?" | Cache utilization comparison |

---

### Operational

| # | Prompt | Expected Output |
|---|---|---|
| 1 | "Is CoCo data fresh? When was the last record ingested?" | MAX(event_timestamp) from unified view |
| 2 | "Have any budget alerts fired today?" | Alert history for current date |
| 3 | "What's the Dynamic Table refresh status?" | DT_DAILY_SUMMARY and DT_USER_DAILY_METRICS refresh lag |
| 4 | "Are all scheduled tasks running successfully?" | Task history with success/failure counts |
| 5 | "How much compute does this monitoring system itself consume?" | Credits used by queries against COCO_TRACKING schema |

---

## Section 2: CoCo CLI Prompts (for extending this system)

Use these prompts with Cortex Code (CoCo) CLI to modify, extend, or operate the tracking system.

---

### User & Budget Management

```
"Add user JSMITH to the CoCo budget system with a daily limit of 3.0 credits"
```

```
"Update the daily credit limit for user TSPANN to 8.0 credits"
```

```
"Remove user OLDUSER from the budget tracking table"
```

```
"Show me all configured user budgets and their current daily usage"
```

---

### Alert Management

```
"Create a new alert that fires when total daily CoCo credits exceed 20.0 across all users"
```

```
"Resume the ALERT_BUDGET_OVERRUN alert and verify it's active"
```

```
"Add an email notification to the budget overrun alert in addition to Slack"
```

```
"Show me the last 10 times any CoCo alert fired"
```

---

### Reporting

```
"Generate an ad-hoc cost report for this week grouped by user and model"
```

```
"Create a SQL query that produces an executive summary of CoCo usage for the last 30 days"
```

```
"Build a query that shows the top 10 most expensive CoCo sessions with details"
```

```
"Create a Jupyter notebook to analyze token distribution patterns"
```

---

### Development & Testing

```
"Show me the execution plan for the DT_DAILY_SUMMARY dynamic table"
```

```
"Add a new metric 'avg_tokens_per_session' to the daily summary dynamic table"
```

```
"Test the semantic view with the question: 'how much did we spend yesterday?'"
```

```
"Validate that all views in COCO_TRACKING schema return data"
```

```
"Run EXPLAIN on VW_WEEKLY_TRENDS and suggest optimization opportunities"
```

---

### Dashboard & Visualization

```
"Add a new chart to the Streamlit dashboard showing model distribution over time"
```

```
"Create a heatmap visualization of usage by hour and day of week"
```

```
"Add a budget progress bar for each user to the dashboard sidebar"
```

```
"Implement a date range filter on the dashboard that defaults to last 30 days"
```

---

### System Extension

```
"Add a new view that tracks CoCo usage by Snowflake role instead of user"
```

```
"Create a stored procedure that generates a weekly PDF report and emails it"
```

```
"Add data quality DMFs to DT_DAILY_SUMMARY to catch null dates or negative credits"
```

```
"Create a notification integration for Microsoft Teams alongside Slack"
```

```
"Build a forecasting model using Cortex ML to predict next week's usage"
```

---

## Tips for Effective Prompting

### For the Agent
- Be specific about time ranges: "last 7 days" is better than "recently"
- Name the metric you want: "credits" vs "tokens" vs "sessions" vs "dollars"
- Ask for comparisons: "vs last week" adds useful context to any metric
- Request format: "as a table" or "as a trend" guides the response

### For CoCo CLI
- Reference specific object names: `DT_DAILY_SUMMARY`, `VW_WEEKLY_TRENDS`
- Include the schema: `ANALYTICS_DEV_DB.COCO_TRACKING.*`
- Specify the warehouse: queries should run on `INGEST`
- State constraints: "don't execute against prod", "keep it under 10 seconds"
