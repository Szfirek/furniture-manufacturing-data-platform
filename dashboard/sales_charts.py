from calendar import monthrange
from datetime import timedelta
from html import escape
from math import ceil

import plotly.graph_objects as go
import streamlit as st
from ui import money, percent, section

COLORS = (
    "#11665B", "#BF661E", "#4969B1", "#9D4982",
    "#6B811E", "#147F9B", "#AD4343", "#7361A3",
)
SYMBOLS = ("circle", "diamond", "square", "triangle-up", "cross", "triangle-down")
CHART_CONFIG = {
    "displaylogo": False,
    "scrollZoom": False,
    "modeBarButtonsToRemove": ["lasso2d", "select2d"],
}


def changes(data):
    previous = data["previous"]
    current_value = data["order_value_after_discount"]
    baseline = previous["order_value"]
    growth = None
    if current_value is not None and baseline is not None and baseline > 0:
        growth = 100 * (current_value - baseline) / baseline
    margin_delta = None
    if data["margin_pct"] is not None and previous["margin_pct"] is not None:
        margin_delta = data["margin_pct"] - previous["margin_pct"]
    return growth, margin_delta


def timeline(rows, start, end, monthly):
    first = min(row["period_start"] for row in rows)
    last = max(row["period_start"] for row in rows)
    points = []
    cursor = first
    while cursor <= last:
        if monthly:
            finish = cursor.replace(day=monthrange(cursor.year, cursor.month)[1])
            lower, upper = max(cursor, start), min(finish, end)
            partial = lower != cursor or upper != finish
            tick = cursor.strftime("%b %Y") + ("*" if partial else "")
            label = f"{lower:%d}–{upper:%d %b %Y}" if partial else tick
        else:
            finish = cursor
            tick = label = cursor.strftime("%d %b %Y")
        points.append((cursor, tick, label))
        cursor = finish + timedelta(days=1)
    return points


def trend_figure(rows, points, names, metric):
    margin = metric == "margin_pct"
    colors = {name: index for index, name in enumerate(names)}
    by_series = {}
    for row in rows:
        by_series.setdefault(row["series"], {})[row["period_start"]] = row

    chart = go.Figure()
    ticks = [tick for _, tick, _ in points]
    for name in sorted(by_series):
        index = colors.get(name, 0)
        color = "#6B7480" if name == "Unknown category" else COLORS[index % len(COLORS)]
        values, details = [], []
        for day, _, label in points:
            row = by_series[name].get(day)
            if row is None or row[metric] is None:
                values.append(None)
                details.append([label, "", "", "", ""])
                continue
            values.append(float(row[metric]))
            details.append([
                label, money(row["order_value"]), percent(row["margin_pct"]),
                percent(row["coverage_pct"]), money(row["estimated_margin"]),
            ])
        if not any(value is not None for value in values):
            continue
        chart.add_trace(go.Scatter(
            name=escape(name),
            x=ticks,
            y=values,
            mode="lines+markers",
            connectgaps=False,
            line=dict(width=2.5, color=color),
            marker=dict(
                size=8 if len(ticks) <= 35 else 5,
                symbol=SYMBOLS[index % len(SYMBOLS)],
                line=dict(color="white", width=0.8),
            ),
            customdata=details,
            hovertemplate=(
                "<b>%{fullData.name}</b> · %{customdata[0]}<br>"
                "Order value · %{customdata[1]}<br>"
                "Estimated margin · %{customdata[2]}<br>"
                "Cost coverage · %{customdata[3]}<br>"
                "Margin amount · %{customdata[4]}<extra></extra>"
            ),
        ))
    step = max(1, ceil(len(ticks) / 8))
    shown = ticks[::step]
    if shown[-1] != ticks[-1]:
        if len(ticks) > 8 and (len(ticks) - 1) % step < step / 2:
            shown.pop()
        shown.append(ticks[-1])
    chart.update_layout(
        template="plotly_white",
        paper_bgcolor="rgba(0,0,0,0)",
        plot_bgcolor="rgba(0,0,0,0)",
        height=368 if len(chart.data) <= 5 else 420,
        margin=dict(l=12, r=20, t=14, b=14),
        font=dict(family="Arial, sans-serif", size=13, color="#39554D"),
        hoverlabel=dict(bgcolor="#FFFFFF", font_color="#16382F", namelength=-1),
        hovermode="closest",
        showlegend=True,
        legend=dict(orientation="h", x=0, y=-0.20, yanchor="top", font_size=12),
        xaxis=dict(
            type="category", categoryorder="array", categoryarray=ticks,
            tickmode="array", tickvals=shown, ticktext=shown,
            automargin=True, showgrid=False, tickangle=-25 if len(shown) > 5 else 0,
        ),
        yaxis=dict(
            title="Estimated margin" if margin else "Order value (PLN)",
            ticksuffix="%" if margin else "",
            tickformat=",.1f" if margin else ",.0f",
            rangemode="normal" if margin else "tozero",
            gridcolor="#DCE5DE", zeroline=True, zerolinecolor="#A6BEB3",
            automargin=True, nticks=6,
        ),
    )
    return chart


def render_plot(rows, points, names, metric):
    figure = trend_figure(rows, points, names, metric)
    if not figure.data:
        st.info("No margin can be calculated. Select a period with covered order value above zero.")
        return
    st.plotly_chart(
        figure, key="trend_" + metric, theme=None, width="stretch", config=CHART_CONFIG
    )


def sales_panel(data, start, end, monthly, names):
    rows = data["trend"]
    if not rows:
        st.info("No trend data for this selection. Refresh after the reporting models finish.")
        return
    previous = data["previous"]
    growth, margin_delta = changes(data)
    points = timeline(rows, start, end, monthly)
    interval = "Monthly" if monthly else "Daily"
    prior = f'{previous["start"]:%d %b %Y} – {previous["end"]:%d %b %Y}'
    change = f"{growth:+.2f}%" if growth is not None else "N/A"
    delta = f"{margin_delta:+.2f} pp" if margin_delta is not None else "N/A"
    section("Sales performance", f"{interval} by order date · Compared with {prior}")
    if previous["order_value"] is None:
        st.caption("No matching orders in the previous period. Changes are unavailable.")
    elif previous["first_order"] and (
        previous["start"] < previous["first_order"] or end > previous["last_order"]
    ):
        st.caption("The comparison extends beyond observed order dates. Totals use recorded orders only.")
    if any(tick.endswith("*") for _, tick, _ in points):
        st.caption("* Only the selected days of this month are included.")
    with st.container(border=True):
        section(
            "Order value trends",
            f'After discounts · Previous value {money(previous["order_value"])} · Change {change}',
        )
        render_plot(rows, points, names, "order_value")
    with st.container(border=True):
        section(
            "Estimated margin trends",
            f'Previous margin {percent(previous["margin_pct"])} · Change {delta} · '
            f'Cost coverage {percent(data["coverage_pct"])} vs {percent(previous["coverage_pct"])} previously',
        )
        render_plot(rows, points, names, "margin_pct")
        st.caption(
            "Margin uses only covered lines. Gaps indicate missing orders or no usable cost base. "
            "Hover over a point to check coverage. Changes in margin are in percentage points."
        )
