-- =============================================================================
-- CIBC Wealth Growth -- NLQ smoke tests (Databricks SQL, Unity Catalog)
-- Target: se_library.wealth_growth  (literal names; paste into a SQL editor and run)
-- One query per brief NLQ. "Now" = the end of the data window, 2026-10-31 (FY26 month 12).
-- "Last quarter" = FY26 Q4 (Aug-Oct 2026). CIBC fiscal year runs Nov-Oct. All amounts CAD.
-- =============================================================================

-- NLQ 1. Which regions had the highest net new assets in Imperial Service last quarter,
--        and how does that compare year over year?
-- Expect: Greater Toronto Area #1 at roughly 1.8x FY25 Q4; the Prairies regions (Calgary,
-- Edmonton, Sask/Man) near zero or negative; Greater Vancouver collapses (advisor departures).
SELECT r.region_name,
       ROUND(SUM(CASE WHEN d.fiscal_quarter_label = 'FY26 Q4' THEN f.net_new_assets ELSE 0 END) / 1e6, 1) AS nna_fy26_q4_mm,
       ROUND(SUM(CASE WHEN d.fiscal_quarter_label = 'FY25 Q4' THEN f.net_new_assets ELSE 0 END) / 1e6, 1) AS nna_fy25_q4_mm,
       ROUND(SUM(CASE WHEN d.fiscal_quarter_label = 'FY26 Q4' THEN f.net_new_assets ELSE 0 END)
           / NULLIF(SUM(CASE WHEN d.fiscal_quarter_label = 'FY25 Q4' THEN f.net_new_assets ELSE 0 END), 0) - 1, 3) AS yoy_change
FROM `se_library`.`wealth_growth`.fact_client_month f
JOIN `se_library`.`wealth_growth`.dim_date d   ON d.date_key = f.snapshot_date_key
JOIN `se_library`.`wealth_growth`.dim_branch b ON b.branch_id = f.branch_id
JOIN `se_library`.`wealth_growth`.dim_region r ON r.region_id = b.region_id
WHERE f.client_segment = 'Imperial Service'
  AND d.fiscal_quarter_label IN ('FY26 Q4', 'FY25 Q4')
GROUP BY r.region_name
ORDER BY nna_fy26_q4_mm DESC;

-- NLQ 2. How many personal banking clients crossed $250K in investable assets this fiscal year
--        but still have no dedicated advisor?
-- Expect: about 600 clients, roughly 60% Digital-First (the FY26 windfall cohort; digital clients rarely get referred).
SELECT c.primary_channel,
       COUNT(*) AS clients,
       ROUND(SUM(cur.investable_assets) / 1e6, 1) AS investable_assets_mm,
       ROUND(AVG(cur.investable_assets), 0) AS avg_investable_assets
FROM `se_library`.`wealth_growth`.fact_client_month cur
JOIN `se_library`.`wealth_growth`.dim_client c ON c.client_id = cur.client_id
LEFT JOIN `se_library`.`wealth_growth`.fact_client_month prv
       ON prv.client_id = cur.client_id AND prv.snapshot_date_key = 20251031   -- FY25 year-end
WHERE cur.snapshot_date_key = 20261031                                        -- latest snapshot
  AND cur.client_segment = 'Retail'
  AND NOT cur.has_dedicated_advisor
  AND cur.investable_assets >= 250000
  AND COALESCE(prv.investable_assets, 0) < 250000
GROUP BY c.primary_channel
ORDER BY clients DESC;

-- NLQ 3. What is the fee-based vs. transactional revenue mix by advisor tenure band
--        over the trailing 12 months?
-- Expect: a clear gradient. Advisors with <5 yrs tenure earn ~87% of revenue fee-based;
-- advisors with 20+ yrs earn ~55%.
SELECT a.tenure_band,
       COUNT(DISTINCT a.advisor_id) AS advisors,
       ROUND(SUM(f.fee_based_revenue) / 1e6, 2) AS fee_based_revenue_mm,
       ROUND(SUM(f.transactional_revenue) / 1e6, 2) AS transactional_revenue_mm,
       ROUND(SUM(f.fee_based_revenue) / SUM(f.fee_based_revenue + f.transactional_revenue), 3) AS fee_based_share
FROM `se_library`.`wealth_growth`.fact_client_month f
JOIN `se_library`.`wealth_growth`.dim_advisor a ON a.advisor_id = f.advisor_id
WHERE f.snapshot_date_key BETWEEN 20251101 AND 20261031      -- trailing 12 months = FY26
  AND f.advisor_id <> -1
GROUP BY a.tenure_band
ORDER BY fee_based_share DESC;

-- NLQ 4. What is the AUM retention rate for clients whose advisor left in the last 18 months?
-- Baseline = the client's investable assets at the month-end just before the departure.
-- Expect: ~63% retained, against ~137% growth for advised clients with no advisor change
-- over a similar period (compare 20250430 -> 20261031).
WITH dep AS (
  SELECT a.advisor_id, a.departure_date, MAX(d.date_key) AS base_key
  FROM `se_library`.`wealth_growth`.dim_advisor a
  JOIN `se_library`.`wealth_growth`.dim_date d ON d.is_month_end AND d.full_date < a.departure_date
  WHERE a.departure_date >= DATE '2025-05-01'
  GROUP BY a.advisor_id, a.departure_date
),
affected AS (
  SELECT DISTINCT asg.client_id, dep.base_key
  FROM `se_library`.`wealth_growth`.fact_advisor_assignment asg
  JOIN dep ON dep.advisor_id = asg.advisor_id
  WHERE asg.end_reason = 'Advisor Departed'
)
SELECT COUNT(*) AS clients,
       ROUND(SUM(b.investable_assets) / 1e6, 1) AS aum_at_departure_mm,
       ROUND(SUM(n.investable_assets) / 1e6, 1) AS aum_now_mm,
       ROUND(SUM(n.investable_assets) / SUM(b.investable_assets), 3) AS aum_retention_rate
