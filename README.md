# Supermarket ETL & Live Excel Dashboard Pipeline

An end-to-end **PostgreSQL → Microsoft Excel** analytics pipeline built with a three-layer architecture (`raw` → `clean` → `mart`). Transactional supermarket data is loaded into the `raw` schema, cleaned and deduplicated automatically through SQL `VIEW` layers, and synced to an interactive Excel dashboard via **Data → Refresh All**.

## Architecture

```text
raw schema  ──►  clean views  ──►  mart.sales_full  ──►  Baraka Supermarket.xlsx
(raw tables)     (dedup & cast)    (analytics ready)     (Excel Refresh All)
```

- **Database:** PostgreSQL (`supermarket`) *(Note: written in PostgreSQL syntax with separate schemas; not designed for MySQL)*
- **SQL Client:** DBeaver
- **BI & Reporting:** Microsoft Excel (`Baraka Supermarket.xlsx` — PivotTables, PivotCharts, Slicers, ODBC / Power Query connection)
- **Observed `mart.sales_full` row count:** `45,452` rows

## Repository Structure

| File | Description |
| --- | --- |
| `01_create_and_load_raw.sql` | Creates the `raw` schema/tables and loads initial supermarket data |
| `03_clean_views.sql` | Cleans, standardizes, casts types, and deduplicates raw records via SQL views |
| `04_mart_views.sql` | Builds analytics-ready `mart` views (including `mart.sales_full`) for Excel |
| `06_validation_checks.sql` | Post-load data quality and row-count validation queries |
| `Baraka Supermarket.xlsx` | Interactive Excel dashboard connected to PostgreSQL `mart` views |



<img width="1732" height="776" alt="dashboard_preview png" src="https://github.com/user-attachments/assets/d90230ab-7122-4fb8-bd9a-fc263f4557f5" />



## Validation Checks (`06_validation_checks.sql`)

- Total row counts across `raw.sales`, `raw.sale_items`, and `mart.sales_full`
- Batch marker check (`sale_id IN ('115382', '115894')`) to verify incremental inserts
- Duplicate `sale_id` detection (`GROUP BY sale_id HAVING COUNT(*) > 1`)
- Invalid/future year anomaly check (`sale_date LIKE '2062-%'`)

## How to Reproduce

1. Create a PostgreSQL database named **`supermarket`**.
2. Open DBeaver, connect directly to **`supermarket`** (not `postgres` or `N/A`), and run the scripts in order using **Execute → Execute SQL Script**:
   - `01_create_and_load_raw.sql`
   - `03_clean_views.sql`
   - `04_mart_views.sql`
   - `06_validation_checks.sql`
3. Open **`Baraka Supermarket.xlsx`**, update the database connection source to point to your local **`supermarket`** PostgreSQL instance, and click **Data → Refresh All**.

## Author

**Ruzimurod Dusmurodov**  
GitHub: [@studious-palm-tree](https://github.com/studious-palm-tree)
