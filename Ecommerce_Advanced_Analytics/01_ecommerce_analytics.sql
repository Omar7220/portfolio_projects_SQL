/* E-commerce Advanced Analytics | Microsoft SQL Server | Sandbox only */
SET NOCOUNT ON;
DROP VIEW IF EXISTS dbo.vw_OrderRevenue;
DROP TABLE IF EXISTS dbo.OrderItems;
DROP TABLE IF EXISTS dbo.Orders;
DROP TABLE IF EXISTS dbo.Products;
DROP TABLE IF EXISTS dbo.Customers;
GO
CREATE TABLE dbo.Customers(CustomerID int PRIMARY KEY,CustomerName varchar(100),SignupDate date,City varchar(60));
CREATE TABLE dbo.Products(ProductID int PRIMARY KEY,ProductName varchar(100),Category varchar(50),ListPrice decimal(10,2));
CREATE TABLE dbo.Orders(OrderID int PRIMARY KEY,CustomerID int REFERENCES dbo.Customers,OrderDate date,Status varchar(15) CHECK(Status IN('Completed','Cancelled','Returned')));
CREATE TABLE dbo.OrderItems(OrderItemID int PRIMARY KEY,OrderID int REFERENCES dbo.Orders,ProductID int REFERENCES dbo.Products,Quantity int CHECK(Quantity>0),UnitPrice decimal(10,2),DiscountAmount decimal(10,2) DEFAULT 0);
INSERT dbo.Customers VALUES(1,'Amina','2025-10-02','Cairo'),(2,'Omar','2025-10-18','Giza'),(3,'Nour','2025-11-03','Alexandria'),(4,'Ziad','2025-11-20','Cairo'),(5,'Laila','2025-12-01','Giza'),(6,'Yara','2025-12-15','Cairo');
INSERT dbo.Products VALUES(10,'Wireless Headphones','Electronics',1200),(11,'USB-C Hub','Electronics',850),(12,'Running Shoes','Fashion',1800),(13,'Backpack','Fashion',950),(14,'Coffee Maker','Home',2200),(15,'Desk Lamp','Home',600);
INSERT dbo.Orders VALUES(100,1,'2025-10-05','Completed'),(101,2,'2025-10-20','Completed'),(102,1,'2025-11-08','Completed'),(103,3,'2025-11-12','Completed'),(104,4,'2025-11-25','Cancelled'),(105,2,'2025-12-02','Completed'),(106,5,'2025-12-05','Completed'),(107,3,'2025-12-18','Completed'),(108,1,'2026-01-04','Completed'),(109,6,'2026-01-09','Completed'),(110,2,'2026-01-15','Returned'),(111,5,'2026-01-20','Completed');
INSERT dbo.OrderItems VALUES(1,100,10,1,1150,0),(2,100,11,1,800,50),(3,101,12,1,1750,0),(4,102,13,1,950,0),(5,102,15,2,580,60),(6,103,10,1,1200,0),(7,104,14,1,2200,0),(8,105,11,2,850,100),(9,106,12,1,1800,100),(10,107,14,1,2100,0),(11,108,10,1,1150,0),(12,108,13,1,900,50),(13,109,15,1,600,0),(14,110,14,1,2200,0),(15,111,11,1,850,0);
GO
CREATE OR ALTER VIEW dbo.vw_OrderRevenue AS
SELECT o.OrderID,o.CustomerID,o.OrderDate,o.Status,
 SUM(oi.Quantity*oi.UnitPrice-oi.DiscountAmount) NetRevenue,SUM(oi.Quantity) Units
FROM dbo.Orders o JOIN dbo.OrderItems oi ON oi.OrderID=o.OrderID
GROUP BY o.OrderID,o.CustomerID,o.OrderDate,o.Status;
GO
-- 1. Monthly revenue and MoM growth
WITH M AS(
 SELECT DATEFROMPARTS(YEAR(OrderDate),MONTH(OrderDate),1) MonthStart,COUNT(*) CompletedOrders,
 SUM(NetRevenue) Revenue,AVG(1.0*NetRevenue) AOV
 FROM dbo.vw_OrderRevenue WHERE Status='Completed'
 GROUP BY DATEFROMPARTS(YEAR(OrderDate),MONTH(OrderDate),1)
), P AS(SELECT *,LAG(Revenue) OVER(ORDER BY MonthStart) PreviousRevenue FROM M)
SELECT *,CAST((Revenue-PreviousRevenue)/NULLIF(PreviousRevenue,0) AS decimal(9,4)) MoM_Growth FROM P ORDER BY MonthStart;

