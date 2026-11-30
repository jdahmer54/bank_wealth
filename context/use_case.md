# CIBC Wealth Growth — Mass Affluent & Private Wealth (Imperial Service / Wood Gundy / Private Wealth)

**Slug:** `cibc_wealth_growth` · **Customer:** CIBC · **Warehouse:** Databricks (Unity Catalog), target `se_library.wealth_growth`
**Currency:** CAD (single currency, no FX) · **Calendar:** CIBC fiscal year (Nov–Oct) · **Window:** 36 monthly snapshots, Nov 2023 (FY24 M1) to Oct 2026 (FY26 M12)
**Data tier:** 3 (bespoke synthetic, deterministic, seed 42) · **Source:** https://www.cibc.com/en/about-cibc.html

## Scenario

The #1 pillar of CIBC's strategy is growing its mass affluent and private wealth franchise. That franchise runs through Imperial
Service (advisor-led planning in banking centres), CIBC Wood Gundy (full-service investment advisors) and CIBC Private
Wealth. Canadian wealth management revenue grew about 18% in Q4 FY25. The questions leaders ask are about **where net new
assets come from**, **which retail clients are ready for advice but don't have an advisor yet**, **how advisor books are
priced**, and **what an advisor's departure costs in assets**.

The dataset is a scaled sample of the wealth franchise: about 23K client households, 374 advisors, 47 branches and offices in
11 regions, and about $15B in investable assets at the latest month-end. Its shape is realistic (segment mix, seasonality,
fee vs. transactional economics). Its absolute totals are deliberately not CIBC's real figures.

## Brief NLQs

| # | Natural-language question | Answered from |
|---|---|---|
| 1 | Which regions had the highest net new assets in Imperial Service last quarter, and how does that compare year over year? | `fact_client_month` × date × branch → region |
| 2 | How many personal banking clients crossed $250K in investable assets this fiscal year but still have no dedicated advisor? | `fact_client_month` (two snapshots) × client |
| 3 | What's the fee-based vs. transactional revenue mix by advisor tenure band over the trailing 12 months? | `fact_client_month` × advisor |
| 4 | What's the AUM retention rate for clients whose advisor left in the last 18 months? | `fact_advisor_assignment` + `fact_client_month` × advisor |
| 5 | Which product holdings best predict a Retail client moving up to an advised wealth segment? | `dim_account` × product × client |
| 6 | Why did total AUM fall in April 2025: market movement or client outflows? | `fact_client_month` (market_change vs. NNA) |
| 7 | Which Wood Gundy office lost the most assets to departing advisors this fiscal year? | `fact_asset_flow` × assignment × advisor × branch |
| 8 | How did RRSP-season contributions compare year over year? | `fact_asset_flow` × date (is_rrsp_season) |
| 9 | What are total AUM and revenue by business line at the latest month-end? | `fact_client_month` |

"Now" is the end of the window, **2026-10-31**. "Last quarter" is **FY26 Q4** (Aug–Oct 2026). "This fiscal year" and
"trailing 12 months" are **FY26** (Nov 2025–Oct 2026).

### More NLQs the model supports (good for live, unscripted demo follow-ups)

- What is our NNA by registration type (RRSP vs. TFSA vs. Non-Registered) this fiscal year?
- Show net new assets by flow channel (Advisor vs. Digital vs. Branch) for Imperial Service.
- Which advisors have the largest books in Greater Toronto, and what's their fee-based share?
- How many clients upgraded from Retail to Imperial Service each quarter?
- What share of Private Wealth AUM is fee-based vs. transactional?
- What is revenue per client by segment and age band?
- Which Imperial Service advisors grew their book fastest year over year?
- How much AUM moved to competitors (independent vs. bank-owned dealers) when advisors left?
- Compare net interest revenue from deposits and loans across segments.
- What's the average investable assets of Digital-First vs. Branch Retail clients?

## Engineered stories (what the data is built to show)

| Story | Where it shows | Validated value (seed 42) |
|---|---|---|
| **GTA outperformer:** Imperial Service NNA in Greater Toronto ramps from May 2025 | NLQ 1 | GTA FY26 Q4 $49.5M vs FY25 Q4 $27.2M (+82%), #1 region |
| **Prairies lag:** inflows weaken and withdrawals rise in Calgary, Edmonton and Sask/Man | NLQ 1 | FY26 Q4 NNA of $0.4M, $0.7M and −$0.5M (vs $4.6M–$6.6M a year earlier) |
| **Under-served affluent:** an FY26 windfall cohort (home-sale and inheritance proceeds) lands mostly with Digital-First clients, who rarely get referred to an advisor | NLQ 2 | 612 clients crossed $250K with no advisor; 377 (62%) are Digital-First |
| **Tenure → pricing model:** newer advisors run fee-based books | NLQ 3 | Fee-based share of revenue: 87% (<5 yrs), 77%, 68%, 55% (20+ yrs) |
| **Departure leakage:** 30–45% of a departing advisor's clients follow within 0–4 months; the rest see elevated attrition for 6 months | NLQ 4 | 63% AUM retained (424 clients, $414M → $261M); advised clients with no advisor change grew to 137% |
| **Montreal Wood Gundy wave:** 6 IAs leave for an independent dealer in March 2026 | NLQ 7 | Wood Gundy Montreal Centre-Ville lost ~$110M in transfers out in FY26 (next office: ~$15M) |
| **Upgrade predictor:** Managed Portfolio Solution + Premium Travel Rewards Card holders get referred about 4× as often | NLQ 5 | 17.3% upgrade rate vs ~5.4% baseline |
| **April 2025 tariff-shock drawdown** (−7.8% market month, then recovery) | NLQ 6 | Market change −$805M while NNA stayed positive (+$58M) |
| **RRSP / TFSA seasonality:** Feb and early-March RRSP peak, January TFSA bump, December lull | NLQ 8 | RRSP-season RRSP contributions $161M → $181M → $239M (FY24→FY26) |
| **Emergent: Greater Vancouver dip** — three IS advisor departures (Dec 2025 – Sep 2026) erase Vancouver's IS NNA | NLQ 1 | FY26 Q4 $0.0M vs $15.7M; a good "why?" drill into NLQ 4 |

