-- 03. CLEAN qatlam: tozalash qoidalari
-- Nega VIEW? Raw'ga yangi qator tushsa, u avtomatik tozalanadi.
-- Dastlabki ma'lumot o'zgarmaydi, har bir qoida esa shu faylda ko'rinib turadi.

DROP SCHEMA IF EXISTS mart CASCADE;
DROP SCHEMA IF EXISTS clean CASCADE;
CREATE SCHEMA clean;

-- ========== Yordamchi funksiyalar ==========

-- Ortiqcha bo'shliqlarni olib tashlaydi; '', 'N/A' va '-' ni NULL qiladi
CREATE FUNCTION clean.txt(v TEXT) RETURNS TEXT LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE WHEN upper(trim(v)) IN ('', 'N/A', '-') THEN NULL
                ELSE regexp_replace(trim(v), '\s+', ' ', 'g') END
$$;

-- Har bir so'zni bosh harf bilan yozadi.
-- INITCAP ishlatilmagan: u "Ulug'bek" ni "Ulug'Bek" qilib qo'yadi.
CREATE FUNCTION clean.title_case(v TEXT) RETURNS TEXT LANGUAGE sql IMMUTABLE AS $$
    SELECT string_agg(upper(left(w, 1)) || lower(substr(w, 2)), ' ' ORDER BY n)
    FROM unnest(string_to_array(clean.txt(v), ' ')) WITH ORDINALITY AS t(w, n)
$$;

-- 2025-03-05, 05.03.2025 va 05/03/2025 -> DATE (nuqta va slash: kun birinchi)
CREATE FUNCTION clean.to_dt(v TEXT) RETURNS DATE LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE
        WHEN trim(v) ~ '^\d{4}-\d{2}-\d{2}$'   THEN to_date(trim(v), 'YYYY-MM-DD')
        WHEN trim(v) ~ '^\d{2}\.\d{2}\.\d{4}$' THEN to_date(trim(v), 'DD.MM.YYYY')
        WHEN trim(v) ~ '^\d{2}/\d{2}/\d{4}$'   THEN to_date(trim(v), 'DD/MM/YYYY')
    END
$$;

