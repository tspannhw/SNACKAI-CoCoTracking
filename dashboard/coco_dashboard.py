"""
CoCo Usage Tracker - Streamlit in Snowflake Dashboard
Tracks Cortex Code usage, costs, and activity across users and models.
Schema: ANALYTICS_DEV_DB.COCO_TRACKING
"""

import streamlit as st
import pandas as pd
import plotly.express as px
import plotly.graph_objects as go
from datetime import datetime, timedelta

st.set_page_config(page_title="CoCo Usage Tracker", page_icon="🔍", layout="wide")

CREDIT_RATE_USD = 2.00
SCHEMA = "ANALYTICS_DEV_DB.COCO_TRACKING"

# Support both Streamlit in Snowflake (SiS) and local development
try:
    from snowflake.snowpark.context import get_active_session
    session = get_active_session()
except Exception:
    import os
    from snowflake.snowpark import Session
    from cryptography.hazmat.primitives import serialization
    from cryptography.hazmat.backends import default_backend

    key_path = os.environ.get("SNOWFLAKE_PRIVATE_KEY_PATH",
                              os.path.expanduser("~/.snowflake/keys/snowflake_private_key.p8"))
    with open(key_path, "rb") as f:
        private_key = serialization.load_pem_private_key(f.read(), password=None, backend=default_backend())
    pkb = private_key.private_bytes(
        encoding=serialization.Encoding.DER,
        format=serialization.PrivateFormat.PKCS8,
        encryption_algorithm=serialization.NoEncryption(),
    )
    session = Session.builder.configs({
        "account": os.environ.get("SNOWFLAKE_ACCOUNT", "YOUR_ACCOUNT"),
        "user": os.environ.get("SNOWFLAKE_USER", "YOUR_USER"),
        "private_key": pkb,
        "role": os.environ.get("SNOWFLAKE_ROLE", "ACCOUNTADMIN"),
        "warehouse": os.environ.get("SNOWFLAKE_WAREHOUSE", "INGEST"),
        "database": "ANALYTICS_DEV_DB",
        "schema": "COCO_TRACKING",
    }).create()

# --- Custom CSS ---
st.markdown("""
<style>
    .stMetric {
        background-color: #f0f4ff;
        border-radius: 8px;
        padding: 12px;
        border-left: 4px solid #29B5E8;
    }
    .stMetric label {
        color: #11567F;
        font-weight: 600;
    }
    div[data-testid="stSidebar"] {
        background-color: #11567F;
    }
    div[data-testid="stSidebar"] label {
        color: #FFFFFF;
    }
    div[data-testid="stSidebar"] .stMarkdown p {
        color: #E0E0E0;
    }
</style>
""", unsafe_allow_html=True)

# --- Sidebar ---
st.sidebar.markdown("## ❄️ Snowflake")
st.sidebar.markdown("### CoCo Usage Tracker")
st.sidebar.markdown("Monitor Cortex Code adoption, costs, and activity across your organization.")
st.sidebar.markdown("---")

page = st.sidebar.radio("Navigation", [
    "📊 Executive Summary",
    "👥 User Analytics",
    "🧮 Model & Cost Analysis",
    "⚠️ Alerts & Budgets",
    "🔎 CoCo Activity"
])

st.sidebar.markdown("---")
st.sidebar.markdown(f"**Credit Rate:** ${CREDIT_RATE_USD:.2f}/credit")
st.sidebar.markdown(f"**Last Refresh:** {datetime.now().strftime('%Y-%m-%d %H:%M')}")


# --- Data Fetching ---
@st.cache_data(ttl=300)
def fetch_unified_usage(start_date: str, end_date: str) -> pd.DataFrame:
    query = f"""
        SELECT
            USAGE_DATE, SOURCE, USER_NAME, MODEL_NAME,
            TOKEN_CREDITS AS CREDITS,
            COST_USD,
            TOKENS,
            1 AS REQUESTS
        FROM {SCHEMA}.VW_COCO_USAGE_UNIFIED
        WHERE usage_date BETWEEN '{start_date}' AND '{end_date}'
        ORDER BY usage_date
    """
    try:
        return session.sql(query).to_pandas()
    except Exception as e:
        st.error(f"Error fetching usage data: {e}")
        return pd.DataFrame()


@st.cache_data(ttl=300)
def fetch_user_leaderboard() -> pd.DataFrame:
    try:
        return session.sql(f"SELECT * FROM {SCHEMA}.VW_USER_LEADERBOARD").to_pandas()
    except Exception as e:
        st.error(f"Error fetching leaderboard: {e}")
        return pd.DataFrame()


