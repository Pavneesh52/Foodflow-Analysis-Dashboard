"""Builds excel/foodflow_exploration.xlsx (data sheets + formula-driven summary sheets)."""
import csv, os, sqlite3
from datetime import datetime
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
from openpyxl.utils import get_column_letter

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
con = sqlite3.connect(os.path.join(ROOT, "foodflow.db"))
q1 = lambda q: con.execute(q).fetchone()[0]

FONT = "Arial"
f_norm = Font(name=FONT, size=10)
f_bold = Font(name=FONT, size=10, bold=True)
f_head = Font(name=FONT, size=10, bold=True, color="FFFFFF")
f_title = Font(name=FONT, size=14, bold=True)
f_input = Font(name=FONT, size=10, color="0000FF")
f_note = Font(name=FONT, size=9, italic=True, color="595959")
fill_head = PatternFill("solid", fgColor="1F3864")
fill_input = PatternFill("solid", fgColor="FFF2CC")
fill_sub = PatternFill("solid", fgColor="D9E2F3")
thin = Side(style="thin", color="BFBFBF")
box = Border(left=thin, right=thin, top=thin, bottom=thin)
wrap = Alignment(wrap_text=True, vertical="top")

def read_csv(name):
    with open(os.path.join(ROOT, "data", name), newline="", encoding="utf-8") as f:
        r = csv.reader(f); h = next(r); return h, list(r)

def dt(s): return datetime.strptime(s, "%Y-%m-%d %H:%M:%S") if s else None
def d(s): return datetime.strptime(s, "%Y-%m-%d") if s else None
def num(s): return float(s) if s != "" else None

wb = Workbook()
wb.remove(wb.active)
ws_readme = wb.create_sheet("README")
ws_dq = wb.create_sheet("Data_Quality")
ws_fn = wb.create_sheet("Funnel")
ws_or = wb.create_sheet("Orders_Retention")
ws_pay = wb.create_sheet("Payments")
ws_rice = wb.create_sheet("RICE")
ws_us = wb.create_sheet("User_Stories")
ws_u = wb.create_sheet("users")
ws_s = wb.create_sheet("sessions")
ws_e = wb.create_sheet("events")
ws_o = wb.create_sheet("orders")

# ---------------- data sheets ----------------
def data_sheet(ws, headers, rows, conv, datecols, widths):
    ws.append(headers)
    for c in range(1, len(headers) + 1):
        cell = ws.cell(1, c); cell.font = f_head; cell.fill = fill_head
        ws.column_dimensions[get_column_letter(c)].width = widths[c - 1]
    for r in rows:
        ws.append([conv[i](v) for i, v in enumerate(r)])
    ws.freeze_panes = "A2"
    for col, fmt in datecols.items():
        for row in ws.iter_rows(min_row=2, min_col=col, max_col=col):
            row[0].number_format = fmt
    for row in ws.iter_rows(min_row=2):
        for cell in row:
            cell.font = f_norm

ident = lambda v: v if v != "" else None
h, rows = read_csv("users.csv")
data_sheet(ws_u, h + ["delivered_orders (formula)"], rows, [ident, d, ident, ident, ident], {2: "yyyy-mm-dd"}, [10, 12, 12, 18, 10, 24])
NU = len(rows) + 1
h, rows = read_csv("sessions.csv")
data_sheet(ws_s, h + ["before_signup (formula)"], rows, [ident, ident, dt, ident], {3: "yyyy-mm-dd hh:mm:ss"}, [12, 10, 20, 10, 22])
NS = len(rows) + 1
h, rows = read_csv("events.csv")
data_sheet(ws_e, h, rows, [ident, ident, ident, ident, dt, ident, ident, ident], {5: "yyyy-mm-dd hh:mm:ss"}, [11, 12, 10, 18, 20, 12, 14, 18])
NE = len(rows) + 1
h, rows = read_csv("orders.csv")
data_sheet(ws_o, h, rows, [ident, ident, ident, dt, num, num, ident, ident], {4: "yyyy-mm-dd hh:mm:ss"}, [10, 10, 12, 20, 12, 12, 14, 14])
NO = len(rows) + 1

