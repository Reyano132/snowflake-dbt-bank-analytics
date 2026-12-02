"""
Retail Bank Analytics dashboard - Streamlit in Snowflake.

Reads the dbt marts built in the dev environment (BANK_ANALYTICS_DEV.DBT_DEV_MARTS).

Deploy:
  1. Snowsight > Projects > Streamlit > + Streamlit App
  2. Role BANK_ADMIN, warehouse BANK_BI_WH, location BANK_ANALYTICS_DEV.PUBLIC
  3. Replace the sample code with this file and click Run.
If you changed DBT_DEV_SCHEMA in scripts/set_env.ps1, change MARTS_SCHEMA below to match.
"""
from decimal import Decimal

import altair as alt
import pandas as pd
import streamlit as st
from snowflake.snowpark.context import get_active_session

DATABASE = "BANK_ANALYTICS_DEV"
MARTS_SCHEMA = "DBT_DEV_MARTS"
MARTS = f"{DATABASE}.{MARTS_SCHEMA}"

st.set_page_config(page_title="Retail Bank Analytics", layout="wide")
session = get_active_session()


# ----------------------------------------------------------------------------- data
@st.cache_data(ttl=600)
def load(table: str) -> pd.DataFrame:
    df = session.table(f"{MARTS}.{table}").to_pandas()
    # Snowflake NUMBER(p,s) arrives as Python Decimal: convert so pandas/Altair can do math
    for col in df.columns:
        if df[col].dtype == object and df[col].map(lambda v: isinstance(v, Decimal)).any():
            df[col] = df[col].astype(float)
    return df


try:
    loans = load("MART_LOAN_RISK_FEATURES")
    customers = load("MART_CUSTOMER_360")
    cashflow = load("MART_REGIONAL_CASHFLOW_MONTHLY")
except Exception as exc:  # most likely: dbt build not run yet, or wrong schema name
    st.error(f"Could not read the marts in {MARTS}. Run `dbt build` first and check MARTS_SCHEMA.\n\n{exc}")
    st.stop()

loans["GRANTED_YEAR"] = pd.to_datetime(loans["GRANTED_DATE"]).dt.year
cashflow["MONTH_START_DATE"] = pd.to_datetime(cashflow["MONTH_START_DATE"])


# ----------------------------------------------------------------------------- filters
st.sidebar.header("Filters")
all_regions = sorted(customers["REGION_NAME"].dropna().unique())
regions = st.sidebar.multiselect("Region", all_regions, default=all_regions)
year_min, year_max = int(loans["GRANTED_YEAR"].min()), int(loans["GRANTED_YEAR"].max())
years = st.sidebar.slider("Loan granted between", year_min, year_max, (year_min, year_max))
st.sidebar.caption(f"Source: `{MARTS}`")

if not regions:
    st.warning("Pick at least one region.")
    st.stop()

loans_f = loans[loans["REGION_NAME"].isin(regions) & loans["GRANTED_YEAR"].between(*years)]
customers_f = customers[customers["REGION_NAME"].isin(regions)]
cashflow_f = cashflow[cashflow["REGION_NAME"].isin(regions)]

st.title("Retail Bank Analytics")
st.caption("Czech retail bank, 1993-1998 · Snowflake + dbt")

tab_risk, tab_customers, tab_cash = st.tabs(["Loan risk", "Customers", "Cash flow"])


def pct(x: float) -> str:
    return "–" if pd.isna(x) else f"{x:.1%}"


# ----------------------------------------------------------------------------- loan risk
with tab_risk:
    if loans_f.empty:
        st.info("No loans match the filters.")
    else:
        c1, c2, c3, c4 = st.columns(4)
        c1.metric("Loans", f"{len(loans_f):,}")
        c2.metric("Loan volume", f"{loans_f['LOAN_AMOUNT'].sum() / 1e6:,.1f} M CZK")
        c3.metric("Default rate", pct(loans_f["IS_DEFAULT"].mean()))
        c4.metric("High-risk share", pct((loans_f["RISK_BAND"] == "high").mean()))

        left, right = st.columns(2)
        with left:
            st.subheader("Default rate by region")
            by_region = (loans_f.groupby("REGION_NAME")
                         .agg(loans=("LOAN_ID", "count"), default_rate=("IS_DEFAULT", "mean"))
                         .reset_index())
            st.altair_chart(
                alt.Chart(by_region).mark_bar().encode(
                    x=alt.X("default_rate:Q", title="Default rate", axis=alt.Axis(format="%")),
                    y=alt.Y("REGION_NAME:N", sort="-x", title=None),
                    tooltip=["REGION_NAME", "loans", alt.Tooltip("default_rate:Q", format=".1%")],
                ),
                use_container_width=True,
            )
        with right:
            st.subheader("Does the risk band rank defaults?")
            by_band = (loans_f.groupby("RISK_BAND")
                       .agg(loans=("LOAN_ID", "count"), default_rate=("IS_DEFAULT", "mean"))
                       .reindex(["low", "medium", "high"]).dropna(how="all").reset_index())
            st.altair_chart(
                alt.Chart(by_band).mark_bar().encode(
                    x=alt.X("RISK_BAND:N", sort=["low", "medium", "high"], title="Risk band"),
                    y=alt.Y("default_rate:Q", title="Default rate", axis=alt.Axis(format="%")),
                    color=alt.Color("RISK_BAND:N", legend=None,
                                    scale=alt.Scale(domain=["low", "medium", "high"],
                                                    range=["#4c9a6a", "#e0a93b", "#c8553d"])),
                    tooltip=["RISK_BAND", "loans", alt.Tooltip("default_rate:Q", format=".1%")],
                ),
                use_container_width=True,
            )

        st.subheader("Account behaviour in the 6 months before the loan")
        features = {
            "AVG_BALANCE": "Average balance",
            "MIN_BALANCE": "Lowest balance",
            "AVG_MONTHLY_INFLOW": "Monthly inflow",
            "PAYMENT_TO_INCOME_RATIO": "Instalment / inflow",
            "CASH_WITHDRAWAL_SHARE": "Cash share of spending",
            "MONTHS_WITH_NEGATIVE_BALANCE": "Months with negative balance",
        }
        compare = loans_f.groupby("IS_DEFAULT")[list(features)].mean().T.rename(index=features)
        compare = compare.rename(columns={False: "Repaid / on track", True: "Defaulted"})
        st.dataframe(compare.style.format("{:,.2f}"), use_container_width=True)

        st.subheader("Running loans flagged high risk")
        watch = loans_f[loans_f["STATUS_NAME"].str.startswith("running") & (loans_f["RISK_BAND"] == "high")]
        st.dataframe(
            watch[["LOAN_ID", "REGION_NAME", "DISTRICT_NAME", "GRANTED_DATE", "LOAN_AMOUNT",
                   "MONTHLY_PAYMENT", "STATUS_NAME", "MIN_BALANCE", "PENALTY_INTEREST_CHARGES"]]
            .sort_values("LOAN_AMOUNT", ascending=False),
            use_container_width=True, hide_index=True,
        )

