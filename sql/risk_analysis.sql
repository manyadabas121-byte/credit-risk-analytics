-- Credit Risk & Loan Default Analysis
-- Analytical layer for PostgreSQL
--
-- The views below build explainable borrower- and loan-level metrics from
-- schema.sql. The priority score is an analyst triage score, not a probability
-- of default and not an automated lending decision.

CREATE SCHEMA IF NOT EXISTS analytics;

DROP VIEW IF EXISTS analytics.loan_review_queue;
DROP VIEW IF EXISTS analytics.borrower_risk_profile;
DROP VIEW IF EXISTS analytics.loan_risk_profile;
DROP VIEW IF EXISTS analytics.monthly_repayment_trends;
DROP VIEW IF EXISTS analytics.portfolio_by_credit_band;
DROP VIEW IF EXISTS analytics.portfolio_summary;
DROP VIEW IF EXISTS analytics.loan_repayment_rollup;

-- 1. One consistent repayment roll-up per loan.
CREATE OR REPLACE VIEW analytics.loan_repayment_rollup AS
SELECT
    l.loan_id,
    l.borrower_id,
    l.loan_amount,
    l.interest_rate,
    l.loan_term_months,
    l.loan_status,
    COUNT(r.repayment_id) AS repayment_count,
    COALESCE(SUM(r.payment_amount), 0)::DECIMAL(12,2) AS total_paid,
    MIN(r.payment_date) AS first_payment_date,
    MAX(r.payment_date) AS latest_payment_date,
    COUNT(*) FILTER (WHERE LOWER(COALESCE(r.payment_status, '')) IN
        ('late', 'overdue', 'missed', 'defaulted')) AS late_payment_count,
    COUNT(*) FILTER (WHERE LOWER(COALESCE(r.payment_status, '')) IN
        ('on_time', 'on time', 'paid', 'complete', 'completed')) AS on_time_payment_count
FROM loans l
LEFT JOIN repayments r ON r.loan_id = l.loan_id
GROUP BY l.loan_id, l.borrower_id, l.loan_amount, l.interest_rate,
         l.loan_term_months, l.loan_status;

-- 2. Borrower-level profile with credit bands, exposure ratios, and risk tier.
CREATE OR REPLACE VIEW analytics.borrower_risk_profile AS
WITH borrower_rollup AS (
    SELECT
        b.borrower_id,
        b.age,
        b.annual_income,
        b.credit_score,
        b.employment_status,
        COUNT(l.loan_id) AS loan_count,
        COALESCE(SUM(l.loan_amount), 0)::DECIMAL(14,2) AS total_borrowed,
        COALESCE(SUM(lr.total_paid), 0)::DECIMAL(14,2) AS total_paid,
        COUNT(*) FILTER (WHERE LOWER(COALESCE(l.loan_status, '')) IN
            ('default', 'defaulted', 'charged_off', 'charge_off')) AS defaulted_loan_count,
        COUNT(*) FILTER (WHERE LOWER(COALESCE(l.loan_status, '')) IN
            ('active', 'current', 'open')) AS active_loan_count,
        COALESCE(SUM(lr.late_payment_count), 0) AS late_payment_count,
        COALESCE(SUM(lr.repayment_count), 0) AS repayment_count
    FROM borrowers b
    LEFT JOIN loans l ON l.borrower_id = b.borrower_id
    LEFT JOIN analytics.loan_repayment_rollup lr ON lr.loan_id = l.loan_id
    GROUP BY b.borrower_id, b.age, b.annual_income, b.credit_score,
             b.employment_status
), scored AS (
    SELECT
        br.*,
        CASE
            WHEN br.credit_score IS NULL THEN 'Unknown'
            WHEN br.credit_score < 580 THEN 'Poor'
            WHEN br.credit_score < 670 THEN 'Fair'
            WHEN br.credit_score < 740 THEN 'Good'
            ELSE 'Very good'
        END AS credit_score_band,
        CASE WHEN br.annual_income > 0
            THEN ROUND(br.total_borrowed / br.annual_income, 4)
            ELSE NULL END AS loan_to_income_ratio,
        CASE WHEN br.repayment_count > 0
            THEN ROUND(br.late_payment_count::DECIMAL / br.repayment_count, 4)
            ELSE 0 END AS late_payment_rate
    FROM borrower_rollup br
)
SELECT
    s.*,
    CASE
        WHEN s.defaulted_loan_count > 0 OR s.credit_score < 580
            OR s.late_payment_rate >= 0.30 THEN 'High'
        WHEN s.credit_score < 670 OR s.late_payment_rate >= 0.10
            OR s.loan_to_income_ratio >= 0.40 THEN 'Medium'
        ELSE 'Low'
    END AS borrower_risk_tier
