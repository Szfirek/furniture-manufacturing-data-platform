from html import escape

import streamlit as st

STYLES = """
<style>
.fm-brand{display:flex;align-items:center;gap:12px;padding:4px 0 15px}
.fm-brand strong{display:block;color:#123e36;font-size:19px;letter-spacing:-.7px;line-height:1.2}
.fm-brand small,.fm-cap{display:block;text-transform:uppercase;letter-spacing:1.6px;
    font-size:11px;font-weight:700;color:#53716a}
.fm-brand small{margin-top:5px;font-size:10px}
.fm-head{display:flex;gap:1rem;align-items:end;justify-content:space-between;flex-wrap:wrap}
.fm-head h1{font-size:clamp(28px,3vw,42px);line-height:1.12;letter-spacing:-1.6px;
    color:#173b33;margin:0;padding:7px 0 0}
.fm-dates{color:#34584e;font-size:14px;font-weight:600;line-height:1.5}
.fm-dates span{display:block;font-size:12px;font-weight:400;color:#5a7169}
.fm-shell{container-type:inline-size}
.fm-grid{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:15px;margin:6px 0}
.fm-card{display:flex;flex-direction:column;background:#fff;border:1px solid #dfe6df;
    border-radius:17px;padding:18px 20px;gap:8px;min-width:0;color:#16382f;
    box-shadow:0 2px 3px #18352d04}
.fm-card:first-child{background:#124d42;color:#fff;border-color:#124d42}
.fm-label{display:flex;justify-content:space-between;align-items:center;gap:6px;
    font-size:14px;font-weight:600;line-height:1.25}
.fm-icon{display:inline-flex;align-items:center;justify-content:center;flex:none;
    width:33px;height:33px;color:#226f60;background:#e8f4ee;border-radius:10px}
.fm-card:first-child .fm-icon{background:#29685c;color:#dbf6ed}
.fm-card:nth-child(2) .fm-icon,.fm-card:nth-child(4) .fm-icon{color:#925410;background:#fff1d9}
.fm-value{font-variant-numeric:tabular-nums;letter-spacing:-1.1px;line-height:1.2;
    font-size:clamp(24px,3.2cqw,39px);font-weight:680;overflow-wrap:anywhere}
.fm-value small{font-weight:500;letter-spacing:0;font-size:14px}
.fm-note{margin-top:auto;color:#536d66;font-size:13px;line-height:1.45}
.fm-card:first-child .fm-note{color:#d2ede6}
.fm-section{font-size:19px;letter-spacing:-.5px;font-weight:650;color:#183d34;margin:9px 0 2px}
.fm-hint{font-size:14px;line-height:1.5;color:#516c63}
@container (max-width:850px){.fm-grid{grid-template-columns:repeat(2,minmax(0,1fr))}}
@container (max-width:530px){.fm-grid{grid-template-columns:1fr}.fm-value{font-size:30px}}
</style>
"""

ICONS = (
    "M3 7h18v13H3z M6 7V4h12v3 M3 11h18 M15 15h3",
    "M5 19 19 5 M9 7a2 2 0 1 1-4 0 2 2 0 0 1 4 0 M19 17a2 2 0 1 1-4 0 2 2 0 0 1 4 0",
    "M6 4h12v17l-3-2-3 2-3-2-3 2z M9 9h6 M9 13h4",
    "M3 19V9l6 3V9l6 3V5h5l1 14z M7 16h1 M12 16h1 M17 16h1",
    "M2 6h12v11H8 M4 17H2V6 M14 9h4l4 4v4h-2 M14 17h2 M8 17a2 2 0 1 1-4 0 2 2 0 1 1 4 0 M20 17a2 2 0 1 1-4 0 2 2 0 1 1 4 0",
    "M12 2 3 7v10l9 5 9-5V7z M3 7l9 5 9-5 M12 12v10 M7.5 4.5l9 5",
)


def number(value, digits=0):
    if value is None:
        return "N/A"
    return f"{value:,.{digits}f}".replace(",", " ")


def percent(value):
    return f"{number(value, 2)}%" if value is not None else "N/A"


def money(value):
    return f"{number(value, 2)} PLN" if value is not None else "N/A"


def brand():
    st.html("""
        <div class="fm-brand">
          <svg width="44" height="44" viewBox="0 0 44 44" aria-hidden="true">
            <rect width="44" height="44" rx="13" fill="#124d42"/>
            <path d="M12 12v20m0-10h20v10M12 16h13v6M12 26h20"
              stroke="#fff9ed" stroke-width="2.5" stroke-linecap="round"
              stroke-linejoin="round" fill="none"/>
            <circle cx="32" cy="12" r="3" fill="#f3bd72"/>
          </svg>
          <div><strong>Furniture Analytics</strong><small>Manufacturing</small></div>
        </div>
    """)


def header(start, end, retrieved):
    st.html(f"""
        <div class="fm-head">
          <div><div class="fm-cap">Business performance</div><h1>Operations overview</h1></div>
          <div class="fm-dates">{start:%d %b %Y} – {end:%d %b %Y}
          <span>Queried {retrieved:%d %b %Y · %H:%M UTC}</span></div>
        </div>
    """)


def section(title, hint):
    st.html(
        f'<div class="fm-section">{escape(title)}</div>'
        f'<div class="fm-hint">{escape(hint)}</div>'
    )


def kpi_cards(data):
    coverage = percent(data["coverage_pct"])
    margin_note = f"Cost coverage · {coverage} of order value"
    if data["margin_pct"] is None:
        margin_note = f"Cost coverage · {coverage} · No usable cost base"
    elif data["covered_items"] < data["line_count"]:
        margin_note = f"Covered lines only · {coverage} of order value"
    cards = (
        ("Order value", number(data["order_value_after_discount"], 2),
         "After discounts · Excludes shipping"),
        ("Estimated margin", percent(data["margin_pct"]), margin_note),
        ("Total orders", number(data["order_count"]),
         f'{number(data["line_count"])} order lines · By order date'),
        ("Planned capacity utilization", percent(data["utilization_pct"]),
         f'Factory-wide · {number(data["high_load_days"])} days above 80%'),
        ("On-time shipment rate", percent(data["on_time_pct"]),
         f'{number(data["on_time_orders"])} of {number(data["eligible_orders"])} eligible shipments'),
        ("Stock fulfillment rate", percent(data["stock_pct"]),
         f'{number(data["stock_units"])} of {number(data["units"])} units from stock'
         if data["units"] is not None else "No ordered units"),
    )
    blocks = []
    for index, (label, value, note) in enumerate(cards):
        unit = " <small>PLN</small>" if index == 0 and value != "N/A" else ""
        blocks.append(f"""
            <article class="fm-card">
              <div class="fm-label">{escape(label)}
                <span class="fm-icon">
                  <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor"
                    stroke-linecap="round" stroke-linejoin="round" stroke-width="1.7" aria-hidden="true">
                    <path d="{ICONS[index]}"/>
                  </svg>
                </span>
              </div>
              <div class="fm-value">{escape(value)}{unit}</div>
              <div class="fm-note">{escape(note)}</div>
            </article>
        """)
    st.html('<div class="fm-shell"><div class="fm-grid">' + "".join(blocks) + "</div></div>")
