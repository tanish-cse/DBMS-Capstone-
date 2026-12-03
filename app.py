import os
from flask import Flask, jsonify, render_template, request
import mysql.connector
from mysql.connector import Error

app = Flask(__name__)

DB_CONFIG = {
    "host": os.environ.get("MYSQL_HOST", "localhost"),
    "user": os.environ.get("MYSQL_USER", "root"),
    "password": os.environ.get("MYSQL_PASSWORD", ""),
    "database": os.environ.get("MYSQL_DATABASE", "library_dbms"),
    "port": int(os.environ.get("MYSQL_PORT", 3306)),
}


def get_db_connection():
    return mysql.connector.connect(**DB_CONFIG)


@app.errorhandler(Error)
def handle_database_error(error):
    app.logger.exception("Database request failed")
    return jsonify({
        "error": "Database request failed. Check that MySQL is running and the library_dbms schema is installed."
    }), 503


@app.route("/")
def index():
    return render_template("index.html")


@app.route("/api/stats", methods=["GET"])
def get_stats():
    conn = get_db_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("""
            SELECT
                (SELECT COUNT(*) FROM books) AS total_titles,
                (SELECT COALESCE(SUM(total_copies), 0) FROM books) AS total_copies,
                (SELECT COALESCE(SUM(available_copies), 0) FROM books) AS available_copies,
                (SELECT COUNT(*) FROM members WHERE status = 'Active') AS active_members,
                (SELECT COUNT(*) FROM borrow_records WHERE return_date IS NULL) AS active_loans,
                (SELECT COUNT(*) FROM borrow_records WHERE return_date IS NULL AND due_date < CURRENT_DATE) AS overdue_loans,
                (SELECT COALESCE(SUM(fine_amount), 0) FROM borrow_records) AS total_fines
        """)
        stats = cursor.fetchone()
        return jsonify(stats)
    finally:
        cursor.close()
        conn.close()


@app.route("/api/books", methods=["GET"])
def list_books():
    conn = get_db_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("SELECT * FROM vw_book_catalog ORDER BY book_id DESC")
        return jsonify(cursor.fetchall())
    finally:
        cursor.close()
        conn.close()


@app.route("/api/books", methods=["POST"])
def add_book():
    data = request.get_json()
    conn = get_db_connection()
    cursor = conn.cursor()
    try:
        # Ensure author exists or insert new
        cursor.execute("SELECT author_id FROM authors WHERE name = %s", (data["author_name"],))
        row = cursor.fetchone()
        if row:
            author_id = row[0]
        else:
            cursor.execute("INSERT INTO authors (name) VALUES (%s)", (data["author_name"],))
            author_id = cursor.lastrowid

        # Ensure category exists or insert new
        cursor.execute("SELECT category_id FROM categories WHERE name = %s", (data["category_name"],))
        cat_row = cursor.fetchone()
        if cat_row:
            category_id = cat_row[0]
        else:
            cursor.execute(
                "INSERT INTO categories (name, shelf_code) VALUES (%s, %s)",
                (data["category_name"], data.get("shelf_code", "GEN-1")),
            )
            category_id = cursor.lastrowid

        total = int(data.get("total_copies", 1))
        cursor.execute(
            """
            INSERT INTO books (isbn, title, author_id, category_id, published_year, total_copies, available_copies)
            VALUES (%s, %s, %s, %s, %s, %s, %s)
            """,
            (
                data["isbn"],
                data["title"],
                author_id,
                category_id,
                int(data.get("published_year", 2024)),
                total,
                total,
            ),
        )
        conn.commit()
        return jsonify({"message": "Book added", "book_id": cursor.lastrowid}), 201
    except Error as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 400
    finally:
        cursor.close()
        conn.close()


@app.route("/api/books/<int:book_id>", methods=["DELETE"])
def delete_book(book_id):
    conn = get_db_connection()
    cursor = conn.cursor()
    try:
        cursor.execute("DELETE FROM books WHERE book_id = %s", (book_id,))
        conn.commit()
        return jsonify({"message": "Book deleted"})
    except Error as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 400
    finally:
        cursor.close()
        conn.close()


