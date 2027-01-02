from collections import defaultdict
from math import ceil

import pandas as pd
import plotly.graph_objects as go
import streamlit as st
from plotly.subplots import make_subplots
from sales_charts import CHART_CONFIG, timeline
from ui import money, number, percent, section

AMOUNTS = {
    "material_cost": "Materials",
    "labor_cost": "Labor",
    "unit_manufacturing_cost": "Unit cost",
    "catalog_price": "Catalog price",
    "catalog_margin": "Catalog margin",
}


def stamp(value):
    return value.isoformat(sep=" ") if value is not None else "Open"


def complete(row):
    return row["is_cost_complete"] and all(row[key] is not None for key in AMOUNTS)


def comparable_pairs(rows):
    return [
        (before, after) for before, after in zip(rows, rows[1:])
        if before["product_id"] == after["product_id"]
        and before["valid_to"] == after["valid_from"]
        and complete(before) and complete(after)
        and after["material_cost_change"] is not None
    ]


def priority(rows):
    pairs = comparable_pairs(rows)
    return (
        sum(after["material_cost_change"] != 0 for _, after in pairs),
        len(pairs),
        sum(complete(row) for row in rows),
    )


MONTHLY_AMOUNTS = dict(AMOUNTS, material_cost="Est. materials", labor_cost="Est. labor")


def available(row):
    if "period_start" in row:
        return bool(row["matched_units"])
    return complete(row)


def axis_label(row, index):
    if "period_start" in row:
        return row["tick"]
    return f"#{index + 1} · {row['valid_from']:%d %b %Y}<br>{row['valid_from']:%H:%M:%S}"


def hover_text(row):
    if "period_start" in row:
        lines = [
            f"<b>{row['label']}</b>",
            f"Matched · {number(row['matched_units'])} of {number(row['requested_units'])} units",
        ]
        fields = MONTHLY_AMOUNTS
    else:
        lines = [
            f"<b>From {stamp(row['valid_from'])}</b>",
            f"Until {stamp(row['valid_to'])}",
        ]
        fields = AMOUNTS
    lines.extend(f"{label} · {money(row[key])}" for key, label in fields.items())
    lines.append(f"Margin rate · {percent(row['catalog_margin_pct'])}")
    return "<br>".join(lines)


def history_figure(rows, rate):
    monthly = "period_start" in rows[0]
    labels = MONTHLY_AMOUNTS if monthly else AMOUNTS
    fig = make_subplots(
        rows=2, cols=1, shared_xaxes=True, vertical_spacing=0.13,
        row_heights=[0.66, 0.34],
    )
    x = list(range(len(rows)))
    common = dict(
        x=x, customdata=[hover_text(row) if available(row) else "" for row in rows],
        hovertemplate="%{customdata}<extra></extra>",
    )

    def values(field):
        return [
            float(row[field]) if available(row) and row[field] is not None else None
            for row in rows
        ]

    for field, color in (("material_cost", "#11665B"), ("labor_cost", "#86C7B5")):
        fig.add_trace(go.Bar(
            **common, y=values(field), name=labels[field], marker_color=color,
        ), row=1, col=1)
    if monthly and any(row["matched_units"] and row["material_cost"] is None for row in rows):
        fig.add_trace(go.Bar(
            **common, y=[
                float(row["unit_manufacturing_cost"])
                if row["matched_units"] and row["material_cost"] is None else None
                for row in rows
            ],
            name="Unsplit cost", marker_color="#94A3B8",
        ), row=1, col=1)
    for field, color, symbol in (
        ("unit_manufacturing_cost", "#153731", "line-ew"),
        ("catalog_price", "#B55C15", "diamond"),
    ):
        fig.add_trace(go.Scatter(
            **common, y=values(field), name=labels[field], mode="markers",
            marker=dict(
                color=color, size=16 if symbol == "line-ew" else 10, symbol=symbol,
                line=dict(color=color, width=3 if symbol == "line-ew" else 1),
            ),
        ), row=1, col=1)
    margin = values("catalog_margin_pct" if rate else "catalog_margin")
    fig.add_trace(go.Bar(
        **common, y=margin, name="Catalog margin", showlegend=False,
        marker_color=["#AB3B47" if value is not None and value < 0 else "#4969A6" for value in margin],
    ), row=2, col=1)
    step = max(1, ceil(len(rows) / 6))
    ticks = list(range(0, len(rows), step))
    if ticks[-1] != x[-1]:
        if x[-1] - ticks[-1] < step / 2:
            ticks.pop()
        ticks.append(x[-1])
    fig.update_xaxes(
        range=[-0.5, len(rows) - 0.5], showgrid=False, zeroline=False,
        tickmode="array", tickvals=ticks,
        ticktext=[axis_label(rows[i], i) for i in ticks],
        tickangle=-25 if len(ticks) > 3 else 0, automargin=True,
    )
    fig.update_yaxes(
        gridcolor="#DCE5DE", zerolinecolor="#A6BEB3", rangemode="tozero",
        nticks=5, automargin=True,
    )
    fig.update_yaxes(title_text="PLN per unit", row=1, col=1)
    fig.update_yaxes(
        title_text="Margin (%)" if rate else "Margin (PLN)", ticksuffix="%" if rate else "",
        row=2, col=1,
    )
    fig.update_layout(
        template="plotly_white", barmode="stack", bargap=0.72 if len(rows) == 1 else 0.38,
        height=568, margin=dict(l=12, r=14, t=92, b=14),
        paper_bgcolor="rgba(0,0,0,0)", plot_bgcolor="rgba(0,0,0,0)",
        font=dict(family="Arial, sans-serif", size=12, color="#39554D"),
        hoverlabel=dict(bgcolor="#FFFFFF", font_color="#16382F", align="left"),
        legend=dict(
            orientation="h", x=0, y=1.04, yanchor="bottom", traceorder="normal",
            itemclick=False, itemdoubleclick=False,
        ),
    )
    return fig


