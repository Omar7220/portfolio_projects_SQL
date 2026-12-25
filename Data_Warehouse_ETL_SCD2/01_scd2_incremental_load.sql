/* SCD Type 2 incremental dimension load | SQL Server | Sandbox only */
SET NOCOUNT ON;
SET XACT_ABORT ON;
DROP TABLE IF EXISTS dbo.ETL_Audit;
DROP TABLE IF EXISTS dbo.StageCustomer;
DROP TABLE IF EXISTS dbo.DimCustomer;
GO
CREATE TABLE dbo.DimCustomer(
 CustomerKey int IDENTITY(1,1) PRIMARY KEY,CustomerID int NOT NULL,
 CustomerName varchar(100) NOT NULL,City varchar(60) NOT NULL,Segment varchar(30) NOT NULL,
 EffectiveFrom datetime2(0) NOT NULL,EffectiveTo datetime2(0) NOT NULL,IsCurrent bit NOT NULL,
 CHECK(EffectiveTo>EffectiveFrom)
);
CREATE UNIQUE INDEX UX_DimCustomer_Current ON dbo.DimCustomer(CustomerID) WHERE IsCurrent=1;
CREATE TABLE dbo.StageCustomer(CustomerID int PRIMARY KEY,CustomerName varchar(100),City varchar(60),Segment varchar(30),SourceModifiedAt datetime2(0));
CREATE TABLE dbo.ETL_Audit(AuditID bigint IDENTITY PRIMARY KEY,BatchName varchar(80),StartedAt datetime2(0),CompletedAt datetime2(0) NULL,InsertedVersions int NULL,ClosedVersions int NULL,LoadStatus varchar(20),ErrorMessage nvarchar(2048) NULL);

-- Batch 1: initial snapshot
INSERT dbo.StageCustomer VALUES(1,'Amina Hassan','Cairo','Retail','2026-01-01T06:00:00'),(2,'Omar Ali','Giza','Business','2026-01-01T06:00:00'),(3,'Nour Samy','Alexandria','Retail','2026-01-01T06:00:00');
DECLARE @Batch varchar(80)='Initial snapshot',@LoadTime datetime2(0)='2026-01-01T07:00:00',
 @AuditID bigint,@Inserted int,@Closed int;
BEGIN TRY
 BEGIN TRANSACTION;
 INSERT dbo.ETL_Audit(BatchName,StartedAt,LoadStatus) VALUES(@Batch,SYSUTCDATETIME(),'Running');
 SET @AuditID=SCOPE_IDENTITY();
 INSERT dbo.DimCustomer(CustomerID,CustomerName,City,Segment,EffectiveFrom,EffectiveTo,IsCurrent)
 SELECT s.CustomerID,s.CustomerName,s.City,s.Segment,@LoadTime,'9999-12-31T23:59:59',1
 FROM dbo.StageCustomer s WHERE NOT EXISTS(SELECT 1 FROM dbo.DimCustomer d WHERE d.CustomerID=s.CustomerID AND d.IsCurrent=1);
 SET @Inserted=@@ROWCOUNT; SET @Closed=0;
 UPDATE dbo.ETL_Audit SET CompletedAt=SYSUTCDATETIME(),InsertedVersions=@Inserted,ClosedVersions=@Closed,LoadStatus='Succeeded' WHERE AuditID=@AuditID;
 COMMIT;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK;
 THROW;
END CATCH;

-- Batch 2: one changed customer, two unchanged, one new customer
TRUNCATE TABLE dbo.StageCustomer;
INSERT dbo.StageCustomer VALUES
(1,'Amina Hassan','New Cairo','Premium','2026-01-02T06:00:00'),
(2,'Omar Ali','Giza','Business','2026-01-02T06:00:00'),
(3,'Nour Samy','Alexandria','Retail','2026-01-02T06:00:00'),
(4,'Ziad Mostafa','Cairo','Retail','2026-01-02T06:00:00');
SET @Batch='Daily delta - 2026-01-02'; SET @LoadTime='2026-01-02T07:00:00';
BEGIN TRY
 BEGIN TRANSACTION;
 INSERT dbo.ETL_Audit(BatchName,StartedAt,LoadStatus) VALUES(@Batch,SYSUTCDATETIME(),'Running');
 SET @AuditID=SCOPE_IDENTITY();

 -- Close current versions whose tracked attributes changed
 UPDATE d SET EffectiveTo=DATEADD(SECOND,-1,@LoadTime),IsCurrent=0
 FROM dbo.DimCustomer d JOIN dbo.StageCustomer s ON s.CustomerID=d.CustomerID
 WHERE d.IsCurrent=1 AND (d.CustomerName<>s.CustomerName OR d.City<>s.City OR d.Segment<>s.Segment);
 SET @Closed=@@ROWCOUNT;

 -- Insert new business keys and replacement versions for changed keys
 INSERT dbo.DimCustomer(CustomerID,CustomerName,City,Segment,EffectiveFrom,EffectiveTo,IsCurrent)
 SELECT s.CustomerID,s.CustomerName,s.City,s.Segment,@LoadTime,'9999-12-31T23:59:59',1
 FROM dbo.StageCustomer s
 WHERE NOT EXISTS(SELECT 1 FROM dbo.DimCustomer d WHERE d.CustomerID=s.CustomerID AND d.IsCurrent=1);
 SET @Inserted=@@ROWCOUNT;

 UPDATE dbo.ETL_Audit SET CompletedAt=SYSUTCDATETIME(),InsertedVersions=@Inserted,ClosedVersions=@Closed,LoadStatus='Succeeded' WHERE AuditID=@AuditID;
 COMMIT;
END TRY
BEGIN CATCH
 IF XACT_STATE()<>0 ROLLBACK;
 UPDATE dbo.ETL_Audit SET CompletedAt=SYSUTCDATETIME(),LoadStatus='Failed',ErrorMessage=ERROR_MESSAGE() WHERE AuditID=@AuditID;
 THROW;
END CATCH;

-- Full history and current dimension state
SELECT CustomerID,CustomerName,City,Segment,EffectiveFrom,EffectiveTo,IsCurrent
FROM dbo.DimCustomer ORDER BY CustomerID,EffectiveFrom;

-- Point-in-time lookup
DECLARE @AsOf datetime2(0)='2026-01-01T12:00:00';
SELECT CustomerID,CustomerName,City,Segment FROM dbo.DimCustomer
WHERE EffectiveFrom<=@AsOf AND EffectiveTo>@AsOf;

-- Audit and reconciliation
SELECT * FROM dbo.ETL_Audit ORDER BY AuditID;
SELECT (SELECT COUNT(*) FROM dbo.StageCustomer) SourceRows,
       (SELECT COUNT(*) FROM dbo.DimCustomer WHERE IsCurrent=1) CurrentDimensionRows;
