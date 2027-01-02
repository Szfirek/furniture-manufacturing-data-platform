from collections import Counter

import pandas as pd
import streamlit as st
from capacity_charts import capacity_panel
from database import REPORTS, DashboardError
from reporting import load_catalog, load_dashboard, refresh
from sales_charts import sales_panel
from ui import STYLES, brand, header, kpi_cards, money, number, percent, section

st.set_page_config(
    page_title="Furniture Analytics",
    page_icon="🪑",
    layout="wide",
    initial_sidebar_state="expanded",
)


def reset_filters():
    st.session_state["revision"] = st.session_state.get("revision", 0) + 1


def product_labels(products, category):
    choices = {}
    for row in products:
        if category is not None and row["category_name"] != category:
            continue
        key = row["product_id"]
        if key not in choices or row["priority"] > choices[key]["priority"]:
            choices[key] = row
    counts = Counter(row["product_name"] for row in choices.values())
    return {
        key: row["product_name"] if counts[row["product_name"]] == 1
        else f'{row["product_name"]} · {row["category_name"]}'
        for key, row in choices.items()
    }


def filter_panel(first, last, products):
    key = str(st.session_state.get("revision", 0))
    with st.sidebar:
        st.subheader("Filters")
        period = st.date_input(
            "Reporting period",
            value=(first, last),
            min_value=first,
            max_value=last,
            format="DD/MM/YYYY",
            key="period_" + key,
        )
        categories = sorted({row["category_name"] for row in products})
        category = st.selectbox(
            "Category",
            categories,
            index=None,
            placeholder="All categories",
            key="category_" + key,
        )
        labels = product_labels(products, category)
        product = st.selectbox(
            "Product",
            sorted(labels, key=lambda item: labels[item].casefold()),
            index=None,
            format_func=lambda item: labels.get(item, "All products"),
            placeholder="All products",
            key=f"product_{key}_{category!r}",
        )
        st.caption("Product filters apply to orders and their shipments. Capacity covers the factory.")
        st.markdown("**Sales trends**")
        interval = st.radio(
            "Trend interval", ("Monthly", "Daily"), horizontal=True, key="interval_" + key
        )
        split = st.toggle("Split by category", value=True, key="split_" + key)
        st.button("Reset filters", on_click=reset_filters, width="stretch")
        st.divider()
        st.caption("PostgreSQL · dbt_dev_marts")
        st.caption(f"Read-only access · {len(REPORTS)} reports")
        st.caption("Results are cached for up to 5 minutes.")
    if not period or len(period) != 2:
        st.info("Select the start and end dates to view results.")
        st.stop()
    return period[0], period[1], category, product, interval == "Monthly", split


def overview(data, categories, start, end, monthly, names):
    kpi_cards(data)
    if not categories:
        st.info("No matching order lines. Try a wider period or reset the product filters.")
        return
    sales_panel(data, start, end, monthly, names)
    section(
        "Order mix",
        "By order date. An order can contain products from multiple categories.",
    )
    table = pd.DataFrame(categories).rename(columns={
        "category_name": "Category",
        "orders": "Orders",
        "units": "Units",
        "order_value": "Order value",
        "coverage_pct": "Cost coverage",
        "margin_pct": "Est. margin",
    })
    for name in ("Order value", "Cost coverage", "Est. margin"):
        table[name] = pd.to_numeric(table[name], errors="coerce")
    st.dataframe(
        table,
        hide_index=True,
        width="stretch",
        column_config={
            "Order value": st.column_config.NumberColumn(format="%.2f PLN"),
            "Cost coverage": st.column_config.NumberColumn(format="%.2f%%"),
            "Est. margin": st.column_config.NumberColumn(format="%.2f%%"),
        },
    )
    st.caption("Orders without a historical product version use current catalog labels. Costs still use the order date.")


def production(data):
    section("Factory plan", "Full reporting period · Planned hours for the whole factory, including future work.")
    a, b, c = st.columns(3)
    a.metric("Utilization", percent(data["utilization_pct"]), border=True)
    b.metric("Days above 80%", number(data["high_load_days"]), border=True)
    c.metric("Overloaded days", number(data["overload_days"]), border=True)
    if not data["working_days"]:
        st.info("There are no days with positive capacity in this period.")
    if data["overload_days"]:
        st.warning("Planned hours exceed available hours on at least one day.")
    capacity_panel(data["capacity_days"])
    section("Shipment timing", "By dispatch date · One shipment per order with a known deadline.")
    if data["eligible_orders"]:
        a, b, c = st.columns(3)
        a.metric("Early", number(data["early_orders"]), border=True)
        b.metric("On deadline", number(data["on_deadline_orders"]), border=True)
        c.metric("Late", number(data["late_orders"]), border=True)
    else:
        st.info("No eligible shipments in this selection.")
    section("Fulfillment mix", "By order date · Share of ordered units.")
    a, b = st.columns(2)
    a.metric("From stock", percent(data["stock_pct"]), border=True)
    b.metric("To production", percent(data["production_pct"]), border=True)


def costs(data):
    section(
        "Historical cost coverage",
        "Only order lines with one complete cost period contribute to estimated margin.",
    )
    if not data["line_count"]:
        st.info("No order lines match your selection.")
        return
    a, b, c = st.columns(3)
    a.metric("Covered order value", money(data["covered_revenue"]), border=True)
    b.metric("Manufacturing cost", money(data["estimated_cost"]), border=True)
    c.metric("Estimated margin", percent(data["margin_pct"]), border=True)
    st.caption(f'Cost coverage by order value · {percent(data["coverage_pct"])}')
    if data["overlapping_periods"]:
        st.warning("More than one cost period matched some lines. Check the reporting tests.")
    if not data["covered_items"]:
        st.info("No complete costs match these orders. Orders may predate the first snapshot.")
    st.dataframe(
        pd.DataFrame({
            "Cost status": ["Covered", "No period", "Incomplete", "Ambiguous"],
            "Order lines": [
                data["covered_items"], data["no_period"],
                data["incomplete_cost"], data["overlapping_periods"],
            ],
        }),
        hide_index=True,
        width="stretch",
    )
    st.caption("Cost estimates use observed prices with the current bill of materials and labor rate.")


def main():
    st.html(STYLES)
    with st.sidebar:
        brand()
        st.button("Refresh data", type="primary", on_click=refresh, width="stretch")
    with st.spinner("Loading reporting filters…"):
        first, last, products = load_catalog()
    if first is None or last is None:
        st.info("No reporting dates are available. Refresh after the next warehouse load.")
        return
    start, end, category, product, monthly, split = filter_panel(first, last, products)
    with st.spinner("Calculating metrics…"):
        data, categories, retrieved = load_dashboard(start, end, category, product, monthly, split)
    header(start, end, retrieved)
    executive, operations, margin = st.tabs([
        "Executive overview", "Production & fulfillment", "Cost & margin analysis"
    ])
    with executive:
        names = sorted({item["category_name"] for item in products})
        overview(data, categories, start, end, monthly, names)
    with operations:
        production(data)
    with margin:
        costs(data)


try:
    main()
except DashboardError as error:
    st.error(str(error))
    st.info("Check the warehouse connection, then choose Refresh data.")
