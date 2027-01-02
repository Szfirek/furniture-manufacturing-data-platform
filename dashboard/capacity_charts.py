from calendar import Calendar
from collections import defaultdict
from html import escape

import pandas as pd
import plotly.graph_objects as go
import streamlit as st
from ui import number, percent, section

WEEKDAYS = ("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
BANDS = {
    "no_capacity": ("No capacity", "#E6EBE9", "#50635D"),
    "low": ("≤60%", "#CEF0E2", "#12483C"),
    "moderate": (">60% to 80%", "#197566", "#FFFFFF"),
    "high": (">80% to 95%", "#F9CE71", "#573808"),
    "critical": (">95% to 100%", "#F48D58", "#512710"),
    "over_capacity": ("Over capacity", "#A13242", "#FFFFFF"),
}
HOURS = {
    "available_labor_hours": "Available",
    "allocated_labor_hours": "Allocated",
    "order_labor_hours": "Orders",
    "stock_labor_hours": "Stock",
    "unmatched_labor_hours": "Unmatched",
    "free_labor_hours": "Remaining",
}


def hours(value):
    return number(value, 3).rstrip("0").rstrip(".") + " h"


def day_details(row):
    lines = [
        f"<b>{row['production_date']:%a, %d %b %Y}</b>",
        f"Planned load · {percent(row['utilization_pct'])}",
    ]
    if row["is_over_capacity"]:
        lines.append("<b>Over capacity</b>")
    elif row["is_high_load"]:
        lines.append("<b>Above 80%</b>")
    lines.extend(f"{label} · {hours(row[key])}" for key, label in HOURS.items())
    return "<br>".join(lines)


def cell_label(row):
    pct = row["utilization_pct"]
    if row["is_over_capacity"]:
        return "Over"
    if pct is None:
        return "—"
    threshold = {"moderate": 60, "high": 80, "critical": 95}.get(row["load_band"])
    if threshold is not None and pct < threshold + 0.5:
        return f">{threshold}%"
    return f"{pct:.0f}%"


def calendar_figure(month, rows):
    days = {row["production_date"]: row for row in rows}
    weeks = Calendar().monthdatescalendar(month.year, month.month)
    colors = [
        [edge / len(BANDS), color]
        for index, (_, color, _) in enumerate(BANDS.values())
        for edge in (index, index + 1)
    ]
    values, details, labels = [], [], []
    for week_index, week in enumerate(weeks):
        values.append([])
        details.append([])
        for day in week:
            row = days.get(day) if day.month == month.month else None
            if row is None:
                values[-1].append(None)
                details[-1].append("")
                continue
            band = row["load_band"]
            values[-1].append(list(BANDS).index(band) + 0.5)
            details[-1].append(day_details(row))
            labels.append(dict(
                x=day.weekday(), y=week_index, showarrow=False,
                text=f"<b>{day.day}</b><br>{cell_label(row)}",
                font=dict(size=12, color=BANDS[band][2]),
            ))
    fig = go.Figure(go.Heatmap(
        x=list(range(7)), y=list(range(len(weeks))), z=values, text=details,
        zmin=0, zmax=len(BANDS), colorscale=colors, xgap=4, ygap=4,
        showscale=False, hoverongaps=False, hovertemplate="%{text}<extra></extra>",
    ))
    fig.update_xaxes(
        side="top", tickmode="array", tickvals=list(range(7)), ticktext=WEEKDAYS,
        range=[-0.5, 6.5], fixedrange=True, showgrid=False, zeroline=False,
    )
    fig.update_yaxes(range=[len(weeks) - 0.5, -0.5], visible=False, fixedrange=True)
    fig.update_layout(
        annotations=labels, height=62 * len(weeks) + 36,
        margin=dict(t=30, b=4, l=2, r=2), template="none",
        paper_bgcolor="rgba(0,0,0,0)", plot_bgcolor="rgba(0,0,0,0)",
        font=dict(color="#244D43", size=12),
        hoverlabel=dict(bgcolor="#153F36", font_color="white", align="left"),
    )
    return fig


def legend():
    items = "".join(
        f'<span style="display:inline-flex;align-items:center;gap:6px">'
        f'<span style="width:12px;height:12px;border-radius:3px;background:{color}"></span>'
        f'{escape(label)}</span>'
        for label, color, _ in BANDS.values()
    )
    st.html(
        '<div style="display:flex;flex-wrap:wrap;gap:6px 16px;font-size:13px;color:#36564D">'
        + items + "</div>"
    )


def bottlenecks(rows):
    alerts = [row for row in rows if row["is_high_load"] or row["is_over_capacity"]]
    section(
        "Potential bottlenecks",
        "Full reporting period · Overloaded days first, then days with the fewest hours left.",
    )
    if not alerts:
        st.caption("No days above 80% or over capacity in the reporting period.")
        return
    alerts.sort(key=lambda row: (row["free_labor_hours"], row["production_date"]))
    table = pd.DataFrame([
        {
            "Date": row["production_date"],
            "Status": "Over capacity" if row["is_over_capacity"] else "Above 80%",
            "Load": float(row["utilization_pct"]) if row["utilization_pct"] is not None else None,
            **{name: float(row[key]) for key, name in HOURS.items()},
        }
        for row in alerts
    ])
    st.dataframe(
        table, hide_index=True, width="stretch", height=min(350, 40 + 36 * len(alerts)),
        column_config={
            "Load": st.column_config.NumberColumn(format="%.2f%%"),
            **{name: st.column_config.NumberColumn(format="%.3f h") for name in HOURS.values()},
        },
    )


def capacity_panel(rows):
    if not rows:
        st.caption("No production calendar entries for this reporting period.")
        return
    groups = defaultdict(list)
    for row in rows:
        groups[row["production_date"].replace(day=1)].append(row)
    months = sorted(groups)
    default = max(months, key=lambda month: (
        sum(row["is_high_load"] or row["is_over_capacity"] for row in groups[month]),
        sum(row["allocated_labor_hours"] for row in groups[month]),
    ))
    with st.container(border=True):
        section(
            "Production calendar",
            "Planned load by day · The month selector only changes this calendar and its totals.",
        )
        revision = st.session_state.get("revision", 0)
        month = st.selectbox(
            "Calendar month", months, index=months.index(default),
            format_func=lambda value: value.strftime("%B %Y"),
            key=f"capacity_month_{revision}_{rows[0]['production_date']}_{rows[-1]['production_date']}",
        )
        selected = groups[month]
        totals = {key: sum(row[key] for row in selected) for key in HOURS}
        st.markdown(
            f"{selected[0]['production_date']:%d %b} – {selected[-1]['production_date']:%d %b} · "
            f"**{hours(totals['allocated_labor_hours'])}** allocated "
            f"of **{hours(totals['available_labor_hours'])}** available"
        )
        st.caption(" · ".join(
            f"{name} {hours(totals[key])}" for key, name in list(HOURS.items())[2:]
        ))
        legend()
        st.plotly_chart(
            calendar_figure(month, selected), key="production_calendar",
            width="stretch", theme=None, config={"displayModeBar": False},
        )
        st.caption(
            "Hover for exact hours. Colors use unrounded hours. Blank cells are outside "
            "the selection or have no record. Gray days have zero available hours."
        )
    bottlenecks(rows)
