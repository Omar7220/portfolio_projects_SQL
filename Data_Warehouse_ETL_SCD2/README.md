# Data Warehouse ETL & SCD Type 2 — SQL Server

A reproducible dimensional data engineering example that tracks customer attribute history while loading daily source extracts.

## Skills
Star-schema concepts, surrogate and business keys, SCD Type 2, staging tables, incremental loads, transactions, TRY/CATCH, XACT_ABORT, filtered unique indexes, and ETL audit logging.

## What it does
- Creates a customer dimension with effective dates and a current-row flag.
- Loads an initial source snapshot.
- Simulates a later batch with a changed customer and a new customer.
- Closes prior versions and inserts new versions only when tracked attributes change.
- Supports point-in-time dimension lookups and basic reconciliation.

## Run
Execute `01_scd2_incremental_load.sql` in a dedicated SQL Server sandbox using SSMS. The script rebuilds its demo objects at the start.

## Production considerations
This teaching example should be extended with batch identifiers, late-arriving dimensions, source deletion rules, data-quality quarantine, concurrency controls, and orchestration/monitoring before production use. The example uses separate UPDATE and INSERT statements rather than MERGE.