@st.cache_data(ttl=300)
def fetch_model_cost_breakdown() -> pd.DataFrame:
    try:
        return session.sql(f"SELECT * FROM {SCHEMA}.VW_MODEL_COST_BREAKDOWN").to_pandas()
    except Exception as e:
        st.error(f"Error fetching model costs: {e}")
        return pd.DataFrame()


@st.cache_data(ttl=300)
def fetch_user_budgets() -> pd.DataFrame:
    query = f"""
        SELECT
            b.USER_NAME,
            b.DAILY_CREDIT_LIMIT,
            b.MONTHLY_CREDIT_LIMIT,
            b.ALERT_THRESHOLD_PCT,
            COALESCE(m.TOTAL_CREDITS, 0) AS CREDITS_USED,
            COALESCE(m.COST_USD, 0) AS COST_USED,
            ROUND(COALESCE(m.TOTAL_CREDITS, 0) / NULLIF(b.DAILY_CREDIT_LIMIT, 0) * 100, 1) AS UTILIZATION_PCT
        FROM {SCHEMA}.USER_BUDGETS b
        LEFT JOIN (
            SELECT USER_NAME, SUM(TOTAL_CREDITS) AS TOTAL_CREDITS, SUM(COST_USD) AS COST_USD
            FROM {SCHEMA}.DT_USER_DAILY_METRICS
            WHERE USAGE_DATE = CURRENT_DATE()
            GROUP BY USER_NAME
        ) m ON b.USER_NAME = m.USER_NAME
    """
    try:
        return session.sql(query).to_pandas()
    except Exception as e:
        st.error(f"Error fetching budgets: {e}")
        return pd.DataFrame()


@st.cache_data(ttl=300)
def fetch_alerts(limit: int = 50) -> pd.DataFrame:
    query = f"""
        SELECT *
        FROM {SCHEMA}.COST_ALERTS_LOG
        ORDER BY CREATED_AT DESC
        LIMIT {limit}
    """
    try:
        return session.sql(query).to_pandas()
    except Exception as e:
        st.error(f"Error fetching alerts: {e}")
        return pd.DataFrame()


@st.cache_data(ttl=300)
def fetch_coco_activity(limit: int = 100) -> pd.DataFrame:
    try:
        return session.sql(
            f"SELECT * FROM {SCHEMA}.VW_COCO_QUERY_ACTIVITY ORDER BY QUERY_DATE DESC LIMIT {limit}"
        ).to_pandas()
    except Exception as e:
        st.error(f"Error fetching activity: {e}")
        return pd.DataFrame()