FROM scored s;

-- 3. Loan-level profile. Raw status and derived signals stay together.
CREATE OR REPLACE VIEW analytics.loan_risk_profile AS
WITH base AS (
    SELECT
        lr.*,
        b.age,
        b.annual_income,
        b.credit_score,
        b.employment_status,
        CASE
            WHEN b.credit_score IS NULL THEN 'Unknown'
            WHEN b.credit_score < 580 THEN 'Poor'
            WHEN b.credit_score < 670 THEN 'Fair'
            WHEN b.credit_score < 740 THEN 'Good'
            ELSE 'Very good'
        END AS credit_score_band,
        CASE WHEN b.annual_income > 0
            THEN ROUND(lr.loan_amount / b.annual_income, 4)
            ELSE NULL END AS loan_to_income_ratio,
        CASE WHEN lr.repayment_count > 0
            THEN ROUND(lr.late_payment_count::DECIMAL / lr.repayment_count, 4)
            ELSE 0 END AS late_payment_rate
    FROM analytics.loan_repayment_rollup lr
    JOIN borrowers b ON b.borrower_id = lr.borrower_id
)
SELECT
    base.*,
    CASE
        WHEN LOWER(COALESCE(base.loan_status, '')) IN
            ('default', 'defaulted', 'charged_off', 'charge_off') THEN 'Defaulted'
        WHEN base.credit_score < 580 OR base.late_payment_rate >= 0.30
            OR base.loan_to_income_ratio >= 0.50 THEN 'High'
        WHEN base.credit_score < 670 OR base.late_payment_rate >= 0.10
            OR base.loan_to_income_ratio >= 0.40 THEN 'Medium'
        ELSE 'Low'
    END AS loan_risk_tier
FROM base;

-- 4. Review queue with a transparent points-based priority and reason list.
CREATE OR REPLACE VIEW analytics.loan_review_queue AS
SELECT
    lp.*,
    (
        CASE WHEN lp.loan_risk_tier = 'Defaulted' THEN 60 ELSE 0 END
        + CASE WHEN lp.credit_score < 580 THEN 25 ELSE 0 END
        + CASE WHEN lp.credit_score BETWEEN 580 AND 669 THEN 10 ELSE 0 END
        + CASE WHEN lp.late_payment_rate >= 0.30 THEN 20 ELSE 0 END
        + CASE WHEN lp.late_payment_rate BETWEEN 0.10 AND 0.2999 THEN 10 ELSE 0 END
        + CASE WHEN lp.loan_to_income_ratio >= 0.50 THEN 15 ELSE 0 END
        + CASE WHEN lp.loan_to_income_ratio BETWEEN 0.40 AND 0.4999 THEN 8 ELSE 0 END
        + CASE WHEN lp.repayment_count = 0 THEN 5 ELSE 0 END
    ) AS review_priority_score,
    ARRAY_REMOVE(ARRAY[
        CASE WHEN lp.loan_risk_tier = 'Defaulted'
            THEN 'loan_status indicates default' END,
        CASE WHEN lp.credit_score < 580
            THEN 'credit score below 580' END,
        CASE WHEN lp.late_payment_rate >= 0.30
            THEN 'late-payment rate at least 30%' END,
        CASE WHEN lp.loan_to_income_ratio >= 0.50
            THEN 'loan-to-income ratio at least 50%' END,
        CASE WHEN lp.repayment_count = 0
            THEN 'no repayment history available' END
    ], NULL) AS review_reasons
