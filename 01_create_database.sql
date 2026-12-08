/* =============================================================================
   Hospital Patient Analytics | 01 - Create database
   Target: Microsoft SQL Server 2016 SP1 or later (SSMS)
   ============================================================================= */
USE master;
GO

-- The script never drops an existing database, so medical history cannot be wiped by a re-run.
IF DB_ID(N'HospitalPatientAnalytics') IS NULL
    CREATE DATABASE HospitalPatientAnalytics;
GO

-- FULL recovery allows point-in-time restore. It requires scheduled LOG backups;
-- on a development machine without them, switch to SIMPLE.
ALTER DATABASE HospitalPatientAnalytics SET RECOVERY FULL;
GO

-- Readers (reporting, Pandas extracts) do not block writers.
ALTER DATABASE HospitalPatientAnalytics SET READ_COMMITTED_SNAPSHOT ON WITH ROLLBACK IMMEDIATE;
GO
