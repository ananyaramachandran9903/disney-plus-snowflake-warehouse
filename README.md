# Disney+ Catalog Data Warehouse on Snowflake

## Project Overview

Raw data is rarely ready for analysis, and in practice new data keeps arriving.

For this project, our team built a complete data warehouse in Snowflake for the Disney+ catalog. Raw data lands in a Bronze layer, is cleaned and modeled in a Silver layer, and is summarized for reporting in a Gold layer. When a new file arrives, it moves through every layer automatically without creating duplicates.

On top of the warehouse, we added a Streamlit dashboard and Snowflake's AI features for sentiment analysis, search by meaning, and plain-English questions.

---

## Business Objective

Build an automated warehouse that answers key questions about the Disney+ catalog and keeps itself up to date.

### Key Business Questions

1. How has the Disney+ catalog changed over time?
2. Which genres are most represented?
3. Which countries contribute the most content?

---

## Dataset

`disney_plus_shows.csv`

* 992 rows, one per title listing
* 19 columns including title, type, rating, release and added dates, runtime, genre, country, cast, awards, Metascore, and IMDb rating
* Release years from 1928 to 2020

We also created a 5-title incremental file to simulate new data arriving.

---

## Tools Used

* SQL
* Snowflake (Snowpipe, Streams, Stored Procedures, Dynamic Tables)
* Snowflake Cortex AI (Sentiment, AI Classify, Translate, AI Complete, Cortex Search, Cortex Analyst)
* Streamlit
* Python

---

## Methodology

### 1. Bronze Layer

Created the database, roles, schemas, and a stage, then loaded all 992 rows into a raw table with every column stored as text so nothing changes on load.

### 2. Silver Layer

Built a star schema with six tables: a fact table, title, genre, and country dimensions, and two bridge tables to handle titles with multiple genres and countries. Cleaning included:

* Turning "N/A" and blanks into nulls
* Parsing three different date formats
* Converting runtime and ratings to numbers
* Removing duplicate titles
* Splitting comma-separated genres and countries

### 3. Gold Layer

Created three dynamic tables, one for each business question, that refresh within a minute when Silver changes.

### 4. Automated Incremental Pipeline

Set up Snowpipe to load new files, a stream to capture new rows, and a stored procedure that moves them into Silver. The procedure runs as a single transaction and skips anything that already exists, so running it twice never creates duplicates.

### 5. Dashboard and AI Layer

* Built a Streamlit dashboard on the Gold tables
* Used Cortex AI to score sentiment, assign a theme, translate, and write a tagline for each plot description
* Built Cortex Search to find titles by meaning
* Built a semantic model so Cortex Analyst can answer questions in plain English

---

## Key Findings

### Finding 1: The Pipeline Handles New Data Correctly

When the incremental file was loaded, every layer updated with no duplicates. Bronze went from 992 to 997 rows, Silver gained 5 titles, 14 genre links, and 7 country links, and Gold gained 4 new rows.

### Finding 2: Family Content Dominates the Catalog

Family (665 titles), Comedy (497), and Animation (372) are the most common genres, and the USA is by far the largest production country.

### Finding 3: AI Enrichment Adds a New View of the Catalog

871 of the 997 titles had a usable plot description and were scored for sentiment and theme. Comedy & Family Fun was the largest theme with 370 titles, and Documentary & Nature plots read the most positive.

### Finding 4: Search by Meaning Works on New Titles Immediately

Cortex Search returned the newly added titles for matching searches, such as "kids learning science in space", with no extra setup.

---

## Project Structure

```text
disney-plus-snowflake-warehouse/
│
├── README.md
│
├── sql/
│   └── disney_plus_pipeline.sql
│
├── streamlit/
│   └── disney_dashboard.py
│
├── semantic_model/
│   └── DISNEY_CATALOG_SV.sv.yaml
│
└── presentation/
    ├── disney_plus_snowflake_deck.pdf
    └── disney_plus_snowflake_deck.mp4
```

---

## Running the Project

1. In `sql/disney_plus_pipeline.sql`, replace `<YOUR_SNOWFLAKE_USER>` with your Snowflake username.
2. Upload `disney_plus_shows.csv` to the `MY_STAGE` stage and run Steps 1 to 12.
3. Upload a CSV with the same 19 columns to the `incremental/` folder of the stage and run Steps 13 to 16.
4. Create a Streamlit app in Snowsight in the GOLD schema and paste in `streamlit/disney_dashboard.py`.

Steps 18 to 20 need a Snowflake account in a region with Cortex AI enabled.

---

## Future Improvements

* Standardize the rating values in Silver
* Run the stored procedure automatically from the stream with a scheduled task
* Add the AI theme as a dimension in Gold for reporting

---

## Authors

Group project completed for **MIS 381N Information Management**, MS Business Analytics & AI, McCombs School of Business.

* Kalani Dissanayake
* Ananya Ramachandran

**My contribution:** I built Steps 13 to 20: the automated incremental pipeline, the row count checks, the Streamlit dashboard, and the Cortex AI, Search, and Analyst features. I also put together the final presentation, and rebuilt Steps 1 to 12 in my own Snowflake account to run the full pipeline end to end.