FROM analytics.loan_risk_profile lp;

-- 5. Portfolio-level KPIs.
CREATE OR REPLACE VIEW analytics.portfolio_summary AS
SELECT
    COUNT(DISTINCT borrower_id) AS borrower_count,
    COUNT(loan_id) AS loan_count,
    COUNT(*) FILTER (WHERE loan_risk_tier = 'Defaulted') AS defaulted_loan_count,
    COUNT(*) FILTER (WHERE loan_risk_tier = 'High') AS high_risk_loan_count,
    COALESCE(SUM(loan_amount), 0)::DECIMAL(14,2) AS total_loan_amount,
    COALESCE(SUM(loan_amount) FILTER (
        WHERE loan_risk_tier IN ('Defaulted', 'High')
    ), 0)::DECIMAL(14,2) AS high_risk_exposure,
    ROUND(COUNT(*) FILTER (WHERE loan_risk_tier = 'Defaulted')::DECIMAL
        / NULLIF(COUNT(loan_id), 0), 4) AS default_rate,
    ROUND(COALESCE(SUM(loan_amount) FILTER (
        WHERE loan_risk_tier IN ('Defaulted', 'High')
    ), 0) / NULLIF(SUM(loan_amount), 0), 4) AS high_risk_exposure_share
FROM analytics.loan_risk_profile;

-- 6. Portfolio by credit-score band.
CREATE OR REPLACE VIEW analytics.portfolio_by_credit_band AS
SELECT
    credit_score_band,
    COUNT(DISTINCT borrower_id) AS borrower_count,
    COUNT(loan_id) AS loan_count,
    COALESCE(SUM(loan_amount), 0)::DECIMAL(14,2) AS total_exposure,
    COUNT(*) FILTER (WHERE loan_risk_tier = 'Defaulted') AS defaulted_loans,
    ROUND(COUNT(*) FILTER (WHERE loan_risk_tier = 'Defaulted')::DECIMAL
        / NULLIF(COUNT(loan_id), 0), 4) AS default_rate
FROM analytics.loan_risk_profile
GROUP BY credit_score_band;

-- 7. Monthly repayment trends.
CREATE OR REPLACE VIEW analytics.monthly_repayment_trends AS
SELECT
    DATE_TRUNC('month', payment_date)::DATE AS payment_month,
    COUNT(*) AS repayment_count,
    COALESCE(SUM(payment_amount), 0)::DECIMAL(14,2) AS payment_volume,
    COUNT(*) FILTER (WHERE LOWER(COALESCE(payment_status, '')) IN
        ('late', 'overdue', 'missed', 'defaulted')) AS late_payment_count,
    ROUND(COUNT(*) FILTER (WHERE LOWER(COALESCE(payment_status, '')) IN
        ('late', 'overdue', 'missed', 'defaulted'))::DECIMAL
        / NULLIF(COUNT(*), 0), 4) AS late_payment_rate
FROM repayments
GROUP BY DATE_TRUNC('month', payment_date)::DATE;

-- 8. Optional review queries.
-- SELECT loan_id, borrower_id, loan_risk_tier, review_priority_score,
--        review_reasons, loan_amount, credit_score, late_payment_rate
-- FROM analytics.loan_review_queue
-- ORDER BY review_priority_score DESC, loan_amount DESC
-- LIMIT 20;

-- SELECT borrower_id, borrower_risk_tier, credit_score_band,
--        defaulted_loan_count, late_payment_rate, loan_to_income_ratio
-- FROM analytics.borrower_risk_profile
-- WHERE borrower_risk_tier IN ('High', 'Medium')
-- ORDER BY defaulted_loan_count DESC, late_payment_rate DESC;
