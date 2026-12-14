
-- =====================================================================================
-- STEP 1: Create Project Database and Set Session Context
-- =====================================================================================
-- Create the project database

USE ROLE ACCOUNTADMIN;
CREATE DATABASE IF NOT EXISTS DB_PROJECT_GROUP_9;

-- Create the project role
CREATE ROLE IF NOT EXISTS ROLE_PROJECT;

-- Grant warehouse usage privileges to the project role
GRANT USAGE ON WAREHOUSE COMPUTE_WH
TO ROLE ROLE_PROJECT;

-- Grant database access and schema creation privileges
GRANT USAGE ON DATABASE DB_PROJECT_GROUP_9
TO ROLE ROLE_PROJECT;

GRANT CREATE SCHEMA ON DATABASE DB_PROJECT_GROUP_9
TO ROLE ROLE_PROJECT;

-- Assign the project role to the user
GRANT ROLE ROLE_PROJECT TO USER <YOUR_SNOWFLAKE_USER>;  -- replace with your Snowflake username

-- Set the session context
USE ROLE ROLE_PROJECT;
USE WAREHOUSE COMPUTE_WH;
USE DATABASE DB_PROJECT_GROUP_9;

-- Verify everything is correct
SELECT
    CURRENT_ROLE() AS ACTIVE_ROLE,
    CURRENT_DATABASE() AS ACTIVE_DATABASE,
    CURRENT_WAREHOUSE() AS ACTIVE_WAREHOUSE;


    
-- =====================================================================================
-- STEP 2: Create Bronze, Silver, and Gold Schemas
-- =====================================================================================
-- Create the Bronze schema to store raw data
CREATE SCHEMA IF NOT EXISTS BRONZE;

-- Create the Silver schema to store cleaned and transformed data
CREATE SCHEMA IF NOT EXISTS SILVER;

-- Create the Gold schema to store aggregated data for business reporting
CREATE SCHEMA IF NOT EXISTS GOLD;

-- Verify that all three schemas were created
SHOW SCHEMAS IN DATABASE DB_PROJECT_GROUP_9;

-- fixing ownership

USE ROLE ACCOUNTADMIN;

-- Give the project role ownership of the three schemas
GRANT OWNERSHIP ON SCHEMA DB_PROJECT_GROUP_9.BRONZE TO ROLE ROLE_PROJECT COPY CURRENT GRANTS;
GRANT OWNERSHIP ON SCHEMA DB_PROJECT_GROUP_9.SILVER TO ROLE ROLE_PROJECT COPY CURRENT GRANTS;
GRANT OWNERSHIP ON SCHEMA DB_PROJECT_GROUP_9.GOLD   TO ROLE ROLE_PROJECT COPY CURRENT GRANTS;

-- Also give it ownership of the objects already inside BRONZE
GRANT OWNERSHIP ON ALL TABLES       IN SCHEMA DB_PROJECT_GROUP_9.BRONZE TO ROLE ROLE_PROJECT COPY CURRENT GRANTS;
GRANT OWNERSHIP ON ALL STAGES       IN SCHEMA DB_PROJECT_GROUP_9.BRONZE TO ROLE ROLE_PROJECT COPY CURRENT GRANTS;
GRANT OWNERSHIP ON ALL FILE FORMATS IN SCHEMA DB_PROJECT_GROUP_9.BRONZE TO ROLE ROLE_PROJECT COPY CURRENT GRANTS;

-- Check: the owner column should now say ROLE_PROJECT for BRONZE, SILVER and GOLD
SHOW SCHEMAS IN DATABASE DB_PROJECT_GROUP_9;

-- Switch back to the project role
USE ROLE ROLE_PROJECT;
USE WAREHOUSE COMPUTE_WH;
USE DATABASE DB_PROJECT_GROUP_9;
USE SCHEMA BRONZE;

-- =====================================================================================
-- STEP 3: Create a Stage in the Bronze Schema
-- =====================================================================================

-- Set the schema context to Bronze
USE SCHEMA BRONZE;

-- Create an internal stage to store the CSV data files
CREATE OR REPLACE STAGE my_stage
    ENCRYPTION = (TYPE = 'SNOWFLAKE_SSE');

-- Verify the stage was created
DESCRIBE STAGE my_stage;

-- Check the contents of the stage
LIST @my_stage;

-- =====================================================================================
-- STEP 4: Create the Bronze Layer Table
-- =====================================================================================

-- Set the schema context to Bronze
USE SCHEMA BRONZE;

-- Create a table to store the raw Disney+ dataset
CREATE OR REPLACE TABLE disney_raw (
    imdb_id       VARCHAR,
    title         VARCHAR,
    plot          VARCHAR,
    type          VARCHAR,
    rated         VARCHAR,
    year          VARCHAR,
    released_at   VARCHAR,
    added_at      VARCHAR,
    runtime       VARCHAR,
    genre         VARCHAR,
    director      VARCHAR,
    writer        VARCHAR,
    actors        VARCHAR,
    language      VARCHAR,
    country       VARCHAR,
    awards        VARCHAR,
    metascore     VARCHAR,
    imdb_rating   VARCHAR,
    imdb_votes    VARCHAR
);

-- Verify that the table was created
DESCRIBE TABLE disney_raw;

-- Confirm that the table is initially empty
SELECT * FROM disney_raw;

-- =====================================================================================
-- STEP 5: Load the Disney+ Dataset into the Bronze Layer
-- =====================================================================================

-- Set the schema context to Bronze
USE SCHEMA BRONZE;

-- Verify that the CSV file was uploaded to the stage
LIST @my_stage;

-- Create a file format for the Disney+ CSV dataset
CREATE OR REPLACE FILE FORMAT mycommaformat
    TYPE = CSV
    COMPRESSION = NONE
    FIELD_DELIMITER = ','
    FIELD_OPTIONALLY_ENCLOSED_BY = '"'
    SKIP_HEADER = 1
    ERROR_ON_COLUMN_COUNT_MISMATCH = FALSE;

-- Load the Disney+ CSV data into the Bronze table
COPY INTO disney_raw
FROM @my_stage/
FILES = ('disney_plus_shows.csv')
FILE_FORMAT = (FORMAT_NAME = mycommaformat)
ON_ERROR = CONTINUE;

-- Verify that the data was loaded successfully
SELECT * FROM disney_raw;

-- Check the total number of rows loaded
SELECT COUNT(*) AS total_rows
FROM disney_raw;


-- =====================================================================================
-- STEP 6: Design the Silver Layer Schema
-- =====================================================================================

-- The Silver layer uses a dimensional model to organize the Disney+ dataset.
-- The design includes fact, dimension, and bridge tables.

-- Dimension Tables:
-- DIM_TITLE: Stores descriptive information about each title.
-- DIM_GENRE: Stores unique genres.
-- DIM_COUNTRY: Stores unique production countries.

-- Fact Table:
-- FACT_CONTENT: Stores catalog records and links to DIM_TITLE.

-- Bridge Tables:
-- BRIDGE_TITLE_GENRE: Connects titles to multiple genres.
-- BRIDGE_TITLE_COUNTRY: Connects titles to multiple countries.

-- This structure supports reporting by content type, genre,
-- country, release year, and content rating.


-- =====================================================================================
-- STEP 7: Create the Silver Layer Tables
-- =====================================================================================

-- Set the schema context to Silver
USE SCHEMA SILVER;


