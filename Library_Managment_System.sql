DROP DATABASE IF EXISTS library_managment;
CREATE DATABASE IF NOT EXISTS library_managment;
USE library_managment;


DROP TABLE IF EXISTS author, books, members, borrow_a_book;

CREATE TABLE author(
author_id INT AUTO_INCREMENT PRIMARY KEY,
first_name VARCHAR(50),
last_name VARCHAR(50),
email VARCHAR(100),
phone VARCHAR(20)
);

CREATE TABLE library (
    library_id INT AUTO_INCREMENT PRIMARY KEY,
    library_name VARCHAR(100) UNIQUE
);

CREATE TABLE books (
    book_id INT AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(255) NOT NULL,
    author_id INT,
    published_year INT,
    genre VARCHAR(100),
    available_copies INT,
    library_id INT,
    returned_copies INT DEFAULT 0,
    FOREIGN KEY (author_id) REFERENCES author(author_id),
    FOREIGN KEY (library_id) REFERENCES library(library_id)
    );


CREATE TABLE members (
    member_id INT AUTO_INCREMENT PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    email VARCHAR(100) UNIQUE,
    membership_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    favorite_book_id INT,
    FOREIGN KEY (favorite_book_id) REFERENCES books(book_id)
);

CREATE TABLE borrow_a_book (
    borrow_id INT AUTO_INCREMENT PRIMARY KEY,
    member_id INT,
    book_id INT,
    borrow_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    return_date DATE,
    return_borrowed int,
    library_id INT,
    FOREIGN KEY (member_id) REFERENCES members(member_id),
    FOREIGN KEY (book_id) REFERENCES books(book_id),
	FOREIGN KEY (library_id) REFERENCES library(library_id)

);

Drop PROCEDURE IF EXISTS add_random_authors;
Drop PROCEDURE IF EXISTS add_random_libraries;

DELIMITER $$

## add_random_authors
CREATE PROCEDURE add_random_authors()
BEGIN
    DECLARE counter INT DEFAULT 0;

    WHILE counter < 50 DO
        INSERT INTO author (first_name, last_name, email, phone)
        VALUES (
            CONCAT('Author', counter+1),  
            CONCAT('LastName', counter+1), 
            CONCAT('author', counter+1, '@example.com'),
            CONCAT('555-00000', counter+1) 
        );
        
        SET counter = counter + 1;
    END WHILE;
END $$
DELIMITER ;


DELIMITER $$
## add_random_libraries
CREATE PROCEDURE add_random_libraries()
BEGIN
    DECLARE counter INT DEFAULT 0;

    WHILE counter < 10 DO
        INSERT INTO library (library_name)
        VALUES (
            CONCAT('Library', counter+1)
        );
        
        SET counter = counter + 1;
    END WHILE;
END $$
DELIMITER ;


select * from books;
DELIMITER $$
## add_random_libraries
CREATE PROCEDURE add_random_books()
BEGIN
    DECLARE counter INT DEFAULT 0;
    DECLARE aut INT DEFAULT 50;
    DECLARE lib INT DEFAULT 10;

    WHILE counter < 100 DO
        INSERT INTO books (title, author_id, published_year, genre, available_copies, library_id, returned_copies)
        VALUES (
            CONCAT('Tittle', counter+1),
            FLOOR(1 + RAND() * 15),
            2025-FLOOR(1 + RAND() * 10),
            CONCAT('Genre', FLOOR(1 + RAND() * 10)),
            FLOOR(1 + RAND() * 100),
            FLOOR(1 + RAND() * 10),
            FLOOR(1 + RAND() * 50)
        );
        SET counter = counter + 1;
    END WHILE;
END $$
DELIMITER ;





select * from members;
DELIMITER $$
## add_random_members
CREATE PROCEDURE add_random_members()
BEGIN
    DECLARE counter INT DEFAULT 0;
    DECLARE book INT DEFAULT 50;

    WHILE counter < 100 DO
        INSERT INTO members (name, email, membership_date, favorite_book_id)
        VALUES (
            CONCAT('Filani', counter+1),
			CONCAT('Filani', counter+1, '@example.com'),
            DATE(DATE_ADD(CURDATE(), INTERVAL - FLOOR(RAND() * 365) DAY)),
            FLOOR(1 + RAND() * 100)
        );
        SET counter = counter + 1;
    END WHILE;
END $$
DELIMITER ;





select * from members;
DELIMITER $$
## add_random_borrows
CREATE PROCEDURE add_random_borrows()
BEGIN
    DECLARE counter INT DEFAULT 0;
    DECLARE members INT DEFAULT 100;
    DECLARE books INT DEFAULT 100;
    DECLARE libraries INT DEFAULT 10;

    WHILE counter < 200 DO
        INSERT INTO borrow_a_book (member_id, book_id, borrow_date, return_date, return_borrowed, library_id)
        VALUES (
            FLOOR(1 + RAND() * members),
			FLOOR(1 + RAND() * books),
            DATE(DATE_ADD(CURDATE(), INTERVAL - FLOOR(RAND() * 30) DAY)),
            DATE(DATE_ADD(CURDATE(), INTERVAL + FLOOR(RAND() * 30) DAY)),
            round(RAND(),0),
            FLOOR(1 + RAND() * libraries)
        );
        SET counter = counter + 1;
    END WHILE;
END $$
DELIMITER ;

CALL add_random_authors();
select * from author;

CALL add_random_libraries();
select * from library;

CALL add_random_books();
select * from books;

CALL add_random_members();
select * from members;

CALL add_random_borrows();
select * from borrow_a_book;


-- VIEWS
CREATE VIEW available_books AS
SELECT b.book_id, b.title, b.published_year, b.genre, b.available_copies, l.library_name
FROM books b
JOIN library l ON b.library_id = l.library_id
WHERE b.available_copies > 0;
SELECT * FROM available_books;




