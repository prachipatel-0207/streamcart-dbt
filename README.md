# StreamCart dbt Project

## Project Overview

This project implements a complete dbt data transformation pipeline for the StreamCart retail platform. It transforms raw JSON order and product data into clean staging models, intermediate business models, dimensional marts, reporting marts, snapshots, tests, and documentation.

## Warehouse Requirements

* Snowflake
* dbt Core 1.11+
* Python 3.x

## profiles.yml Configuration

Create a local `profiles.yml` file under your dbt profiles directory and configure:

* Account
* User
* Password
* Warehouse
* Database
* Schema
* Role

The `profiles.yml` file is intentionally excluded from Git using `.gitignore`.

## Running the Project

Install packages

```bash
dbt deps
```

Build models

```bash
dbt run
```

Run tests

```bash
dbt test
```

Generate documentation

```bash
dbt docs generate
dbt docs serve
```

Run snapshots

```bash
dbt snapshot
```

## Mart Models

### dim_customers

Customer dimension containing customer attributes, revenue metrics, segmentation, and country information.

### fct_orders

Fact table containing one row per order line item enriched with product and channel information.

### monthly_revenue_summary

Monthly revenue aggregated by product category.

### channel_performance_summary

Revenue and order metrics by sales channel.

### product_performance

Product-level revenue and ranking metrics.