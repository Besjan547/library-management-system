# Library management system

![MySQL](https://img.shields.io/badge/MySQL-8-4479A1?logo=mysql&logoColor=white)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)
![CI](https://github.com/Besjan547/library-management-system/actions/workflows/ci.yml/badge.svg)
![License](https://img.shields.io/badge/license-MIT-blue)

A MySQL database for a small group of libraries that keeps track of authors, books, members and borrows. I wrote it in plain SQL: stored procedures lend and take back books inside transactions, views answer the everyday questions, and a seed script fills it with realistic sample data. It runs in Docker with one command.

## Contents

- [Features](#features)
- [Tech stack](#tech-stack)
- [How it works](#how-it-works)
- [Getting started](#getting-started)
- [Environment variables](#environment-variables)
- [License](#license)

## Features

With this database you can:

- add books to a library, each with a number of copies
- register members, each with a unique email and an optional favorite book
- lend a book for 14 days when a copy is on the shelf, and take it back later
- see which books are on the shelf right now, with their author and library
- list the overdue borrows and how many days late each one is
- rank books by how often they've been borrowed, and compare stock and borrowing across libraries
- fill the database with sample data: 6 libraries, 30 authors, 60 books, 120 members and 300 borrows over the last 90 days

`borrow_book` and `return_book` run in a transaction and lock the book's row, so two members can't take the last copy at the same time. They turn a request down with a clear error when no copy is on the shelf, when the member already has the book, or when a date is before the member joined or in the future. Foreign keys, `NOT NULL` and `CHECK` constraints keep the tables valid even when someone writes to them directly: `available_copies` can't go below zero or above `total_copies`, and a book can't be due or returned before it was borrowed. Indexes cover searches by title and by author name, and the lookup of open and overdue borrows. A test script checks the sample data and every rule, and GitHub Actions runs it on MySQL 8.0 and 8.4 on every push.

## Tech stack

| Layer | Technologies |
| --- | --- |
| Database | MySQL 8, tested on 8.0 and 8.4 |
| Language | SQL: tables, constraints and indexes, stored procedures with transactions, views |
| Infrastructure | Docker Compose for the local database, GitHub Actions for the tests |

## How it works

The `sql/` folder holds four scripts that run in name order. The first one drops and creates the `library_management` database, so running them again always starts from an empty database. Docker runs them on the first start of the container, and without Docker you pipe them into the `mysql` client yourself.

| File | What it does |
| --- | --- |
| [`sql/01_schema.sql`](sql/01_schema.sql) | Creates the database and the five tables, with their constraints and indexes |
| [`sql/02_procedures.sql`](sql/02_procedures.sql) | Creates `add_book`, `register_member`, `borrow_book` and `return_book` |
| [`sql/03_views.sql`](sql/03_views.sql) | Creates the four views |
| [`sql/04_seed.sql`](sql/04_seed.sql) | Adds the sample libraries, authors and books, and generates members and borrows |
| [`tests/checks.sql`](tests/checks.sql) | Checks the sample data and the rules in the procedures, and stops at the first one that fails |

The sample borrows aren't inserted directly. `add_sample_borrows` walks through the last 90 days and calls `borrow_book` and `return_book`, so the copies on the shelf always match the books that are out, and the overdue borrows at the end are the ones a real library would have. Libraries, authors and books come from fixed lists, while members and borrows are random, so every fresh database has different ones. All names, titles, emails and phone numbers are made up.

### Data model

Each line is labeled with the foreign key that links the two tables. `return_date` stays empty until the book comes back, and `returned` is computed from it.

```mermaid
erDiagram
    author ||--o{ books : author_id
    library ||--o{ books : library_id
    books |o--o{ members : favorite_book_id
    members ||--o{ borrow_a_book : member_id
    books ||--o{ borrow_a_book : book_id

    library {
        int library_id PK
        varchar library_name UK
    }
    author {
        int author_id PK
        varchar first_name
        varchar last_name
        varchar email UK
        varchar phone
    }
    books {
        int book_id PK
        varchar title
        int author_id FK
        int library_id FK
        smallint published_year
        varchar genre
        int total_copies
        int available_copies "0 to total_copies"
    }
    members {
        int member_id PK
        varchar name
        varchar email UK
        date membership_date "defaults to today"
        int favorite_book_id FK "optional"
    }
    borrow_a_book {
        int borrow_id PK
        int member_id FK
        int book_id FK
        date borrow_date "defaults to today"
        date due_date "14 days later"
        date return_date "empty until returned"
        boolean returned "computed"
    }
```

### Procedures

The procedures that create a row return its id in their last parameter. Pass `NULL` as a date to use today. When a rule is broken, the procedure stops with `SQLSTATE 45000` and a message such as `No copies of this book are on the shelf`, and changes nothing.

| Procedure | What it does |
| --- | --- |
| `add_book` | Adds a title to a library with all of its copies on the shelf. Takes the title, author, library, year, genre and number of copies, and returns the `book_id` |
| `register_member` | Registers a member. Takes the name, a unique email, an optional favorite book and the membership date, and returns the `member_id` |
| `borrow_book` | Lends a book for 14 days and takes a copy off the shelf. Takes the member, the book and the borrow date, and returns the `borrow_id` |
| `return_book` | Takes the book back and puts the copy back on the shelf. Takes the `borrow_id` and the return date |
| `add_sample_members`, `add_sample_borrows` | Generate the sample members and borrows. Each takes how many to make, and the seed script calls each one once |

### Views

| View | What it shows |
| --- | --- |
| `available_books` | Titles with at least one copy on the shelf, with their author and library |
| `overdue_borrows` | Books past their due date that haven't come back, with the member and how many days late they are |
| `popular_books` | How many times each title has been borrowed |
| `library_activity` | For each library: titles, copies, copies on the shelf, borrows, books out and overdue books |

## Getting started

### Prerequisites

- [Docker](https://docs.docker.com/get-started/get-docker/) with Docker Compose (Docker Desktop includes both)
- [Git](https://git-scm.com/downloads)

To run it without Docker, you need [MySQL](https://dev.mysql.com/downloads/mysql/) 8.0.16 or newer instead. See [Without Docker](#without-docker).

### 1. Clone the repo and create the `.env` file

```bash
git clone https://github.com/Besjan547/library-management-system.git
cd library-management-system
cp .env.example .env
```

Open `.env` and set `MYSQL_ROOT_PASSWORD` to a password of your choice. Change `MYSQL_PORT` if something on your machine already uses port 3306.

### 2. Start the database

Run this in the repo folder:

```bash
docker compose up -d --wait
```

This starts MySQL 8.4 and, on the first start, runs the scripts in `sql/` to create the database and fill it with sample data. `--wait` returns once the database is ready, which takes about 10 seconds after Docker has downloaded the MySQL image. The data stays in a Docker volume when you stop the container.

### 3. Run the checks

```bash
docker compose exec -T db sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot' < tests/checks.sql
```

It prints `All checks passed`, or the first check that failed. It adds a few test rows along the way and removes them at the end.

### 4. Open a MySQL prompt

```bash
docker compose exec db mysql -uroot -p library_management
```

Enter the password from your `.env` file.

### 5. Try some queries

```sql
-- Stock and borrowing per library
SELECT library_name, titles, copies, on_shelf, borrows, on_loan, overdue
FROM library_activity
ORDER BY borrows DESC;

-- The five most borrowed books
SELECT title, author, times_borrowed
FROM popular_books
ORDER BY times_borrowed DESC
LIMIT 5;

-- Overdue books, the most overdue first
SELECT member, title, library_name, due_date, days_overdue
FROM overdue_borrows
ORDER BY days_overdue DESC;

-- Register a member, lend them a book and take it back
CALL register_member('Lea Hoxha', 'lea.hoxha@example.com', NULL, NULL, @member_id);
SET @book_id = (SELECT book_id FROM books WHERE title = 'Thinking in Code');
CALL borrow_book(@member_id, @book_id, NULL, @borrow_id);
CALL return_book(@borrow_id, NULL);
```

### Without Docker

With MySQL 8.0.16 or newer installed, run the scripts and then the checks from the repo folder. Each command asks for your MySQL root password.

```bash
cat sql/*.sql | mysql -u root -p
mysql -u root -p < tests/checks.sql
```

In MySQL Workbench, open the four files in `sql/` and run them in order with Query > Execute (All or Selection).

### Docker commands

| Command | What it does |
| --- | --- |
| `docker compose up -d --wait` | Starts the database and waits until it's ready |
| `docker compose exec db mysql -uroot -p library_management` | Opens a MySQL prompt |
| `docker compose down` | Stops the database and keeps the data |
| `docker compose down -v` | Stops the database and deletes the data, so the next start builds it again with new sample members and borrows |

## Environment variables

Docker Compose reads these from the `.env` file in the repo folder.

| Variable | Description | Example |
| --- | --- | --- |
| `MYSQL_ROOT_PASSWORD` | Password for the MySQL root user in the container | `change-me` |
| `MYSQL_PORT` | Port on your machine that MySQL listens on | `3306` |

## License

This project is licensed under the [MIT License](LICENSE).