def cost_table(rows):
    records = []
    for index, row in enumerate(rows, 1):
        valid = complete(row)
        record = {
            "Period": index,
            "From": stamp(row["valid_from"]),
            "Until (exclusive)": stamp(row["valid_to"]),
            "Status": "Complete" if valid else "Incomplete",
        }
        for field, name in AMOUNTS.items():
            record[name] = money(row[field]) if valid or field == "catalog_price" else "N/A"
        record["Margin rate"] = percent(row["catalog_margin_pct"]) if valid else "N/A"
        records.append(record)
    return pd.DataFrame(records)


def month_rows(rows, start, end):
    by_month = {row["period_start"]: row for row in rows}
    missing = dict.fromkeys(AMOUNTS)
    missing.update(catalog_margin_pct=None, matched_units=0, requested_units=0)
    return [
        dict(by_month.get(day, missing), period_start=day, tick=tick, label=label)
        for day, tick, label in timeline(rows, start, end, monthly=True)
    ]


def monthly_table(rows):
    return pd.DataFrame([
        {
            "Month": row["label"],
            "Matched": int(row["matched_units"]),
            "Requested": int(row["requested_units"]),
            **{name: money(row[field]) for field, name in MONTHLY_AMOUNTS.items()},
            "Margin rate": percent(row["catalog_margin_pct"]),
        }
        for row in rows
    ])


def comparison(pairs, key, monthly):
    if not pairs:
        st.caption("No adjacent observations to compare. Months or versions with missing costs are skipped.")
        return
    changes = [
        i for i, (a, b) in enumerate(pairs)
        if a["material_cost"] is not None and b["material_cost"] is not None
        and a["material_cost"] != b["material_cost"]
    ]

    def label(i):
        a, b = pairs[i]
        if monthly:
            return f"{a['label']} → {b['label']}"
        return f"{stamp(a['valid_from'])} → {stamp(b['valid_from'])}"

    index = st.selectbox(
        "Compare consecutive periods", list(range(len(pairs))),
        index=len(pairs) - 1 if monthly or not changes else changes[-1],
        format_func=label, key=f"compare_{key}",
    )
    before, after = pairs[index]
    delta = {
        field: after[field] - before[field]
        if after[field] is not None and before[field] is not None else None
        for field in AMOUNTS
    }
    a, b, c = st.columns(3)
    a.metric("Price change", money(delta["catalog_price"]), border=True)
    b.metric("Unit cost change", money(delta["unit_manufacturing_cost"]), border=True)
    c.metric("Margin change", money(delta["catalog_margin"]), border=True)
    if delta["material_cost"] is not None:
        prefix = "Estimated breakdown" if monthly else "Snapshot breakdown"
        st.caption(
            f"{prefix} per unit · Materials {money(delta['material_cost'])} · "
            f"Labor {money(delta['labor_cost'])}. At a constant price and labor cost, "
            f"the margin effect of materials alone is {money(-delta['material_cost'] or 0)}."
        )
    else:
        st.caption("A reliable cost split is unavailable for this comparison.")


def draw(rows, key, monthly):
    mode = st.radio(
        "Catalog margin", ("PLN per unit", "Percent of price"), horizontal=True,
        key=f"cost_unit_{key}",
    )
    st.plotly_chart(
        history_figure(rows, mode == "Percent of price"),
        key=f"cost_plot_{key}", theme=None, width="stretch", config=CHART_CONFIG,
    )
    if any(available(row) and row["catalog_margin_pct"] is None for row in rows):
        st.caption("A margin percentage is unavailable when the catalog price is zero.")
    if monthly:
        st.caption(
            "Hover for details. An asterisk marks a partial month. Blank months have no matched units. "
            "The chart spans the first and last months with production demand."
        )
    else:
        st.caption("Each mark represents a complete snapshot version. Hover for its exact validity interval.")


