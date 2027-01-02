from collections import defaultdict
from decimal import Decimal, ROUND_HALF_UP
from html import escape

import pandas as pd
import plotly.graph_objects as go
import streamlit as st
from sales_charts import CHART_CONFIG, timeline
from ui import number, percent, section

SOURCES = (
    ("stock_units", "From stock", "#11665B"),
    ("production_units", "To production", "#C46B27"),
)


def share_of(count, total):
    if not total:
        return None
    ratio = Decimal(100) * count / total
    return ratio.quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def totals_by(rows, *fields):
    groups = defaultdict(lambda: {"units": 0, "stock_units": 0, "production_units": 0})
    for row in rows:
        key = tuple(row[field] for field in fields)
        totals = groups[key]
        for field in totals:
            totals[field] += int(row[field])
    return groups


def chart_rows(rows, start, end, monthly):
    if monthly:
        groups = totals_by(rows, "period_start")
        return [
            (tick, label, groups.get((day,)))
            for day, tick, label in timeline(rows, start, end, monthly=True)
        ]
    groups = totals_by(rows, "category_name")
    ranked = sorted(groups.items(), key=lambda item: (-item[1]["units"], item[0]))
    return [(escape(name), escape(name), totals) for (name,), totals in ranked]


def details(label, row):
    if not row:
        return ""
    lines = [f"<b>{label}</b> · {number(row['units'])} units"]
    for field, name, _ in SOURCES:
        share = share_of(row[field], row["units"])
        lines.append(f"{name} · {number(row[field])} ({percent(share)})")
    return "<br>".join(lines)


def fulfillment_figure(points, relative):
    labels = [tick for tick, _, _ in points]
    tips = [details(label, row) for _, label, row in points]
    chart = go.Figure()
    for field, name, color in SOURCES:
        values, texts = [], []
        for _, _, row in points:
            if row is None:
                values.append(None)
                texts.append("")
                continue
            ratio = 100 * row[field] / row["units"]
            values.append(ratio if relative else row[field])
            text = f"{ratio:.1f}%" if relative else number(row[field])
            texts.append(text if ratio >= 14 else "")
        chart.add_bar(
            name=name, orientation="h", x=values, y=labels, marker_color=color,
            text=texts, textposition="inside", insidetextanchor="middle",
            textfont=dict(color="white", size=12), insidetextfont=dict(color="white"),
            customdata=tips, hovertemplate="%{customdata}<extra></extra>",
        )
    chart.update_layout(
        template="plotly_white", barmode="stack", bargap=0.32,
        height=max(235, 39 * len(points) + 100), margin=dict(l=8, r=16, t=48, b=10),
        uniformtext=dict(minsize=10, mode="hide"),
        paper_bgcolor="rgba(0,0,0,0)", plot_bgcolor="rgba(0,0,0,0)",
        font=dict(family="Arial, sans-serif", size=13, color="#39554D"),
        hoverlabel=dict(bgcolor="#FFFFFF", font_color="#16382F", align="left"),
        legend=dict(
            orientation="h", x=0, y=1.02, yanchor="bottom", font_size=12,
            traceorder="normal", itemclick=False, itemdoubleclick=False,
        ),
        yaxis=dict(
            type="category", categoryorder="array", categoryarray=labels,
            tickmode="array", tickvals=labels, ticktext=labels,
            autorange="reversed", automargin=True, showgrid=False,
        ),
        xaxis=dict(
            range=[0, 100] if relative else None, rangemode="tozero",
            title="Share of ordered units" if relative else "Ordered units",
            ticksuffix="%" if relative else "", tickformat=",.0f",
            dtick=20 if relative else (1 if max(r["units"] for _, _, r in points if r) < 6 else None),
            gridcolor="#DCE5DE", zerolinecolor="#A6BEB3", automargin=True,
        ),
    )
    return chart


def product_table(rows):
    groups = totals_by(rows, "product_id", "product_name", "category_name")
    records = []
    for (_, name, category), row in groups.items():
        records.append({
            "Product": name or "Unknown product",
            "Category": category,
            "Ordered": row["units"],
            "From stock": row["stock_units"],
            "To production": row["production_units"],
            "Stock share": float(share_of(row["stock_units"], row["units"])),
            "Production share": float(share_of(row["production_units"], row["units"])),
        })
    return pd.DataFrame(records).sort_values(
        ["To production", "Ordered", "Product"], ascending=[False, False, True]
    )


def fulfillment_panel(data, start, end):
    section(
        "Fulfillment mix",
        "By order date · Includes open orders and excludes cancellations. "
        "These quantities show how ordered units were allocated.",
    )
    rows = data["fulfillment"]
    if not rows:
        st.info("No order lines match the selected dates and product filters.")
        return
    invalid = sum(row["inconsistent_lines"] for row in rows)
    if invalid:
        st.warning(
            f"Check the stock and production split on {number(invalid)} order lines. "
            "The breakdown is hidden until the quantities reconcile."
        )
        return
    a, b, c = st.columns(3)
    a.metric("Ordered units", number(data["units"]), border=True)
    b.metric("From stock", percent(data["stock_pct"]), border=True)
    c.metric("To production", percent(data["production_pct"]), border=True)
    with st.container(border=True):
        section(
            "Stock vs. production",
            f"{number(data['stock_units'])} units allocated from stock · "
            f"{number(data['production_units'])} units assigned to production",
        )
        revision = st.session_state.get("revision", 0)
        left, right = st.columns(2)
        with left:
            group = st.radio(
                "Group by", ("Month", "Category"), horizontal=True,
                key=f"fulfillment_group_{revision}",
            )
        with right:
            mode = st.radio(
                "Show allocation as", ("Share (%)", "Units"), horizontal=True,
                key=f"fulfillment_mode_{revision}",
            )
        monthly = group == "Month"
        points = chart_rows(rows, start, end, monthly)
        st.plotly_chart(
            fulfillment_figure(points, mode == "Share (%)"),
            key="fulfillment_mix", theme=None, width="stretch", config=CHART_CONFIG,
        )
        if monthly:
            st.caption(
                "Hover for units and shares. An asterisk marks a partial month. "
                "Blank rows indicate months without matching orders."
            )
        else:
            st.caption("Categories are sorted by ordered units. Each bar covers the selected period.")
        with st.expander("Product breakdown"):
            st.caption("Sorted by units assigned to production. Names and categories follow the order lines.")
            st.dataframe(
                product_table(rows), hide_index=True, width="stretch",
                column_config={
                    "Stock share": st.column_config.NumberColumn(format="%.2f%%"),
                    "Production share": st.column_config.NumberColumn(format="%.2f%%"),
                },
            )