# --- Page: Executive Summary ---
def render_executive_summary():
    st.title("📊 Executive Summary")
    st.markdown("High-level view of Cortex Code usage and costs.")

    col_start, col_end = st.columns(2)
    with col_start:
        start_date = st.date_input(
            "Start Date",
            value=datetime.now().date() - timedelta(days=30)
        )
    with col_end:
        end_date = st.date_input("End Date", value=datetime.now().date())

    df = fetch_unified_usage(str(start_date), str(end_date))

    if df.empty:
        st.info("No usage data found for the selected date range.")
        return

    # Normalize column names
    df.columns = [c.upper() for c in df.columns]

    total_credits = df["CREDITS"].sum() if "CREDITS" in df.columns else 0
    total_cost = total_credits * CREDIT_RATE_USD
    total_requests = df["REQUESTS"].sum() if "REQUESTS" in df.columns else len(df)
    active_users = df["USER_NAME"].nunique() if "USER_NAME" in df.columns else 0
    active_days = df["USAGE_DATE"].nunique() if "USAGE_DATE" in df.columns else 0

    # WoW delta for credits
    midpoint = start_date + (end_date - start_date) / 2
    if "USAGE_DATE" in df.columns:
        df["USAGE_DATE"] = pd.to_datetime(df["USAGE_DATE"])
        first_half = df[df["USAGE_DATE"] < pd.Timestamp(midpoint)]["CREDITS"].sum()
        second_half = df[df["USAGE_DATE"] >= pd.Timestamp(midpoint)]["CREDITS"].sum()
        credit_delta = second_half - first_half if first_half > 0 else None
    else:
        credit_delta = None

    # Metric cards
    c1, c2, c3, c4, c5 = st.columns(5)
    c1.metric("Total Credits", f"{total_credits:,.2f}", delta=f"{credit_delta:,.2f}" if credit_delta else None)
    c2.metric("Total Cost (USD)", f"${total_cost:,.2f}")
    c3.metric("Total Requests", f"{total_requests:,}")
    c4.metric("Active Users", f"{active_users}")
    c5.metric("Active Days", f"{active_days}")

    st.markdown("---")

    # Daily credits line chart
    if "USAGE_DATE" in df.columns and "CREDITS" in df.columns:
        daily = df.groupby(["USAGE_DATE", "SOURCE"] if "SOURCE" in df.columns else ["USAGE_DATE"]).agg(
            {"CREDITS": "sum"}
        ).reset_index()

        if "SOURCE" in daily.columns:
            fig_line = px.line(
                daily, x="USAGE_DATE", y="CREDITS", color="SOURCE",
                title="Daily Credits by Source",
                labels={"USAGE_DATE": "Date", "CREDITS": "Credits"}
            )
        else:
            fig_line = px.line(
                daily, x="USAGE_DATE", y="CREDITS",
                title="Daily Credits Over Time",
                labels={"USAGE_DATE": "Date", "CREDITS": "Credits"}
            )

        fig_line.update_layout(template="plotly_white", height=400)
        st.plotly_chart(fig_line, use_container_width=True)

    # Bottom row: pie + bar
    col_left, col_right = st.columns(2)

    with col_left:
        if "SOURCE" in df.columns:
            source_credits = df.groupby("SOURCE")["CREDITS"].sum().reset_index()
            fig_pie = px.pie(
                source_credits, values="CREDITS", names="SOURCE",
                title="Credits by Source",
                color_discrete_sequence=px.colors.qualitative.Set2
            )
            fig_pie.update_layout(height=350)
            st.plotly_chart(fig_pie, use_container_width=True)

    with col_right:
        if "USAGE_DATE" in df.columns and "REQUESTS" in df.columns:
            df["DOW"] = df["USAGE_DATE"].dt.day_name()
            dow_order = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
            dow_data = df.groupby("DOW")["REQUESTS"].sum().reindex(dow_order).reset_index()
            dow_data.columns = ["Day", "Requests"]
            fig_bar = px.bar(
                dow_data, x="Day", y="Requests",
                title="Requests by Day of Week",
                color_discrete_sequence=["#29B5E8"]
            )
            fig_bar.update_layout(template="plotly_white", height=350)
            st.plotly_chart(fig_bar, use_container_width=True)


# --- Page: User Analytics ---
def render_user_analytics():
    st.title("👥 User Analytics")
    st.markdown("User adoption and activity patterns.")

    df_leaders = fetch_user_leaderboard()

    if df_leaders.empty:
        st.info("No user leaderboard data available.")
        return

    df_leaders.columns = [c.upper() for c in df_leaders.columns]

    st.subheader("User Leaderboard")
    st.dataframe(df_leaders, use_container_width=True, hide_index=True)

    st.markdown("---")

    # User drill-down
    if "USER_NAME" in df_leaders.columns:
        selected_user = st.selectbox("Select a user for detailed view", df_leaders["USER_NAME"].tolist())

        if selected_user:
            st.subheader(f"Activity for: {selected_user}")

            user_row = df_leaders[df_leaders["USER_NAME"] == selected_user].iloc[0]

            mc1, mc2, mc3 = st.columns(3)
            if "TOTAL_CREDITS" in df_leaders.columns:
                mc1.metric("Total Credits", f"{user_row['TOTAL_CREDITS']:,.2f}")
            if "TOTAL_REQUESTS" in df_leaders.columns:
                mc2.metric("Total Requests", f"{user_row['TOTAL_REQUESTS']:,}")
            if "ACTIVE_DAYS" in df_leaders.columns:
                mc3.metric("Active Days", f"{user_row['ACTIVE_DAYS']}")

            # User daily trend
            end_date = datetime.now().date()
            start_date = end_date - timedelta(days=30)
            df_usage = fetch_unified_usage(str(start_date), str(end_date))

            if not df_usage.empty:
                df_usage.columns = [c.upper() for c in df_usage.columns]
                if "USER_NAME" in df_usage.columns:
                    user_daily = df_usage[df_usage["USER_NAME"] == selected_user]
                    if not user_daily.empty and "USAGE_DATE" in user_daily.columns:
                        user_daily["USAGE_DATE"] = pd.to_datetime(user_daily["USAGE_DATE"])
                        trend = user_daily.groupby("USAGE_DATE")["CREDITS"].sum().reset_index()
                        fig = px.line(
                            trend, x="USAGE_DATE", y="CREDITS",
                            title=f"Daily Credits - {selected_user}",
                            labels={"USAGE_DATE": "Date", "CREDITS": "Credits"}
                        )
                        fig.update_layout(template="plotly_white", height=300)
                        st.plotly_chart(fig, use_container_width=True)


