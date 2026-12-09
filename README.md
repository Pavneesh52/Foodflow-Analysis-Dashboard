# FoodFlow: Product Analytics and Data Quality Case Study

A product-analytics project on a **synthetic** food-delivery app dataset, built with
**Excel + SQLite (DB Browser for SQLite)** and a dashboard-ready export for Power BI.

> The data is synthetic. It was generated with a fixed random seed and contains deliberate
> data-quality problems (duplicates, orphan IDs, bad timestamps, invalid order values) so the
> quality checks have something real to find. Never present it as real company data.

---

## 1. What is in this folder

```
FoodFlow-Product-Analytics/
├── foodflow.db                  <- ready-made database (schema + data + views already loaded)
├── data/                        <- the 4 raw CSV files
│   ├── users.csv   sessions.csv   events.csv   orders.csv
├── sql/                         <- run these in order (see section 3)
│   ├── 00_create_schema.sql
│   ├── 01_data_quality_checks.sql
│   ├── 02_clean_views.sql
│   ├── 03_basic_queries.sql
│   ├── 04_joins.sql
│   ├── 05_funnel_analysis.sql
│   ├── 06_cart_payment_analysis.sql
│   ├── 07_retention_analysis.sql
│   └── 08_dashboard_views.sql
├── excel/foodflow_exploration.xlsx   <- Excel exploration workbook (formula-driven)
├── dashboard/                   <- CSV exports of the summary views (for Power BI)
├── case-study/case_study_template.md <- fill this with YOUR findings
└── scripts/                     <- optional: regenerate data / rebuild database / rebuild Excel
```

---

## 2. Setup: DB Browser for SQLite

1. Download **DB Browser for SQLite** (free, "DB4S") from sqlitebrowser.org and install it.
2. Choose **ONE** of these two routes.

### Route A: fastest (use the ready-made database)
1. Open DB4S, then **File > Open Database**, choose `foodflow.db`.
2. Open the **Browse Data** tab and pick a table to check it has rows.
3. Go to the **Execute SQL** tab and start at section 3.

The clean views (`clean_events`, `clean_orders`, ...) and dashboard views (`v_*`) already exist.

### Route B: build it yourself (best for learning)
1. **File > New Database**, save it as `foodflow.db`. When DB4S shows the "Edit table definition" dialog, click **Cancel**.
2. Go to the **Execute SQL** tab. Click the **Open SQL file** icon (folder icon in that tab), choose `sql/00_create_schema.sql`.
3. Run it: click in the editor with **nothing selected** and press **Ctrl+Return** (or the play button). This creates 4 empty tables.
4. Import each CSV, in this order: **users, sessions, events, orders**
   - **File > Import > Table from CSV file...** and choose the CSV.
   - The table name must match the file name (users, sessions, events, orders).
   - Tick **Column names in first line**. Field separator **Comma**, quote character **"**, encoding **UTF-8**.
   - If DB4S says the table already exists, choose **Yes** to import into it.
5. Press **Ctrl+S** (**Write Changes**). Nothing is saved until you do this.
6. Verify the counts: users 3000, sessions 10570, events 37210, orders 2079.
   ```sql
   SELECT COUNT(*) FROM users;   SELECT COUNT(*) FROM sessions;
   SELECT COUNT(*) FROM events;  SELECT COUNT(*) FROM orders;
   ```
7. Open and run `sql/02_clean_views.sql` (whole file, nothing selected, Ctrl+Return), then `sql/08_dashboard_views.sql`. Write Changes again.

Blank CSV cells may import as NULL or as empty text. The SQL handles both.

---

## 3. How to run the SQL files

| Order | File | Business question | Run how |
|---|---|---|---|
| 1 | `00_create_schema.sql` | (setup) | Whole file. Route B only |
| 2 | `01_data_quality_checks.sql` | Can we trust the data? | **One query at a time**: select it, Ctrl+Return |
| 3 | `02_clean_views.sql` | Raw to clean, with proof nothing went missing | **Whole file**, then run the R1 to R6 reconciliation queries one by one |
| 4 | `03_basic_queries.sql` | Headline counts and splits | One query at a time |
| 5 | `04_joins.sql` | How do the tables connect? Who buys? | One query at a time |
| 6 | `05_funnel_analysis.sql` | Where do users drop off? | One query at a time |
| 7 | `06_cart_payment_analysis.sql` | Cart abandonment, payment failures | One query at a time |
| 8 | `07_retention_analysis.sql` | Do customers come back? | One query at a time |
| 9 | `08_dashboard_views.sql` | Summary views for the dashboard | **Whole file** |

