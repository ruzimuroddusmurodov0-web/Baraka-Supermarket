-- Supermarket ETL Pipeline: Post-Load Validation Checks
SELECT COUNT(*) AS raw_sales_total FROM raw.sales;

SELECT COUNT(*) AS raw_items_total FROM raw.sale_items;

SELECT COUNT(*) AS new_batch_markers
FROM raw.sales
WHERE sale_id IN ('115382', '115894');

-- Detect duplicate sale_id records in raw layer
SELECT sale_id, COUNT(*) AS duplicate_count
FROM raw.sales
GROUP BY sale_id
HAVING COUNT(*) > 1
ORDER BY sale_id;

-- Check invalid/future year anomalies in raw layer
SELECT sale_id, sale_date
FROM raw.sales
WHERE sale_date LIKE '2062-%';

-- Verify final mart layer row count synced to Excel
SELECT COUNT(*) AS mart_sales_full_rows
FROM mart.sales_full;                              