# Data dictionary

## borrowers

| Column | Meaning | Validation |
| --- | --- | --- |
| borrower_id | Unique borrower identifier | Primary key, required |
| age | Borrower age at data capture | Expected to be at least 18 |
| annual_income | Annual income in the database currency | Non-negative |
| credit_score | Credit score used for analysis | Expected range 0–850 |
| employment_status | Employment category | Standardise values before reporting |

## loans

| Column | Meaning | Validation |
| --- | --- | --- |
| loan_id | Unique loan identifier | Primary key, required |
| borrower_id | Borrower who received the loan | Foreign key to borrowers |
| loan_amount | Original principal amount | Greater than zero |
| interest_rate | Annual interest rate, stored as a percentage | Non-negative |
| loan_term_months | Contracted term in months | Greater than zero |
| loan_status | Current loan state | Standardise default/current/closed values |

## repayments

| Column | Meaning | Validation |
| --- | --- | --- |
| repayment_id | Unique repayment record | Primary key, required |
| loan_id | Loan receiving the repayment | Foreign key to loans |
| payment_date | Date the payment was recorded | Required |
| payment_amount | Amount paid | Non-negative |
| payment_status | Payment outcome | Standardise on-time/late/missed values |

## Derived measures

The analysis layer derives loan_to_income_ratio, late_payment_rate, credit_score_band, borrower_risk_tier, loan_risk_tier, and review_priority_score. These are analytical fields and should be reviewed with the data owner before use in a regulated credit process.
