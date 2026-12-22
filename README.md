# Credit Risk & Loan Default Analytics

![SQL](https://img.shields.io/badge/SQL-PostgreSQL-336791?style=flat-square&logo=postgresql&logoColor=white)
![Focus](https://img.shields.io/badge/focus-credit%20risk%20analytics-0f766e?style=flat-square)
![Status](https://img.shields.io/badge/status-schema%20and%20analysis%20ready-2563eb?style=flat-square)

## Project overview

This project is a portfolio-ready SQL foundation for analysing borrower risk, loan performance, and repayment behaviour. It is designed around a simple operational question:

> Which borrowers and loans should an analyst investigate first, and what evidence supports that decision?

The repository separates the database structure from the analysis layer. The schema defines borrowers, loans, and repayments. The analysis script builds transparent borrower- and loan-level metrics for a credit review, dashboard, or model-preparation workflow.

The SQL is explainable. Every risk flag is backed by an observable field such as credit score, income, loan amount, repayment status, or payment timing. The project is an analytical workflow that helps a reviewer understand portfolio behaviour before a formal model or policy is built.

## Repository map

~~~text
credit-risk-analytics/
├── README.md
├── sql/
│   ├── schema.sql              # Core relational schema and constraints
│   ├── risk_analysis.sql       # Reusable risk metrics, views, and review queries
│   └── data_quality_checks.sql # Validation checks before analysis
└── docs/
    └── data-dictionary.md      # Field definitions, assumptions, and caveats
~~~

## Data model

~~~mermaid
erDiagram
    BORROWERS ||--o{ LOANS : receives
    LOANS ||--o{ REPAYMENTS : has
    BORROWERS { int borrower_id PK int age decimal annual_income int credit_score varchar employment_status }
    LOANS { int loan_id PK int borrower_id FK decimal loan_amount decimal interest_rate int loan_term_months varchar loan_status }
    REPAYMENTS { int repayment_id PK int loan_id FK date payment_date decimal payment_amount varchar payment_status }
~~~

## Analysis workflow

1. Run sql/schema.sql in a PostgreSQL database.
2. Load validated borrower, loan, and repayment records.
3. Run sql/data_quality_checks.sql and resolve blocking issues.
4. Run sql/risk_analysis.sql to create the analytical views.
5. Query the views from a dashboard, notebook, or review queue.

The scripts use PostgreSQL syntax. The analysis is written as views so that the logic can be inspected, tested, and reused without copying large queries into several places.

## Core metrics

- portfolio size, active loans, defaulted loans, and outstanding exposure
- debt-to-income proxy and loan-to-income ratio
- borrower credit-score bands
- repayment completion and late-payment signals
- payment consistency and late-payment rate
- borrower-level and loan-level risk tiers
- a transparent priority score for analyst review
- monthly portfolio trends

The priority score is a triage aid. It is not a probability of default and should not be used as a standalone approval or rejection rule.

## Example questions answered

~~~sql
SELECT *
FROM analytics.loan_review_queue
ORDER BY review_priority_score DESC, loan_id;

SELECT *
FROM analytics.portfolio_by_credit_band
ORDER BY credit_score_band;

SELECT *
FROM analytics.monthly_repayment_trends
ORDER BY payment_month;
~~~

## Assumptions and limitations

- loan_status and payment_status are treated as controlled categories. Production data should enforce these with lookup tables or check constraints.
- A repayment record does not contain an instalment schedule or contractual due date. The analysis uses payment-status fields and payment timing where available. It does not invent days-past-due values.
- The schema does not include collateral, loan purpose, approved limit, or macroeconomic variables. Those fields would be needed for a fuller credit-risk framework.
- The score is designed for explainable prioritisation. It is not a regulated credit decision, a fairness assessment, or a calibrated statistical model.
- The repository contains schema and analysis logic. It does not include private customer data.

## Reproducibility

~~~bash
createdb credit_risk
psql -d credit_risk -f sql/schema.sql
psql -d credit_risk -f sql/data_quality_checks.sql
psql -d credit_risk -f sql/risk_analysis.sql
~~~

Do not commit credentials, customer identifiers, or exported production data.

## Next steps

- add a masked sample dataset for reproducible demos
- add automated tests for status values and foreign-key completeness
- compare the transparent triage score with a calibrated probability-of-default model
- add fairness checks only where lawful, necessary, and properly governed
- connect the analytical views to a dashboard

## Author

Built as a credit-risk analytics portfolio project with a focus on clear SQL, traceable assumptions, and recruiter-friendly documentation.
