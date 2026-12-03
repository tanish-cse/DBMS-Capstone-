-- ============================================================================
-- Smart Library Management System - MySQL Database Schema (3NF Normalized)
-- DBMS Capstone Project
-- ============================================================================

CREATE DATABASE IF NOT EXISTS library_dbms;
USE library_dbms;

-- 1. Authors Table
CREATE TABLE IF NOT EXISTS authors (
    author_id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(120) NOT NULL,
    country VARCHAR(80) DEFAULT 'Unknown',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- 2. Categories Table
CREATE TABLE IF NOT EXISTS categories (
    category_id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(80) NOT NULL UNIQUE,
    shelf_code VARCHAR(20) NOT NULL
);

-- 3. Books Table
CREATE TABLE IF NOT EXISTS books (
    book_id INT AUTO_INCREMENT PRIMARY KEY,
    isbn VARCHAR(20) NOT NULL UNIQUE,
    title VARCHAR(200) NOT NULL,
    author_id INT NOT NULL,
    category_id INT NOT NULL,
    published_year INT,
    total_copies INT NOT NULL DEFAULT 1,
    available_copies INT NOT NULL DEFAULT 1,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_books_author FOREIGN KEY (author_id) REFERENCES authors(author_id) ON DELETE RESTRICT,
    CONSTRAINT fk_books_category FOREIGN KEY (category_id) REFERENCES categories(category_id) ON DELETE RESTRICT,
    CONSTRAINT chk_copies CHECK (available_copies >= 0 AND available_copies <= total_copies)
);

-- 4. Members Table
CREATE TABLE IF NOT EXISTS members (
    member_id INT AUTO_INCREMENT PRIMARY KEY,
    full_name VARCHAR(120) NOT NULL,
    email VARCHAR(150) NOT NULL UNIQUE,
    phone VARCHAR(20),
    membership_type ENUM('Student', 'Faculty', 'Guest') NOT NULL DEFAULT 'Student',
    join_date DATE NOT NULL DEFAULT (CURRENT_DATE),
    status ENUM('Active', 'Suspended') NOT NULL DEFAULT 'Active'
);

-- 5. Borrow Records (Transactions) Table
CREATE TABLE IF NOT EXISTS borrow_records (
    record_id INT AUTO_INCREMENT PRIMARY KEY,
    book_id INT NOT NULL,
    member_id INT NOT NULL,
    issue_date DATE NOT NULL DEFAULT (CURRENT_DATE),
    due_date DATE NOT NULL,
    return_date DATE NULL,
    status ENUM('Issued', 'Returned', 'Overdue') NOT NULL DEFAULT 'Issued',
    fine_amount DECIMAL(8, 2) NOT NULL DEFAULT 0.00,
    CONSTRAINT fk_borrow_book FOREIGN KEY (book_id) REFERENCES books(book_id) ON DELETE CASCADE,
    CONSTRAINT fk_borrow_member FOREIGN KEY (member_id) REFERENCES members(member_id) ON DELETE CASCADE
);

-- ============================================================================
-- SQL Views
-- ============================================================================

CREATE OR REPLACE VIEW vw_book_catalog AS
SELECT 
    b.book_id,
    b.isbn,
    b.title,
    a.name AS author_name,
    c.name AS category_name,
    c.shelf_code,
    b.published_year,
    b.total_copies,
    b.available_copies
FROM books b
JOIN authors a ON b.author_id = a.author_id
JOIN categories c ON b.category_id = c.category_id;

CREATE OR REPLACE VIEW vw_active_loans AS
SELECT 
    br.record_id,
    b.title AS book_title,
    b.isbn,
    m.full_name AS member_name,
    m.email AS member_email,
    br.issue_date,
    br.due_date,
    DATEDIFF(CURRENT_DATE, br.due_date) AS days_overdue,
    br.status
FROM borrow_records br
JOIN books b ON br.book_id = b.book_id
JOIN members m ON br.member_id = m.member_id
WHERE br.return_date IS NULL;

-- ============================================================================
-- Stored Procedures (Transactional Issue & Return)
-- ============================================================================

DELIMITER //

CREATE PROCEDURE sp_issue_book(
    IN p_book_id INT,
    IN p_member_id INT,
    IN p_days INT
)
BEGIN
    DECLARE v_avail INT;
    START TRANSACTION;
    
    SELECT available_copies INTO v_avail 
    FROM books 
    WHERE book_id = p_book_id 
    FOR UPDATE;
    
    IF v_avail > 0 THEN
        INSERT INTO borrow_records (book_id, member_id, issue_date, due_date, status)
        VALUES (p_book_id, p_member_id, CURRENT_DATE, DATE_ADD(CURRENT_DATE, INTERVAL p_days DAY), 'Issued');
        
        UPDATE books 
        SET available_copies = available_copies - 1 
        WHERE book_id = p_book_id;
        
        COMMIT;
    ELSE
        ROLLBACK;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No available copies of this book.';
    END IF;
END //

CREATE PROCEDURE sp_return_book(
    IN p_record_id INT
)
BEGIN
    DECLARE v_book_id INT;
    DECLARE v_due_date DATE;
    DECLARE v_late_days INT;
    DECLARE v_fine DECIMAL(8, 2);
    
    START TRANSACTION;
    
    SELECT book_id, due_date INTO v_book_id, v_due_date
    FROM borrow_records
    WHERE record_id = p_record_id AND return_date IS NULL
    FOR UPDATE;
    
    SET v_late_days = GREATEST(0, DATEDIFF(CURRENT_DATE, v_due_date));
    SET v_fine = v_late_days * 10.00; -- Rs. 10 per day fine
    
    UPDATE borrow_records
    SET return_date = CURRENT_DATE,
        status = 'Returned',
        fine_amount = v_fine
    WHERE record_id = p_record_id;
    
    UPDATE books
    SET available_copies = available_copies + 1
    WHERE book_id = v_book_id;
    
    COMMIT;
END //

DELIMITER ;

-- ============================================================================
-- Seed Data
-- ============================================================================

INSERT INTO authors (name, country) VALUES
('Abraham Silberschatz', 'USA'),
('Thomas H. Cormen', 'USA'),
('Robert C. Martin', 'USA'),
('Martin Kleppmann', 'UK'),
('Yashavant Kanetkar', 'India');

INSERT INTO categories (name, shelf_code) VALUES
('Database Systems', 'CS-A1'),
('Algorithms', 'CS-A2'),
('Software Engineering', 'CS-B1'),
('Distributed Systems', 'CS-B2'),
('Programming', 'CS-C1');

INSERT INTO books (isbn, title, author_id, category_id, published_year, total_copies, available_copies) VALUES
('978-0078022159', 'Database System Concepts', 1, 1, 2019, 6, 4),
('978-0262046305', 'Introduction to Algorithms', 2, 2, 2022, 5, 4),
('978-0132350884', 'Clean Code', 3, 3, 2008, 4, 3),
('978-1449373320', 'Designing Data-Intensive Applications', 4, 4, 2017, 3, 2),
('978-8183331630', 'Let Us C', 5, 5, 2020, 8, 8);

INSERT INTO members (full_name, email, phone, membership_type, join_date, status) VALUES
('Aarav Sharma', 'aarav.sharma@college.edu', '9876543210', 'Student', '2026-08-01', 'Active'),
('Priya Verma', 'priya.verma@college.edu', '9876543211', 'Student', '2026-08-15', 'Active'),
('Dr. Rajesh Gupta', 'r.gupta@college.edu', '9876543212', 'Faculty', '2025-01-10', 'Active'),
('Neha Patel', 'neha.patel@college.edu', '9876543213', 'Student', '2026-09-01', 'Active');

INSERT INTO borrow_records (book_id, member_id, issue_date, due_date, return_date, status, fine_amount) VALUES
(1, 1, DATE_SUB(CURRENT_DATE, INTERVAL 18 DAY), DATE_SUB(CURRENT_DATE, INTERVAL 4 DAY), NULL, 'Overdue', 0.00),
(1, 2, DATE_SUB(CURRENT_DATE, INTERVAL 5 DAY), DATE_ADD(CURRENT_DATE, INTERVAL 9 DAY), NULL, 'Issued', 0.00),
(2, 3, DATE_SUB(CURRENT_DATE, INTERVAL 3 DAY), DATE_ADD(CURRENT_DATE, INTERVAL 11 DAY), NULL, 'Issued', 0.00),
(3, 4, DATE_SUB(CURRENT_DATE, INTERVAL 10 DAY), DATE_ADD(CURRENT_DATE, INTERVAL 4 DAY), NULL, 'Issued', 0.00),
(4, 1, DATE_SUB(CURRENT_DATE, INTERVAL 20 DAY), DATE_SUB(CURRENT_DATE, INTERVAL 6 DAY), DATE_SUB(CURRENT_DATE, INTERVAL 4 DAY), 'Returned', 20.00);