-- '12 500', '12,500', '12500 so''m' -> 12500 (narxlar butun so'mda)
CREATE FUNCTION clean.to_price(v TEXT) RETURNS NUMERIC LANGUAGE sql IMMUTABLE AS $$
    SELECT nullif(regexp_replace(v, '[^0-9]', '', 'g'), '')::numeric
$$;

CREATE FUNCTION clean.to_city(v TEXT) RETURNS TEXT LANGUAGE sql IMMUTABLE AS $$
    SELECT CASE
        WHEN lower(trim(v)) ~ '^(toshkent|tashkent)'    THEN 'Toshkent'
        WHEN lower(trim(v)) ~ '^(samarqand|samarkand)'  THEN 'Samarqand'
        WHEN lower(trim(v)) ~ '^(buxoro|bukhara)'       THEN 'Buxoro'
        WHEN lower(trim(v)) ~ '^(andijon|andijan)'      THEN 'Andijon'
        WHEN lower(trim(v)) ~ '^(farg|ferg)'            THEN 'Farg''ona'
        WHEN lower(trim(v)) ~ '^namangan'               THEN 'Namangan'
        ELSE clean.title_case(v)
    END
$$;

-- ========== Do'konlar ==========
CREATE VIEW clean.stores AS
SELECT DISTINCT ON (store_id)
       store_id::int                 AS store_id,
       clean.title_case(store_name)  AS store_name,
       clean.to_city(city)           AS city,
       clean.txt(region)             AS region,
       clean.to_dt(open_date)        AS open_date,
       size_m2::int                  AS size_m2
FROM raw.stores
ORDER BY store_id, loaded_at DESC;

-- ========== Mahsulotlar ==========
CREATE VIEW clean.products AS
SELECT DISTINCT ON (product_id)
       product_id,
       -- "SUT 2.5% 1L" -> "Sut 2.5% 1L"
       regexp_replace(upper(left(clean.txt(product_name), 1)) || lower(substr(clean.txt(product_name), 2)),
                      '(\d)l\M', '\1L', 'g')                                   AS product_name,
       upper(left(clean.txt(category), 1)) || lower(substr(clean.txt(category), 2)) AS category,
       coalesce(clean.title_case(brand), 'Noma''lum')                          AS brand,
       CASE WHEN lower(trim(unit)) IN ('kg', 'kilogramm') THEN 'kg' ELSE 'dona' END AS unit,
       clean.to_price(cost_price)                                              AS cost_price,
       clean.to_price(sale_price)                                              AS sale_price
FROM raw.products
ORDER BY product_id, loaded_at DESC;

-- ========== Mijozlar ==========
CREATE VIEW clean.customers AS
WITH c AS (
    SELECT DISTINCT ON (customer_id) *,
           clean.to_dt(birth_date)                  AS bd,
           regexp_replace(phone, '[^0-9]', '', 'g') AS digits
    FROM raw.customers
    ORDER BY customer_id, loaded_at DESC
)
SELECT customer_id,
       clean.title_case(full_name) AS full_name,
       CASE WHEN lower(trim(gender)) IN ('erkak', 'm', 'male', 'e')  THEN 'Erkak'
            WHEN lower(trim(gender)) IN ('ayol', 'f', 'female', 'a') THEN 'Ayol'
            ELSE 'Noma''lum' END   AS gender,
       -- 1900-yil va kelajakdagi sanalar ishonchsiz
       CASE WHEN bd BETWEEN DATE '1930-01-01' AND current_date THEN bd END AS birth_date,
       CASE WHEN length(digits) >= 9 THEN '+998' || right(digits, 9) END   AS phone,
       coalesce(clean.to_city(city), 'Noma''lum') AS city,
       clean.to_dt(registered_at)  AS registered_at
FROM c;

-- ========== Cheklar ==========
CREATE VIEW clean.sales AS
WITH s AS (
    SELECT DISTINCT ON (sale_id) *
    FROM raw.sales
    ORDER BY sale_id, loaded_at DESC
)
SELECT s.sale_id::int AS sale_id,
       -- Yil raqamlari almashib ketgan: 2052 -> 2025, 2062 -> 2026
       clean.to_dt(replace(replace(s.sale_date, '2052', '2025'), '2062', '2026')) AS sale_date,
       s.sale_time::time AS sale_time,
       s.store_id::int   AS store_id,
       c.customer_id,    -- mijozlar jadvalida yo'q ID -> NULL (kartasiz mijoz)
       CASE WHEN lower(trim(s.payment_method)) IN ('naqd', 'naqd pul', 'cash')          THEN 'Naqd'
            WHEN lower(trim(s.payment_method)) IN ('karta', 'card', 'plastik karta')    THEN 'Karta'
            WHEN lower(trim(s.payment_method)) IN ('payme', 'pay me')                   THEN 'Payme'
            WHEN lower(trim(s.payment_method)) IN ('click', 'klik')                     THEN 'Click'
            ELSE 'Noma''lum' END AS payment_method,
       CASE WHEN lower(trim(s.status)) IN ('returned', 'qaytarilgan') THEN 'Qaytarilgan'
            ELSE 'Yakunlangan' END AS status
FROM s
LEFT JOIN (SELECT DISTINCT customer_id FROM raw.customers) c ON c.customer_id = s.customer_id;

-- ========== Chek qatorlari ==========
CREATE VIEW clean.sale_items AS
WITH i AS (
    SELECT DISTINCT ON (item_id) *,
           abs(nullif(replace(trim(quantity), ',', '.'), '')::numeric)      AS q,   -- manfiy -> musbat
           coalesce(nullif(regexp_replace(discount_pct, '[^0-9]', '', 'g'), '')::numeric, 0) AS d
    FROM raw.sale_items
    ORDER BY item_id, loaded_at DESC
)
SELECT i.item_id::int AS item_id,
       i.sale_id::int AS sale_id,
       i.product_id,
       (CASE WHEN i.q >= 100 THEN i.q / 100 ELSE i.q END)::numeric(10,2) AS quantity, -- 200 -> 2
       coalesce(clean.to_price(i.unit_price), p.sale_price)              AS unit_price, -- bo'sh narx katalogdan
       CASE WHEN i.d > 100 THEN 0 ELSE i.d END                           AS discount_pct
FROM i
JOIN clean.products p ON p.product_id = i.product_id   -- katalogda yo'q mahsulot chiqariladi
WHERE i.q > 0;                                         -- nol va bo'sh miqdor chiqariladi

-- ========== Oylik reja ==========
CREATE VIEW clean.store_targets AS
SELECT store_id::int AS store_id, month::date AS month, max(revenue_target::numeric) AS revenue_target
FROM raw.store_targets
GROUP BY 1, 2;
