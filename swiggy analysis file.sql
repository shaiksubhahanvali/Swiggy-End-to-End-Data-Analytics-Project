CREATE DATABASE IF NOT EXISTS swiggy_analytics;
USE swiggy_analytics;

CREATE TABLE IF NOT EXISTS swiggy_raw (
    source_row_id INT UNSIGNED PRIMARY KEY,
    state VARCHAR(100),
    city VARCHAR(100),
    order_date DATE,
    restaurant_name VARCHAR(255),
    location VARCHAR(255),
    category VARCHAR(255),
    dish_name VARCHAR(500),
    price_inr DECIMAL(12,2),
    rating DECIMAL(4,2),
    rating_count INT );

CREATE TABLE IF NOT EXISTS food_type_labels (
    source_row_id INT UNSIGNED PRIMARY KEY,
    food_type VARCHAR(20) NOT NULL);

-- check the table counts total rows 197430
SELECT 'swiggy_raw' AS table_name, COUNT(*) AS total_records
FROM swiggy_raw
UNION ALL
SELECT 'food_type_labels' AS table_name, COUNT(*) AS total_records
FROM food_type_labels;


-- 1. Record counts, date range and price / rating ranges.
SELECT COUNT(*) AS records, MIN(order_date) AS first_date,
       MAX(order_date) AS last_date, MIN(price_inr) AS min_price,
       MAX(price_inr) AS max_price, MIN(rating) AS min_rating,
       MAX(rating) AS max_rating
FROM swiggy_raw;

-- 2. Missing values (NULL or blank text).
SELECT SUM(state IS NULL OR TRIM(state) = '') AS missing_state,
       SUM(city IS NULL OR TRIM(city) = '') AS missing_city,
       SUM(order_date IS NULL) AS missing_date,
       SUM(restaurant_name IS NULL OR TRIM(restaurant_name) = '') AS missing_restaurant,
       SUM(location IS NULL OR TRIM(location) = '') AS missing_location,
       SUM(category IS NULL OR TRIM(category) = '') AS missing_category,
       SUM(dish_name IS NULL OR TRIM(dish_name) = '') AS missing_dish,
       SUM(price_inr IS NULL) AS missing_price,
       SUM(rating IS NULL) AS missing_rating,
       SUM(rating_count IS NULL) AS missing_rating_count
FROM swiggy_raw;

-- 3. Invalid numeric values. Zero rating counts are allowed.
SELECT * FROM swiggy_raw
WHERE price_inr < 0 OR rating NOT BETWEEN 0 AND 5 OR rating_count < 0;

-- 4. Repeated rows, excluding the generated source ID.
-- Investigate, but do not delete: no actual order ID is supplied.
SELECT state, city, order_date, restaurant_name, location, category,
       dish_name, price_inr, rating, rating_count, COUNT(*) AS occurrences
FROM swiggy_raw
GROUP BY state, city, order_date, restaurant_name, location, category,
         dish_name, price_inr, rating, rating_count
HAVING COUNT(*) > 1 ORDER BY occurrences DESC;

-- 5. Food labels: counts and missing / orphaned mappings.
SELECT food_type, COUNT(*) AS records FROM food_type_labels GROUP BY food_type;
SELECT COUNT(*) AS missing_or_invalid_labels
FROM swiggy_raw r LEFT JOIN food_type_labels f USING (source_row_id)
WHERE f.source_row_id IS NULL OR f.food_type NOT IN ('Veg','Non-Veg');
SELECT COUNT(*) AS orphaned_labels FROM food_type_labels f
LEFT JOIN swiggy_raw r USING (source_row_id) WHERE r.source_row_id IS NULL;

-- Food type distribution
SELECT food_type,COUNT(*) AS total_records
FROM food_type_labels
GROUP BY food_type;

-- Missing or invalid food type labels
SELECT COUNT(*) AS missing_or_invalid_labels
FROM swiggy_raw AS r
LEFT JOIN food_type_labels AS f
USING (source_row_id)
WHERE f.source_row_id IS NULL
   OR f.food_type IS NULL
   OR f.food_type NOT IN ('Veg', 'Non-Veg');
   