-- Create the title dimension table
CREATE OR REPLACE TABLE dim_title (
    title_id       NUMBER AUTOINCREMENT,
    imdb_id        VARCHAR,
    title          VARCHAR,
    plot           VARCHAR,
    type           VARCHAR,
    rated          VARCHAR,
    year           VARCHAR,
    released_at    DATE,
    added_at       DATE,
    runtime        NUMBER,
    director       VARCHAR,
    writer         VARCHAR,
    actors         VARCHAR,
    language       VARCHAR,
    awards         VARCHAR,
    metascore      NUMBER,
    imdb_rating    NUMBER(3,1),
    imdb_votes     NUMBER,
    PRIMARY KEY (title_id)
);


-- Create the genre dimension table
CREATE OR REPLACE TABLE dim_genre (
    genre_id       NUMBER AUTOINCREMENT,
    genre_name     VARCHAR,
    PRIMARY KEY (genre_id)
);


-- Create the country dimension table
CREATE OR REPLACE TABLE dim_country (
    country_id     NUMBER AUTOINCREMENT,
    country_name   VARCHAR,
    PRIMARY KEY (country_id)
);


-- Create the content fact table
CREATE OR REPLACE TABLE fact_content (
    content_id     NUMBER AUTOINCREMENT,
    title_id       NUMBER,
    title_count    NUMBER DEFAULT 1,
    PRIMARY KEY (content_id),
    FOREIGN KEY (title_id) REFERENCES dim_title(title_id)
);


-- Create the bridge table for titles and genres
CREATE OR REPLACE TABLE bridge_title_genre (
    title_id       NUMBER,
    genre_id       NUMBER,
    PRIMARY KEY (title_id, genre_id),
    FOREIGN KEY (title_id) REFERENCES dim_title(title_id),
    FOREIGN KEY (genre_id) REFERENCES dim_genre(genre_id)
);


-- Create the bridge table for titles and countries
CREATE OR REPLACE TABLE bridge_title_country (
    title_id       NUMBER,
    country_id     NUMBER,
    PRIMARY KEY (title_id, country_id),
    FOREIGN KEY (title_id) REFERENCES dim_title(title_id),
    FOREIGN KEY (country_id) REFERENCES dim_country(country_id)
);


-- Verify that all Silver tables were created
SHOW TABLES IN SCHEMA SILVER;

-- Verify the structure of the title dimension table
DESCRIBE TABLE dim_title;

-- Confirm that the tables are initially empty
SELECT * FROM dim_title;
SELECT * FROM dim_genre;
SELECT * FROM dim_country;
SELECT * FROM fact_content;
SELECT * FROM bridge_title_genre;
SELECT * FROM bridge_title_country;



-- =====================================================================================
-- STEP 8: Populate the Silver Layer Tables
-- =====================================================================================

-- Set the schema context to Silver
USE SCHEMA SILVER;

-- STEP 8A: Populate the Title Dimension Table
-- Insert cleaned title data from the Bronze layer
-- Remove duplicate records and convert data types

INSERT INTO dim_title (
    imdb_id,
    title,
    plot,
    type,
    rated,
    year,
    released_at,
    added_at,
    runtime,
    director,
    writer,
    actors,
    language,
    awards,
    metascore,
    imdb_rating,
    imdb_votes
)
SELECT
    NULLIF(NULLIF(TRIM(imdb_id), 'N/A'), ''),
    TRIM(title),
    NULLIF(NULLIF(TRIM(plot), 'N/A'), ''),
    TRIM(type),
    NULLIF(NULLIF(TRIM(rated), 'N/A'), ''),
    TRIM(year),
    COALESCE(
        TRY_TO_DATE(released_at, 'DD MON YYYY'),
        TRY_TO_DATE(released_at, 'MMMM DD, YYYY'),
        TRY_TO_DATE(released_at, 'YYYY-MM-DD')
    ),
    COALESCE(
        TRY_TO_DATE(added_at, 'MMMM DD, YYYY'),
        TRY_TO_DATE(added_at, 'YYYY-MM-DD')
    ),
    TRY_TO_NUMBER(REPLACE(runtime, ' min', '')),
    NULLIF(NULLIF(TRIM(director), 'N/A'), ''),
    NULLIF(NULLIF(TRIM(writer), 'N/A'), ''),
    NULLIF(NULLIF(TRIM(actors), 'N/A'), ''),
    NULLIF(NULLIF(TRIM(language), 'N/A'), ''),
    NULLIF(NULLIF(TRIM(awards), 'N/A'), ''),
    TRY_TO_NUMBER(metascore),
    TRY_TO_DECIMAL(imdb_rating, 3, 1),
    TRY_TO_NUMBER(REPLACE(imdb_votes, ',', ''))
FROM DB_PROJECT_GROUP_9.BRONZE.DISNEY_RAW
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY title, type, year, plot
    ORDER BY imdb_id
) = 1;


-- Verify the title dimension was populated
SELECT COUNT(*) AS total_titles
FROM dim_title;


-- STEP 8B: Populate the Genre Dimension Table
-- Split comma-separated genres into individual values
-- Store each unique genre only once

INSERT INTO dim_genre (genre_name)
SELECT DISTINCT
    TRIM(g.value::VARCHAR)
FROM DB_PROJECT_GROUP_9.BRONZE.DISNEY_RAW b,
LATERAL FLATTEN(INPUT => SPLIT(b.genre, ',')) g
WHERE TRIM(g.value::VARCHAR) NOT IN ('', 'N/A');


-- Verify the genre dimension was populated
SELECT * FROM dim_genre
ORDER BY genre_name;

-- STEP 8C: Populate the Country Dimension Table
-- Split comma-separated countries into individual values
-- Store each unique country only once

INSERT INTO dim_country (country_name)
SELECT DISTINCT
    TRIM(c.value::VARCHAR)
FROM DB_PROJECT_GROUP_9.BRONZE.DISNEY_RAW b,
LATERAL FLATTEN(INPUT => SPLIT(b.country, ',')) c
WHERE TRIM(c.value::VARCHAR) NOT IN ('', 'N/A');


-- Verify the country dimension was populated
SELECT * FROM dim_country
ORDER BY country_name;

-- STEP 8D: Populate the Content Fact Table
-- Create one fact record for each unique title
-- Use TITLE_COUNT = 1 to support content reporting

INSERT INTO fact_content (
    title_id,
    title_count
)
SELECT
    title_id,
    1
FROM dim_title;


-- Verify the fact table was populated
SELECT COUNT(*) AS total_content
FROM fact_content;

-- STEP 8E: Populate the Title-Genre Bridge Table
-- Connect each title to its associated genres
-- Use the generated TITLE_ID and GENRE_ID values

INSERT INTO bridge_title_genre (
    title_id,
    genre_id
)
SELECT DISTINCT
    t.title_id,
    g.genre_id
FROM DB_PROJECT_GROUP_9.BRONZE.DISNEY_RAW b
JOIN dim_title t
    ON TRIM(b.title) = t.title
    AND TRIM(b.type) = t.type
    AND EQUAL_NULL(TRIM(b.year), t.year)
    AND EQUAL_NULL(
        NULLIF(NULLIF(TRIM(b.plot), 'N/A'), ''),
        t.plot
    ),
LATERAL FLATTEN(INPUT => SPLIT(b.genre, ',')) f
JOIN dim_genre g
    ON TRIM(f.value::VARCHAR) = g.genre_name;


-- Verify the title-genre relationships
SELECT COUNT(*) AS total_title_genres
FROM bridge_title_genre;