def monthly_panel(rows, start, end, key):
    if not rows:
        st.info("No made-to-order units for these dates. Widen the date range or view SCD2 versions.")
        return
    months = month_rows(rows, start, end)
    matched = sum(row["matched_units"] for row in months)
    requested = sum(row["requested_units"] for row in months)
    count = sum(available(row) for row in months)
    with st.container(border=True):
        section(
            "Monthly cost and catalog margin",
            f"{number(count)} months with costs · {number(matched)} of {number(requested)} "
            "made-to-order units matched to production jobs.",
        )
        st.caption(
            "Weighted by matched units, using the order date, the price before discounts and "
            "the cost recorded when the job was planned. Stock units and cancellations are excluded."
        )
        if matched < requested:
            st.warning(
                f"{number(requested - matched)} units excluded because the job quantity or cost "
                "could not be matched reliably."
            )
        if count:
            draw(months, key, True)
            st.caption(
                "The split estimates labor using recorded hours at today's hourly rate. "
                "Materials are the remaining cost. The recorded total is unchanged."
            )
            pairs = [
                (a, b) for a, b in zip(months, months[1:]) if available(a) and available(b)
            ]
            if count > 1:
                comparison(pairs, key, True)
            else:
                st.caption("Only one month has matched jobs. More orders are needed for a trend.")
    with st.expander("Monthly values", expanded=count <= 1):
        st.dataframe(monthly_table(months), hide_index=True, width="stretch")


def snapshot_panel(rows, key):
    if not rows:
        st.info("No snapshot versions for this product and category.")
        return
    scope = st.radio(
        "History range", ("All snapshots", "Reporting period"), horizontal=True,
        key=f"cost_scope_{key}",
    )
    periods = [row for row in rows if scope == "All snapshots" or row["in_period"]]
    if not periods:
        st.info("No version is valid in this date range. Select All snapshots to see the full history.")
        return
    invalid = any(
        row["valid_to"] is not None and row["valid_to"] <= row["valid_from"]
        for row in periods
    ) or any(
        prev["valid_to"] is None or prev["valid_to"] > curr["valid_from"]
        for prev, curr in zip(periods, periods[1:])
    )
    usable = [row for row in periods if complete(row)]
    section(
        "Observed product and part versions",
        f"{len(usable)} complete out of {len(periods)} versions · "
        "Estimates use the current bill of materials, processing assumptions and labor rate.",
    )
    if invalid:
        st.warning("Overlapping or invalid versions. Resolve the intervals before comparing costs.")
    elif not usable:
        st.info("No complete costs yet. Check part availability and labor inputs.")
    elif len(usable) == 1:
        row = usable[0]
        st.caption(f"One complete cost observation · From {stamp(row['valid_from'])} · Until {stamp(row['valid_to'])}")
        a, b, c = st.columns(3)
        a.metric("Unit cost", money(row["unit_manufacturing_cost"]), border=True)
        b.metric("Catalog price", money(row["catalog_price"]), border=True)
        c.metric("Catalog margin", money(row["catalog_margin"]), border=True)
        st.caption(
            f"Materials {money(row['material_cost'])} · Labor {money(row['labor_cost'])} · "
            f"Margin {percent(row['catalog_margin_pct'])}. "
            "A second complete version is required to show a change."
        )
    else:
        with st.container(border=True):
            draw(usable, key, False)
            comparison(comparable_pairs(periods), f"{key}_{scope}", False)
    with st.expander("Cost periods", expanded=len(usable) <= 1 or invalid):
        st.caption(
            "Start inclusive, end exclusive. Open means no end has been recorded. "
            "Incomplete versions remain in this table and are excluded from comparisons."
        )
        st.dataframe(cost_table(periods), hide_index=True, width="stretch")


def history_panel(rows, category, product, monthly_rows, start, end):
    section(
        "Product cost history",
        "Monthly orders use recorded job costs. SCD2 versions show when dbt observed changes. "
        "Both views use catalog prices before discounts.",
    )
    if not rows and not monthly_rows:
        st.info("No production or snapshot data for this selection. Check the product and date filters.")
        return
    snapshots, months = defaultdict(list), defaultdict(list)
    labels = {}
    for group, records in ((snapshots, rows), (months, monthly_rows)):
        for row in records:
            pid = row["product_id"]
            group[pid].append(row)
            labels[pid] = f"{row['product_name'] or 'Unknown product'} · {row['category_name']}"
    revision = st.session_state.get("revision", 0)
    key = f"{revision}_{category!r}_{product}"
    options = sorted(labels, key=lambda pid: labels[pid].casefold())

    def ranking(pid):
        observed = [row for row in months[pid] if available(row)]
        return (
            len(observed), len({row["unit_manufacturing_cost"] for row in observed}),
            priority(snapshots[pid]),
        )

    if product is None:
        best = max(options, key=ranking)
        selected = st.selectbox(
            "Product for cost history", options, index=options.index(best),
            format_func=labels.get, key=f"cost_product_{key}",
        )
    else:
        selected = product
        st.text(labels[selected])
    mode = st.radio(
        "Cost source", ("Monthly orders", "SCD2 versions"), horizontal=True,
        index=0 if any(available(row) for row in months[selected]) else 1,
        key=f"cost_source_{key}_{selected}",
    )
    if mode == "Monthly orders":
        monthly_panel(months[selected], start, end, f"monthly_{key}_{selected}")
    else:
        snapshot_panel(snapshots[selected], f"versions_{key}_{selected}")
