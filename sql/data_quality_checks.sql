-- Data quality checks for credit-risk-analytics.
-- Run before risk_analysis.sql.

-- Orphaned loans
SELECT l.loan_id, l.borrower_id
FROM loans l
LEFT JOIN borrowers b ON b.borrower_id = l.borrower_id
WHERE b.borrower_id IS NULL;

-- Orphaned repayments
SELECT r.repayment_id, r.loan_id
FROM repayments r
LEFT JOIN loans l ON l.loan_id = r.loan_id
WHERE l.loan_id IS NULL;

-- Duplicate primary keys
SELECT borrower_id, COUNT(*) AS duplicate_count
FROM borrowers GROUP BY borrower_id HAVING COUNT(*) > 1;

SELECT loan_id, COUNT(*) AS duplicate_count
FROM loans GROUP BY loan_id HAVING COUNT(*) > 1;

SELECT repayment_id, COUNT(*) AS duplicate_count
FROM repayments GROUP BY repayment_id HAVING COUNT(*) > 1;

-- Invalid numeric values
SELECT * FROM borrowers
WHERE age < 18 OR annual_income < 0 OR credit_score < 0 OR credit_score > 850;

SELECT * FROM loans
WHERE loan_amount <= 0 OR interest_rate < 0 OR loan_term_months <= 0;

SELECT * FROM repayments
WHERE payment_amount < 0 OR payment_date IS NULL;

-- Status profiling for standardisation.
SELECT 'loan_status' AS field_name, loan_status AS field_value, COUNT(*) AS row_count
FROM loans GROUP BY loan_status
UNION ALL
SELECT 'payment_status', payment_status, COUNT(*)
FROM repayments GROUP BY payment_status
ORDER BY field_name, row_count DESC;
