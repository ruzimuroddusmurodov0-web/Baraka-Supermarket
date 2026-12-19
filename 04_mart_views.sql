-- 04. MART qatlam: Excel aynan shu VIEW'larga ulanadi

DROP SCHEMA IF EXISTS mart CASCADE;
CREATE SCHEMA mart;

-- Barcha savdo qatorlari, hisoblangan ustunlar bilan
CREATE VIEW mart.sales_base AS
WITH x AS (
    SELECT i.*, s.sale_date, s.sale_time, s.store_id, s.customer_id, s.payment_method, s.status,
           p.product_name, p.category, p.brand, p.unit, p.cost_price,
           round(i.quantity * i.unit_price, 2)                                AS gross,
           round(i.quantity * i.unit_price * (1 - i.discount_pct / 100), 2)   AS net,
           round(i.quantity * p.cost_price, 2)                                AS cost
    FROM clean.sale_items i
    JOIN clean.sales    s ON s.sale_id    = i.sale_id
    JOIN clean.products p ON p.product_id = i.product_id
)
SELECT x.sale_id, x.item_id, x.sale_date,
       extract(year    FROM x.sale_date)::int        AS year,
       extract(quarter FROM x.sale_date)::int        AS quarter,
       date_trunc('month', x.sale_date)::date        AS month_start,
       extract(month   FROM x.sale_date)::int        AS month_no,
       (ARRAY['Yan','Fev','Mar','Apr','May','Iyn','Iyl','Avg','Sen','Okt','Noy','Dek'])
           [extract(month FROM x.sale_date)::int]    AS month_name,
       extract(isodow  FROM x.sale_date)::int        AS weekday_no,
       (ARRAY['Dush','Sesh','Chor','Pay','Jum','Shan','Yak'])
           [extract(isodow FROM x.sale_date)::int]   AS weekday_name,
       extract(hour    FROM x.sale_time)::int        AS sale_hour,
       st.store_name, st.city, st.region,
       x.customer_id,
       CASE WHEN x.customer_id IS NULL THEN 'Kartasiz' ELSE 'Karta egasi' END AS customer_type,
       coalesce(c.gender, 'Noma''lum')               AS gender,
       CASE WHEN c.birth_date IS NULL THEN 'Noma''lum'
            WHEN age(x.sale_date, c.birth_date) < interval '25 years' THEN '18-24'
            WHEN age(x.sale_date, c.birth_date) < interval '35 years' THEN '25-34'
            WHEN age(x.sale_date, c.birth_date) < interval '45 years' THEN '35-44'
            WHEN age(x.sale_date, c.birth_date) < interval '60 years' THEN '45-59'
            ELSE '60+' END                           AS age_group,
       x.product_id, x.product_name, x.category, x.brand, x.unit,
       x.quantity, x.unit_price::numeric(14,2) AS unit_price, x.discount_pct::int AS discount_pct,
       x.gross::numeric(14,2)           AS gross_amount,
       (x.gross - x.net)::numeric(14,2) AS discount_amount,
       x.net::numeric(14,2)             AS revenue,
       x.cost::numeric(14,2)            AS cost_amount,
       (x.net - x.cost)::numeric(14,2)  AS profit,
       x.payment_method, x.status
FROM x
JOIN clean.stores st        ON st.store_id   = x.store_id
LEFT JOIN clean.customers c ON c.customer_id = x.customer_id;

-- ASOSIY: dashboard uchun. Qaytarilgan cheklar kirmaydi.
CREATE VIEW mart.sales_full AS
SELECT * FROM mart.sales_base WHERE status = 'Yakunlangan';

-- Qaytarilgan cheklar alohida
CREATE VIEW mart.returned_sales AS
SELECT * FROM mart.sales_base WHERE status = 'Qaytarilgan';

-- Reja va fakt: oy x do'kon (reja oxirgi savdo oyigacha)
CREATE VIEW mart.plan_vs_fact AS
WITH f AS (
    SELECT store_name, month_start, sum(revenue) AS revenue FROM mart.sales_full GROUP BY 1, 2
)
SELECT t.month, extract(year FROM t.month)::int AS year, s.store_name, s.city,
       t.revenue_target::numeric(14,2)          AS revenue_target,
       coalesce(f.revenue, 0)::numeric(14,2)    AS revenue
FROM clean.store_targets t
JOIN clean.stores s ON s.store_id = t.store_id
LEFT JOIN f ON f.store_name = s.store_name AND f.month_start = t.month
WHERE t.month <= (SELECT max(month_start) FROM f);

-- RFM: mijozlarni oxirgi xarid, chastota va summa bo'yicha segmentlash
CREATE VIEW mart.customer_rfm AS
WITH m AS (
    SELECT customer_id, max(sale_date) AS last_purchase,
           (SELECT max(sale_date) FROM clean.sales) - max(sale_date) AS recency_days,
           count(DISTINCT sale_id)::int AS frequency, sum(revenue) AS monetary
    FROM mart.sales_full WHERE customer_id IS NOT NULL GROUP BY 1
), r AS (
    SELECT m.*, ntile(5) OVER (ORDER BY recency_days DESC, customer_id) AS r_score,
                ntile(5) OVER (ORDER BY frequency, customer_id)         AS f_score,
                ntile(5) OVER (ORDER BY monetary, customer_id)          AS m_score
    FROM m
)
SELECT r.customer_id, c.full_name, c.gender, c.city, r.last_purchase, r.recency_days, r.frequency,
       r.monetary::numeric(14,2) AS monetary, r.r_score, r.f_score, r.m_score,
       CASE WHEN r_score >= 4 AND f_score >= 4 THEN 'Eng yaxshi'
            WHEN r_score <= 2 AND f_score >= 4 THEN 'Yo''qotish xavfi'
            WHEN r_score >= 4 AND f_score <= 2 THEN 'Yangi yoki kam keladigan'
            WHEN r_score <= 2 AND f_score <= 2 THEN 'Uxlab qolgan'
            ELSE 'O''rtacha' END AS segment
FROM r JOIN clean.customers c USING (customer_id);
