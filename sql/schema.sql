-- Credit Risk & Loan Default Analysis
-- Database schema

CREATE TABLE borrowers (
    borrower_id INT PRIMARY KEY,
    age INT,
    annual_income DECIMAL(12,2),
    credit_score INT,
    employment_status VARCHAR(50)
);

CREATE TABLE loans (
    loan_id INT PRIMARY KEY,
    borrower_id INT,
    loan_amount DECIMAL(12,2),
    interest_rate DECIMAL(5,2),
    loan_term_months INT,
    loan_status VARCHAR(30),
    FOREIGN KEY (borrower_id)
        REFERENCES borrowers(borrower_id)
);

CREATE TABLE repayments (
    repayment_id INT PRIMARY KEY,
    loan_id INT,
    payment_date DATE,
    payment_amount DECIMAL(12,2),
    payment_status VARCHAR(30),
    FOREIGN KEY (loan_id)
        REFERENCES loans(loan_id)
);
