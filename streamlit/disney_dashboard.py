# =====================================================================================
# STEP 17: Streamlit Dashboard – Disney+ Catalog (Gold Layer Reports)
# Reads the three Gold dynamic tables and shows one visualization per business use case
# =====================================================================================

import streamlit as st
import pandas as pd
import altair as alt
from snowflake.snowpark.context import get_active_session

st.set_page_config(page_title="Disney+ Catalog Dashboard", layout="wide")

# Connect to Snowflake using the app's built-in session
session = get_active_session()


# Load a Gold table into a pandas DataFrame (cached for 60 seconds)
@st.cache_data(ttl=60)
def load_gold_table(table_name):
    return session.table(f"DB_PROJECT_GROUP_9.GOLD.{table_name}").to_pandas()


by_year = load_gold_table("CONTENT_BY_YEAR")
by_genre = load_gold_table("CONTENT_BY_GENRE")
by_country = load_gold_table("CONTENT_BY_COUNTRY")

# Release year is stored as text in Gold; convert it to a number for charting
by_year["RELEASE_YEAR"] = pd.to_numeric(by_year["RELEASE_YEAR"], errors="coerce")
by_year = by_year.dropna(subset=["RELEASE_YEAR"])
by_year["RELEASE_YEAR"] = by_year["RELEASE_YEAR"].astype(int)


# ---------------------------------------------------------------------------
# Header and sidebar filter
# ---------------------------------------------------------------------------
st.title("Disney+ Catalog Dashboard")
st.caption("Group 9 · Gold layer reports built on the Disney+ Movies and TV Shows dataset")

all_types = sorted(
    set(by_year["CONTENT_TYPE"])
    | set(by_genre["CONTENT_TYPE"])
    | set(by_country["CONTENT_TYPE"])
)
selected_types = st.sidebar.multiselect(
    "Content type", options=all_types, default=all_types
)

if not selected_types:
    st.warning("Select at least one content type in the sidebar.")
    st.stop()

year_df = by_year[by_year["CONTENT_TYPE"].isin(selected_types)]
genre_df = by_genre[by_genre["CONTENT_TYPE"].isin(selected_types)]
country_df = by_country[by_country["CONTENT_TYPE"].isin(selected_types)]


# ---------------------------------------------------------------------------
# Summary metrics
# ---------------------------------------------------------------------------
m1, m2, m3, m4 = st.columns(4)
m1.metric("Titles with a release year", f"{int(year_df['TOTAL_TITLES'].sum()):,}")
m2.metric("Genres represented", genre_df["GENRE_NAME"].nunique())
m3.metric("Countries represented", country_df["COUNTRY_NAME"].nunique())
m4.metric(
    "Titles released 2024–2026",
    int(year_df.loc[year_df["RELEASE_YEAR"] >= 2024, "TOTAL_TITLES"].sum()),
    help="These titles arrived through the incremental load (Snowpipe → Stream → Stored Procedure).",
)


# ---------------------------------------------------------------------------
# Visualizations
# ---------------------------------------------------------------------------
tab1, tab2, tab3, tab4 = st.tabs(
    ["Content by Year", "Content by Genre", "Content by Country", "Data Tables"]
)

# Visualization 1: Content by release year and type (Use Case 1)
with tab1:
    st.subheader("How has the Disney+ catalog evolved over time?")
    min_year, max_year = int(year_df["RELEASE_YEAR"].min()), int(year_df["RELEASE_YEAR"].max())
    year_range = st.slider("Release year range", min_year, max_year, (min_year, max_year))
    chart_df = year_df[year_df["RELEASE_YEAR"].between(*year_range)]

    year_chart = (
        alt.Chart(chart_df)
        .mark_line(point=True)
        .encode(
            x=alt.X("RELEASE_YEAR:Q", title="Release year", axis=alt.Axis(format="d")),
            y=alt.Y("TOTAL_TITLES:Q", title="Number of titles"),
            color=alt.Color("CONTENT_TYPE:N", title="Content type"),
            tooltip=["RELEASE_YEAR", "CONTENT_TYPE", "TOTAL_TITLES"],
        )
        .properties(height=420)
    )
    st.altair_chart(year_chart, use_container_width=True)
    st.caption("Source: GOLD.CONTENT_BY_YEAR")

# Visualization 2: Top genres by type (Use Case 2)
with tab2:
    st.subheader("Which genres are most represented in the catalog?")
    n_genres = genre_df["GENRE_NAME"].nunique()
    top_n = st.slider(
        "Number of genres to show", 1, max(n_genres, 2), min(10, max(n_genres, 2)), key="genre_slider"
    )
    top_genres = genre_df.groupby("GENRE_NAME")["TOTAL_TITLES"].sum().nlargest(top_n).index
    genre_chart = (
        alt.Chart(genre_df[genre_df["GENRE_NAME"].isin(top_genres)])
        .mark_bar()
        .encode(
            x=alt.X("sum(TOTAL_TITLES):Q", title="Number of titles"),
            y=alt.Y("GENRE_NAME:N", sort="-x", title=None),
            color=alt.Color("CONTENT_TYPE:N", title="Content type"),
            tooltip=["GENRE_NAME", "CONTENT_TYPE", "TOTAL_TITLES"],
        )
        .properties(height=max(300, top_n * 32))
    )
    st.altair_chart(genre_chart, use_container_width=True)
    st.caption("Source: GOLD.CONTENT_BY_GENRE · A title can belong to several genres, so totals overlap.")

# Visualization 3: Top production countries by type (Use Case 3)
with tab3:
    st.subheader("Which countries contribute the most content?")
    n_countries = country_df["COUNTRY_NAME"].nunique()
    top_n_c = st.slider(
        "Number of countries to show", 1, max(n_countries, 2), min(10, max(n_countries, 2)), key="country_slider"
    )
    top_countries = country_df.groupby("COUNTRY_NAME")["TOTAL_TITLES"].sum().nlargest(top_n_c).index
    country_chart = (
        alt.Chart(country_df[country_df["COUNTRY_NAME"].isin(top_countries)])
        .mark_bar()
        .encode(
            x=alt.X("sum(TOTAL_TITLES):Q", title="Number of titles"),
            y=alt.Y("COUNTRY_NAME:N", sort="-x", title=None),
            color=alt.Color("CONTENT_TYPE:N", title="Content type"),
            tooltip=["COUNTRY_NAME", "CONTENT_TYPE", "TOTAL_TITLES"],
        )
        .properties(height=max(300, top_n_c * 32))
    )
    st.altair_chart(country_chart, use_container_width=True)
    st.caption("Source: GOLD.CONTENT_BY_COUNTRY · Co-productions count toward each country.")

# Raw Gold tables for reference
with tab4:
    st.markdown("**GOLD.CONTENT_BY_YEAR**")
    st.dataframe(year_df.sort_values(["RELEASE_YEAR", "CONTENT_TYPE"]), use_container_width=True)
    st.markdown("**GOLD.CONTENT_BY_GENRE**")
    st.dataframe(genre_df.sort_values("TOTAL_TITLES", ascending=False), use_container_width=True)
    st.markdown("**GOLD.CONTENT_BY_COUNTRY**")
    st.dataframe(country_df.sort_values("TOTAL_TITLES", ascending=False), use_container_width=True)