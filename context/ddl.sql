-- CIBC Wealth Growth demo -- Databricks (Unity Catalog) DDL
-- ${CATALOG} / ${SCHEMA} are substituted by load.sh. Delta tables; PKs informational.
-- FKs documented as comments (the AtScale model owns the joins).

CREATE OR REPLACE TABLE `${CATALOG}`.`${SCHEMA}`.dim_date (
  date_key BIGINT NOT NULL,
  full_date DATE,
  calendar_year INT,
  calendar_quarter INT,
  calendar_month INT,
  month_name STRING,
  year_month STRING,
  day_of_month INT,
  day_of_week STRING,
  fiscal_year INT,
  fiscal_year_label STRING,
  fiscal_quarter INT,
  fiscal_quarter_label STRING,
  fiscal_month INT,
  is_month_end BOOLEAN,
  is_rrsp_season BOOLEAN,
  is_tfsa_new_room_month BOOLEAN,
  CONSTRAINT dim_date_pk PRIMARY KEY (date_key)
);

CREATE OR REPLACE TABLE `${CATALOG}`.`${SCHEMA}`.dim_region (
  region_id BIGINT NOT NULL,
  region_name STRING,
  province STRING,
  region_group STRING,
  CONSTRAINT dim_region_pk PRIMARY KEY (region_id)
);

-- FK dim_branch.region_id -> dim_region
CREATE OR REPLACE TABLE `${CATALOG}`.`${SCHEMA}`.dim_branch (
  branch_id BIGINT NOT NULL,
  branch_name STRING,
  branch_type STRING,
  business_line STRING,
  branch_location STRING,
  region_id BIGINT,
  CONSTRAINT dim_branch_pk PRIMARY KEY (branch_id)
);

-- FK dim_advisor.branch_id -> dim_branch
CREATE OR REPLACE TABLE `${CATALOG}`.`${SCHEMA}`.dim_advisor (
  advisor_id BIGINT NOT NULL,
  advisor_name STRING,
  advisor_role STRING,
  business_line STRING,
  branch_id BIGINT,
  hire_date DATE,
  departure_date DATE,
  departure_destination STRING,
  advisor_status STRING,
  tenure_years DOUBLE,
  tenure_band STRING,
  CONSTRAINT dim_advisor_pk PRIMARY KEY (advisor_id)
);

CREATE OR REPLACE TABLE `${CATALOG}`.`${SCHEMA}`.dim_product (
  product_id BIGINT NOT NULL,
  product_name STRING,
  product_category STRING,
  product_line STRING,
  revenue_type STRING,
  is_investment BOOLEAN,
  CONSTRAINT dim_product_pk PRIMARY KEY (product_id)
);

CREATE OR REPLACE TABLE `${CATALOG}`.`${SCHEMA}`.dim_flow_type (
  flow_type_id BIGINT NOT NULL,
  flow_type_name STRING,
  flow_direction STRING,
  counts_toward_nna BOOLEAN,
  nna_sign INT,
  CONSTRAINT dim_flow_type_pk PRIMARY KEY (flow_type_id)
);

-- FK dim_client.home_branch_id -> dim_branch
-- FK dim_client.upgrade_date_key -> dim_date
CREATE OR REPLACE TABLE `${CATALOG}`.`${SCHEMA}`.dim_client (
  client_id BIGINT NOT NULL,
  client_code STRING,
  age_band STRING,
  life_stage STRING,
  primary_channel STRING,
  home_branch_id BIGINT,
  client_since_date DATE,
  acquired_in_window BOOLEAN,
  segment_at_window_start STRING,
  onboarding_segment STRING,
  current_segment STRING,
  upgrade_date_key BIGINT,
  client_status STRING,
  CONSTRAINT dim_client_pk PRIMARY KEY (client_id)
);

-- FK dim_account.client_id -> dim_client
-- FK dim_account.product_id -> dim_product
CREATE OR REPLACE TABLE `${CATALOG}`.`${SCHEMA}`.dim_account (
  account_id BIGINT NOT NULL,
  client_id BIGINT,
  product_id BIGINT,
  registration_type STRING,
  open_date DATE,
  close_date DATE,
  account_status STRING,
  open_channel STRING,
  CONSTRAINT dim_account_pk PRIMARY KEY (account_id)
);

-- FK fact_client_month.snapshot_date_key -> dim_date
-- FK fact_client_month.client_id -> dim_client
-- FK fact_client_month.advisor_id -> dim_advisor
-- FK fact_client_month.branch_id -> dim_branch
CREATE OR REPLACE TABLE `${CATALOG}`.`${SCHEMA}`.fact_client_month (
  snapshot_date_key BIGINT NOT NULL,
  client_id BIGINT NOT NULL,
  advisor_id BIGINT,
  branch_id BIGINT,
  client_segment STRING,
  has_dedicated_advisor BOOLEAN,
  fee_based_aum DECIMAL(18,2),
  transactional_assets DECIMAL(18,2),
  deposit_gic_balance DECIMAL(18,2),
  investable_assets DECIMAL(18,2),
  loan_balance DECIMAL(18,2),
  gross_inflows DECIMAL(18,2),
  gross_outflows DECIMAL(18,2),
  net_new_assets DECIMAL(18,2),
  market_change DECIMAL(18,2),
  fee_based_revenue DECIMAL(18,2),
  transactional_revenue DECIMAL(18,2),
  net_interest_revenue DECIMAL(18,2),
  total_revenue DECIMAL(18,2),
  product_count INT,
  is_active BOOLEAN,
  CONSTRAINT fact_client_month_pk PRIMARY KEY (snapshot_date_key, client_id)
)
CLUSTER BY (snapshot_date_key, client_id);

-- FK fact_asset_flow.flow_date_key -> dim_date
-- FK fact_asset_flow.client_id -> dim_client
-- FK fact_asset_flow.account_id -> dim_account
-- FK fact_asset_flow.advisor_id -> dim_advisor
-- FK fact_asset_flow.branch_id -> dim_branch
-- FK fact_asset_flow.flow_type_id -> dim_flow_type
CREATE OR REPLACE TABLE `${CATALOG}`.`${SCHEMA}`.fact_asset_flow (
  flow_id BIGINT NOT NULL,
  flow_date_key BIGINT,
  client_id BIGINT,
  account_id BIGINT,
  advisor_id BIGINT,
  branch_id BIGINT,
  flow_type_id BIGINT,
  registration_type STRING,
  flow_channel STRING,
  client_segment STRING,
  amount DECIMAL(18,2),
  nna_amount DECIMAL(18,2),
  CONSTRAINT fact_asset_flow_pk PRIMARY KEY (flow_id)
)
CLUSTER BY (flow_date_key, client_id);

-- FK fact_advisor_assignment.client_id -> dim_client
-- FK fact_advisor_assignment.advisor_id -> dim_advisor
-- FK fact_advisor_assignment.end_date_key -> dim_date
CREATE OR REPLACE TABLE `${CATALOG}`.`${SCHEMA}`.fact_advisor_assignment (
  assignment_id BIGINT NOT NULL,
  client_id BIGINT,
  advisor_id BIGINT,
  start_date_key BIGINT,
  end_date_key BIGINT,
  start_reason STRING,
  end_reason STRING,
  is_current BOOLEAN,
  CONSTRAINT fact_advisor_assignment_pk PRIMARY KEY (assignment_id)
)
CLUSTER BY (advisor_id, client_id);
