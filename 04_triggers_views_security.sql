/* =============================================================================
   Hospital Patient Analytics | 04 - Triggers, analytical views, security role
   Target: Microsoft SQL Server 2016 SP1 or later (SSMS)
   ============================================================================= */
USE HospitalPatientAnalytics;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;   -- required for filtered indexes (sqlcmd defaults to OFF)
GO

/* ---------- Triggers: only for rules that CHECK constraints cannot express - */
CREATE OR ALTER TRIGGER dbo.trg_Admissions_NoOverlap
ON dbo.Admissions AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1
               FROM inserted AS i
               JOIN dbo.Admissions AS a
                 ON a.PatientID = i.PatientID AND a.AdmissionID <> i.AdmissionID
               WHERE i.AdmissionDate < ISNULL(a.DischargeDate, '9999-12-31')
                 AND a.AdmissionDate < ISNULL(i.DischargeDate, '9999-12-31'))
        THROW 50001, 'A patient cannot have overlapping admissions.', 1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_LabResults_Validate
ON dbo.LabResults AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted AS i
               JOIN dbo.LabTests AS t ON t.LabTestID = i.LabTestID
               WHERE t.TestStatus <> 'Completed' OR i.ResultDate < t.TestDate)
        THROW 50002, 'Results require a Completed test and a ResultDate on or after TestDate.', 1;
END;
GO

CREATE OR ALTER TRIGGER dbo.trg_LabTests_Validate
ON dbo.LabTests AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF EXISTS (SELECT 1 FROM inserted AS i
               JOIN dbo.LabResults AS r ON r.LabTestID = i.LabTestID
               WHERE i.TestStatus <> 'Completed' OR r.ResultDate < i.TestDate)
        THROW 50003, 'A test with results must stay Completed and cannot be dated after its results.', 1;
END;
GO

/* ---------- Views ---------------------------------------------------------- */
CREATE OR ALTER VIEW dbo.vw_DiagnosisDetails
AS
SELECT d.DiagnosisID, d.PatientID, d.DoctorID, d.RecordID,
       c.DiagnosisName, d.DiagnosisCode, d.DiagnosisDate, d.Description
FROM dbo.Diagnoses AS d
JOIN dbo.DiagnosisCodes AS c ON c.DiagnosisCode = d.DiagnosisCode;
GO

/* No-show dataset: one row per attended or missed appointment.
   History features count only appointments dated BEFORE the booking date, so nothing
   unknown at booking time leaks into the features. */
CREATE OR ALTER VIEW dbo.vw_ML_AppointmentNoShow
AS
SELECT a.AppointmentID,
       a.PatientID,
       a.DoctorID,
       doc.DepartmentID,
       p.Gender,
       DATEDIFF(YEAR, p.DateOfBirth, a.AppointmentDate)
         - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, p.DateOfBirth, a.AppointmentDate), p.DateOfBirth) > a.AppointmentDate
                THEN 1 ELSE 0 END                          AS AgeAtAppointment,
       DATEDIFF(DAY, a.BookingDate, a.AppointmentDate)     AS LeadTimeDays,
       DATEDIFF(DAY, '19000101', a.AppointmentDate) % 7 + 1 AS DayOfWeekIso,   -- 1 = Monday
       DATEPART(HOUR, a.AppointmentTime)                   AS AppointmentHour,
       h.PriorVisits,
       h.PriorNoShows,
       CAST(CASE WHEN a.AppointmentStatus = 'NoShow' THEN 1 ELSE 0 END AS BIT) AS IsNoShow
FROM dbo.Appointments AS a
JOIN dbo.Patients AS p   ON p.PatientID = a.PatientID
JOIN dbo.Doctors  AS doc ON doc.DoctorID = a.DoctorID
CROSS APPLY (
    SELECT COUNT(*) AS PriorVisits,
           ISNULL(SUM(CASE WHEN x.AppointmentStatus = 'NoShow' THEN 1 ELSE 0 END), 0) AS PriorNoShows
    FROM dbo.Appointments AS x
    WHERE x.PatientID = a.PatientID
      AND x.AppointmentDate < a.BookingDate
      AND x.AppointmentStatus IN ('Completed','NoShow')
) AS h
WHERE a.AppointmentStatus IN ('Completed','NoShow');
GO

/* Readmission dataset: one row per discharged stay.
   ReadmittedWithin30Days is NULL when 30 days have not yet passed and no readmission
   has occurred (outcome unknown - exclude these rows from training). */
CREATE OR ALTER VIEW dbo.vw_ML_Readmission
AS
WITH Stays AS (
    SELECT AdmissionID, PatientID, DepartmentID, AdmissionDate, DischargeDate,
           LEAD(AdmissionDate) OVER (PARTITION BY PatientID ORDER BY AdmissionDate) AS NextAdmissionDate,
           ROW_NUMBER()        OVER (PARTITION BY PatientID ORDER BY AdmissionDate) - 1 AS PriorAdmissions
    FROM dbo.Admissions
)
SELECT s.AdmissionID,
       s.PatientID,
       s.DepartmentID,
       p.Gender,
       DATEDIFF(YEAR, p.DateOfBirth, s.AdmissionDate)
         - CASE WHEN DATEADD(YEAR, DATEDIFF(YEAR, p.DateOfBirth, s.AdmissionDate), p.DateOfBirth) > CAST(s.AdmissionDate AS DATE)
                THEN 1 ELSE 0 END                                          AS AgeAtAdmission,
       CAST(DATEDIFF(MINUTE, s.AdmissionDate, s.DischargeDate) / 1440.0 AS DECIMAL(7,2)) AS LengthOfStayDays,
       s.PriorAdmissions,
       (SELECT COUNT(*) FROM dbo.Diagnoses AS d
         WHERE d.PatientID = s.PatientID
           AND d.DiagnosisDate <= CAST(s.DischargeDate AS DATE))           AS DiagnosesToDischarge,
       CASE WHEN DATEDIFF(DAY, s.DischargeDate, s.NextAdmissionDate) <= 30 THEN 1
            WHEN s.NextAdmissionDate IS NOT NULL THEN 0
            WHEN DATEDIFF(DAY, s.DischargeDate, SYSDATETIME()) > 30 THEN 0
       END                                                                 AS ReadmittedWithin30Days
FROM Stays AS s
JOIN dbo.Patients AS p ON p.PatientID = s.PatientID
WHERE s.DischargeDate IS NOT NULL;
GO

/* ---------- Security: application users may not erase history -------------- */
IF DATABASE_PRINCIPAL_ID(N'ClinicalAppRole') IS NULL
    CREATE ROLE ClinicalAppRole;
GO
GRANT SELECT, INSERT, UPDATE ON SCHEMA::dbo TO ClinicalAppRole;
DENY DELETE ON SCHEMA::dbo TO ClinicalAppRole;
GO