## Grain

| Table | Type | Grain | Rows |
|---|---|---|---|
| `fact_client_month` | Periodic snapshot | client × month-end (from first appearance through window end) | 774,166 |
| `fact_asset_flow` | Transaction | one asset flow (contribution, transfer, withdrawal, internal move) | 339,187 |
| `fact_advisor_assignment` | Accumulating / bridge | one client–advisor relationship spell | 10,766 |
| `dim_account` | Dimension | one account (banking, lending, or investment × registration) | 137,796 |
| `dim_client` | Dimension | one client household | 23,000 |
| `dim_advisor` | Dimension | one advisor (+ `-1` No Dedicated Advisor) | 375 |
| `dim_branch` | Dimension | banking centre / Wood Gundy office / Private Wealth office | 47 |
| `dim_region` | Dimension | wealth region | 11 |
| `dim_product` | Dimension | product | 16 |
| `dim_flow_type` | Dimension | flow type | 5 |
| `dim_date` | Dimension | day (Nov 2023 – Oct 2026), with fiscal attributes | 1,096 |

## Measures and additivity

- **Semi-additive balances** (last non-empty over `snapshot_date_key`; never sum across months): `investable_assets`,
  `fee_based_aum`, `transactional_assets`, `deposit_gic_balance`, `loan_balance`, `product_count`.
  `investable_assets = fee_based_aum + transactional_assets + deposit_gic_balance`.
- **Additive flows:** `gross_inflows`, `gross_outflows`, `net_new_assets`, `market_change`, `fee_based_revenue`,
  `transactional_revenue`, `net_interest_revenue`, `total_revenue`; and `amount` / `nna_amount` on `fact_asset_flow`.
- **Identity:** `investable_assets(t) − investable_assets(t−1) = net_new_assets(t) + market_change(t)` for every client-month.
- **NNA definition:** external flows only (Contribution + External Transfer In − Withdrawal − External Transfer Out).
  Internal Transfers (cash → invested, and the rebalancing on upgrade) are excluded. Monthly NNA in `fact_asset_flow`
  reconciles to `fact_client_month` (max difference $0.14 from rounding).
- **Suggested calculated measures** (for the semantic layer): fee-based revenue share, NNA growth rate (NNA ÷ opening
  AUM), AUM retention, upgrade rate, revenue ROA (revenue ÷ average AUM), YoY / QoQ on any flow.

## Role-playing and modeling notes

- `dim_date` plays several roles: snapshot date, flow date, assignment start/end, and client upgrade date.
- `advisor_id = -1` is the "No Dedicated Advisor" unknown member, so Retail rows always join.
- `fact_client_month.branch_id` is the client's servicing branch: the advisor's branch for advised clients, the home
  banking centre for Retail clients. Use it for region rollups. `dim_advisor.branch_id` is the advisor's own branch.
- `client_segment` on the facts is the segment **as of that month/flow**, so upgrades move clients between segments over time.
  `dim_client` also carries `onboarding_segment` and `current_segment`.
- Tenure band is measured as of 2026-10-31, or the departure date for advisors who left.

## Known limitations

- Scaled sample: client and advisor counts and AUM are a fraction of CIBC's real book. Use it for shape and ratios, not totals.
- No PII: clients have codes only, and advisor names are fictional.
- Market performance is one synthetic monthly series applied to all invested assets (transactional assets get a 1.1× beta). There are no holdings or securities.
- Revenue is modeled from balances (fee rate on fee-based AUM, ROA on transactional assets, spread on deposits and loans). There is no trade-level commission detail.
- Initial-book assignments can start before the data window. `start_date_key` values before Nov 2023 have no `dim_date` row.
- Every client holds RRSP, TFSA and Non-Registered investment accounts, which simplifies registration flows.
- Out of scope: U.S. Commercial Banking & Wealth (would need USD/FX), Capital Markets, the Personal Banking credit portfolio, and an advisor prospect pipeline.