# helper formulas
for r in range(2, NU + 1):
    c = ws_u.cell(r, 6, f'=COUNTIFS(orders!$B$2:$B${NO},A{r},orders!$H$2:$H${NO},"delivered",orders!$E$2:$E${NO},">0")')
    c.font = f_norm
for r in range(2, NS + 1):
    c = ws_s.cell(r, 5, f'=IFERROR(IF(INT(C{r})<INDEX(users!$B$2:$B${NU},MATCH(B{r},users!$A$2:$A${NU},0)),1,0),0)')
    c.font = f_norm

EV_T = f"events!$D$2:$D${NE}"; EV_TS = f"events!$E$2:$E${NE}"; EV_M = f"events!$G$2:$G${NE}"
OR_V = f"orders!$E$2:$E${NO}"; OR_S = f"orders!$H$2:$H${NO}"; OR_D = f"orders!$D$2:$D${NO}"

def title(ws, text, sub=None):
    ws["A1"] = text; ws["A1"].font = f_title
    if sub:
        ws["A2"] = sub; ws["A2"].font = f_note
def head(ws, row, labels, col=1):
    for i, l in enumerate(labels):
        c = ws.cell(row, col + i, l); c.font = f_head; c.fill = fill_head
        c.alignment = Alignment(wrap_text=True, vertical="center"); c.border = box
def put(ws, ref, value, font=None, fmt=None, fill=None, align=None):
    c = ws[ref]; c.value = value; c.font = font or f_norm; c.border = box
    if fmt: c.number_format = fmt
    if fill: c.fill = fill
    if align: c.alignment = align
    return c
def inp(ws, ref, value, fmt=None):
    return put(ws, ref, value, f_input, fmt, fill_input)

# ---------------- README ----------------
title(ws_readme, "FoodFlow Product Analytics - Excel Exploration Workbook")
lines = [
 ("What this is", "Excel exploration of the synthetic FoodFlow food-delivery dataset (users, sessions, events, orders). Phase 1 of the project: inspect, check quality, explore. SQL (DB Browser for SQLite) does the full analysis."),
 ("Data", "SYNTHETIC. Generated with a fixed random seed. It contains deliberate data-quality problems so the quality checks have something real to find. Do not present it as real company data."),
 ("Sheets", "Data_Quality | Funnel | Orders_Retention | Payments | RICE | User_Stories | users | sessions | events | orders"),
 ("Colour legend", "Blue text on yellow = input or number copied from a SQL query (edit it if you re-run). Black text = formula."),
 ("Raw vs clean", "Excel summary sheets use RAW data (they include duplicates and bad rows). The SQL views produce the CLEAN numbers. Funnel sheet shows both side by side."),
 ("Helper columns", "users!F counts delivered orders per user (formula). sessions!E flags sessions that start before signup (formula)."),
 ("PivotTables", "Insert > PivotTable on the events sheet (rows: event_type, values: count of event_id) to explore. openpyxl cannot create PivotTables, so the summary sheets use COUNTIF formulas instead."),
 ("Metric definitions", "Purchase = order with status delivered and value > 0. Purchasing customer = user with at least 1 purchase. Repeat customer = 2+ purchases. Cart abandonment = sessions with add_to_cart that never reach payment_completed."),
 ("Estimates", "RICE Impact, Confidence and Effort are judgement estimates, not measured values. State this when you present them."),
]
r = 3
for k, v in lines:
    ws_readme.cell(r, 1, k).font = f_bold
    c = ws_readme.cell(r, 2, v); c.font = f_norm; c.alignment = wrap
    ws_readme.row_dimensions[r].height = 45
    r += 1
ws_readme.column_dimensions["A"].width = 20; ws_readme.column_dimensions["B"].width = 110

