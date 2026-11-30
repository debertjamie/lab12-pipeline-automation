# Lab 12 Data Pipeline Automation Report

## Environment

GitHub Codespaces (Option 1)

## Part B

`make el` loaded 20 customers, 10 products and 244 sales rows into the raw schema, `make transform` built 8 models (3 staging views and 5 tables in dw), and `make test` ran 18 tests with 17 passes and 1 warning.

### Question 1

| pandas (Practice 10) | SQL in stg_sales.sql |
|---|---|
| `pd.to_datetime(errors="coerce")` | `try_cast(trim(order_date) as date)` |
| `pd.to_numeric(...).fillna(0)` | `coalesce(try_cast(trim(quantity) as integer), 0)` |
| `drop_duplicates("order_id")` | `qualify row_number() over (partition by order_id order by _source_file desc) = 1` |
| Dropping negative quantities | `where quantity >= 0` |

### Question 2

The 244 raw rows become 241 in fact_sales for three reasons. Order 1011 appears twice and deduplication in staging removes one copy, order 1241 has a quantity of -1 and is removed in staging by `where quantity >= 0`, and order 1242 has the date "not-a-date", which becomes NULL in staging and is excluded by `where order_date is not null` in fact_sales. The counts confirm it: raw.sales has 244 rows and 243 distinct order IDs, staging.stg_sales has 242 rows with 1 NULL date, and dw.fact_sales has 241 rows.

### Question 3

The warning comes from `not_null_stg_sales_order_date`, which finds order 1242. It is set to `severity: warn` in `staging/schema.yml` because the row is known to be bad and is already filtered out in fact_sales, so it is reported without stopping the pipeline.

### Question 4

`fact_sales.sql` uses `{{ ref('stg_sales') }}` instead of a table name. dbt builds a dependency graph from every `ref()` and `source()` and runs the models in that order.

## Part C

All tasks succeeded in the Graph view. The report log shows the monthly revenue per category, and the XCom of extract_load holds the row counts (20 customers, 10 products, 244 sales). In `retail_pipeline.py` the schedule is `@daily` with `catchup=False`, `default_args` sets 1 retry with a 20 second delay (dbt_test overrides it with `retries=0`), and the task order is set by `loaded >> dbt_run >> dbt_test >> report()`.

## Part D

After `make new-day`, raw.sales grew to 289 rows and July 2024 appeared in the report without any code change, because extract_load reads every file that matches `sales_*.csv`.

After `make break`, dbt_test failed on `relationships_fact_sales_customer_id__customer_id__ref_dim_customer_` because order 1289 refers to customer 999, which does not exist in dim_customer. The report and export_csv tasks did not run (upstream_failed), so no report was produced from broken data. After `make fix` all tasks succeeded again.

When dbt_test failed, dbt_run had already written order 1289 into dw.fact_sales, since tests only check data after it is built. `dbt build` runs each model's tests right after building it and skips the downstream models when a test fails, but in this project it did not stop this case, because a relationships test depends on two models and fact_sales and mart_monthly_revenue were still built. Splitting the DAG into `dbt build --select staging` followed by `dbt build --select marts`, with the orphan check on the staging models, stops the bad row before the marts are built.

## Part E

- `mart_sales_region_month.sql`: orders, units and revenue per region per month.
- `mart_top5_products_per_category.sql`: top 5 products by revenue in each category, using `ROW_NUMBER()` and `QUALIFY`.
- `mart_revenue_growth.sql`: month-over-month revenue growth using `LAG()`.
- `mart_top_customers.sql`: customers ranked by total spending.
- New test in `marts/schema.yml`: `accepted_values` on `dim_product.category` (Electronics, Furniture, Accessories).
- New DAG task `export_csv` after report, which writes `mart_monthly_revenue` to `data/export/monthly_revenue.csv`.

After these changes, `dbt run` builds 12 models and `dbt test` runs 19 tests with 18 passes and 1 warning.

## Lessons Learned

1. Splitting the pipeline into tasks makes failures easy to locate, since the failed task and its log point to the exact test and row.
2. Loading raw data unchanged and transforming it in SQL allows the transformations to be rerun at any time against the original source data.
3. dbt derives the build order from `ref()`, so new models need no change to how the pipeline runs.
4. Tests declared in YAML replace hand-written quality checks, and the warn or error severity decides which problems stop the pipeline.
5. Tests that run after `dbt run` only detect bad data and do not block it, so bad data has to be tested where it enters, before the marts are built.
6. A scheduled DAG picks up new data automatically, with retries and logs, without anyone running a script by hand.
7. The dev container gives everyone the same versions of Python, Airflow, dbt and DuckDB.
