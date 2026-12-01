---
name: sql-server
description: Guidelines and best practices for writing T-SQL, Stored Procedures, and optimizing MS SQL Server.
---

# SQL Server (T-SQL) Best Practices & Rules

Use this skill when writing T-SQL, creating Stored Procedures, optimizing indexes, or managing database designs in Microsoft SQL Server.

## 1. Naming Conventions
* Maintain consistent casing, typically `PascalCase` or `camelCase` depending on existing project schemas.
* Table names should be plural (e.g., `Invoices`, `Quotations`).
* Prefix stored procedures with `sp` ONLY if they are system procedures; otherwise, use a custom prefix like `sp_` is discouraged because it makes SQL Server search the master database first. Prefer `usp_` or no prefix (e.g., `Invoices_Create`).

## 2. Stored Procedures Best Practices
* Always start stored procedures with `SET NOCOUNT ON;` to prevent the sending of DONE_IN_PROC messages to the client for each statement.
* Use statement terminators (semicolon `;`) as they are required in modern SQL Server versions.
* Implement error handling using `BEGIN TRY ... END TRY BEGIN CATCH ... END CATCH` blocks.
* Handle transactions safely: check `XACT_STATE()` before issuing a `COMMIT` or `ROLLBACK` in catch blocks.
* Avoid parameter sniffing by using local variables or adding `OPTION (RECOMPILE)` for highly variable search parameter queries.

## 3. Data Types
* Use `NVARCHAR` for strings containing Unicode characters. Always specify length (avoid `NVARCHAR(MAX)` unless strictly necessary, as it prevents index key usage).
* Use `DATETIME2` instead of `DATETIME` for better precision, range, and compliance with ANSI standards.
* Use `DECIMAL` / `NUMERIC` for currency and exact decimal numbers. Never use `FLOAT`.

## 4. Query Optimization
* Avoid `SELECT *`.
* Use `EXISTS` instead of `IN` when checking for existence of rows in subqueries, as it performs better.
* Avoid using index hints (`WITH (INDEX(...))`) unless profiling proves it is absolutely necessary.
* Avoid using `NOLOCK` indiscriminately. Under high concurrency, it can lead to dirty reads, skipped rows, or duplicate rows. Use `READ COMMITTED SNAPSHOT` isolation level at the database level instead.