# ---------------- Data_Quality ----------------
title(ws_dq, "Data Quality Report", "Formula = calculated live from the data sheets. Blue/yellow = value copied from the SQL checks (01_data_quality_checks.sql).")
head(ws_dq, 4, ["Check", "Table", "Result", "Source", "Likely cause (hypothesis, not confirmed)", "Decision"])
checks = [
 ("Missing city", "users", f"=COUNTBLANK(users!C2:C{NU})", "Excel formula", "Optional field skipped at signup", "Keep user, label 'Unknown'"),
 ("Missing acquisition channel", "users", f"=COUNTBLANK(users!D2:D{NU})", "Excel formula", "Attribution not captured", "Keep user, label 'Unknown'"),
 ("Sessions that start before signup", "sessions", f"=SUM(sessions!E2:E{NS})", "Excel formula (helper col E)", "Clock or logging error", "Exclude session and its events"),
 ("Events with timestamp outside data window", "events", f'=COUNTIF({EV_TS},">="&DATE(2025,7,1))+COUNTIF({EV_TS},"<"&DATE(2025,1,1))', "Excel formula", "Device clock or ingestion bug", "Exclude"),
 ("Orders with missing, zero or negative value", "orders", f'=COUNTIF({OR_V},"<=0")+COUNTBLANK({OR_V})', "Excel formula", "Pricing or logging defect", "Exclude from value analysis"),
 ("Orders with status written in capitals (DELIVERED)", "orders", f'=SUMPRODUCT(--EXACT({OR_S},"DELIVERED"))', "Excel formula", "Inconsistent source system", "Normalise (lower + trim), keep"),
 ("Orders with unexpected status (pending)", "orders", f'=COUNTIF({OR_S},"pending")', "Excel formula", "Order not finalised at export time", "Exclude from purchase counts"),
]
checks_static = [
 ("Duplicate event rows (extra copies)", "events", q1("SELECT COUNT(*) FROM (SELECT ROW_NUMBER() OVER (PARTITION BY session_id,user_id,event_type,event_timestamp ORDER BY event_id) rn FROM events) WHERE rn>1"), "SQL Q3b", "Event sent twice (retry or double logging)", "Keep first, drop the rest"),
 ("Events with orphan user ID", "events", q1("SELECT COUNT(*) FROM events WHERE user_id NOT IN (SELECT user_id FROM users)"), "SQL Q4", "Deleted or unregistered users", "Exclude"),
 ("Orders with orphan user ID", "orders", q1("SELECT COUNT(*) FROM orders WHERE user_id NOT IN (SELECT user_id FROM users)"), "SQL Q4", "Deleted or unregistered users", "Exclude"),
 ("Payments completed with no order row", "events", q1("SELECT COUNT(*) FROM events WHERE event_type='payment_completed' AND session_id NOT IN (SELECT session_id FROM orders)"), "SQL Q9", "Order creation failed after payment (raw count, includes duplicate payment events)", "Flag for engineering and finance review"),
]
r = 5
for c in checks:
    for i, v in enumerate(c):
        cell = ws_dq.cell(r, 1 + i, v); cell.font = f_norm; cell.border = box; cell.alignment = wrap
    ws_dq.cell(r, 3).number_format = "#,##0"
    r += 1
for c in checks_static:
    for i, v in enumerate(c):
        cell = ws_dq.cell(r, 1 + i, v); cell.font = f_norm; cell.border = box; cell.alignment = wrap
    inp(ws_dq, f"C{r}", c[2], "#,##0")
    r += 1
r += 1
ws_dq.cell(r, 1, "Checks above are counted per rule and can overlap (for example a duplicate that is also an orphan). The status table below assigns every row to exactly ONE status, so it adds up.").font = f_note
r += 2
ws_dq.cell(r, 1, "Reconciliation: every raw event gets exactly one status").font = f_bold
r += 1
head(ws_dq, r, ["Event status (from SQL view dq_event_summary)", "", "Rows", "% of raw rows"])
r += 1
first = r
for status, cnt in con.execute("SELECT dq_status, row_count FROM dq_event_summary ORDER BY dq_status"):
    put(ws_dq, f"A{r}", status); put(ws_dq, f"B{r}", "")
    inp(ws_dq, f"C{r}", cnt, "#,##0")
    r += 1