@app.route("/api/members", methods=["GET"])
def list_members():
    conn = get_db_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("""
            SELECT m.*, 
                   (SELECT COUNT(*) FROM borrow_records br 
                    WHERE br.member_id = m.member_id AND br.return_date IS NULL) AS active_loans
            FROM members m
            ORDER BY m.member_id DESC
        """)
        return jsonify(cursor.fetchall())
    finally:
        cursor.close()
        conn.close()


@app.route("/api/members", methods=["POST"])
def add_member():
    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        return jsonify({"error": "A JSON object is required"}), 400

    full_name = data.get("full_name")
    email = data.get("email")
    if not isinstance(full_name, str) or not full_name.strip():
        return jsonify({"error": "Full name is required"}), 400
    if not isinstance(email, str) or not email.strip():
        return jsonify({"error": "Email address is required"}), 400

    membership_type = data.get("membership_type", "Student")
    if not isinstance(membership_type, str) or membership_type not in {"Student", "Faculty", "Guest"}:
        return jsonify({"error": "Membership type must be Student, Faculty, or Guest"}), 400

    phone = data.get("phone", "")
    if not isinstance(phone, str):
        return jsonify({"error": "Phone number must be text"}), 400

    conn = None
    cursor = None
    try:
        conn = get_db_connection()
        cursor = conn.cursor()
        cursor.execute(
            """
            INSERT INTO members (full_name, email, phone, membership_type)
            VALUES (%s, %s, %s, %s)
            """,
            (
                full_name.strip(),
                email.strip(),
                phone.strip(),
                membership_type,
            ),
        )
        conn.commit()
        return jsonify({"message": "Member registered", "member_id": cursor.lastrowid}), 201
    except Error as e:
        if conn:
            conn.rollback()
        app.logger.exception("Failed to register member")
        if getattr(e, "errno", None) == 1062:
            return jsonify({"error": "A member with this email already exists"}), 409
        if conn is None:
            return jsonify({"error": "Unable to connect to the database. Check the MySQL configuration and try again."}), 503
        return jsonify({"error": "Unable to save the member. Check the submitted details and try again."}), 400
    finally:
        if cursor:
            cursor.close()
        if conn:
            conn.close()


@app.route("/api/loans", methods=["GET"])
def list_loans():
    conn = get_db_connection()
    cursor = conn.cursor(dictionary=True)
    try:
        cursor.execute("""
            SELECT br.record_id, br.book_id, b.title AS book_title, b.isbn,
                   br.member_id, m.full_name AS member_name,
                   br.issue_date, br.due_date, br.return_date,
                   CASE
                       WHEN br.return_date IS NOT NULL THEN 'Returned'
                       WHEN br.due_date < CURRENT_DATE THEN 'Overdue'
                       ELSE 'Issued'
                   END AS status,
                   br.fine_amount
            FROM borrow_records br
            JOIN books b ON br.book_id = b.book_id
            JOIN members m ON br.member_id = m.member_id
            ORDER BY br.record_id DESC
        """)
        return jsonify(cursor.fetchall())
    finally:
        cursor.close()
        conn.close()


@app.route("/api/loans/issue", methods=["POST"])
def issue_book():
    data = request.get_json()
    conn = get_db_connection()
    cursor = conn.cursor()
    try:
        cursor.callproc("sp_issue_book", [int(data["book_id"]), int(data["member_id"]), int(data.get("days", 14))])
        conn.commit()
        return jsonify({"message": "Book issued successfully"}), 201
    except Error as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 400
    finally:
        cursor.close()
        conn.close()


@app.route("/api/loans/return/<int:record_id>", methods=["POST"])
def return_book(record_id):
    conn = get_db_connection()
    cursor = conn.cursor()
    try:
        cursor.callproc("sp_return_book", [record_id])
        conn.commit()
        return jsonify({"message": "Book returned successfully"})
    except Error as e:
        conn.rollback()
        return jsonify({"error": str(e)}), 400
    finally:
        cursor.close()
        conn.close()


if __name__ == "__main__":
    app.run(debug=True, port=int(os.environ.get("PORT", 5055)))
