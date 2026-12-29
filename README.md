# Credit Risk Analysis: SQL Data Cleaning and Power BI Dashboard for UK Retail Lending

**Oluwamayowa Adekile, Data Analyst** · MySQL · Power BI · DAX
[LinkedIn](https://www.linkedin.com/in/oluwamayowaadekile) · [Download the Power BI file](https://1drv.ms/u/c/cd502a5a4f3c6ad6/IQCAfkiWPQygQrPhNhm1mqD_AfnoBIiOJCfnUx589Vr-QBM?e=ygYjeg)

![Portfolio overview](images/portfolio_overview.png)

## Executive summary

A UK retail lender needs a trustworthy view of loan performance, but its raw loan export could not be analysed reliably. I cleaned and validated it in MySQL, then built a two-page Power BI dashboard covering portfolio health and credit risk.

**Headline finding: grade D and E loans are 34.5% of loans but 59.8% of defaults.** Grade E defaults at 30.3%, about 11 times the 2.7% for grade A.

- 2,000 raw records cleaned into 1,971 validated loans
- £42.6M lent and £20.8M outstanding
- 13.24% default rate (261 loans) and 8.73% currently late (172 loans)
- £734K recovered against £3.47M still outstanding on defaulted loans (21.1%)
- 29 records with reused loan IDs set aside in an exceptions table, not silently deleted

## The business problem

Risk and finance teams need to know: how much are we lending, how much is at risk, who is defaulting and how much do we recover? The raw export had:

- Every column stored as text, including amounts with currency symbols
- Mixed UK and US date formats
- Placeholder values
- Loan status and default flag disagreeing on 26 records
- 29 loan IDs shared by different customers

Left uncleaned, these risk a wrong default rate, misstated exposure and poor lending decisions.

## Methodology

1. **Load as text:** all 26 columns, so no value is rejected on import
2. **Profile:** row counts, duplicate IDs, date formats and value ranges
3. **Clean:** standardise text, dates and currency values in working tables, keeping the source application date for audit
4. **Validate:** range rules that turn impossible values into nulls
5. **Build:** a typed `credit_risk_final` table, one row per loan ID
6. **Reconcile:** unmatched records go to `credit_risk_exceptions`, and default date issues are flagged

## Key cleaning decisions

- **Reused loan IDs:** the record with the lowest customer ID is kept and the rest go to the exceptions table, pending source confirmation.
- **Default flag:** derived from loan status, which is treated as the source of truth.
- **Impossible values:** ages outside 18 to 100, credit scores outside 300 to 850 and similar become null, not zero.

## SQL highlight: one row per loan ID

```sql
ROW_NUMBER() OVER (PARTITION BY TRIM(Loan_ID) ORDER BY Customer_ID) AS rn
-- the final table keeps rows WHERE rn = 1
```

## Skills demonstrated

- **SQL (MySQL):** window functions (`ROW_NUMBER() OVER (PARTITION BY ...)`), subqueries, anti-joins, `CASE`, `REGEXP`, `REGEXP_REPLACE`, `STR_TO_DATE`, `CAST`, `NULLIF`, `UNION ALL` reconciliation, staging tables
- **Power BI and DAX:** KPI cards, measures, slicers, conditional formatting, two-page navigation
- **Data quality:** audit trail, exceptions table, quality flags, business rule checks

## The dashboard

### Page 1: Portfolio overview

Loan volume, value, outstanding balance, status, risk grade and region.

![Portfolio overview](images/portfolio_overview.png)

### Page 2: Credit risk analysis

Default rates by grade, employment and age, exposure by purpose, and recoveries.

![Credit risk analysis](images/credit_risk_analysis.png)

## Key findings

| Risk grade | Loans | Defaults | Default rate |
|---|---|---|---|
| A | 376 | 10 | 2.66% |
| B | 421 | 28 | 6.65% |
| C | 494 | 67 | 13.56% |
| D | 429 | 80 | 18.65% |
| E | 251 | 76 | 30.28% |

- **Employment:** unemployed borrowers default at 30.5%, against 11.7% for employed.
- **Unknown employment:** 22.0% default rate, nearly twice that of employed borrowers.
- **Missed payments:** 26.1% of loans with three or more have defaulted.
- **Credit score:** 26.5% of loans scoring below 580 have defaulted.

## Recommendations

1. **Review limits and approval criteria for grades D and E**, which produce most defaults.
2. **Strengthen affordability checks where applicants are unemployed**, within fair and responsible lending rules.
3. **Start collections contact by the second missed payment**, and test whether it reduces defaults.
4. **Review lending policy for credit scores below 580.**
5. **Make employment status mandatory** at application.
6. **Review the recovery process**, comparing results by collections approach.
7. **Enforce unique loan IDs and date validation** at source.

## Limitations

- Findings show associations, not causes.
- 29 records with reused loan IDs are excluded. Which record to keep needs source system confirmation.
- Five closed loans show an outstanding balance, and three non-defaulted loans show recoveries. These need review.
- The trend chart stops at 31 October 2025, as November and December have one application each. Headline totals include all 1,971 loans.
- Some loans lack a credit score, loan amount or default date.

## Next steps

- Build a probability of default model
- Add cohort (vintage) analysis
- Estimate expected loss by risk grade

## Project files

- [SQL cleaning script](sql/credit_risk_cleaning.sql)
- [Power BI file](powerbi/credit_risk.pbix)