last = r - 1
for rr in range(first, last + 1):
    put(ws_dq, f"D{rr}", f"=C{rr}/$C${r}", fmt="0.0%")
put(ws_dq, f"A{r}", "Total classified", f_bold); put(ws_dq, f"B{r}", ""); put(ws_dq, f"C{r}", f"=SUM(C{first}:C{last})", f_bold, "#,##0"); put(ws_dq, f"D{r}", "")
tot = r; r += 1
put(ws_dq, f"A{r}", "Raw rows in events sheet", f_bold); put(ws_dq, f"B{r}", ""); put(ws_dq, f"C{r}", f"=COUNTA(events!A2:A{NE})", f_bold, "#,##0"); put(ws_dq, f"D{r}", "")
raw = r; r += 1
put(ws_dq, f"A{r}", "Reconciled?", f_bold); put(ws_dq, f"B{r}", "")
put(ws_dq, f"C{r}", f'=IF(C{tot}=C{raw},"YES","NO - investigate")', f_bold); put(ws_dq, f"D{r}", "")
for col, w in zip("ABCDEF", [48, 12, 14, 26, 46, 34]):
    ws_dq.column_dimensions[col].width = w
ws_dq.freeze_panes = "A5"

# ---------------- Funnel ----------------
title(ws_fn, "Conversion Funnel", "Block A: raw event counts (formulas). Block B: clean DISTINCT sessions copied from SQL view v_funnel_sessions, with conversion and drop-off (formulas).")
stages = [("App open", "app_open"), ("Restaurant view", "restaurant_view"), ("Add to cart", "add_to_cart"),
          ("Checkout started", "checkout_started"), ("Payment completed", "payment_completed")]
head(ws_fn, 4, ["Step", "Stage", "A: raw event count"])
for i, (name, code) in enumerate(stages):
    r = 5 + i
    put(ws_fn, f"A{r}", i + 1); put(ws_fn, f"B{r}", name)
    put(ws_fn, f"C{r}", f'=COUNTIF({EV_T},"{code}")', fmt="#,##0")
put(ws_fn, "A10", "Block A counts EVENTS, not sessions: one session can have several restaurant_view events and duplicates inflate counts. Use Block B for conversion.", f_note)
head(ws_fn, 12, ["Step", "Stage", "B: clean sessions", "B: % of app opens", "B: step conversion", "B: drop-off"])
clean = {row[0]: row[2] for row in con.execute("SELECT * FROM v_funnel_sessions")}
for i, (name, code) in enumerate(stages):
    r = 13 + i
    put(ws_fn, f"A{r}", i + 1); put(ws_fn, f"B{r}", name)
    inp(ws_fn, f"C{r}", clean[i + 1], "#,##0")
    put(ws_fn, f"D{r}", f"=C{r}/$C$13", fmt="0.0%")
    if i == 0:
        put(ws_fn, f"E{r}", ""); put(ws_fn, f"F{r}", "")
    else:
        put(ws_fn, f"E{r}", f"=C{r}/C{r-1}", fmt="0.0%"); put(ws_fn, f"F{r}", f"=1-E{r}", fmt="0.0%")
put(ws_fn, "A19", "Largest drop-off (stage reached, vs previous stage):", f_bold)
ws_fn.merge_cells("A19:B19")
put(ws_fn, "C19", '=INDEX(B14:B17,MATCH(MAX(F14:F17),F14:F17,0))', f_bold)
put(ws_fn, "D19", "=MAX(F14:F17)", f_bold, "0.0%")
put(ws_fn, "A21", "Cart abandonment (clean): sessions with cart that did not pay", f_bold)
ws_fn.merge_cells("A21:B21")
put(ws_fn, "C21", "=1-C17/C15", f_bold, "0.0%")
put(ws_fn, "A22", "Note: payment sessions slightly exceed orders because 14 payments have no order row (see Data_Quality).", f_note)
for col, w in zip("ABCDEF", [8, 28, 18, 18, 18, 14]):
    ws_fn.column_dimensions[col].width = w