-- STEP 8F: Populate the Title-Country Bridge Table
-- Connect each title to its associated production countries
-- Use the generated TITLE_ID and COUNTRY_ID values

INSERT INTO bridge_title_country (
    title_id,
    country_id
)
SELECT DISTINCT
    t.title_id,
    c.country_id
FROM DB_PROJECT_GROUP_9.BRONZE.DISNEY_RAW b
JOIN dim_title t
    ON TRIM(b.title) = t.title
    AND TRIM(b.type) = t.type
    AND EQUAL_NULL(TRIM(b.year), t.year)
    AND EQUAL_NULL(
        NULLIF(NULLIF(TRIM(b.plot), 'N/A'), ''),
        t.plot
    ),
LATERAL FLATTEN(INPUT => SPLIT(b.country, ',')) f
JOIN dim_country c
    ON TRIM(f.value::VARCHAR) = c.country_name;


-- Verify the title-country relationships
SELECT COUNT(*) AS total_title_countries
FROM bridge_title_country;


-- STEP 8G: Verify the Silver Layer Data
-- Check the total number of records in each Silver table
SELECT 'DIM_TITLE' AS table_name, COUNT(*) AS total_rows
FROM dim_title

UNION ALL

SELECT 'DIM_GENRE', COUNT(*)
FROM dim_genre

UNION ALL

SELECT 'DIM_COUNTRY', COUNT(*)
FROM dim_country

UNION ALL

SELECT 'FACT_CONTENT', COUNT(*)
FROM fact_content

UNION ALL

SELECT 'BRIDGE_TITLE_GENRE', COUNT(*)
FROM bridge_title_genre

UNION ALL

SELECT 'BRIDGE_TITLE_COUNTRY', COUNT(*)
FROM bridge_title_country;


-- Check for duplicate title records
SELECT
    title,
    type,
    year,
    plot,
    COUNT(*) AS duplicate_count
FROM dim_title
GROUP BY title, type, year, plot
HAVING COUNT(*) > 1;


-- Check for fact records without matching titles
SELECT COUNT(*) AS unmatched_facts
FROM fact_content f
LEFT JOIN dim_title t
    ON f.title_id = t.title_id
WHERE t.title_id IS NULL;


-- Check for genre relationships without matching titles or genres
SELECT COUNT(*) AS unmatched_genres
FROM bridge_title_genre b
LEFT JOIN dim_title t
    ON b.title_id = t.title_id
LEFT JOIN dim_genre g
    ON b.genre_id = g.genre_id
WHERE t.title_id IS NULL
   OR g.genre_id IS NULL;


-- Check for country relationships without matching titles or countries
SELECT COUNT(*) AS unmatched_countries
FROM bridge_title_country b
LEFT JOIN dim_title t
    ON b.title_id = t.title_id
LEFT JOIN dim_country c
    ON b.country_id = c.country_id
WHERE t.title_id IS NULL
   OR c.country_id IS NULL;

-- =====================================================================================
-- STEP 9: Create a Silver View to Display Bronze Data
-- =====================================================================================

-- Set the schema context to Silver
USE SCHEMA SILVER;

-- Create a view that displays the original Bronze data
CREATE OR REPLACE VIEW vw_disney_bronze AS
SELECT *
FROM DB_PROJECT_GROUP_9.BRONZE.DISNEY_RAW;

-- Verify that the view was created
SHOW VIEWS IN SCHEMA SILVER;

-- Display the Bronze data through the Silver view
SELECT * FROM vw_disney_bronze;

-- Confirm that the view contains the same number of rows as the Bronze table
SELECT COUNT(*) AS total_rows
FROM vw_disney_bronze;

-- =====================================================================================
-- STEP 10: Define Three Business Reporting Use Cases
-- =====================================================================================

-- Use Case 1: Content Distribution by Type and Release Year
-- Analyze the number of Disney+ movies and TV series released each year.
-- Business Question: How has the Disney+ content catalog evolved over time?


-- Use Case 2: Genre Popularity Across the Catalog
-- Analyze the number of titles in each genre, grouped by content type.
-- Business Question: Which genres are most represented in the Disney+ catalog?


-- Use Case 3: Content Distribution by Production Country
-- Analyze the number of titles associated with each production country.
-- Business Question: Which countries contribute the most content to Disney+?


-- =====================================================================================
-- STEP 11: Design and Populate Gold Layer Tables
-- =====================================================================================

-- Set the schema context to Gold
USE SCHEMA GOLD;

-- STEP 11A: Create Gold Table for Content by Release Year
-- Summarize the number of movies and TV series released each year
-- Use Case 1: How has the Disney+ content catalog evolved over time?

CREATE OR REPLACE DYNAMIC TABLE content_by_year
    TARGET_LAG = '1 minute'
    WAREHOUSE = COMPUTE_WH
    REFRESH_MODE = AUTO
AS
SELECT
    year AS release_year,
    type AS content_type,
    COUNT(*) AS total_titles
FROM DB_PROJECT_GROUP_9.SILVER.DIM_TITLE
WHERE year IS NOT NULL
    AND TRIM(year) <> ''
    AND TRY_TO_NUMBER(year) IS NOT NULL
GROUP BY year, type;

-- Verify that the dynamic table was created and populated
SELECT * FROM content_by_year
ORDER BY release_year, content_type;


-- STEP 11B: Create Gold Table for Content by Genre
-- Summarize the number of titles in each genre by content type
-- Use Case 2: Which genres are most represented in the Disney+ catalog?

CREATE OR REPLACE DYNAMIC TABLE content_by_genre
    TARGET_LAG = '1 minute'
    WAREHOUSE = COMPUTE_WH
    REFRESH_MODE = AUTO
AS
SELECT
    g.genre_name,
    t.type AS content_type,
    COUNT(DISTINCT t.title_id) AS total_titles
FROM DB_PROJECT_GROUP_9.SILVER.DIM_TITLE t
INNER JOIN DB_PROJECT_GROUP_9.SILVER.BRIDGE_TITLE_GENRE b
    ON t.title_id = b.title_id
INNER JOIN DB_PROJECT_GROUP_9.SILVER.DIM_GENRE g
    ON b.genre_id = g.genre_id
GROUP BY g.genre_name, t.type;

-- Verify that the dynamic table was created and populated
SELECT * FROM content_by_genre
ORDER BY total_titles DESC;


-- STEP 11C: Create Gold Table for Content by Production Country
-- Summarize the number of titles associated with each production country
-- Use Case 3: Which countries contribute the most content to Disney+?

CREATE OR REPLACE DYNAMIC TABLE content_by_country
    TARGET_LAG = '1 minute'
    WAREHOUSE = COMPUTE_WH
    REFRESH_MODE = AUTO
AS
SELECT
    c.country_name,
    t.type AS content_type,
    COUNT(DISTINCT t.title_id) AS total_titles
FROM DB_PROJECT_GROUP_9.SILVER.DIM_TITLE t
INNER JOIN DB_PROJECT_GROUP_9.SILVER.BRIDGE_TITLE_COUNTRY b
    ON t.title_id = b.title_id
INNER JOIN DB_PROJECT_GROUP_9.SILVER.DIM_COUNTRY c
    ON b.country_id = c.country_id
GROUP BY c.country_name, t.type;

-- Verify that the dynamic table was created and populated
SELECT * FROM content_by_country
ORDER BY total_titles DESC;


-- STEP 11D: Verify All Gold Layer Tables
-- Confirm that all three dynamic tables were created
SHOW DYNAMIC TABLES IN SCHEMA GOLD;

