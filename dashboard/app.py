import pandas as pd
import streamlit as st
from database import DashboardError, inspect_reports

st.set_page_config(page_title="Furniture Analytics", page_icon="🪑", layout="centered")

st.caption("FURNITURE ANALYTICS  /  DATA SOURCE")
st.title("Warehouse connection")
st.write("PostgreSQL · furniture_dwh · dbt_dev_marts")
st.button("Check connection", type="primary")

try:
    with st.spinner("Checking reporting tables…"):
        reports = inspect_reports()
except DashboardError as error:
    st.error(str(error))
    st.stop()

st.success(f"Connected as furniture_dashboard · Read-only · {len(reports)}/7 reports")
st.dataframe(pd.DataFrame(reports), hide_index=True, width="stretch")

if any(report["Data"] == "Empty" for report in reports):
    st.info("Empty tables are accessible but currently contain no rows.")