-- 2. Cohort retention by months since first completed purchase
WITH O AS(
 SELECT CustomerID,DATEFROMPARTS(YEAR(OrderDate),MONTH(OrderDate),1) OrderMonth
 FROM dbo.vw_OrderRevenue WHERE Status='Completed'
), C AS(SELECT CustomerID,MIN(OrderMonth) CohortMonth FROM O GROUP BY CustomerID),
A AS(
 SELECT c.CohortMonth,o.OrderMonth,DATEDIFF(MONTH,c.CohortMonth,o.OrderMonth) MonthNumber,
 COUNT(DISTINCT o.CustomerID) ActiveCustomers
 FROM O o JOIN C c ON c.CustomerID=o.CustomerID GROUP BY c.CohortMonth,o.OrderMonth
), S AS(SELECT CohortMonth,COUNT(*) CohortSize FROM C GROUP BY CohortMonth)
SELECT a.CohortMonth,a.MonthNumber,s.CohortSize,a.ActiveCustomers,
 CAST(1.0*a.ActiveCustomers/NULLIF(s.CohortSize,0) AS decimal(8,4)) RetentionRate
FROM A a JOIN S s ON s.CohortMonth=a.CohortMonth ORDER BY a.CohortMonth,a.MonthNumber;

-- 3. RFM scoring. Recency score is reversed: more recent customers receive higher scores.
WITH M AS(
 SELECT c.CustomerID,c.CustomerName,DATEDIFF(DAY,MAX(r.OrderDate),CONVERT(date,'2026-01-31')) RecencyDays,
 COUNT(*) Frequency,SUM(r.NetRevenue) MonetaryValue
 FROM dbo.Customers c JOIN dbo.vw_OrderRevenue r ON r.CustomerID=c.CustomerID
 WHERE r.Status='Completed' GROUP BY c.CustomerID,c.CustomerName
), S AS(
 SELECT *,NTILE(4) OVER(ORDER BY RecencyDays DESC) RecencyScore,
 NTILE(4) OVER(ORDER BY Frequency) FrequencyScore,NTILE(4) OVER(ORDER BY MonetaryValue) MonetaryScore
 FROM M
)
SELECT *,CASE WHEN RecencyScore>=3 AND FrequencyScore>=3 AND MonetaryScore>=3 THEN 'Champions'
 WHEN FrequencyScore>=3 THEN 'Loyal Customers' WHEN RecencyScore<=2 THEN 'At Risk' ELSE 'Potential Growth' END Segment
FROM S ORDER BY MonetaryValue DESC;

-- 4. Top products per category and revenue contribution
WITH P AS(
 SELECT p.ProductID,p.ProductName,p.Category,SUM(oi.Quantity) UnitsSold,
 SUM(oi.Quantity*oi.UnitPrice-oi.DiscountAmount) Revenue
 FROM dbo.Products p JOIN dbo.OrderItems oi ON oi.ProductID=p.ProductID
 JOIN dbo.Orders o ON o.OrderID=oi.OrderID AND o.Status='Completed'
 GROUP BY p.ProductID,p.ProductName,p.Category
), R AS(
 SELECT *,DENSE_RANK() OVER(PARTITION BY Category ORDER BY Revenue DESC) CategoryRank,
 SUM(Revenue) OVER(PARTITION BY Category) CategoryRevenue FROM P
)
SELECT ProductName,Category,UnitsSold,Revenue,CategoryRank,
 CAST(1.0*Revenue/NULLIF(CategoryRevenue,0) AS decimal(8,4)) RevenueShare
FROM R WHERE CategoryRank<=3 ORDER BY Category,CategoryRank;

-- 5. Purchase intervals and cumulative customer revenue
SELECT CustomerID,OrderID,OrderDate,NetRevenue,
 LAG(OrderDate) OVER(PARTITION BY CustomerID ORDER BY OrderDate,OrderID) PreviousPurchase,
 DATEDIFF(DAY,LAG(OrderDate) OVER(PARTITION BY CustomerID ORDER BY OrderDate,OrderID),OrderDate) DaysBetweenPurchases,
 SUM(NetRevenue) OVER(PARTITION BY CustomerID ORDER BY OrderDate,OrderID ROWS UNBOUNDED PRECEDING) CumulativeRevenue
FROM dbo.vw_OrderRevenue WHERE Status='Completed' ORDER BY CustomerID,OrderDate;