-- Check the total number of aggregated records in each Gold table
SELECT 'CONTENT_BY_YEAR' AS table_name, COUNT(*) AS total_rows
FROM content_by_year

UNION ALL

SELECT 'CONTENT_BY_GENRE', COUNT(*)
FROM content_by_genre

UNION ALL

SELECT 'CONTENT_BY_COUNTRY', COUNT(*)
FROM content_by_country;


-- =====================================================================================
-- STEP 12: Record Initial Silver and Gold Layer Row Counts
-- =====================================================================================

-- Set the project context
USE ROLE ROLE_PROJECT;
USE WAREHOUSE COMPUTE_WH;
USE DATABASE DB_PROJECT_GROUP_9;


-- STEP 12A: Record Initial Silver Layer Row Counts
-- Store the initial row counts for all six Silver tables
-- These counts will be used to compare against the incremental load

CREATE OR REPLACE TABLE GOLD.initial_silver_counts AS
SELECT 'DIM_TITLE' AS table_name, COUNT(*) AS initial_count
FROM SILVER.dim_title

UNION ALL

SELECT 'DIM_GENRE', COUNT(*)
FROM SILVER.dim_genre

UNION ALL

SELECT 'DIM_COUNTRY', COUNT(*)
FROM SILVER.dim_country

UNION ALL

SELECT 'FACT_CONTENT', COUNT(*)
FROM SILVER.fact_content

UNION ALL

SELECT 'BRIDGE_TITLE_GENRE', COUNT(*)
FROM SILVER.bridge_title_genre

UNION ALL

SELECT 'BRIDGE_TITLE_COUNTRY', COUNT(*)
FROM SILVER.bridge_title_country;

-- Verify the initial Silver row counts
SELECT * FROM GOLD.initial_silver_counts;


-- STEP 12B: Record Initial Gold Layer Row Counts
-- Store the initial row counts for all three Gold dynamic tables

CREATE OR REPLACE TABLE GOLD.initial_gold_counts AS
SELECT 'CONTENT_BY_YEAR' AS table_name, COUNT(*) AS initial_count
FROM GOLD.content_by_year

UNION ALL

SELECT 'CONTENT_BY_GENRE', COUNT(*)
FROM GOLD.content_by_genre

UNION ALL

SELECT 'CONTENT_BY_COUNTRY', COUNT(*)
FROM GOLD.content_by_country;

-- Verify the initial Gold row counts
SELECT * FROM GOLD.initial_gold_counts;

-- STEP 12C: Verify All Initial Row Counts
-- Display the initial counts for both Silver and Gold layers

SELECT
    'SILVER' AS layer,
    table_name,
    initial_count
FROM GOLD.initial_silver_counts

UNION ALL

SELECT
    'GOLD' AS layer,
    table_name,
    initial_count
FROM GOLD.initial_gold_counts

ORDER BY layer, table_name;

-- =====================================================
-- STEP 13: Create Incremental Data File
-- =====================================================
-- Created disney_plus_incremental.csv containing
-- 5 fictional Disney+ titles for incremental loading.
-- The file has the same 19 columns as BRONZE.DISNEY_RAW.
-- This simulates new incoming Disney+ content.

-- =====================================================================================
-- STEP 14: Incremental Loading with Snowpipe, Stream, and Stored Procedure
-- =====================================================================================

-- STEP 14A: Set the session context
USE ROLE ROLE_PROJECT;
USE WAREHOUSE COMPUTE_WH;
USE DATABASE DB_PROJECT_GROUP_9;
USE SCHEMA BRONZE;

-- New files will go in the 'incremental/' folder of MY_STAGE, kept apart
-- from the original file so the pipe never reloads disney_plus_shows.csv
LIST @my_stage/incremental/;   -- should return no rows for now

-- STEP 14B: Create a stream on the Bronze table to detect newly inserted rows
CREATE OR REPLACE STREAM disney_raw_stream
    ON TABLE disney_raw
    APPEND_ONLY = TRUE;

-- Verify the stream was created
SHOW STREAMS IN SCHEMA BRONZE;

-- Confirm the stream is empty (the original 992 rows were loaded before it existed)
SELECT SYSTEM$STREAM_HAS_DATA('DB_PROJECT_GROUP_9.BRONZE.DISNEY_RAW_STREAM') AS has_new_data;  -- FALSE
SELECT COUNT(*) AS rows_in_stream FROM disney_raw_stream;     

-- STEP 14C: Create a Snowpipe that loads new files from the incremental folder
CREATE OR REPLACE PIPE disney_pipe
AS
COPY INTO DB_PROJECT_GROUP_9.BRONZE.disney_raw
FROM @DB_PROJECT_GROUP_9.BRONZE.my_stage/incremental/
FILE_FORMAT = (FORMAT_NAME = DB_PROJECT_GROUP_9.BRONZE.mycommaformat)
ON_ERROR = CONTINUE;

-- Verify the pipe was created and is running
SHOW PIPES IN SCHEMA BRONZE;
SELECT SYSTEM$PIPE_STATUS('DB_PROJECT_GROUP_9.BRONZE.DISNEY_PIPE') AS pipe_status;
-- Look for "executionState":"RUNNING" and "pendingFileCount":0-- 0

-- STEP 14D-1: Create a staging table to hold the new rows read from the stream
CREATE TABLE IF NOT EXISTS DB_PROJECT_GROUP_9.BRONZE.disney_stream_staging
    LIKE DB_PROJECT_GROUP_9.BRONZE.disney_raw;


-- STEP 14D-2: Create the stored procedure that moves new Bronze rows into Silver
CREATE OR REPLACE PROCEDURE DB_PROJECT_GROUP_9.BRONZE.sp_process_disney_stream()
RETURNS VARCHAR
LANGUAGE SQL
AS
$$
DECLARE
    rows_from_stream     INTEGER DEFAULT 0;
    titles_added         INTEGER DEFAULT 0;
    genres_added         INTEGER DEFAULT 0;
    countries_added      INTEGER DEFAULT 0;
    facts_added          INTEGER DEFAULT 0;
    genre_links_added    INTEGER DEFAULT 0;
    country_links_added  INTEGER DEFAULT 0;