# ---------------- Orders_Retention ----------------
title(ws_or, "Orders and Retention (raw data, formula-driven)", "Purchase = delivered order with value > 0. Matches SQL file 07 (T1 to T3).")
head(ws_or, 4, ["Order status", "Orders", "% of all orders"])
for i, st in enumerate(["delivered", "cancelled", "pending"]):
    r = 5 + i
    put(ws_or, f"A{r}", st); put(ws_or, f"B{r}", f'=COUNTIF({OR_S},"{st}")', fmt="#,##0")
    put(ws_or, f"C{r}", f"=B{r}/$B$8", fmt="0.0%")
put(ws_or, "A8", "Total orders", f_bold); put(ws_or, "B8", f"=COUNTA(orders!A2:A{NO})", f_bold, "#,##0"); put(ws_or, "C8", "")
put(ws_or, "A9", "Average order value (delivered, value > 0)", f_bold)
put(ws_or, "B9", f'=AVERAGEIFS({OR_V},{OR_S},"delivered",{OR_V},">0")', fmt="#,##0.00")
head(ws_or, 11, ["Retention metric", "Value"])
rows_or = [
 ("Registered users", f"=COUNTA(users!A2:A{NU})", "#,##0"),
 ("Purchasing customers (1+ purchase)", f'=COUNTIF(users!F2:F{NU},">0")', "#,##0"),
 ("Ever-purchased % of registered users", "=B13/B12", "0.0%"),
 ("Repeat customers (2+ purchases)", f'=COUNTIF(users!F2:F{NU},">1")', "#,##0"),
 ("Repeat purchase rate", "=B15/B13", "0.0%"),
 ("Average orders per purchasing customer", f'=SUMIF(users!F2:F{NU},">0")/B13', "0.00"),
]
for i, (k, f, fmt) in enumerate(rows_or):
    put(ws_or, f"A{12+i}", k); put(ws_or, f"B{12+i}", f, fmt=fmt)
head(ws_or, 19, ["Purchases per customer", "Customers"])
for i, lab in enumerate(["1", "2", "3", "4", "5+"]):
    r = 20 + i
    put(ws_or, f"A{r}", lab)
    if lab == "5+":
        put(ws_or, f"B{r}", f'=COUNTIF(users!F2:F{NU},">=5")', fmt="#,##0")
    else:
        put(ws_or, f"B{r}", f'=COUNTIF(users!F2:F{NU},{lab})', fmt="#,##0")
head(ws_or, 26, ["Month start (input)", "Delivered orders", "Delivered order value"])
for i in range(6):
    r = 27 + i
    inp(ws_or, f"A{r}", datetime(2025, 1 + i, 1), "yyyy-mm")
    put(ws_or, f"B{r}", f'=COUNTIFS({OR_S},"delivered",{OR_V},">0",{OR_D},">="&A{r},{OR_D},"<"&EDATE(A{r},1))', fmt="#,##0")
    put(ws_or, f"C{r}", f'=SUMIFS({OR_V},{OR_S},"delivered",{OR_V},">0",{OR_D},">="&A{r},{OR_D},"<"&EDATE(A{r},1))', fmt="#,##0")
for col, w in zip("ABC", [46, 18, 22]):
    ws_or.column_dimensions[col].width = w