# ----------------------------------------------------------------------------- customers
with tab_customers:
    c1, c2, c3, c4 = st.columns(4)
    c1.metric("Clients", f"{len(customers_f):,}")
    c2.metric("Avg tenure", f"{customers_f['TENURE_MONTHS'].mean():.0f} months")
    c3.metric("Hold a card", pct((customers_f["N_CARDS"] > 0).mean()))
    c4.metric("Hold a loan", pct(customers_f["HAS_LOAN"].mean()))

    left, right = st.columns(2)
    with left:
        st.subheader("Customer segments")
        seg = customers_f["CUSTOMER_SEGMENT"].value_counts().rename_axis("segment").reset_index(name="clients")
        st.altair_chart(
            alt.Chart(seg).mark_bar().encode(
                x=alt.X("clients:Q", title="Clients"),
                y=alt.Y("segment:N", sort="-x", title=None),
                tooltip=["segment", "clients"],
            ),
            use_container_width=True,
        )
    with right:
        st.subheader("Age and gender")
        ages = customers_f.groupby(["AGE_BAND", "GENDER"]).size().reset_index(name="clients")
        st.altair_chart(
            alt.Chart(ages).mark_bar().encode(
                x=alt.X("AGE_BAND:N", title="Age band", sort=["18-24", "25-34", "35-49", "50-64", "65+"]),
                y=alt.Y("clients:Q", title="Clients"),
                color=alt.Color("GENDER:N", title="Gender"),
                tooltip=["AGE_BAND", "GENDER", "clients"],
            ),
            use_container_width=True,
        )

    st.subheader("By region")
    region_table = customers_f.groupby("REGION_NAME").agg(
        clients=("CLIENT_ID", "count"),
        avg_balance_12m=("AVG_MONTH_END_BALANCE_12M", "mean"),
        inflow_12m=("INFLOW_12M", "sum"),
        with_loan=("HAS_LOAN", "mean"),
    ).sort_values("clients", ascending=False)
    st.dataframe(
        region_table.style.format({"avg_balance_12m": "{:,.0f}", "inflow_12m": "{:,.0f}", "with_loan": "{:.1%}"}),
        use_container_width=True,
    )

# ----------------------------------------------------------------------------- cash flow
with tab_cash:
    totals = cashflow_f.groupby("MONTH_START_DATE")[["DEPOSITS", "WITHDRAWALS", "NET_FLOW"]].sum().reset_index()
    last12 = totals[totals["MONTH_START_DATE"] > totals["MONTH_START_DATE"].max() - pd.DateOffset(months=12)]
    c1, c2, c3 = st.columns(3)
    c1.metric("Deposits, last 12 months", f"{last12['DEPOSITS'].sum() / 1e6:,.1f} M CZK")
    c2.metric("Withdrawals, last 12 months", f"{last12['WITHDRAWALS'].sum() / 1e6:,.1f} M CZK")
    c3.metric("Net inflow, last 12 months", f"{last12['NET_FLOW'].sum() / 1e6:,.1f} M CZK")

    st.subheader("Deposits vs. withdrawals")
    long = totals.melt("MONTH_START_DATE", ["DEPOSITS", "WITHDRAWALS"], var_name="flow", value_name="amount")
    st.altair_chart(
        alt.Chart(long).mark_line().encode(
            x=alt.X("MONTH_START_DATE:T", title=None),
            y=alt.Y("amount:Q", title="CZK"),
            color=alt.Color("flow:N", title=None),
            tooltip=[alt.Tooltip("MONTH_START_DATE:T", format="%b %Y"), "flow", alt.Tooltip("amount:Q", format=",.0f")],
        ),
        use_container_width=True,
    )

    st.subheader("Net inflow by region")
    st.altair_chart(
        alt.Chart(cashflow_f).mark_line().encode(
            x=alt.X("MONTH_START_DATE:T", title=None),
            y=alt.Y("NET_FLOW:Q", title="Net inflow (CZK)"),
            color=alt.Color("REGION_NAME:N", title="Region"),
            tooltip=[alt.Tooltip("MONTH_START_DATE:T", format="%b %Y"), "REGION_NAME",
                     alt.Tooltip("NET_FLOW:Q", format=",.0f"), "ACTIVE_ACCOUNTS"],
        ),
        use_container_width=True,
    )
