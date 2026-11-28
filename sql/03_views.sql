-- Views for the questions a library asks every day.

USE library_management;

-- Titles with at least one copy on the shelf
CREATE OR REPLACE VIEW available_books AS
SELECT
    b.book_id,
    b.title,
    CONCAT(a.first_name, ' ', a.last_name) AS author,
    b.genre,
    b.published_year,
    b.available_copies,
    b.total_copies,
    l.library_name
FROM books b
JOIN author a  ON a.author_id = b.author_id
JOIN library l ON l.library_id = b.library_id
WHERE b.available_copies > 0;

-- Books that are past their due date and haven't come back
CREATE OR REPLACE VIEW overdue_borrows AS
SELECT
    bb.borrow_id,
    m.name  AS member,
    m.email AS member_email,
    b.title,
    l.library_name,
    bb.borrow_date,
    bb.due_date,
    DATEDIFF(CURRENT_DATE, bb.due_date) AS days_overdue
FROM borrow_a_book bb
JOIN members m ON m.member_id = bb.member_id
JOIN books b   ON b.book_id = bb.book_id
JOIN library l ON l.library_id = b.library_id
WHERE bb.return_date IS NULL
  AND bb.due_date < CURRENT_DATE;

-- How many times each title has been borrowed, including titles that never were
CREATE OR REPLACE VIEW popular_books AS
SELECT
    b.book_id,
    b.title,
    CONCAT(a.first_name, ' ', a.last_name) AS author,
    b.genre,
    l.library_name,
    COUNT(bb.borrow_id) AS times_borrowed
FROM books b
JOIN author a  ON a.author_id = b.author_id
JOIN library l ON l.library_id = b.library_id
LEFT JOIN borrow_a_book bb ON bb.book_id = b.book_id
GROUP BY b.book_id, b.title, a.first_name, a.last_name, b.genre, l.library_name;

-- Stock and borrowing per library
CREATE OR REPLACE VIEW library_activity AS
SELECT
    l.library_id,
    l.library_name,
    COALESCE(stock.titles, 0)   AS titles,
    COALESCE(stock.copies, 0)   AS copies,
    COALESCE(stock.on_shelf, 0) AS on_shelf,
    COALESCE(loans.borrows, 0)  AS borrows,
    COALESCE(loans.on_loan, 0)  AS on_loan,
    COALESCE(loans.overdue, 0)  AS overdue
FROM library l
LEFT JOIN (
    SELECT
        library_id,
        COUNT(*)              AS titles,
        SUM(total_copies)     AS copies,
        SUM(available_copies) AS on_shelf
    FROM books
    GROUP BY library_id
) stock ON stock.library_id = l.library_id
LEFT JOIN (
    SELECT
        b.library_id,
        COUNT(*)                                                     AS borrows,
        SUM(bb.return_date IS NULL)                                  AS on_loan,
        SUM(bb.return_date IS NULL AND bb.due_date < CURRENT_DATE)   AS overdue
    FROM borrow_a_book bb
    JOIN books b ON b.book_id = bb.book_id
    GROUP BY b.library_id
) loans ON loans.library_id = l.library_id;