# --- Page: Model & Cost Analysis ---
def render_model_cost():
    st.title("🧮 Model & Cost Analysis")
    st.markdown("Token usage and cost breakdown by model.")

    df = fetch_model_cost_breakdown()

    if df.empty:
        st.info("No model cost data available.")
        return

    df.columns = [c.upper() for c in df.columns]

    # Model summary table
    st.subheader("Model Breakdown")
    st.dataframe(df, use_container_width=True, hide_index=True)

    st.markdown("---")

    col_left, col_right = st.columns(2)

    with col_left:
        # Stacked bar: token types by model
        token_cols = [c for c in df.columns if "TOKEN" in c and c != "TOTAL_TOKENS"]
        if token_cols and "MODEL_NAME" in df.columns:
            melted = df.melt(
                id_vars=["MODEL_NAME"],
                value_vars=token_cols,
                var_name="Token Type",
                value_name="Tokens"
            )
            fig_stack = px.bar(
                melted, x="MODEL_NAME", y="Tokens", color="Token Type",
                title="Token Types by Model",
                barmode="stack",
                color_discrete_sequence=px.colors.qualitative.Safe
            )
            fig_stack.update_layout(template="plotly_white", height=400)
            st.plotly_chart(fig_stack, use_container_width=True)

    with col_right:
        # Token type distribution pie
        if token_cols:
            token_totals = df[token_cols].sum()
            fig_pie = px.pie(
                values=token_totals.values,
                names=token_totals.index,
                title="Token Type Distribution",
                color_discrete_sequence=px.colors.qualitative.Pastel
            )
            fig_pie.update_layout(height=400)
            st.plotly_chart(fig_pie, use_container_width=True)

    # Monthly cost trend with projection
    if "USAGE_MONTH" in df.columns and "TOTAL_COST_USD" in df.columns:
        st.subheader("Monthly Cost Trend")
        monthly = df.groupby("USAGE_MONTH")["TOTAL_COST_USD"].sum().reset_index()
        monthly["USAGE_MONTH"] = pd.to_datetime(monthly["USAGE_MONTH"])
        monthly = monthly.sort_values("USAGE_MONTH")

        fig_trend = go.Figure()
        fig_trend.add_trace(go.Scatter(
            x=monthly["USAGE_MONTH"], y=monthly["TOTAL_COST_USD"],
            mode="lines+markers", name="Actual Cost",
            line=dict(color="#29B5E8", width=3)
        ))

        # 30-day projection
        if len(monthly) >= 2:
            avg_growth = monthly["TOTAL_COST_USD"].diff().mean()
            last_date = monthly["USAGE_MONTH"].max()
            last_cost = monthly["TOTAL_COST_USD"].iloc[-1]
            proj_date = last_date + timedelta(days=30)
            proj_cost = last_cost + avg_growth

            fig_trend.add_trace(go.Scatter(
                x=[last_date, proj_date],
                y=[last_cost, proj_cost],
                mode="lines+markers", name="30-day Projection",
                line=dict(color="#FF6B6B", width=2, dash="dash")
            ))

        fig_trend.update_layout(
            template="plotly_white", height=350,
            title="Monthly Cost with Projection",
            xaxis_title="Month", yaxis_title="Cost (USD)"
        )
        st.plotly_chart(fig_trend, use_container_width=True)


# --- Page: Alerts & Budgets ---
def render_alerts_budgets():
    st.title("⚠️ Alerts & Budgets")
    st.markdown("Budget utilization and cost alert monitoring.")

    # Budget status
    st.subheader("User Budget Status")
    df_budgets = fetch_user_budgets()

    if not df_budgets.empty:
        df_budgets.columns = [c.upper() for c in df_budgets.columns]

        for _, row in df_budgets.iterrows():
            user = row.get("USER_NAME", "Unknown")
            limit = row.get("MONTHLY_CREDIT_LIMIT", 0)
            used = row.get("CREDITS_USED", 0)
            pct = row.get("UTILIZATION_PCT", 0)
            threshold = row.get("ALERT_THRESHOLD_PCT", 80)

            col_name, col_bar, col_status = st.columns([2, 5, 1])
            with col_name:
                st.markdown(f"**{user}**")
                st.caption(f"{used:.1f} / {limit:.0f} credits")
            with col_bar:
                color = "red" if pct >= threshold else "orange" if pct >= threshold * 0.75 else "green"
                st.progress(min(pct / 100, 1.0))
            with col_status:
                if pct >= threshold:
                    st.markdown("🔴")
                elif pct >= threshold * 0.75:
                    st.markdown("🟡")
                else:
                    st.markdown("🟢")
    else:
        st.info("No budget data configured.")

    st.markdown("---")

    # Recent alerts
    st.subheader("Recent Alerts")
    df_alerts = fetch_alerts(50)

    if not df_alerts.empty:
        df_alerts.columns = [c.upper() for c in df_alerts.columns]

        # Alert severity distribution
        if "SEVERITY" in df_alerts.columns:
            severity_counts = df_alerts["SEVERITY"].value_counts().reset_index()
            severity_counts.columns = ["Severity", "Count"]

            color_map = {"CRITICAL": "#FF4444", "WARNING": "#FFB347", "INFO": "#29B5E8"}
            fig_sev = px.bar(
                severity_counts, x="Severity", y="Count",
                title="Alert Severity Distribution",
                color="Severity",
                color_discrete_map=color_map
            )
            fig_sev.update_layout(template="plotly_white", height=300)
            st.plotly_chart(fig_sev, use_container_width=True)

        st.dataframe(df_alerts, use_container_width=True, hide_index=True)
    else:
        st.success("No recent alerts. All systems nominal.")


