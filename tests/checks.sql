-- Checks the sample data and every rule in the procedures. Run it on a fresh database,
-- right after the files in sql/. It stops with an error at the first check that fails.
-- It adds a test book, members and borrows, and removes them again at the end.

USE library_management;

DROP PROCEDURE IF EXISTS assert_true;
DROP PROCEDURE IF EXISTS run_checks;

DELIMITER $$

CREATE PROCEDURE assert_true(IN p_ok BOOLEAN, IN p_check VARCHAR(100))
BEGIN
    DECLARE v_message VARCHAR(128) DEFAULT CONCAT('Check failed: ', p_check);
    IF p_ok IS NULL OR NOT p_ok THEN
        SIGNAL SQLSTATE '45999' SET MESSAGE_TEXT = v_message;
    END IF;
END $$

CREATE PROCEDURE run_checks()
BEGIN
    DECLARE v_book_id   INT;
    DECLARE v_member_a  INT;
    DECLARE v_member_b  INT;
    DECLARE v_member_c  INT;
    DECLARE v_borrow_a  INT;
    DECLARE v_borrow_b  INT;
    DECLARE v_borrow_c  INT;
    DECLARE v_unused    INT;
    DECLARE v_refusal   VARCHAR(128);
    DECLARE v_blocked   BOOLEAN DEFAULT FALSE;

    -- Some checks below expect a procedure to turn the request down (SQLSTATE 45000):
    -- keep its message so the check can compare it. Others expect a CHECK constraint
    -- to reject a write (error 3819).
    DECLARE CONTINUE HANDLER FOR SQLSTATE '45000'
        GET STACKED DIAGNOSTICS CONDITION 1 v_refusal = MESSAGE_TEXT;
    DECLARE CONTINUE HANDLER FOR 3819 SET v_blocked = TRUE;

    -- Sample data
    CALL assert_true((SELECT COUNT(*) FROM library) = 6, '6 libraries');
    CALL assert_true((SELECT COUNT(*) FROM author) = 30, '30 authors');
    CALL assert_true((SELECT COUNT(*) FROM books) = 60, '60 books');
    CALL assert_true((SELECT COUNT(*) FROM members) = 120, '120 members');
    CALL assert_true((SELECT COUNT(*) FROM borrow_a_book) = 300, '300 borrows');
    CALL assert_true(NOT EXISTS (
        SELECT 1 FROM books b
        WHERE b.available_copies <> b.total_copies - (
            SELECT COUNT(*) FROM borrow_a_book bb WHERE bb.book_id = b.book_id AND bb.return_date IS NULL)
    ), 'copies on the shelf match the books that are out');
    CALL assert_true(NOT EXISTS (
        SELECT 1 FROM borrow_a_book bb JOIN members m ON m.member_id = bb.member_id
        WHERE bb.borrow_date < m.membership_date
    ), 'no borrow before the member joined');
    CALL assert_true(NOT EXISTS (
        SELECT 1 FROM borrow_a_book WHERE return_date IS NULL
        GROUP BY member_id, book_id HAVING COUNT(*) > 1
    ), 'no member has the same book out twice');
    CALL assert_true(NOT EXISTS (
        SELECT 1 FROM borrow_a_book WHERE due_date <> borrow_date + INTERVAL 14 DAY
    ), 'every book is due 14 days after it was borrowed');

    -- Clean up after an earlier run that failed halfway
    DELETE bb FROM borrow_a_book bb JOIN members m ON m.member_id = bb.member_id WHERE m.email LIKE 'check.%@example.com';
    DELETE FROM members WHERE email LIKE 'check.%@example.com';
    DELETE FROM books WHERE title LIKE 'Check: %';

    -- Adding books
    CALL add_book('Check: Test Book', 1, 1, 2024, 'Fiction', 2, v_book_id);
    CALL assert_true((SELECT available_copies FROM books WHERE book_id = v_book_id) = 2, 'a new book has all copies on the shelf');

    SET v_refusal = NULL;
    CALL add_book('Check: No Copies', 1, 1, 2024, 'Fiction', 0, v_unused);
    CALL assert_true(v_refusal = 'A book needs at least one copy', 'a book without copies is refused');

    -- Registering members: A and B join today, C joined 30 days ago
    CALL register_member('Check A', 'check.a@example.com', NULL, NULL, v_member_a);
    CALL register_member('Check B', 'check.b@example.com', NULL, NULL, v_member_b);
    CALL register_member('Check C', 'check.c@example.com', v_book_id, CURRENT_DATE - INTERVAL 30 DAY, v_member_c);
    CALL assert_true((SELECT membership_date FROM members WHERE member_id = v_member_a) = CURRENT_DATE, 'a member joins today by default');

    SET v_refusal = NULL;
    CALL register_member('Check A again', 'check.a@example.com', NULL, NULL, v_unused);
    CALL assert_true(v_refusal = 'A member with this email already exists', 'a second member with the same email is refused');

    SET v_refusal = NULL;
    CALL register_member('Check D', 'check.d@example.com', NULL, CURRENT_DATE + INTERVAL 1 DAY, v_unused);
    CALL assert_true(v_refusal = 'The membership date is in the future', 'a membership date in the future is refused');

    -- Borrowing
    CALL borrow_book(v_member_a, v_book_id, NULL, v_borrow_a);
    CALL assert_true((SELECT available_copies FROM books WHERE book_id = v_book_id) = 1, 'borrowing takes a copy off the shelf');
    CALL assert_true((SELECT due_date FROM borrow_a_book WHERE borrow_id = v_borrow_a) = CURRENT_DATE + INTERVAL 14 DAY, 'a book is due in 14 days');

    SET v_refusal = NULL;
    CALL borrow_book(v_member_a, v_book_id, NULL, v_unused);
    CALL assert_true(v_refusal = 'This member already has this book', 'borrowing a book the member already has is refused');
    CALL assert_true((SELECT available_copies FROM books WHERE book_id = v_book_id) = 1, 'a refused borrow changes nothing');

    CALL borrow_book(v_member_b, v_book_id, NULL, v_borrow_b);
    CALL assert_true((SELECT available_copies FROM books WHERE book_id = v_book_id) = 0, 'the last copy can be borrowed');
    CALL assert_true(NOT EXISTS (SELECT 1 FROM available_books WHERE book_id = v_book_id), 'a book with no copy on the shelf is not in available_books');

    SET v_refusal = NULL;
    CALL borrow_book(v_member_c, v_book_id, NULL, v_unused);
    CALL assert_true(v_refusal = 'No copies of this book are on the shelf', 'borrowing is refused when no copy is on the shelf');

    SET v_refusal = NULL;
    CALL borrow_book(v_member_b, v_book_id, CURRENT_DATE - INTERVAL 1 DAY, v_unused);
    CALL assert_true(v_refusal = 'The borrow date is before the member joined', 'borrowing before the member joined is refused');

    SET v_refusal = NULL;
    CALL borrow_book(v_member_c, v_book_id, CURRENT_DATE + INTERVAL 1 DAY, v_unused);
    CALL assert_true(v_refusal = 'The borrow date is in the future', 'borrowing in the future is refused');

    SET v_refusal = NULL;
    CALL borrow_book(-1, v_book_id, NULL, v_unused);
    CALL assert_true(v_refusal = 'Member not found', 'borrowing for an unknown member is refused');

    SET v_refusal = NULL;
    CALL borrow_book(v_member_c, -1, NULL, v_unused);
    CALL assert_true(v_refusal = 'Book not found', 'borrowing an unknown book is refused');

    -- Returning
    SET v_refusal = NULL;
    CALL return_book(v_borrow_b, CURRENT_DATE - INTERVAL 1 DAY);
    CALL assert_true(v_refusal = 'The return date is before the borrow date', 'returning before the borrow date is refused');

    SET v_refusal = NULL;
    CALL return_book(v_borrow_b, CURRENT_DATE + INTERVAL 1 DAY);
    CALL assert_true(v_refusal = 'The return date is in the future', 'returning in the future is refused');

    SET v_refusal = NULL;
    CALL return_book(-1, NULL);
    CALL assert_true(v_refusal = 'Borrow not found', 'returning an unknown borrow is refused');

    CALL return_book(v_borrow_a, NULL);
    CALL assert_true((SELECT available_copies FROM books WHERE book_id = v_book_id) = 1, 'returning puts the copy back');
    CALL assert_true((SELECT returned FROM borrow_a_book WHERE borrow_id = v_borrow_a) = 1, 'a returned borrow is marked as returned');

    SET v_refusal = NULL;
    CALL return_book(v_borrow_a, NULL);
    CALL assert_true(v_refusal = 'This book has already been returned', 'returning the same borrow twice is refused');
    CALL assert_true((SELECT available_copies FROM books WHERE book_id = v_book_id) = 1, 'a refused return changes nothing');

    CALL return_book(v_borrow_b, NULL);
    CALL assert_true((SELECT available_copies FROM books WHERE book_id = v_book_id) = 2, 'all copies are back on the shelf');

    -- Overdue borrows: C borrows the book 20 days ago, so it was due 6 days ago
    CALL borrow_book(v_member_c, v_book_id, CURRENT_DATE - INTERVAL 20 DAY, v_borrow_c);
    CALL assert_true((SELECT days_overdue FROM overdue_borrows WHERE borrow_id = v_borrow_c) = 6, 'a late book shows in overdue_borrows');

    -- CHECK constraints stop direct writes that break the rules
    SET v_blocked = FALSE;
    UPDATE books SET available_copies = total_copies + 1 WHERE book_id = v_book_id;
    CALL assert_true(v_blocked, 'available_copies cannot be more than total_copies');

    SET v_blocked = FALSE;
    UPDATE books SET available_copies = -1 WHERE book_id = v_book_id;
    CALL assert_true(v_blocked, 'available_copies cannot be below zero');

    SET v_blocked = FALSE;
    UPDATE borrow_a_book SET return_date = borrow_date - INTERVAL 1 DAY WHERE borrow_id = v_borrow_c;
    CALL assert_true(v_blocked, 'a book cannot be returned before it was borrowed');

    SET v_blocked = FALSE;
    UPDATE borrow_a_book SET due_date = borrow_date - INTERVAL 1 DAY WHERE borrow_id = v_borrow_c;
    CALL assert_true(v_blocked, 'a book cannot be due before it was borrowed');

    -- Remove the test rows
    DELETE bb FROM borrow_a_book bb JOIN members m ON m.member_id = bb.member_id WHERE m.email LIKE 'check.%@example.com';
    DELETE FROM members WHERE email LIKE 'check.%@example.com';
    DELETE FROM books WHERE book_id = v_book_id;
END $$

DELIMITER ;

CALL run_checks();

DROP PROCEDURE run_checks;
DROP PROCEDURE assert_true;

SELECT 'All checks passed' AS result;