-- Total additional repeated records
SELECT COALESCE(SUM(occurrences - 1), 0)
       AS repeated_records
FROM (SELECT COUNT(*) AS occurrences
    FROM swiggy_raw
    GROUP BY
        state, city, order_date,
        restaurant_name, location,
        category, dish_name,
        price_inr, rating, rating_count
    HAVING COUNT(*) > 1
) AS duplicates;


USE swiggy_analytics;

CREATE OR REPLACE VIEW swiggy_cleaned AS
SELECT
    r.source_row_id,
    r.state,
    r.city,
    r.order_date,
    CONCAT('Q', QUARTER(r.order_date)) AS quarter,

    ELT(DAYOFWEEK(r.order_date),
        'Sun','Mon','Tue','Wed',
        'Thu','Fri','Sat') AS day_name,

    1 + FLOOR(
        (DAYOFYEAR(r.order_date) - 1
        + DAYOFWEEK(MAKEDATE(YEAR(r.order_date), 1))
        - 1) / 7
    ) AS week_number,

    r.restaurant_name,
    r.location,
    r.category,
    r.dish_name,
    f.food_type,
    r.price_inr,
    r.rating,
    r.rating_count

FROM swiggy_raw AS r
LEFT JOIN food_type_labels AS f
USING (source_row_id);

SELECT
    COUNT(*) AS total_records,
    SUM(price_inr) AS total_price,
    ROUND(AVG(rating), 2) AS avg_rating,
    ROUND(AVG(price_inr), 2) AS avg_price
FROM swiggy_cleaned;

-- business analysis problems

-- 1. Dashboard KPIs
SELECT SUM(price_inr) AS total_sales_proxy, COUNT(dish_name) AS order_records,
       ROUND(AVG(rating),2) AS avg_rating,
       ROUND(SUM(price_inr)/NULLIF(COUNT(dish_name),0),2) AS aov_proxy
FROM swiggy_cleaned;

-- 2. Monthly sales analysis
SELECT
    YEAR(order_date) AS year,
    MONTH(order_date) AS month_number,
    MONTHNAME(order_date) AS month_name,
    COUNT(*) AS total_order_records,
    ROUND(SUM(price_inr), 2) AS total_sales
FROM swiggy_cleaned
GROUP BY
    YEAR(order_date),
    MONTH(order_date),
    MONTHNAME(order_date)
ORDER BY year, month_number;

-- Quarterly sales analysis
SELECT
    YEAR(order_date) AS year,
    quarter,
    COUNT(*) AS total_order_records,
    ROUND(SUM(price_inr), 2) AS total_sales,
    ROUND(AVG(price_inr), 2) AS average_order_value
FROM swiggy_cleaned
GROUP BY YEAR(order_date), quarter
ORDER BY year, quarter;

-- Day-wise sales analysis
SELECT
    day_name,
    COUNT(*) AS total_order_records,
    ROUND(SUM(price_inr), 2) AS total_sales,
    ROUND(AVG(price_inr), 2) AS average_order_value
FROM swiggy_cleaned
GROUP BY day_name
ORDER BY FIELD(
    day_name,
    'Mon', 'Tue', 'Wed', 'Thu',
    'Fri', 'Sat', 'Sun');
    
    -- Weekly sales analysis
SELECT
    YEAR(order_date) AS year,
    week_number,
    COUNT(*) AS total_order_records,
    ROUND(SUM(price_inr), 2) AS total_sales
FROM swiggy_cleaned
GROUP BY YEAR(order_date), week_number
ORDER BY year, week_number;

-- Food type sales contribution
SELECT
    food_type,
    COUNT(*) AS total_order_records,
    ROUND(SUM(price_inr), 2) AS total_sales,
    ROUND(
        SUM(price_inr) * 100.0 /
        (SELECT SUM(price_inr) FROM swiggy_cleaned),
        2
    ) AS sales_percentage
FROM swiggy_cleaned
GROUP BY food_type
ORDER BY total_sales DESC;



