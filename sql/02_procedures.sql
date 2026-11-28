-- Procedures for the day-to-day work of the library: adding books, registering members,
-- and lending and taking back books.
-- When a rule is broken they stop with SQLSTATE 45000 and a message that says why.

USE library_management;

DROP PROCEDURE IF EXISTS add_book;
DROP PROCEDURE IF EXISTS register_member;
DROP PROCEDURE IF EXISTS borrow_book;
DROP PROCEDURE IF EXISTS return_book;

DELIMITER $$

-- Adds a title to a library with all of its copies on the shelf.
CREATE PROCEDURE add_book(
    IN  p_title          VARCHAR(255),
    IN  p_author_id      INT,
    IN  p_library_id     INT,
    IN  p_published_year SMALLINT,
    IN  p_genre          VARCHAR(50),
    IN  p_copies         INT,
    OUT p_book_id        INT
)
BEGIN
    IF p_copies IS NULL OR p_copies < 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A book needs at least one copy';
    END IF;

    INSERT INTO books (title, author_id, library_id, published_year, genre, total_copies, available_copies)
    VALUES (p_title, p_author_id, p_library_id, p_published_year, p_genre, p_copies, p_copies);

    SET p_book_id = LAST_INSERT_ID();
END $$

-- Registers a member. Pass NULL as the date to register them today.
CREATE PROCEDURE register_member(
    IN  p_name             VARCHAR(100),
    IN  p_email            VARCHAR(100),
    IN  p_favorite_book_id INT,
    IN  p_membership_date  DATE,
    OUT p_member_id        INT
)
BEGIN
    IF EXISTS (SELECT 1 FROM members WHERE email = p_email) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A member with this email already exists';
    END IF;

    IF p_membership_date > CURRENT_DATE THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The membership date is in the future';
    END IF;

    INSERT INTO members (name, email, favorite_book_id, membership_date)
    VALUES (p_name, p_email, p_favorite_book_id, COALESCE(p_membership_date, CURRENT_DATE));

    SET p_member_id = LAST_INSERT_ID();
END $$

-- Lends a book to a member for 14 days and takes one copy off the shelf.
-- Pass NULL as the date to borrow it today.
CREATE PROCEDURE borrow_book(
    IN  p_member_id   INT,
    IN  p_book_id     INT,
    IN  p_borrow_date DATE,
    OUT p_borrow_id   INT
)
BEGIN
    DECLARE v_date         DATE DEFAULT COALESCE(p_borrow_date, CURRENT_DATE);
    DECLARE v_member_since DATE;
    DECLARE v_available    INT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    IF NOT EXISTS (SELECT 1 FROM members WHERE member_id = p_member_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Member not found';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM books WHERE book_id = p_book_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Book not found';
    END IF;

    -- Lock the book's row so that two borrows can't take the last copy at the same time
    SELECT available_copies INTO v_available FROM books WHERE book_id = p_book_id FOR UPDATE;
    SELECT membership_date INTO v_member_since FROM members WHERE member_id = p_member_id;

    IF v_date > CURRENT_DATE THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The borrow date is in the future';
    END IF;

    IF v_date < v_member_since THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The borrow date is before the member joined';
    END IF;

    IF v_available = 0 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No copies of this book are on the shelf';
    END IF;

    IF EXISTS (
        SELECT 1 FROM borrow_a_book
        WHERE member_id = p_member_id AND book_id = p_book_id AND return_date IS NULL
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This member already has this book';
    END IF;

    INSERT INTO borrow_a_book (member_id, book_id, borrow_date, due_date)
    VALUES (p_member_id, p_book_id, v_date, v_date + INTERVAL 14 DAY);

    SET p_borrow_id = LAST_INSERT_ID();

    UPDATE books SET available_copies = available_copies - 1 WHERE book_id = p_book_id;

    COMMIT;
END $$

-- Takes a book back and puts the copy back on the shelf.
-- Pass NULL as the date to return it today.
CREATE PROCEDURE return_book(
    IN p_borrow_id   INT,
    IN p_return_date DATE
)
BEGIN
    DECLARE v_date        DATE DEFAULT COALESCE(p_return_date, CURRENT_DATE);
    DECLARE v_book_id     INT;
    DECLARE v_borrow_date DATE;
    DECLARE v_returned    BOOLEAN;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        RESIGNAL;
    END;

    START TRANSACTION;

    IF NOT EXISTS (SELECT 1 FROM borrow_a_book WHERE borrow_id = p_borrow_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Borrow not found';
    END IF;

    SELECT book_id, borrow_date, returned
    INTO v_book_id, v_borrow_date, v_returned
    FROM borrow_a_book
    WHERE borrow_id = p_borrow_id
    FOR UPDATE;

    IF v_returned THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'This book has already been returned';
    END IF;

    IF v_date > CURRENT_DATE THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The return date is in the future';
    END IF;

    IF v_date < v_borrow_date THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The return date is before the borrow date';
    END IF;

    UPDATE borrow_a_book SET return_date = v_date WHERE borrow_id = p_borrow_id;
    UPDATE books SET available_copies = available_copies + 1 WHERE book_id = v_book_id;

    COMMIT;
END $$

DELIMITER ;
