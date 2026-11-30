# Wealth Growth: AtScale SML model

This is an AtScale SML repository for an advised wealth franchise. It covers net new assets by region and segment, AUM
and revenue mix, advisor tenure economics, retail clients ready for advice, upgrade predictors and advisor-departure
leakage. The target is **Databricks (Unity Catalog)** at `se_library.wealth_growth`. Amounts are in CAD on a fiscal calendar
(the fiscal year runs Nov–Oct).

## Inputs

| Input | File in `context/` | Notes |
|---|---|---|
| Use case document | `use_case.md` | Scenario, 9 brief NLQs, engineered stories, grain, additivity, limitations |
| NLQs | `use_case.md` (Brief NLQs table) + `nlq_smoke_tests.sql` | SQL reference answers with expected values |
| DDL | `ddl.sql` | Databricks Delta DDL. Catalog and schema are loader parameters, not literal names |
| ERD | `erd.mmd` | Mermaid erDiagram, 11 tables |
| Data profile | `data_profile.yaml` | Column-level profile with additivity tags |
| Target warehouse | `manifest.json` / `bundle.yaml` | Databricks, `se_library.wealth_growth` |
| Bundle config | `bundle.yaml`, `manifest.json` | From the demo-data bundle generator |
| Build config | `build.yaml` | Effective config reconstructed for this run |
| Existing SML | (not provided) | |
| Live MCP data source | (not provided; data profile used instead) | |

## Build parameters

- `unrelated_dimension_handling`: repeat
- `warehouse`: Databricks (`as_connection: Databricks`)
- `database` / `schema`: se_library / wealth_growth
- `model_unique_name`: wealth_growth
- `catalog_unique_name`: wealth_growth_catalog
- `currency`: CAD
- `time_window`: fiscal (Nov–Oct)
- `use_cases_covered`: all (9 brief NLQs)
- `use_cases_excluded`: none
- `semi_additive_default`: last_non_empty for balance and count measures on `fact_client_month`; sum for flows and revenue

## Assumptions and decisions

- **warehouse = Databricks**: from the bundle manifest and the Delta DDL. Identifiers are lowercase (Rule 1).
- **database/schema = se_library/wealth_growth**: the DDL only carries loader placeholders for catalog and schema, so the concrete target comes from the bundle manifest (Rule 17).
- **model_unique_name = wealth_growth**: genericized from the use-case title. The customer name is kept out of all model metadata (Rule 18). Segment values such as the advice business-line names are warehouse data values and are left unmasked.
- **catalog_unique_name = wealth_growth_catalog**: `<model>_catalog` (Rule 8c).
- **currency = CAD**: stated in the use case. Formats use `$`.
- **time_window = fiscal**: the use case states a Nov–Oct fiscal year. The Date Dimension uses one Fiscal Calendar hierarchy (Fiscal Year > Fiscal Quarter > Month > Day). Calendar year and month name are secondary attributes.
- **Rule 13 prior year**: added the `prior_fiscal_year` calculated column on `dim_date`, plus `parallel_periods` on Fiscal Quarter and Month. Prior-year calcs use `ParallelPeriod` on `[Date Dimension].[Fiscal Calendar].[Fiscal Year]`.
- **unrelated_dimension_handling = repeat**: the default, applied to all 35 base metrics (Rule 3).
- **Conformed date (Rule 21)**: the snapshot, flow and departure-impact facts each join the plain Date Dimension. Only `fact_advisor_assignment` has two dates, so it alone uses role-plays (`Assignment Start {0}`, `Assignment End {0}`). Initial-book assignments that start before Nov 2023 have no date row.
- **semi-additive (Rules 19 and 20)**: balances, Active/Advised Clients and Clients Crossed 250K This FY use `semi_additive: last` over `fact_client_month_Date_Dimension` with `calculation_method: sum`. `dim_client` and `dim_account` carry metrics, so each has a 1:1 fact relationship to its own dimension.
- **Query datasets (Rule 15)**: five datasets are SQL views over fully-qualified `se_library.wealth_growth` tables:
  - `fact_client_month` adds `crossed_250k_this_fy_flag` by self-joining the prior fiscal year-end (Oct 31) snapshot, plus count helpers. This serves NLQ 2.
  - `fact_asset_flow` adds per-type amount columns and post-advisor-departure transfers out. This serves NLQs 7 and 8.
  - `dim_client` adds product-holding flags, the upgrade-predictor bundle, the upgrade flag and advisor-departure exposure. This serves NLQ 5.
  - `fact_departure_impact` is a new derived fact: AUM at the month-end before an advisor departure vs at the latest snapshot. This serves NLQ 4.
  - `dim_client_segment` is a conformed lookup so both facts' as-of `client_segment` share one dimension.
