/* Call Center Analytics | Microsoft SQL Server | Run in a sandbox */
SET NOCOUNT ON;
DROP VIEW IF EXISTS dbo.vw_DailyQueueKPI;
DROP TABLE IF EXISTS dbo.Interactions;
DROP TABLE IF EXISTS dbo.Agents;
DROP TABLE IF EXISTS dbo.Queues;
GO
CREATE TABLE dbo.Queues(QueueID int PRIMARY KEY,QueueName varchar(60) NOT NULL,SLATargetSeconds int NOT NULL CHECK(SLATargetSeconds>0));
CREATE TABLE dbo.Agents(AgentID int PRIMARY KEY,AgentName varchar(80) NOT NULL,TeamName varchar(50) NOT NULL,HireDate date NOT NULL);
CREATE TABLE dbo.Interactions(
 InteractionID bigint PRIMARY KEY,QueueID int NOT NULL REFERENCES dbo.Queues,AgentID int NULL REFERENCES dbo.Agents,
 StartedAt datetime2(0) NOT NULL,Status varchar(12) NOT NULL CHECK(Status IN('Answered','Abandoned')),
 TalkSeconds int NOT NULL DEFAULT 0 CHECK(TalkSeconds>=0),HoldSeconds int NOT NULL DEFAULT 0 CHECK(HoldSeconds>=0),
 ACWSeconds int NOT NULL DEFAULT 0 CHECK(ACWSeconds>=0),WaitSeconds int NOT NULL CHECK(WaitSeconds>=0),
 QualityScore decimal(5,2) NULL CHECK(QualityScore BETWEEN 0 AND 100),
 CONSTRAINT CK_Interaction_Agent CHECK((Status='Answered' AND AgentID IS NOT NULL) OR Status='Abandoned')
);
INSERT dbo.Queues VALUES(1,'Customer Care',20),(2,'Technical Support',30),(3,'Billing',20);
INSERT dbo.Agents VALUES(101,'Mona Hassan','Team A','2023-04-10'),(102,'Karim Adel','Team A','2022-08-15'),(103,'Salma Nabil','Team B','2024-01-08'),(104,'Youssef Samir','Team B','2021-11-22');
INSERT dbo.Interactions VALUES
(1001,1,101,'2026-01-01T09:00:00','Answered',300,30,30,12,96),
(1002,1,102,'2026-01-01T09:10:00','Answered',330,40,20,28,91),
(1003,2,NULL,'2026-01-01T09:15:00','Abandoned',0,0,0,60,NULL),
(1004,2,104,'2026-01-01T10:00:00','Answered',450,60,30,20,98),
(1005,3,101,'2026-01-01T10:30:00','Answered',240,30,30,8,89),
(1006,1,103,'2026-01-02T09:00:00','Answered',390,60,30,35,94),
(1007,1,NULL,'2026-01-02T09:20:00','Abandoned',0,0,0,60,NULL),
(1008,2,104,'2026-01-02T11:00:00','Answered',330,60,30,15,93),
(1009,3,102,'2026-01-02T12:00:00','Answered',300,30,30,25,87),
(1010,3,NULL,'2026-01-02T12:10:00','Abandoned',0,0,0,60,NULL),
(1011,1,101,'2026-01-03T09:00:00','Answered',270,30,30,10,97),
(1012,2,103,'2026-01-03T10:00:00','Answered',360,60,60,45,90);
GO
CREATE OR ALTER VIEW dbo.vw_DailyQueueKPI AS
SELECT CAST(i.StartedAt AS date) InteractionDate,q.QueueID,q.QueueName,COUNT_BIG(*) Offered,
 SUM(CASE WHEN i.Status='Answered' THEN 1 ELSE 0 END) Answered,
 SUM(CASE WHEN i.Status='Abandoned' THEN 1 ELSE 0 END) Abandoned,
 CAST(1.0*SUM(CASE WHEN i.Status='Answered' AND i.WaitSeconds<=q.SLATargetSeconds THEN 1 ELSE 0 END)/
 NULLIF(SUM(CASE WHEN i.Status='Answered' THEN 1 ELSE 0 END),0) AS decimal(8,4)) SLA_Rate,
 CAST(1.0*SUM(CASE WHEN i.Status='Abandoned' THEN 1 ELSE 0 END)/NULLIF(COUNT_BIG(*),0) AS decimal(8,4)) Abandon_Rate,
 CAST(AVG(CASE WHEN i.Status='Answered' THEN 1.0*(i.TalkSeconds+i.HoldSeconds+i.ACWSeconds) END) AS decimal(10,2)) AHT_Seconds
FROM dbo.Interactions i JOIN dbo.Queues q ON q.QueueID=i.QueueID
GROUP BY CAST(i.StartedAt AS date),q.QueueID,q.QueueName;
GO
-- 1. Daily queue scorecard
SELECT * FROM dbo.vw_DailyQueueKPI ORDER BY InteractionDate,QueueName;

-- 2. Day-over-day SLA and volume movement
WITH D AS(
 SELECT *,LAG(SLA_Rate) OVER(PARTITION BY QueueID ORDER BY InteractionDate) PreviousSLA,
 LAG(Offered) OVER(PARTITION BY QueueID ORDER BY InteractionDate) PreviousOffered
 FROM dbo.vw_DailyQueueKPI
)
SELECT InteractionDate,QueueName,Offered,PreviousOffered,SLA_Rate,PreviousSLA,
 CAST(SLA_Rate-PreviousSLA AS decimal(8,4)) SLA_Change
FROM D ORDER BY QueueName,InteractionDate;

-- 3. Agent productivity and within-team ranking
SELECT a.AgentID,a.AgentName,a.TeamName,COUNT(i.InteractionID) AnsweredInteractions,
 CAST(AVG(1.0*(i.TalkSeconds+i.HoldSeconds+i.ACWSeconds)) AS decimal(10,2)) AHT_Seconds,
 CAST(AVG(i.QualityScore) AS decimal(6,2)) AvgQuality,
 DENSE_RANK() OVER(PARTITION BY a.TeamName ORDER BY AVG(i.QualityScore) DESC,
 AVG(1.0*(i.TalkSeconds+i.HoldSeconds+i.ACWSeconds))) TeamRank
FROM dbo.Agents a LEFT JOIN dbo.Interactions i ON i.AgentID=a.AgentID AND i.Status='Answered'
GROUP BY a.AgentID,a.AgentName,a.TeamName ORDER BY a.TeamName,TeamRank;

-- 4. Rolling 7 observed queue-days; use a calendar dimension for full calendar-day reporting
WITH D AS(
 SELECT *,SUM(Answered) OVER(PARTITION BY QueueID ORDER BY InteractionDate ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) Answered7D,
 SUM(CAST(SLA_Rate*Answered AS decimal(18,4))) OVER(PARTITION BY QueueID ORDER BY InteractionDate ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) WithinSLA7D
 FROM dbo.vw_DailyQueueKPI
)
SELECT InteractionDate,QueueName,Answered7D,
 CAST(WithinSLA7D/NULLIF(Answered7D,0) AS decimal(8,4)) WeightedSLA7D
FROM D ORDER BY QueueName,InteractionDate;

-- 5. Queue-days requiring attention
SELECT *,CASE WHEN SLA_Rate<0.80 THEN 'SLA below 80%' WHEN Abandon_Rate>=0.10 THEN 'High abandonment' ELSE 'Monitor' END AttentionReason
FROM dbo.vw_DailyQueueKPI WHERE SLA_Rate<0.80 OR Abandon_Rate>=0.10
ORDER BY InteractionDate,QueueName;
