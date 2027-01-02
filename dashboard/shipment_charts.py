from math import ceil

import pandas as pd
import plotly.graph_objects as go
import streamlit as st
from sales_charts import CHART_CONFIG, timeline
from ui import number, percent, section

STATUSES = (
    ("early_orders", "Early", "#11665B"),
    ("on_deadline_orders", "On deadline", "#79B9B0"),
    ("late_orders", "Late", "#BC493C"),
)


def delay_label(value):
    return f"{number(value, 2)} days" if value is not None else "N/A"


def month_details(row, label):
    total = row["shipped_orders"]
    lines = [f"<b>{label}</b> · {number(total)} orders"]
    for field, name, _ in STATUSES:
        count = row[field]
        lines.append(f"{name} · {number(count)} ({percent(100 * count / total)})")
    on_time = row["early_orders"] + row["on_deadline_orders"]
    lines.append(f"<b>On time · {percent(100 * on_time / total)}</b>")
    lines.append(f"Average delay when late · {delay_label(row['avg_late_days'])}")
    return "<br>".join(lines)


def shipment_figure(rows, points, share):
    months = {row["period_start"]: row for row in rows}
    labels = [tick for _, tick, _ in points]
    details = [
        month_details(months[day], label) if day in months else ""
        for day, _, label in points
    ]
    chart = go.Figure()
    for field, name, color in STATUSES:
        values = []
        for day, _, _ in points:
            row = months.get(day)
            if row is None:
                values.append(None)
            elif share:
                values.append(100 * row[field] / row["shipped_orders"])
            else:
                values.append(row[field])
        chart.add_bar(
            name=name, x=labels, y=values, marker_color=color, customdata=details,
            hovertemplate="%{customdata}<extra></extra>",
        )
    step = max(1, ceil(len(labels) / 8))
    ticks = labels[::step]
    if ticks[-1] != labels[-1]:
        if (len(labels) - 1) % step < step / 2:
            ticks.pop()
        ticks.append(labels[-1])
    chart.update_layout(
        template="plotly_white", barmode="stack", bargap=0.55 if len(labels) == 1 else 0.28,
        paper_bgcolor="rgba(0,0,0,0)", plot_bgcolor="rgba(0,0,0,0)",
        height=385, margin=dict(l=12, r=18, t=12, b=14),
        font=dict(family="Arial, sans-serif", size=13, color="#39554D"),
        hoverlabel=dict(bgcolor="#FFFFFF", font_color="#16382F", align="left"),
        legend=dict(
            orientation="h", x=0, y=-0.22, yanchor="top", font_size=12,
            traceorder="normal", itemclick=False, itemdoubleclick=False,
        ),
        xaxis=dict(
            type="category", categoryorder="array", categoryarray=labels,
            tickmode="array", tickvals=ticks, ticktext=ticks, showgrid=False,
            tickangle=-25 if len(ticks) > 4 else 0, automargin=True,
        ),
        yaxis=dict(
            title="Share of orders" if share else "Orders",
            range=[0, 100] if share else None, rangemode="tozero",
            ticksuffix="%" if share else "", tickformat=",.0f",
            dtick=20 if share else (1 if max(r["shipped_orders"] for r in rows) < 6 else None),
            gridcolor="#DCE5DE", zerolinecolor="#A6BEB3", automargin=True,
        ),
    )
    return chart


def late_orders(data):
    rows = data["late_shipments"]
    if not rows:
        st.caption("All eligible orders shipped by the required date.")
        return
    st.caption(
        f"Late orders only · Average delay {delay_label(data['avg_late_days'])} · "
        f"Longest delay {number(data['max_late_days'])} d"
    )
    with st.expander(f"Longest delays · {len(rows)} of {number(data['late_orders'])} late orders"):
        table = pd.DataFrame(rows).rename(columns={
            "order_id": "Order ID",
            "required_date": "Required date",
            "shipped_date": "Shipped date",
            "delay_days": "Days late",
        })
        st.dataframe(
            table, hide_index=True, width="stretch",
            column_config={"Order ID": st.column_config.NumberColumn(format="%d")},
        )


def shipment_panel(data, start, end):
    section(
        "Shipment timing",
        "By dispatch date · Each non-cancelled order with a known deadline counts once.",
    )
    total = data["eligible_orders"]
    if not total:
        st.info("No eligible shipments in this selection.")
        return
    for column, (field, label, _) in zip(st.columns(3), STATUSES):
        column.metric(label, number(data[field]), border=True)
    with st.container(border=True):
        section(
            "Monthly shipment mix",
            f"On time · {percent(data['on_time_pct'])} "
            f"({number(data['on_time_orders'])} of {number(total)} orders) · "
            "Includes early shipments and those sent on the deadline.",
        )
        mode = st.radio(
            "Show shipments as", ("Share (%)", "Orders"), horizontal=True,
            key=f"shipment_mode_{st.session_state.get('revision', 0)}",
        )
        rows = data["shipment_months"]
        if rows:
            points = timeline(rows, start, end, monthly=True)
            st.plotly_chart(
                shipment_figure(rows, points, mode == "Share (%)"),
                key="shipment_timing", theme=None, width="stretch", config=CHART_CONFIG,
            )
            st.caption(
                "Hover for counts, shares and delays. An asterisk marks a partial month. "
                "Gaps between bars indicate months without eligible dispatches."
            )
        else:
            st.warning("Monthly shipment data is missing. Check the reporting models.")
        late_orders(data)