BEGIN
    BEGIN TRANSACTION;

    -- 1. Copy the new rows from the stream into staging (this consumes the stream)
    DELETE FROM DB_PROJECT_GROUP_9.BRONZE.disney_stream_staging;

    INSERT INTO DB_PROJECT_GROUP_9.BRONZE.disney_stream_staging (
        imdb_id, title, plot, type, rated, year, released_at, added_at, runtime,
        genre, director, writer, actors, language, country, awards,
        metascore, imdb_rating, imdb_votes
    )
    SELECT
        imdb_id, title, plot, type, rated, year, released_at, added_at, runtime,
        genre, director, writer, actors, language, country, awards,
        metascore, imdb_rating, imdb_votes
    FROM DB_PROJECT_GROUP_9.BRONZE.disney_raw_stream
    WHERE METADATA$ACTION = 'INSERT';
    rows_from_stream := SQLROWCOUNT;

    IF (rows_from_stream = 0) THEN
        COMMIT;
        RETURN 'No new rows found in the stream. Nothing to process.';
    END IF;

    -- 2. Add new titles to DIM_TITLE (same cleaning as Step 8A, skip existing titles)
    INSERT INTO DB_PROJECT_GROUP_9.SILVER.dim_title (
        imdb_id, title, plot, type, rated, year, released_at, added_at, runtime,
        director, writer, actors, language, awards, metascore, imdb_rating, imdb_votes
    )
    SELECT
        NULLIF(NULLIF(TRIM(n.imdb_id), 'N/A'), ''),
        TRIM(n.title),
        NULLIF(NULLIF(TRIM(n.plot), 'N/A'), ''),
        TRIM(n.type),
        NULLIF(NULLIF(TRIM(n.rated), 'N/A'), ''),
        TRIM(n.year),
        COALESCE(
            TRY_TO_DATE(n.released_at, 'DD MON YYYY'),
            TRY_TO_DATE(n.released_at, 'MMMM DD, YYYY'),
            TRY_TO_DATE(n.released_at, 'YYYY-MM-DD')
        ),
        COALESCE(
            TRY_TO_DATE(n.added_at, 'MMMM DD, YYYY'),
            TRY_TO_DATE(n.added_at, 'YYYY-MM-DD')
        ),
        TRY_TO_NUMBER(REPLACE(n.runtime, ' min', '')),
        NULLIF(NULLIF(TRIM(n.director), 'N/A'), ''),
        NULLIF(NULLIF(TRIM(n.writer), 'N/A'), ''),
        NULLIF(NULLIF(TRIM(n.actors), 'N/A'), ''),
        NULLIF(NULLIF(TRIM(n.language), 'N/A'), ''),
        NULLIF(NULLIF(TRIM(n.awards), 'N/A'), ''),
        TRY_TO_NUMBER(n.metascore),
        TRY_TO_DECIMAL(n.imdb_rating, 3, 1),
        TRY_TO_NUMBER(REPLACE(n.imdb_votes, ',', ''))
    FROM (
        SELECT *
        FROM DB_PROJECT_GROUP_9.BRONZE.disney_stream_staging
        QUALIFY ROW_NUMBER() OVER (
            PARTITION BY title, type, year, plot
            ORDER BY imdb_id
        ) = 1
    ) n
    LEFT JOIN DB_PROJECT_GROUP_9.SILVER.dim_title t
        ON TRIM(n.title) = t.title
        AND TRIM(n.type) = t.type
        AND EQUAL_NULL(TRIM(n.year), t.year)
        AND EQUAL_NULL(NULLIF(NULLIF(TRIM(n.plot), 'N/A'), ''), t.plot)
    WHERE t.title_id IS NULL;
    titles_added := SQLROWCOUNT;

    -- 3. Add any new genres to DIM_GENRE
    INSERT INTO DB_PROJECT_GROUP_9.SILVER.dim_genre (genre_name)
    SELECT ng.genre_name
    FROM (
        SELECT DISTINCT TRIM(g.value::VARCHAR) AS genre_name
        FROM DB_PROJECT_GROUP_9.BRONZE.disney_stream_staging n,
             LATERAL FLATTEN(INPUT => SPLIT(n.genre, ',')) g
        WHERE TRIM(g.value::VARCHAR) NOT IN ('', 'N/A')
    ) ng
    LEFT JOIN DB_PROJECT_GROUP_9.SILVER.dim_genre d
        ON ng.genre_name = d.genre_name
    WHERE d.genre_id IS NULL;
    genres_added := SQLROWCOUNT;

    -- 4. Add any new countries to DIM_COUNTRY
    INSERT INTO DB_PROJECT_GROUP_9.SILVER.dim_country (country_name)
    SELECT nc.country_name
    FROM (
        SELECT DISTINCT TRIM(c.value::VARCHAR) AS country_name
        FROM DB_PROJECT_GROUP_9.BRONZE.disney_stream_staging n,
             LATERAL FLATTEN(INPUT => SPLIT(n.country, ',')) c
        WHERE TRIM(c.value::VARCHAR) NOT IN ('', 'N/A')
    ) nc
    LEFT JOIN DB_PROJECT_GROUP_9.SILVER.dim_country d
        ON nc.country_name = d.country_name
    WHERE d.country_id IS NULL;
    countries_added := SQLROWCOUNT;

    -- 5. Add a fact record for every title that does not have one yet
    INSERT INTO DB_PROJECT_GROUP_9.SILVER.fact_content (title_id, title_count)
    SELECT t.title_id, 1
    FROM DB_PROJECT_GROUP_9.SILVER.dim_title t
    LEFT JOIN DB_PROJECT_GROUP_9.SILVER.fact_content f
        ON f.title_id = t.title_id
    WHERE f.title_id IS NULL;
    facts_added := SQLROWCOUNT;

    -- 6. Add new title-genre links (same matching logic as Step 8E)
    INSERT INTO DB_PROJECT_GROUP_9.SILVER.bridge_title_genre (title_id, genre_id)
    SELECT p.title_id, p.genre_id
    FROM (
        SELECT DISTINCT t.title_id, g.genre_id
        FROM DB_PROJECT_GROUP_9.BRONZE.disney_stream_staging n
        JOIN DB_PROJECT_GROUP_9.SILVER.dim_title t
            ON TRIM(n.title) = t.title
            AND TRIM(n.type) = t.type
            AND EQUAL_NULL(TRIM(n.year), t.year)
            AND EQUAL_NULL(NULLIF(NULLIF(TRIM(n.plot), 'N/A'), ''), t.plot),
        LATERAL FLATTEN(INPUT => SPLIT(n.genre, ',')) f
        JOIN DB_PROJECT_GROUP_9.SILVER.dim_genre g
            ON TRIM(f.value::VARCHAR) = g.genre_name
    ) p
    LEFT JOIN DB_PROJECT_GROUP_9.SILVER.bridge_title_genre x
        ON x.title_id = p.title_id
        AND x.genre_id = p.genre_id
    WHERE x.title_id IS NULL;
    genre_links_added := SQLROWCOUNT;

    -- 7. Add new title-country links (same matching logic as Step 8F)
    INSERT INTO DB_PROJECT_GROUP_9.SILVER.bridge_title_country (title_id, country_id)
    SELECT p.title_id, p.country_id
    FROM (
        SELECT DISTINCT t.title_id, c.country_id
        FROM DB_PROJECT_GROUP_9.BRONZE.disney_stream_staging n
        JOIN DB_PROJECT_GROUP_9.SILVER.dim_title t
            ON TRIM(n.title) = t.title
            AND TRIM(n.type) = t.type
            AND EQUAL_NULL(TRIM(n.year), t.year)
            AND EQUAL_NULL(NULLIF(NULLIF(TRIM(n.plot), 'N/A'), ''), t.plot),
        LATERAL FLATTEN(INPUT => SPLIT(n.country, ',')) f
        JOIN DB_PROJECT_GROUP_9.SILVER.dim_country c
            ON TRIM(f.value::VARCHAR) = c.country_name
    ) p
    LEFT JOIN DB_PROJECT_GROUP_9.SILVER.bridge_title_country x
        ON x.title_id = p.title_id
        AND x.country_id = p.country_id
    WHERE x.title_id IS NULL;
    country_links_added := SQLROWCOUNT;

    COMMIT;

    RETURN 'Rows read from stream: ' || rows_from_stream ||
           ' | Titles added: ' || titles_added ||
           ' | Genres added: ' || genres_added ||
           ' | Countries added: ' || countries_added ||
           ' | Facts added: ' || facts_added ||
           ' | Title-genre links added: ' || genre_links_added ||
           ' | Title-country links added: ' || country_links_added;

EXCEPTION
    WHEN OTHER THEN
        ROLLBACK;
        RAISE;
END;
$$;

-- Verify the procedure was created
SHOW PROCEDURES IN SCHEMA BRONZE;

