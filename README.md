# Swiggy Food Delivery Analytics | MySQL & Excel

Independent portfolio project using a third-party educational dataset, not an official Swiggy report. Analysis covers January–August 2025.

## Objective
Reproduce an existing Excel dashboard in MySQL, verify the data, and analyze price-based sales proxies, dish records, ratings, monthly growth, food type, and geographic and category performance.

## Workflow
Raw Excel → CSV staging → MySQL data-quality checks → cleaned SQL view → SQL business analysis → Excel dashboard → GitHub documentation.

## Dataset
- 197,430 rows, 10 original fields; 28 states, 28 cities and 993 distinct restaurant names.
- `source_row_id` is a generated row-position identifier used to match the Excel food labels. It is not an order ID.
- `food_type_labels.csv` preserves the labels from the cleaned Excel workbook. The original classification rule is not available and the labels have not been independently validated.
- Order date is exported as ISO YYYY-MM-DD; price and rating use two decimal places for database import.
- Source: educational dataset downloaded from a YouTube channel; original URL, publisher and redistribution license still need to be confirmed. Do not publish the full data, derived label file, or workbook containing the data unless redistribution is authorized. Use a schema, SQL, aggregated results, and a dashboard screenshot where sharing is permitted. No original workbook is included in this starter archive.

## Reproduce in MySQL 8.0+
1. Open `sql/01_create_database.sql` in MySQL Workbench and execute it.
2. Under SCHEMAS, refresh `swiggy_analytics`. Right-click `swiggy_raw` → Table Data Import Wizard. Select `data/swiggy_raw.csv`, use existing table, ensure UTF-8, comma separator and header row. Check column mapping and import.
3. Repeat for `food_type_labels` using `data/food_type_labels.csv`. Do not import either file twice.
4. Run `02_data_quality.sql`. Confirm both counts are 197,430 and label mismatches are zero. Review repeats, but do not delete them without a business identifier.
5. Run `03_clean_data.sql` to build a non-destructive cleaned view.
6. Run `04_business_analysis.sql` and compare output against `docs/validation.md`. Save SQL result screenshots if desired.
7. Keep the original Excel dashboard as a separate artifact; export a screenshot for GitHub if permitted. Optionally rebuild or refresh a dashboard from SQL later. The existing dashboard has not yet been connected to MySQL.

## Key findings (verified from supplied workbooks)
| Metric | Result |
|---|---:|
| Price sum (sales proxy) | ₹53,012,505.77 |
| Dish records (order proxy) | 197,430 |
| Average rating | 4.34 |
| Average record price (AOV proxy) | ₹268.51 |
| August vs July growth | 2.11% |
| Veg sales contribution | 64.58% |
| Non-Veg sales contribution | 35.42% |

Bengaluru leads cities by price sum (₹5,456,798.41); January has the highest monthly price sum (₹6,825,186.03); Saturday has the highest weekday price sum and record count (₹7,782,935.40; 28,938 records). Q3 is incomplete (July and August only).

## Limitations
The dataset contains no order ID, customer ID, quantity, transaction status or delivery measures. A row cannot be verified as a completed order. SUM(price_inr) is not verified revenue, and AOV is a proxy. Ratings are simple row-level averages, not weighted by rating count. Keep all rows for Excel reconciliation; repeated records may be legitimate. SQL is supplied as a starter and has not been executed against a live MySQL instance in this environment.

## Tools
MySQL 8.0+, MySQL Workbench, Microsoft Excel (Power Query / PivotTables / Charts / Slicers), GitHub.