-- Month-on-month sales growth
WITH monthly_sales AS (
    SELECT
        YEAR(order_date) AS year,
        MONTH(order_date) AS month_number,
        MONTHNAME(order_date) AS month_name,
        SUM(price_inr) AS total_sales
    FROM swiggy_cleaned
    GROUP BY
        YEAR(order_date),
        MONTH(order_date),
        MONTHNAME(order_date)
),
previous_month AS (
    SELECT *,
        LAG(total_sales) OVER (
            ORDER BY year, month_number
        ) AS previous_month_sales
    FROM monthly_sales
)
SELECT
    year,
    month_name,
    ROUND(total_sales, 2) AS total_sales,
    ROUND(previous_month_sales, 2) AS previous_sales,
    ROUND(
        (total_sales - previous_month_sales)
        * 100.0 / NULLIF(previous_month_sales, 0),
        2
    ) AS mom_growth_percentage
FROM previous_month
ORDER BY year, month_number;

-- State-wise sales performance
SELECT
    state,
    COUNT(*) AS total_order_records,
    ROUND(SUM(price_inr), 2) AS total_sales,
    ROUND(AVG(rating), 2) AS average_rating,
    ROUND(AVG(price_inr), 2) AS average_order_value
FROM swiggy_cleaned
GROUP BY state
ORDER BY total_sales DESC;

-- Top 5 cities by sales
-- Top 5 city performance
SELECT
    state,
    city,
    ROUND(SUM(price_inr), 2) AS total_sales,
    COUNT(*) AS total_order_records,
    ROUND(AVG(rating), 2) AS average_rating,
    ROUND(AVG(price_inr), 2) AS average_order_value
FROM swiggy_cleaned
GROUP BY state, city
ORDER BY total_sales DESC
LIMIT 5;

-- Top 10 restaurant-location combinations
SELECT
    restaurant_name,
    state,
    city,
    location,
    COUNT(*) AS total_order_records,
    ROUND(SUM(price_inr), 2) AS total_sales,
    ROUND(AVG(rating), 2) AS average_rating
FROM swiggy_cleaned
GROUP BY
    restaurant_name,
    state,
    city,
    location
ORDER BY total_sales DESC
LIMIT 10;

-- Top 10 food categories by sales
SELECT
    category,
    COUNT(*) AS total_order_records,
    ROUND(SUM(price_inr), 2) AS total_sales,
    ROUND(AVG(price_inr), 2) AS average_price,
    ROUND(AVG(rating), 2) AS average_rating
FROM swiggy_cleaned
GROUP BY category
ORDER BY total_sales DESC
LIMIT 10;

-- Top 10 most frequently listed dishes
SELECT
    dish_name,
    COUNT(*) AS total_order_records,
    ROUND(SUM(price_inr), 2) AS total_sales,
    ROUND(AVG(price_inr), 2) AS average_price,
    ROUND(AVG(rating), 2) AS average_rating
FROM swiggy_cleaned
GROUP BY dish_name
ORDER BY total_order_records DESC, dish_name
LIMIT 10;

-- Top 3 restaurants in each state
WITH restaurant_sales AS (
    SELECT
        state,
        city,
        location,
        restaurant_name,
        COUNT(*) AS total_order_records,
        SUM(price_inr) AS total_sales
    FROM swiggy_cleaned
    GROUP BY
        state,
        city,
        location,
        restaurant_name),
ranked_restaurants AS (
    SELECT *,
        DENSE_RANK() OVER (
            PARTITION BY state
            ORDER BY total_sales DESC) AS restaurant_rank
    FROM restaurant_sales)
SELECT *
FROM ranked_restaurants
WHERE restaurant_rank <= 3
ORDER BY state, restaurant_rank,
         restaurant_name, location;
         
-- Cumulative monthly sales
WITH monthly_sales AS (
    SELECT
        YEAR(order_date) AS year,
        MONTH(order_date) AS month_number,
        MONTHNAME(order_date) AS month_name,
        SUM(price_inr) AS total_sales
    FROM swiggy_cleaned
    GROUP BY
        YEAR(order_date),
        MONTH(order_date),
        MONTHNAME(order_date))
