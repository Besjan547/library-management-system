-- Creates the library_management database with its tables, constraints and indexes.
-- Running it again drops the database first, so all existing data is lost.

DROP DATABASE IF EXISTS library_management;
CREATE DATABASE library_management CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;
USE library_management;

CREATE TABLE library (
    library_id   INT AUTO_INCREMENT PRIMARY KEY,
    library_name VARCHAR(100) NOT NULL UNIQUE
);

CREATE TABLE author (
    author_id  INT AUTO_INCREMENT PRIMARY KEY,
    first_name VARCHAR(50)  NOT NULL,
    last_name  VARCHAR(50)  NOT NULL,
    email      VARCHAR(100) UNIQUE,
    phone      VARCHAR(20),
    INDEX idx_author_name (last_name, first_name)
);

-- One row per title that a library holds, with how many copies it owns
-- and how many of them are on the shelf right now.
CREATE TABLE books (
    book_id          INT AUTO_INCREMENT PRIMARY KEY,
    title            VARCHAR(255) NOT NULL,
    author_id        INT          NOT NULL,
    library_id       INT          NOT NULL,
    published_year   SMALLINT,
    genre            VARCHAR(50)  NOT NULL,
    total_copies     INT          NOT NULL DEFAULT 1,
    available_copies INT          NOT NULL DEFAULT 1,
    CONSTRAINT fk_books_author  FOREIGN KEY (author_id)  REFERENCES author (author_id),
    CONSTRAINT fk_books_library FOREIGN KEY (library_id) REFERENCES library (library_id),
    CONSTRAINT chk_books_copies CHECK (total_copies >= 1 AND available_copies BETWEEN 0 AND total_copies),
    INDEX idx_books_title (title)
);

CREATE TABLE members (
    member_id        INT AUTO_INCREMENT PRIMARY KEY,
    name             VARCHAR(100) NOT NULL,
    email            VARCHAR(100) NOT NULL UNIQUE,
    membership_date  DATE         NOT NULL DEFAULT (CURRENT_DATE),
    favorite_book_id INT,
    CONSTRAINT fk_members_favorite_book FOREIGN KEY (favorite_book_id) REFERENCES books (book_id) ON DELETE SET NULL
);

-- One row per borrow. return_date stays NULL until the book comes back.
CREATE TABLE borrow_a_book (
    borrow_id   INT AUTO_INCREMENT PRIMARY KEY,
    member_id   INT  NOT NULL,
    book_id     INT  NOT NULL,
    borrow_date DATE NOT NULL DEFAULT (CURRENT_DATE),
    due_date    DATE NOT NULL,
    return_date DATE,
    returned    BOOLEAN AS (return_date IS NOT NULL) VIRTUAL,
    CONSTRAINT fk_borrows_member FOREIGN KEY (member_id) REFERENCES members (member_id),
    CONSTRAINT fk_borrows_book   FOREIGN KEY (book_id)   REFERENCES books (book_id),
    CONSTRAINT chk_borrows_dates CHECK (due_date >= borrow_date AND (return_date IS NULL OR return_date >= borrow_date)),
    -- Finds the books that are still out, and the overdue ones among them
    INDEX idx_borrows_open (return_date, due_date)
);