-- BEFORE incremental load: Gold report snapshot
SELECT * FROM GOLD.content_by_year WHERE release_year IN ('2024','2025','2026') ORDER BY 1, 2;  -- no rows yet
SELECT * FROM GOLD.content_by_genre WHERE genre_name IN ('Family','Adventure','Animation') ORDER BY 1, 2;
SELECT COUNT(*) AS bronze_rows FROM BRONZE.disney_raw;  -- 992

-- STEP 14F: Load the incremental file into Bronze using the pipe
USE SCHEMA BRONZE;
-- Copy the incremental file into the folder the pipe watches
COPY FILES
    INTO @my_stage/incremental/
    FROM @my_stage
    FILES = ('disney_plus_incremental.csv');

-- Remove the stray copy from the main folder to keep the stage clean
REMOVE @my_stage/disney_plus_incremental.csv;

-- Check: the file should now appear under incremental/
LIST @my_stage/incremental/;

-- Tell the pipe to load it
ALTER PIPE disney_pipe REFRESH;

-- Wait ~30–60 seconds, then check the load
SELECT SYSTEM$PIPE_STATUS('DB_PROJECT_GROUP_9.BRONZE.DISNEY_PIPE') AS pipe_status;

SELECT file_name, status, row_count, row_parsed, first_error_message, last_load_time
FROM TABLE(INFORMATION_SCHEMA.COPY_HISTORY(
    TABLE_NAME => 'DISNEY_RAW',
    START_TIME => DATEADD(HOUR, -1, CURRENT_TIMESTAMP())
));   -- status = Loaded, row_count = 5

-- Bronze should now have 997 rows
SELECT COUNT(*) AS total_rows FROM disney_raw;

-- STEP 14G: Process the stream into the Silver layer
-- (skip the CALL if you turned on the task in 14E – just wait a minute)
CALL DB_PROJECT_GROUP_9.BRONZE.sp_process_disney_stream();

-- Verify the 5 new titles are in Silver with cleaned values
SELECT title_id, imdb_id, title, type, year, released_at, added_at, runtime, imdb_rating
FROM SILVER.dim_title
WHERE imdb_id LIKE 'tt99%'
ORDER BY title_id;

-- The stream should now be empty (it has been consumed)
SELECT COUNT(*) AS rows_in_stream FROM disney_raw_stream;   -- 0

-- If you used the task instead, check that it ran:
-- SELECT name, state, return_value, completed_time
-- FROM TABLE(INFORMATION_SCHEMA.TASK_HISTORY(TASK_NAME => 'DISNEY_STREAM_TASK'))
-- ORDER BY scheduled_time DESC LIMIT 5;

-- STEP 14H: Verify the Gold dynamic tables picked up the new Silver data
-- (They refresh within ~1 minute; these lines force an immediate refresh)
ALTER DYNAMIC TABLE GOLD.content_by_year    REFRESH;
ALTER DYNAMIC TABLE GOLD.content_by_genre   REFRESH;
ALTER DYNAMIC TABLE GOLD.content_by_country REFRESH;

-- AFTER incremental load: same report queries as the "before" snapshot
SELECT * FROM GOLD.content_by_year WHERE release_year IN ('2024','2025','2026') ORDER BY 1, 2;  -- 4 new rows
SELECT * FROM GOLD.content_by_genre WHERE genre_name IN ('Family','Adventure','Animation') ORDER BY 1, 2;

-- =====================================================================================
-- STEP 15: Record Silver and Gold Layer Row Counts After the Incremental Load
-- =====================================================================================

-- STEP 15A: Record the Silver layer row counts after the incremental load
CREATE OR REPLACE TABLE GOLD.final_silver_counts AS
SELECT 'DIM_TITLE' AS table_name, COUNT(*) AS final_count
FROM SILVER.dim_title

UNION ALL

SELECT 'DIM_GENRE', COUNT(*)
FROM SILVER.dim_genre

UNION ALL

SELECT 'DIM_COUNTRY', COUNT(*)
FROM SILVER.dim_country

UNION ALL

SELECT 'FACT_CONTENT', COUNT(*)
FROM SILVER.fact_content

UNION ALL

SELECT 'BRIDGE_TITLE_GENRE', COUNT(*)
FROM SILVER.bridge_title_genre

UNION ALL

SELECT 'BRIDGE_TITLE_COUNTRY', COUNT(*)
FROM SILVER.bridge_title_country;

-- Verify the final Silver row counts
SELECT * FROM GOLD.final_silver_counts;


-- STEP 15B: Record the Gold layer row counts after the incremental load
CREATE OR REPLACE TABLE GOLD.final_gold_counts AS
SELECT 'CONTENT_BY_YEAR' AS table_name, COUNT(*) AS final_count
FROM GOLD.content_by_year

UNION ALL

SELECT 'CONTENT_BY_GENRE', COUNT(*)
FROM GOLD.content_by_genre

UNION ALL

SELECT 'CONTENT_BY_COUNTRY', COUNT(*)
FROM GOLD.content_by_country;

-- Verify the final Gold row counts
SELECT * FROM GOLD.final_gold_counts;

-- =====================================================================================
-- STEP 16: Compare Row Count Deltas for Each Table (Initial vs. After Incremental Load)
-- =====================================================================================

SELECT
    'SILVER' AS layer,
    i.table_name,
    i.initial_count,
    f.final_count,
    f.final_count - i.initial_count AS row_delta
FROM GOLD.initial_silver_counts i
JOIN GOLD.final_silver_counts f
    ON i.table_name = f.table_name

UNION ALL

SELECT
    'GOLD' AS layer,
    i.table_name,
    i.initial_count,
    f.final_count,
    f.final_count - i.initial_count AS row_delta
FROM GOLD.initial_gold_counts i
JOIN GOLD.final_gold_counts f
    ON i.table_name = f.table_name

ORDER BY layer DESC, table_name;

-- =====================================================================================
-- STEP 17: Build a Streamlit Dashboard on the Gold Layer
-- =====================================================================================
-- A Streamlit in Snowflake app (DISNEY_GOLD_DASHBOARD) was created in Snowsight
-- (Projects > Streamlit) in DB_PROJECT_GROUP_9.GOLD using COMPUTE_WH.
-- The app reads the three Gold dynamic tables and shows:
--   1. Line chart: titles by release year and content type   (GOLD.CONTENT_BY_YEAR)
--   2. Bar chart: top genres by number of titles             (GOLD.CONTENT_BY_GENRE)
--   3. Bar chart: top production countries by titles         (GOLD.CONTENT_BY_COUNTRY)
-- Python source code is included in the presentation / appendix.

-- Remove the unused stage created while testing an alternate deployment method
DROP STAGE IF EXISTS DB_PROJECT_GROUP_9.GOLD.streamlit_stage;

-- Verify the Streamlit app was deployed to the Gold schema
SHOW STREAMLITS IN SCHEMA DB_PROJECT_GROUP_9.GOLD;

-- =====================================================================================
-- STEP 18: Apply Snowflake Cortex AI SQL Functions to the Descriptive Column (PLOT)
-- =====================================================================================

-- STEP 18A: Quick test that Cortex AI functions are available in this account
SELECT
    title,
    plot,
    SNOWFLAKE.CORTEX.SENTIMENT(plot) AS sentiment_score
FROM SILVER.dim_title
WHERE plot IS NOT NULL
LIMIT 3;