**Tips for DB4S**
- To run one query: highlight just that query (up to its semicolon) and press **Ctrl+Return**. With nothing selected, Ctrl+Return runs the whole file.
- Results appear in the grid below the editor. To save a result: use the **Save the results view** button above the grid, then **Export to CSV**.
- If a query shows an error, check the whole statement was selected, including the `WITH` at the start.
- 60 queries across the files; the project target of 15 to 20 is covered with room to spare. Pick the ones you can explain and put them in your repo.

---

## 4. The Excel workbook

`excel/foodflow_exploration.xlsx` has:

| Sheet | What it shows |
|---|---|
| README | Legend and metric definitions |
| Data_Quality | Checks (live formulas) and the reconciliation of event statuses |
| Funnel | Raw event counts, and the clean session funnel with conversion and drop-off |
| Orders_Retention | Order status, average order value, repeat purchase rate, monthly orders |
| Payments | Success rate by method and failure rate by method and month |
| RICE | Prioritisation table (Reach linked to data, other inputs are estimates) |
| User_Stories | Four draft stories with acceptance criteria and metrics |
| users / sessions / events / orders | The raw data (helper formula columns on users and sessions) |

Blue text on yellow = input or a number copied from SQL. Black = formula. Excel uses RAW data and SQL gives CLEAN numbers, so a few figures differ slightly (this is the point of the cleaning step).

To explore with PivotTables: click inside the events sheet, **Insert > PivotTable**, then drag `event_type` to Rows and `event_id` to Values (Count).

---

## 5. Power BI

Power BI does not read SQLite files natively. Use the exported CSVs in `dashboard/`:
`v_kpi_summary`, `v_daily_activity`, `v_funnel_sessions`, `v_monthly_summary`, `v_payment_method_month`, `v_channel_summary`, `v_dq_summary`.
In Power BI Desktop (Windows): **Get data > Text/CSV**, load each file. A suggested layout: Page 1 KPIs, funnel and monthly trend; Page 2 payments and channels; Page 3 data quality.

---

## 6. Metric definitions (use these consistently)

| Metric | Definition |
|---|---|
| Active user | User with at least one clean session |
| Session conversion | Sessions with payment_completed / sessions with app_open |
| Cart abandonment | Sessions with add_to_cart that never reach payment_completed |
| Payment success rate | payment_completed events / (payment_completed + payment_failed events) |
| Purchase | Order with status `delivered` and value > 0 |
| Purchasing customer | User with at least one purchase |
| Repeat purchase rate | Customers with 2+ purchases / purchasing customers |
| DAU / MAU | Distinct active users per day / per month |

## 7. Data dictionary

| Table | Columns |
|---|---|
| users | user_id, signup_date, city, acquisition_channel, device |
| sessions | session_id, user_id, session_start, device |
| events | event_id, session_id, user_id, event_type, event_timestamp, restaurant_id, payment_method, failure_reason |
| orders | order_id, user_id, session_id, order_date, order_value, delivery_fee, payment_method, order_status |

Event types: app_open, restaurant_view, add_to_cart, checkout_started, payment_completed, payment_failed.
Relationships: one user has many sessions; one session has many events; one user has many orders; an order links to a session by session_id.

---

## 8. How the data cleaning works

Every raw row gets **exactly one** status (first matching rule wins), so the status counts add up to the raw total. That proves nothing disappeared silently.

- **Events:** orphan user ID, timestamp outside the data window, session excluded (before signup), duplicate event, clean.
- **Sessions:** orphan user ID, session before signup, clean.
- **Orders:** orphan user ID, missing or invalid value, unexpected status, clean. Status text is normalised first (`DELIVERED` becomes `delivered`).
- **Users:** missing city or channel are kept and labelled `Unknown`.

The root causes listed in the Excel Data_Quality sheet are **hypotheses**. A file cannot prove why a problem happened. Say that in your write-up.

---

## 9. What to do next (the part that is yours)

1. Run all the SQL and record **your own** results. Do not copy numbers from anywhere else.
2. Fill the data-quality log and the reconciliation table (events, orders).
3. Investigate the funnel, the payment-failure pattern by method and month, and retention. For any pattern you find, write the observation, then a hypothesis, then what extra data would confirm it.
4. Build the dashboard from the `dashboard/` CSVs.
5. Write the case study in `case-study/case_study_template.md`.
6. Put the 4 stories in Jira (or reuse your Student Hub space) and link them to the RICE table.
7. Say clearly in the README: synthetic data, retrospective analysis, no claimed business impact.

## 10. Optional scripts

Python 3 with pandas and openpyxl is only needed for these:
- `scripts/generate_dataset.py`: regenerates the 4 CSVs (fixed seed, same output).
- `scripts/build_database.py`: rebuilds `foodflow.db` and the dashboard CSVs.
- `scripts/build_excel.py`: rebuilds the Excel workbook (needs `foodflow.db` first).