- **Unknown member**: `advisor_id = -1` ("No Dedicated Advisor") stays a real member, so Retail rows join. `Advisor Count` counts distinct advisors and excludes -1 through a nullable helper column.
- **Departed advisor role-play**: `fact_departure_impact` joins the Advisor Dimension as `Departed {0}`, because its advisor is the one who left, not the current advisor.
- **Degenerate dimension**: Flow Channel is fact-resident on `fact_asset_flow` (`is_degenerate: true`). It is the only entry in the model `dimensions:` block (Rule 12).
- **dim_product**: reached via an intra-dimension snowflake inside the Account Dimension (`dim_account.product_id` → Product) rather than as a separate dimension (Rule 5).
- **is_unique_key**: set only where the profile shows distinct = row_count: date_key, region_id, branch_id, advisor_id, product_id, flow_type_id, account_id, client_id (Rule 16).
- **Query-dataset logic was checked locally** (duckdb against the bundle CSVs):
  - Clients Crossed 250K This FY (Retail, no advisor, Oct 2026): 612
  - AUM Retention Rate for departures since May 2025: 63.1%
  - Upgrade rate: 17.3% for the predictor bundle vs about 5.4% otherwise
  - Post-departure transfers out in FY26, leading office: about $94M. This uses the servicing branch on the flow; the SQL smoke test attributes to the departed advisor's office (about $110M).

## Generation summary

- **Datasets:** 13. Eight physical tables and five query datasets.
- **Dimensions:** 8. Date (time), Branch (snowflake region), Advisor, Client, Client Segment, Account (snowflake product), Flow Type, and Flow Channel (degenerate).
- **Base metrics:** 35. **Calculated metrics:** 16. **Model relationships:** 23.
- **Role-play prefixes:** `Assignment Start`, `Assignment End` (Date Dimension) and `Departed` (Advisor Dimension).
- **Snowflake bridges:** `dim_branch` → Region, and `dim_account` → Product.
- **Calculated columns:**
  - `dim_date`: prior_fiscal_year, fiscal_quarter_key, month_key, month_label, date_label
  - `dim_account`: is_open_flag
  - `fact_advisor_assignment`: departure_reassignment_flag
- **Time intelligence:** Prior Year, YoY Growth Percent and Fiscal YTD for Net New Assets and Total Revenue. Prior Year and YoY Growth Percent for Investable Assets and RRSP Contributions.

**How each NLQ maps to the model:**

1. Net New Assets by Branch Geography > Region × Fiscal Quarter, filtered to Segment = the advised banking segment. Use Net New Assets Prior Year and YoY Growth Percent for the comparison.
2. Clients Crossed 250K This FY at Month = October 2026, with Segment = Retail and Advisor = No Dedicated Advisor, by Client by Channel.
3. Fee Based Revenue Share by Advisor by Tenure > Tenure Band, for Fiscal Year FY26.
4. AUM Retention Rate (fact_departure_impact), with Date ≥ May 2025.
5. Upgrade Rate by Upgrade Predictor Bundle, with Onboarding Segment = Retail.
6. Market Change vs Net New Assets by Month.
7. Post Departure Transfers Out by Branch by Type, for FY26.
8. RRSP Contributions by Fiscal Year, with Is RRSP Season.
9. Investable Assets and Total Revenue by Segment at October 2026.

**Caveats:**

- Advisor tenure is static as of Oct 31 2026 (or the departure date for leavers).
- `fact_departure_impact` compares against the latest snapshot, not a moving "now".

## Reproducing this build

`context/` holds verbatim copies of every input: the use case, ERD, data profile, Databricks DDL, NLQ smoke tests,
bundle manifest and bundle config, plus the effective `build.yaml`. Re-running the SML generator with the same inputs and
build parameters should produce an equivalent model. Load the data first with the bundle's `load.sh` so that
`se_library.wealth_growth` exists before publishing this model.