SELECT
    year,
    month_name,
    ROUND(total_sales, 2) AS monthly_sales,
    ROUND(
        SUM(total_sales) OVER (
            ORDER BY year, month_number
            ROWS BETWEEN UNBOUNDED PRECEDING
            AND CURRENT ROW
        ), 2
    ) AS cumulative_sales
FROM monthly_sales
ORDER BY year, month_number;

-- Food type performance by city
SELECT
    state,
    city,
    food_type,
    COUNT(*) AS total_order_records,
    ROUND(SUM(price_inr), 2) AS total_sales,
    ROUND(AVG(price_inr), 2) AS average_price,
    ROUND(AVG(rating), 2) AS average_rating
FROM swiggy_cleaned
GROUP BY state, city, food_type
ORDER BY state, city, total_sales DESC;

-- Price range segmentation
WITH price_segments AS (
    SELECT *,
        CASE
            WHEN price_inr < 100 THEN 'Budget'
            WHEN price_inr < 250 THEN 'Economy'
            WHEN price_inr < 500 THEN 'Standard'
            WHEN price_inr < 1000 THEN 'Premium'
            ELSE 'Luxury'
        END AS price_segment
    FROM swiggy_cleaned)
SELECT
    price_segment,
    COUNT(*) AS total_order_records,
    ROUND(SUM(price_inr), 2) AS total_sales,
    ROUND(AVG(price_inr), 2) AS average_price,
    ROUND(AVG(rating), 2) AS average_rating
FROM price_segments
GROUP BY price_segment
ORDER BY FIELD(
    price_segment,
    'Budget', 'Economy', 'Standard',
    'Premium', 'Luxury');
    
-- Top 10 rated restaurants
SELECT
    restaurant_name,
    state,
    city,
    location,
    COUNT(*) AS total_order_records,
    ROUND(AVG(rating), 2) AS average_rating,
    ROUND(SUM(price_inr), 2) AS total_sales
FROM swiggy_cleaned
GROUP BY
    restaurant_name,
    state,
    city,
    location
HAVING COUNT(*) >= 100
ORDER BY
    AVG(rating) DESC,
    total_order_records DESC,
    restaurant_name
LIMIT 10;

-- Monthly sales ranking
WITH monthly_sales AS (
    SELECT
        YEAR(order_date) AS year,
        MONTH(order_date) AS month_number,
        MONTHNAME(order_date) AS month_name,
        SUM(price_inr) AS total_sales
    FROM swiggy_cleaned
    GROUP BY
        YEAR(order_date),
        MONTH(order_date),
        MONTHNAME(order_date))
SELECT
    year,
    month_name,
    ROUND(total_sales, 2) AS total_sales,
    RANK() OVER (
        ORDER BY total_sales DESC
    ) AS sales_rank
FROM monthly_sales
ORDER BY sales_rank;

-- Final day-wise dashboard reconciliation
SELECT
    day_name,
    COUNT(*) AS total_order_records,
    ROUND(SUM(price_inr), 2) AS total_sales
FROM swiggy_cleaned
GROUP BY day_name
ORDER BY FIELD(
    day_name,
    'Sun', 'Mon', 'Tue', 'Wed',
    'Thu', 'Fri', 'Sat');
    
    -- Top 5 city grand total validation
WITH top_cities AS (
    SELECT
        state,
        city,
        SUM(price_inr) AS total_sales
    FROM swiggy_cleaned
    GROUP BY state, city
    ORDER BY total_sales DESC
    LIMIT 5)
SELECT
    ROUND(SUM(s.price_inr), 2) AS total_sales,
    COUNT(*) AS total_order_records,
    ROUND(AVG(s.rating), 2) AS average_rating,
    ROUND(AVG(s.price_inr), 2) AS average_order_value
FROM swiggy_cleaned AS s
INNER JOIN top_cities AS t
    ON s.state = t.state
    AND s.city = t.city;