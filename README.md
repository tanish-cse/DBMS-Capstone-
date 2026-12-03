# Smart Library Management System (DBMS Capstone Project)

A full-stack **Database Management System (DBMS)** web application built with **MySQL**, **Python (Flask)**, and a modern responsive **HTML/Tailwind CSS/JavaScript** frontend.

## Key DBMS Features Implemented
- **Normalized Relational Schema (3NF)**: 5 interconnected tables (`authors`, `categories`, `books`, `members`, `borrow_records`) with Primary Keys, Foreign Keys (`ON DELETE RESTRICT` / `CASCADE`), `UNIQUE`, `ENUM`, and `CHECK` constraints.
- **SQL Views**: `vw_book_catalog` and `vw_active_loans` for simplified multi-table `JOIN` reporting.
- **Stored Procedures & ACID Transactions**: `sp_issue_book` and `sp_return_book` using `START TRANSACTION`, `FOR UPDATE` row-level locking, `COMMIT`, and `ROLLBACK` to maintain stock consistency and calculate overdue fines automatically.
- **Live SQL Query Inspector**: Displays real-time SQL queries executed for every action in the UI.

## Setup Instructions (Localhost with MySQL)

### 1. Import the MySQL Database
Open **MySQL Workbench**, **phpMyAdmin**, or the **MySQL CLI** and run `schema.sql`:
```bash
mysql -u root -p < schema.sql
```
This creates the `library_dbms` database, all 5 tables, views, stored procedures, and sample seed data.

### 2. Install Python Dependencies
```bash
pip install -r requirements.txt
```

### 3. Configure MySQL Credentials (if needed)
By default, `app.py` connects to `localhost` as `root` with an empty password. Set environment variables if your MySQL has a password:
```bash
export MYSQL_HOST=localhost
export MYSQL_USER=root
export MYSQL_PASSWORD=your_password
export MYSQL_DATABASE=library_dbms
```
*(On Windows PowerShell, use `$env:MYSQL_PASSWORD="your_password"`)*

### 4. Run the Web Application
```bash
python app.py
```
Open your browser and go to **`http://127.0.0.1:5055`**. Set the `PORT` environment variable to use a different port.