# ---------------- Payments ----------------
title(ws_pay, "Payment Performance (raw events)", "Attempt = payment_completed or payment_failed event. Raw counts include duplicate events; SQL file 06 gives clean figures.")
methods = ["upi", "card", "wallet", "cod"]
head(ws_pay, 4, ["Payment method", "Successful", "Failed", "Attempts", "Success rate"])
for i, m in enumerate(methods):
    r = 5 + i
    put(ws_pay, f"A{r}", m)
    put(ws_pay, f"B{r}", f'=COUNTIFS({EV_T},"payment_completed",{EV_M},A{r})', fmt="#,##0")
    put(ws_pay, f"C{r}", f'=COUNTIFS({EV_T},"payment_failed",{EV_M},A{r})', fmt="#,##0")
    put(ws_pay, f"D{r}", f"=B{r}+C{r}", fmt="#,##0")
    put(ws_pay, f"E{r}", f"=B{r}/D{r}", fmt="0.0%")
put(ws_pay, "A9", "All methods", f_bold)
put(ws_pay, "B9", "=SUM(B5:B8)", f_bold, "#,##0"); put(ws_pay, "C9", "=SUM(C5:C8)", f_bold, "#,##0")
put(ws_pay, "D9", "=SUM(D5:D8)", f_bold, "#,##0"); put(ws_pay, "E9", "=B9/D9", f_bold, "0.0%")
head(ws_pay, 11, ["Month start (input)"] + [f"{m} failure rate" for m in methods])
for i in range(6):
    r = 12 + i
    inp(ws_pay, f"A{r}", datetime(2025, 1 + i, 1), "yyyy-mm")
    for j, m in enumerate(methods):
        col = get_column_letter(2 + j)
        fail = f'COUNTIFS({EV_T},"payment_failed",{EV_M},"{m}",{EV_TS},">="&$A{r},{EV_TS},"<"&EDATE($A{r},1))'
        ok = f'COUNTIFS({EV_T},"payment_completed",{EV_M},"{m}",{EV_TS},">="&$A{r},{EV_TS},"<"&EDATE($A{r},1))'
        put(ws_pay, f"{col}{r}", f"=IFERROR({fail}/({fail}+{ok}),0)", fmt="0.0%")
put(ws_pay, "A19", "Highest card failure month:", f_bold)
put(ws_pay, "B19", "=INDEX(A12:A17,MATCH(MAX(C12:C17),C12:C17,0))", f_bold, "yyyy-mm")
put(ws_pay, "C19", "=MAX(C12:C17)", f_bold, "0.0%")
put(ws_pay, "A21", "Observation to verify in SQL (06, queries C5 to C7): look for a month where one method fails far more than its usual rate, then check failure_reason for that month.", f_note)
for col, w in zip("ABCDE", [30, 16, 16, 16, 16]):
    ws_pay.column_dimensions[col].width = w

# ---------------- RICE ----------------
title(ws_rice, "RICE Prioritisation", "Reach is linked to the data. Impact, Confidence and Effort are ESTIMATES (blue/yellow) - change them and the ranking updates.")
head(ws_rice, 4, ["Opportunity", "Problem it addresses", "Reach (sessions, Jan-Jun)", "Impact (0.25 / 0.5 / 1 / 2 / 3)", "Confidence", "Effort (person-months)", "RICE score", "Rank"])
REORDER_REACH = q1("SELECT COUNT(*) FROM clean_sessions s JOIN (SELECT user_id, MIN(order_date) AS d FROM clean_orders WHERE order_status='delivered' GROUP BY user_id) f ON f.user_id = s.user_id WHERE s.session_start > f.d")
opps = [
 ("Fix card payment reliability and add a clear retry flow", "Payment failures", "=Payments!D6", 1, 0.8, 1.0),
 ("Show delivery fee and total earlier in the cart", "Checkout abandonment", "=Funnel!C16", 1, 0.5, 1.5),
 ("Abandoned-cart reminder notification", "Cart abandonment", "=Funnel!C15-Funnel!C17", 0.5, 0.5, 1.0),
 ("One-tap reorder of previous meals", "Low repeat purchase", REORDER_REACH, 1, 0.5, 2.0),
 ("Better restaurant search and filters", "Low cart rate after browsing", "=Funnel!C14", 0.5, 0.3, 2.0),
]
for i, (o, p, reach, imp, conf, eff) in enumerate(opps):
    r = 5 + i
    put(ws_rice, f"A{r}", o, align=wrap); put(ws_rice, f"B{r}", p, align=wrap)
    if isinstance(reach, str):
        put(ws_rice, f"C{r}", reach, fmt="#,##0")
    else:
        inp(ws_rice, f"C{r}", reach, "#,##0")
    inp(ws_rice, f"D{r}", imp, "0.00"); inp(ws_rice, f"E{r}", conf, "0%"); inp(ws_rice, f"F{r}", eff, "0.0")
    put(ws_rice, f"G{r}", f"=C{r}*D{r}*E{r}/F{r}", fmt="#,##0")
    put(ws_rice, f"H{r}", f"=RANK(G{r},$G$5:$G$9)")