-- STEP 18B: Use four AI SQL functions in a SELECT on the Silver layer descriptive column
-- 1. SENTIMENT   – scores the tone of each plot from -1 (negative) to +1 (positive)
-- 2. AI_CLASSIFY – assigns each plot to one of six content themes
-- 3. TRANSLATE   – translates each plot from English to Spanish
-- 4. AI_COMPLETE – uses an LLM to generate a short marketing tagline
SELECT
    title,
    type,
    plot,
    ROUND(SNOWFLAKE.CORTEX.SENTIMENT(plot), 3) AS sentiment_score,
    AI_CLASSIFY(
        plot,
        ['Adventure & Fantasy', 'Comedy & Family Fun', 'Drama & Relationships',
         'Documentary & Nature', 'Action & Superheroes', 'Music & Musicals']
    ):labels[0]::STRING AS content_theme,
    SNOWFLAKE.CORTEX.TRANSLATE(plot, 'en', 'es') AS plot_spanish,
    TRIM(AI_COMPLETE(
        'llama3.1-8b',
        'Write a catchy marketing tagline of at most 8 words for this Disney+ title. '
        || 'Return only the tagline, with no quotes. Title: ' || title || '. Plot: ' || plot
    ), ' "') AS ai_tagline
FROM SILVER.dim_title
WHERE plot IS NOT NULL
  AND (title_id IN (SELECT title_id FROM SILVER.dim_title WHERE plot IS NOT NULL ORDER BY title_id LIMIT 10)
       OR imdb_id LIKE 'tt99%')
ORDER BY title_id;

-- STEP 18C: Store AI function results as additional columns in the Bronze table

-- 18C-1: Add two new columns to hold the AI outputs
ALTER TABLE BRONZE.disney_raw ADD COLUMN plot_sentiment FLOAT;
ALTER TABLE BRONZE.disney_raw ADD COLUMN plot_theme VARCHAR;

-- 18C-2: Populate the new columns using two Cortex AI functions
-- (only rows with a real plot; this processes ~900 rows and may take 1–3 minutes)
UPDATE BRONZE.disney_raw
SET
    plot_sentiment = ROUND(SNOWFLAKE.CORTEX.SENTIMENT(plot), 3),
    plot_theme = AI_CLASSIFY(
        plot,
        ['Adventure & Fantasy', 'Comedy & Family Fun', 'Drama & Relationships',
         'Documentary & Nature', 'Action & Superheroes', 'Music & Musicals']
    ):labels[0]::STRING
WHERE plot IS NOT NULL
  AND TRIM(plot) NOT IN ('', 'N/A');

-- 18C-3: Recreate the Step 9 view so SELECT * picks up the two new columns
CREATE OR REPLACE VIEW SILVER.vw_disney_bronze AS
SELECT *
FROM BRONZE.disney_raw;

-- 18C-4: Verify the new columns were populated
SELECT title, plot, plot_sentiment, plot_theme
FROM BRONZE.disney_raw
WHERE plot_theme IS NOT NULL
LIMIT 20;

SELECT
    COUNT(*)              AS total_rows,
    COUNT(plot_sentiment) AS rows_with_sentiment,
    COUNT(plot_theme)     AS rows_with_theme
FROM BRONZE.disney_raw;

-- STEP 18D: Business insights from the AI-generated columns

-- Number of titles and average plot sentiment by AI-assigned theme
SELECT
    plot_theme,
    COUNT(*)                       AS total_titles,
    ROUND(AVG(plot_sentiment), 3)  AS avg_sentiment
FROM BRONZE.disney_raw
WHERE plot_theme IS NOT NULL
GROUP BY plot_theme
ORDER BY total_titles DESC;

-- AI results for the five titles added by the incremental load
SELECT title, type, plot_sentiment, plot_theme
FROM BRONZE.disney_raw
WHERE imdb_id LIKE 'tt99%';

-- STEP 18E (optional): Summarize all Animation plots into one AI-written overview
SELECT
    g.genre_name,
    COUNT(*) AS titles_summarized,
    AI_SUMMARIZE_AGG(t.plot) AS genre_summary
FROM SILVER.dim_title t
JOIN SILVER.bridge_title_genre b ON t.title_id = b.title_id
JOIN SILVER.dim_genre g          ON b.genre_id = g.genre_id
WHERE g.genre_name = 'Animation'
  AND t.plot IS NOT NULL
GROUP BY g.genre_name;

-- =====================================================================================
-- STEP 19: Build a Cortex Search Service on the Bronze Layer Descriptive Column (PLOT)
-- =====================================================================================
USE ROLE ROLE_PROJECT;
USE DATABASE DB_PROJECT_GROUP_9;
USE SCHEMA BRONZE;

SHOW CORTEX SEARCH SERVICES IN SCHEMA BRONZE;
-- STEP 19A: Create a Cortex Search service that indexes the PLOT column
-- ON          = the text column to search by meaning
-- ATTRIBUTES  = columns that can be used to filter search results
-- TARGET_LAG  = how often the index refreshes when Bronze changes

CREATE OR REPLACE CORTEX SEARCH SERVICE disney_plot_search
    ON plot
    ATTRIBUTES type, rated, year
    WAREHOUSE = COMPUTE_WH
    TARGET_LAG = '1 day'
AS (
    SELECT DISTINCT
        plot,
        title,
        type,
        rated,
        year,
        genre,
        country
    FROM DB_PROJECT_GROUP_9.BRONZE.disney_raw
    WHERE plot IS NOT NULL
      AND TRIM(plot) NOT IN ('', 'N/A')
);

-- STEP 19B: Verify the Cortex Search service was created and is ready to serve
SHOW CORTEX SEARCH SERVICES IN SCHEMA BRONZE;

DESCRIBE CORTEX SEARCH SERVICE disney_plot_search;
-- Look for indexing_state = ACTIVE and serving_state = ACTIVE

-- STEP 19C: Run natural-language searches against the PLOT column

-- Search 1: Find titles about kids learning science in space
-- (should surface "Cosmic Classroom", a title added by the incremental load)
WITH search AS (
    SELECT PARSE_JSON(
        SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
            'DB_PROJECT_GROUP_9.BRONZE.DISNEY_PLOT_SEARCH',
            '{
                "query": "kids learning science in space",
                "columns": ["title", "type", "genre", "year", "plot"],
                "limit": 5
             }'
        )
    ) AS response
)
SELECT
    r.index + 1                AS search_rank,
    r.value:title::STRING      AS title,
    r.value:type::STRING       AS type,
    r.value:genre::STRING      AS genre,
    r.value:year::STRING       AS year,
    r.value:plot::STRING       AS plot
FROM search,
LATERAL FLATTEN(INPUT => search.response:results) r;


-- Search 2: Find stories about a princess trying to save her kingdom
WITH search AS (
    SELECT PARSE_JSON(
        SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
            'DB_PROJECT_GROUP_9.BRONZE.DISNEY_PLOT_SEARCH',
            '{
                "query": "a princess who must save her kingdom",
                "columns": ["title", "type", "genre", "year", "plot"],
                "limit": 5
             }'
        )
    ) AS response
)
SELECT
    r.index + 1                AS search_rank,
    r.value:title::STRING      AS title,
    r.value:type::STRING       AS type,
    r.value:genre::STRING      AS genre,
    r.value:year::STRING       AS year,
    r.value:plot::STRING       AS plot
FROM search,
LATERAL FLATTEN(INPUT => search.response:results) r;