FROM affected x
JOIN `se_library`.`wealth_growth`.fact_client_month b ON b.client_id = x.client_id AND b.snapshot_date_key = x.base_key
JOIN `se_library`.`wealth_growth`.fact_client_month n ON n.client_id = x.client_id AND n.snapshot_date_key = 20261031;

-- NLQ 5. Which product holdings best predict a Retail client moving up to an advised wealth segment
--        (Imperial Service, Wood Gundy, Private Wealth)?
-- Expect: clients holding Managed Portfolio Solution + Premium Travel Rewards Card upgrade at ~17%,
-- about 3x the ~5% baseline.
WITH holdings AS (
  SELECT client_id,
         MAX(CASE WHEN product_id = 11 THEN 1 ELSE 0 END) AS has_managed_portfolio,
         MAX(CASE WHEN product_id = 5  THEN 1 ELSE 0 END) AS has_premium_travel_card,
         MAX(CASE WHEN product_id = 6  THEN 1 ELSE 0 END) AS has_mortgage
  FROM `se_library`.`wealth_growth`.dim_account
  GROUP BY client_id
)
SELECT h.has_managed_portfolio, h.has_premium_travel_card,
       COUNT(*) AS retail_clients,
       SUM(CASE WHEN c.current_segment <> 'Retail' THEN 1 ELSE 0 END) AS upgraded,
       ROUND(AVG(CASE WHEN c.current_segment <> 'Retail' THEN 1.0 ELSE 0.0 END), 3) AS upgrade_rate
FROM `se_library`.`wealth_growth`.dim_client c
JOIN holdings h ON h.client_id = c.client_id
WHERE c.onboarding_segment = 'Retail'
GROUP BY h.has_managed_portfolio, h.has_premium_travel_card
ORDER BY upgrade_rate DESC;

-- NLQ 6. Why did total AUM fall in April 2025: market movement or client outflows?
-- Expect: market change of about -$800M against positive net new assets (the tariff-shock drawdown).
SELECT d.year_month,
       ROUND(SUM(f.investable_assets) / 1e9, 2) AS aum_bn,
       ROUND(SUM(f.market_change) / 1e6, 1) AS market_change_mm,
       ROUND(SUM(f.net_new_assets) / 1e6, 1) AS net_new_assets_mm
FROM `se_library`.`wealth_growth`.fact_client_month f
JOIN `se_library`.`wealth_growth`.dim_date d ON d.date_key = f.snapshot_date_key
WHERE f.snapshot_date_key BETWEEN 20250131 AND 20250731
GROUP BY d.year_month
ORDER BY d.year_month;

-- NLQ 7. Which Wood Gundy office lost the most assets to departing advisors this fiscal year?
-- Expect: Wood Gundy Montreal Centre-Ville is far ahead (~$110M; 7 departed advisors: the March 2026
-- wave of 6 to an independent dealer, plus one in May 2026). Next office is ~$15M.
SELECT b.branch_name,
       COUNT(DISTINCT a.advisor_id) AS departed_advisors,
       ROUND(SUM(fl.amount) / 1e6, 1) AS external_transfers_out_mm
FROM `se_library`.`wealth_growth`.fact_asset_flow fl
JOIN `se_library`.`wealth_growth`.fact_advisor_assignment asg
  ON asg.client_id = fl.client_id AND asg.end_reason = 'Advisor Departed'
JOIN `se_library`.`wealth_growth`.dim_advisor a ON a.advisor_id = asg.advisor_id
JOIN `se_library`.`wealth_growth`.dim_branch b ON b.branch_id = a.branch_id
WHERE fl.flow_type_id = 4                                  -- External Transfer Out
  AND fl.flow_date_key BETWEEN 20251101 AND 20261031       -- FY26
  AND fl.flow_date_key >= asg.end_date_key                 -- after the departure
  AND b.branch_type = 'Wood Gundy Office'
GROUP BY b.branch_name
ORDER BY external_transfers_out_mm DESC;

-- NLQ 8. How did RRSP-season contributions compare year over year?
-- Expect: RRSP contributions spike in February and the first days of March, and grow every fiscal year.
SELECT d.fiscal_year_label,
       ROUND(SUM(CASE WHEN d.is_rrsp_season THEN fl.amount ELSE 0 END) / 1e6, 1) AS rrsp_season_rrsp_contributions_mm,
       ROUND(SUM(fl.amount) / 1e6, 1) AS all_rrsp_contributions_mm
FROM `se_library`.`wealth_growth`.fact_asset_flow fl
JOIN `se_library`.`wealth_growth`.dim_date d ON d.date_key = fl.flow_date_key
WHERE fl.flow_type_id = 1 AND fl.registration_type = 'RRSP'
GROUP BY d.fiscal_year_label
ORDER BY d.fiscal_year_label;

-- NLQ 9. What are total AUM and revenue by business line at the latest month-end?
SELECT f.client_segment,
       COUNT(*) AS active_clients,
       ROUND(SUM(f.investable_assets) / 1e9, 2) AS aum_bn,
       ROUND(SUM(f.total_revenue) / 1e6, 2) AS october_revenue_mm
FROM `se_library`.`wealth_growth`.fact_client_month f
WHERE f.snapshot_date_key = 20261031 AND f.is_active
GROUP BY f.client_segment
ORDER BY aum_bn DESC;