put(ws_rice, "A11", "Score = (Reach x Impact x Confidence) / Effort. Reach is in sessions for every row (card = card payment attempts; reorder = sessions of customers after their first purchase, from SQL). Impact, Confidence and Effort are judgement estimates, not measured - say so when presenting.", f_note)
for col, w in zip("ABCDEFGH", [46, 26, 22, 22, 12, 20, 12, 8]):
    ws_rice.column_dimensions[col].width = w
ws_rice.row_dimensions[4].height = 42

# ---------------- User stories ----------------
title(ws_us, "User Stories for the Top Recommendations", "Draft stories: confirm the priority order against your own RICE results before adding them to Jira.")
head(ws_us, 4, ["ID", "User story", "Acceptance criteria", "MoSCoW", "Success metric (primary)", "Guardrail metric"])
stories = [
 ("FF-1", "As a customer paying by card, I want a clear error and a one-tap retry (or switch to another method) so that a failed payment does not lose my order.",
  "- A failed payment shows the reason in plain language.\n- Retry keeps my cart and address.\n- I can switch payment method without restarting checkout.\n- Each failure is logged with method and reason.",
  "Must", "Payment success rate; failed-session recovery rate", "Cancellation rate; duplicate charges"),
 ("FF-2", "As a customer at checkout, I want to see delivery fee and the final total before I start paying so that I am not surprised and do not abandon.",
  "- Delivery fee and total are visible in the cart before checkout.\n- The total at payment equals the total shown earlier.\n- Price change is logged as an event.",
  "Must", "Checkout-to-payment conversion", "Orders cancelled after payment; support tickets about price"),
 ("FF-3", "As a customer who left items in my cart, I want a timely reminder so that I can complete the order quickly.",
  "- A reminder is sent once, 30 minutes after cart inactivity.\n- The reminder opens the saved cart.\n- Users can switch reminders off in settings.",
  "Should", "Cart-to-payment conversion", "Notification opt-out rate; uninstall rate"),
 ("FF-4", "As a returning customer, I want to reorder a past meal in one tap so that I can order again with minimal effort.",
  "- Past orders appear on the home screen.\n- One tap rebuilds the cart if the items are available.\n- Unavailable items are flagged clearly.",
  "Should", "30-day repeat purchase rate", "Cancellation rate; average order value"),
]
for i, s in enumerate(stories):
    r = 5 + i
    for j, v in enumerate(s):
        c = ws_us.cell(r, 1 + j, v); c.font = f_norm; c.alignment = wrap; c.border = box
    ws_us.row_dimensions[r].height = 105
put(ws_us, "A10", "Why no story for restaurant search and filters: it ranks high on RICE only because of its large reach, and it has the weakest evidence (confidence 30%). Defer it until user research or search-event data supports it.", f_note)
put(ws_us, "A11", "FF-1 is Must because the data shows a one-month spike in card failures (see Payments sheet); verify the cause in SQL before committing to the fix.", f_note)
for col, w in zip("ABCDEF", [8, 50, 52, 10, 30, 30]):
    ws_us.column_dimensions[col].width = w

out = os.path.join(ROOT, "excel", "foodflow_exploration.xlsx")
wb.save(out)
print("saved", out, "| rows:", NU - 1, NS - 1, NE - 1, NO - 1)