-- Search 3: Find documentaries about ocean wildlife
WITH search AS (
    SELECT PARSE_JSON(
        SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
            'DB_PROJECT_GROUP_9.BRONZE.DISNEY_PLOT_SEARCH',
            '{
                "query": "documentary about animals living in the ocean",
                "columns": ["title", "type", "genre", "year", "plot"],
                "limit": 5
             }'
        )
    ) AS response
)
SELECT
    r.index + 1                AS search_rank,
    r.value:title::STRING      AS title,
    r.value:type::STRING       AS type,
    r.value:genre::STRING      AS genre,
    r.value:year::STRING       AS year,
    r.value:plot::STRING       AS plot
FROM search,
LATERAL FLATTEN(INPUT => search.response:results) r;


-- Search 4: Superhero stories, filtered to SERIES only (uses the TYPE attribute)
WITH search AS (
    SELECT PARSE_JSON(
        SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
            'DB_PROJECT_GROUP_9.BRONZE.DISNEY_PLOT_SEARCH',
            '{
                "query": "superheroes team up to save the world",
                "columns": ["title", "type", "genre", "year", "plot"],
                "filter": {"@eq": {"type": "series"}},
                "limit": 5
             }'
        )
    ) AS response
)
SELECT
    r.index + 1                AS search_rank,
    r.value:title::STRING      AS title,
    r.value:type::STRING       AS type,
    r.value:genre::STRING      AS genre,
    r.value:year::STRING       AS year,
    r.value:plot::STRING       AS plot
FROM search,
LATERAL FLATTEN(INPUT => search.response:results) r;

-- =====================================================================================
-- STEP 20: Build a Cortex Analyst Service on the Silver Layer (Semantic View)
-- =====================================================================================

-- Set the project context
USE ROLE ROLE_PROJECT;
USE WAREHOUSE COMPUTE_WH;
USE DATABASE DB_PROJECT_GROUP_9;
USE SCHEMA SILVER;

-- STEP 20A: Create a semantic view describing the Silver star schema in business terms
-- Cortex Analyst uses this to translate natural-language questions into SQL
CREATE OR REPLACE SEMANTIC VIEW DB_PROJECT_GROUP_9.SILVER.disney_catalog_sv
  TABLES (
    titles AS DB_PROJECT_GROUP_9.SILVER.DIM_TITLE
      PRIMARY KEY (title_id)
      WITH SYNONYMS = ('shows', 'movies', 'content', 'catalog')
      COMMENT = 'One row per unique Disney+ title (movie, series, or episode)',
    facts AS DB_PROJECT_GROUP_9.SILVER.FACT_CONTENT
      PRIMARY KEY (content_id)
      COMMENT = 'Content fact table with one record per title',
    genres AS DB_PROJECT_GROUP_9.SILVER.DIM_GENRE
      PRIMARY KEY (genre_id)
      COMMENT = 'Unique list of genres',
    countries AS DB_PROJECT_GROUP_9.SILVER.DIM_COUNTRY
      PRIMARY KEY (country_id)
      COMMENT = 'Unique list of production countries',
    title_genres AS DB_PROJECT_GROUP_9.SILVER.BRIDGE_TITLE_GENRE
      COMMENT = 'Bridge table linking titles to their genres (many-to-many)',
    title_countries AS DB_PROJECT_GROUP_9.SILVER.BRIDGE_TITLE_COUNTRY
      COMMENT = 'Bridge table linking titles to their production countries (many-to-many)'
  )
  RELATIONSHIPS (
    facts_to_titles              AS facts (title_id)             REFERENCES titles,
    title_genres_to_titles       AS title_genres (title_id)      REFERENCES titles,
    title_genres_to_genres       AS title_genres (genre_id)      REFERENCES genres,
    title_countries_to_titles    AS title_countries (title_id)   REFERENCES titles,
    title_countries_to_countries AS title_countries (country_id) REFERENCES countries
  )
  DIMENSIONS (
    titles.title_name    AS titles.title
      WITH SYNONYMS = ('title', 'show name', 'movie name')
      COMMENT = 'Name of the title',
    titles.content_type  AS titles.type
      WITH SYNONYMS = ('type', 'format')
      COMMENT = 'Content type: movie, series, or episode',
    titles.age_rating    AS titles.rated
      WITH SYNONYMS = ('rating', 'maturity rating', 'MPAA rating')
      COMMENT = 'Content rating such as G, PG, PG-13, TV-PG, TV-G',
    titles.release_year  AS TRY_TO_NUMBER(titles.year)
      WITH SYNONYMS = ('year', 'year released')
      COMMENT = 'Year the title was released (null for multi-year series like 2018-)',
    titles.added_date    AS titles.added_at
      COMMENT = 'Date the title was added to Disney+',
    titles.added_year    AS YEAR(titles.added_at)
      WITH SYNONYMS = ('year added')
      COMMENT = 'Year the title was added to Disney+',
    titles.title_language AS titles.language
      COMMENT = 'Spoken language(s) of the title',
    titles.director_name AS titles.director
      COMMENT = 'Director(s) of the title',
    genres.genre_name    AS genres.genre_name
      WITH SYNONYMS = ('genre', 'category')
      COMMENT = 'Genre name such as Family, Comedy, Animation',
    countries.country_name AS countries.country_name
      WITH SYNONYMS = ('country', 'production country')
      COMMENT = 'Production country such as USA, UK, Canada'
  )
  METRICS (
    titles.total_titles      AS COUNT(DISTINCT titles.title_id)
      WITH SYNONYMS = ('number of titles', 'title count', 'how many titles')
      COMMENT = 'Number of unique titles',
    titles.avg_imdb_rating   AS AVG(titles.imdb_rating)
      COMMENT = 'Average IMDb rating',
    titles.avg_runtime       AS AVG(titles.runtime)
      COMMENT = 'Average runtime in minutes',
    titles.avg_metascore     AS AVG(titles.metascore)
      COMMENT = 'Average Metascore',
    titles.total_imdb_votes  AS SUM(titles.imdb_votes)
      COMMENT = 'Total IMDb votes',
    facts.total_content      AS SUM(facts.title_count)
      COMMENT = 'Total content records in the fact table',
    title_genres.titles_in_genre     AS COUNT(DISTINCT title_genres.title_id)
      WITH SYNONYMS = ('titles per genre')
      COMMENT = 'Number of unique titles in a genre (use with genre_name)',
    title_countries.titles_in_country AS COUNT(DISTINCT title_countries.title_id)
      WITH SYNONYMS = ('titles per country')
      COMMENT = 'Number of unique titles from a country (use with country_name)'
  )
  COMMENT = 'Disney+ catalog star schema (Silver layer) for Cortex Analyst natural-language queries';


-- STEP 20B: Verify the semantic view was created
SHOW SEMANTIC VIEWS IN SCHEMA SILVER;
DESCRIBE SEMANTIC VIEW DB_PROJECT_GROUP_9.SILVER.disney_catalog_sv;

-- Sanity check: query the semantic view directly with SQL (titles by content type)
SELECT *
FROM SEMANTIC_VIEW(
    DB_PROJECT_GROUP_9.SILVER.disney_catalog_sv
    METRICS titles.total_titles
    DIMENSIONS titles.content_type
)
ORDER BY total_titles DESC;

-- Sanity check: top genres through the bridge table
SELECT *
FROM SEMANTIC_VIEW(
    DB_PROJECT_GROUP_9.SILVER.disney_catalog_sv
    METRICS title_genres.titles_in_genre
    DIMENSIONS genres.genre_name
)
ORDER BY titles_in_genre DESC
LIMIT 5;