# --- Page: CoCo Activity ---
def render_coco_activity():
    st.title("🔎 CoCo Activity")
    st.markdown("Queries executed by Cortex Code sessions.")

    df = fetch_coco_activity(100)

    if df.empty:
        st.info("No CoCo query activity found.")
        return

    df.columns = [c.upper() for c in df.columns]

    # Summary metrics
    total_queries = len(df)
    success_count = df[df["EXECUTION_STATUS"] == "SUCCESS"].shape[0] if "EXECUTION_STATUS" in df.columns else total_queries
    success_rate = (success_count / total_queries * 100) if total_queries > 0 else 0
    avg_exec_time = df["TOTAL_ELAPSED_TIME_MS"].mean() if "TOTAL_ELAPSED_TIME_MS" in df.columns else 0

    m1, m2, m3, m4 = st.columns(4)
    m1.metric("Total Queries", f"{total_queries:,}")
    m2.metric("Success Rate", f"{success_rate:.1f}%")
    m3.metric("Avg Exec Time", f"{avg_exec_time:,.0f} ms")
    m4.metric("Unique Apps", f"{df['COCO_APP'].nunique() if 'COCO_APP' in df.columns else '-'}")

    st.markdown("---")

    # Query type distribution
    col_chart, col_table = st.columns([1, 1])

    with col_chart:
        if "QUERY_TYPE" in df.columns:
            type_counts = df["QUERY_TYPE"].value_counts().reset_index()
            type_counts.columns = ["Query Type", "Count"]
            fig_types = px.bar(
                type_counts, x="Query Type", y="Count",
                title="Query Type Distribution",
                color_discrete_sequence=["#29B5E8"]
            )
            fig_types.update_layout(template="plotly_white", height=350)
            st.plotly_chart(fig_types, use_container_width=True)

    with col_table:
        if "EXECUTION_STATUS" in df.columns:
            status_counts = df["EXECUTION_STATUS"].value_counts().reset_index()
            status_counts.columns = ["Status", "Count"]
            fig_status = px.pie(
                status_counts, values="Count", names="Status",
                title="Query Status Breakdown",
                color_discrete_map={"SUCCESS": "#4CAF50", "FAILED": "#FF4444", "RUNNING": "#FFB347"}
            )
            fig_status.update_layout(height=350)
            st.plotly_chart(fig_status, use_container_width=True)

    # Recent queries table
    st.subheader("Recent Queries")
    display_cols = [c for c in ["QUERY_DATE", "USER_NAME", "QUERY_TYPE", "EXECUTION_STATUS",
                                "TOTAL_ELAPSED_TIME_MS", "COCO_APP", "QUERY_TEXT_PREVIEW"] if c in df.columns]
    if display_cols:
        st.dataframe(df[display_cols], use_container_width=True, hide_index=True)
    else:
        st.dataframe(df, use_container_width=True, hide_index=True)


# --- Page Router ---
if page == "📊 Executive Summary":
    render_executive_summary()
elif page == "👥 User Analytics":
    render_user_analytics()
elif page == "🧮 Model & Cost Analysis":
    render_model_cost()
elif page == "⚠️ Alerts & Budgets":
    render_alerts_budgets()
elif page == "🔎 CoCo Activity":
    render_coco_activity()

# Footer
st.sidebar.markdown("---")
st.sidebar.markdown("Built with Streamlit in Snowflake")
st.sidebar.markdown(f"Schema: `{SCHEMA}`")
