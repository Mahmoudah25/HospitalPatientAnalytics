/* =============================================================================
   Hospital Patient Analytics | 06 - Analytical queries
   Target: Microsoft SQL Server 2016 SP1 or later (SSMS)
   ============================================================================= */
USE HospitalPatientAnalytics;
GO

-- Q1. Total number of registered patients
SELECT COUNT(*) AS TotalPatients,
       SUM(CASE WHEN IsActive = 1 THEN 1 ELSE 0 END) AS ActivePatients
FROM dbo.Patients;

-- Q2. Appointments per department (by the doctor's current department)
SELECT dp.DepartmentName, COUNT(a.AppointmentID) AS AppointmentCount
FROM dbo.Departments AS dp
LEFT JOIN dbo.Doctors AS d      ON d.DepartmentID = dp.DepartmentID
LEFT JOIN dbo.Appointments AS a ON a.DoctorID = d.DoctorID
GROUP BY dp.DepartmentID, dp.DepartmentName
ORDER BY AppointmentCount DESC, dp.DepartmentName;

-- Q3. Most frequently diagnosed conditions (top 10, ties included)
SELECT TOP (10) WITH TIES
       c.DiagnosisCode, c.DiagnosisName,
       COUNT(*) AS DiagnosisCount,
       COUNT(DISTINCT d.PatientID) AS DistinctPatients
FROM dbo.Diagnoses AS d
JOIN dbo.DiagnosisCodes AS c ON c.DiagnosisCode = d.DiagnosisCode
GROUP BY c.DiagnosisCode, c.DiagnosisName
ORDER BY DiagnosisCount DESC;

-- Q4. Appointments per doctor
SELECT d.DoctorID, CONCAT(d.FirstName, N' ', d.LastName) AS DoctorName, dp.DepartmentName,
       COUNT(a.AppointmentID) AS TotalAppointments,
       SUM(CASE WHEN a.AppointmentStatus = 'Completed' THEN 1 ELSE 0 END) AS CompletedAppointments
FROM dbo.Doctors AS d
JOIN dbo.Departments AS dp      ON dp.DepartmentID = d.DepartmentID
LEFT JOIN dbo.Appointments AS a ON a.DoctorID = d.DoctorID
GROUP BY d.DoctorID, d.FirstName, d.LastName, dp.DepartmentName
ORDER BY TotalAppointments DESC, d.DoctorID;

-- Q5. Average admission duration in days (discharged stays only)
SELECT COUNT(*) AS DischargedStays,
       CAST(AVG(DATEDIFF(MINUTE, AdmissionDate, DischargeDate) / 1440.0) AS DECIMAL(6,2)) AS AvgStayDays
FROM dbo.Admissions
WHERE DischargeDate IS NOT NULL;

-- Q6. Patients with multiple admissions
SELECT p.PatientID, CONCAT(p.FirstName, N' ', p.LastName) AS PatientName,
       COUNT(*) AS AdmissionCount,
       MIN(ad.AdmissionDate) AS FirstAdmission,
       MAX(ad.AdmissionDate) AS LatestAdmission
FROM dbo.Patients AS p
JOIN dbo.Admissions AS ad ON ad.PatientID = p.PatientID
GROUP BY p.PatientID, p.FirstName, p.LastName
HAVING COUNT(*) > 1
ORDER BY AdmissionCount DESC, p.PatientID;

-- Q7. Most frequently prescribed medications
SELECT TOP (10) WITH TIES
       m.MedicationID, m.MedicationName,
       COUNT(*) AS TimesPrescribed,
       SUM(pm.Quantity) AS TotalQuantity
FROM dbo.PrescriptionMedications AS pm
JOIN dbo.Medications AS m ON m.MedicationID = pm.MedicationID
GROUP BY m.MedicationID, m.MedicationName
ORDER BY TimesPrescribed DESC;

-- Q8. Monthly patient registrations, including months with none
WITH Months AS (
    SELECT DATEFROMPARTS(YEAR(MIN(RegistrationDate)), MONTH(MIN(RegistrationDate)), 1) AS MonthStart,
           MAX(RegistrationDate) AS LastDate
    FROM dbo.Patients
    UNION ALL
    SELECT DATEADD(MONTH, 1, MonthStart), LastDate
    FROM Months
    WHERE DATEADD(MONTH, 1, MonthStart) <= LastDate
)
SELECT m.MonthStart,
       COUNT(p.PatientID) AS NewPatients,
       SUM(COUNT(p.PatientID)) OVER (ORDER BY m.MonthStart ROWS UNBOUNDED PRECEDING) AS CumulativePatients
FROM Months AS m
LEFT JOIN dbo.Patients AS p
       ON p.RegistrationDate >= m.MonthStart
      AND p.RegistrationDate <  DATEADD(MONTH, 1, m.MonthStart)
GROUP BY m.MonthStart
ORDER BY m.MonthStart
OPTION (MAXRECURSION 1200);

-- Q9. Cancellation and no-show rates (denominator excludes still-Scheduled appointments)
SELECT COUNT(*) AS ResolvedAppointments,
       CAST(100.0 * SUM(CASE WHEN AppointmentStatus = 'Cancelled' THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0) AS DECIMAL(5,2)) AS CancellationRatePct,
       CAST(100.0 * SUM(CASE WHEN AppointmentStatus = 'NoShow'    THEN 1 ELSE 0 END) / NULLIF(COUNT(*), 0) AS DECIMAL(5,2)) AS NoShowRatePct
FROM dbo.Appointments
WHERE AppointmentStatus <> 'Scheduled';

-- Q10. Average appointments per patient (both definitions)
SELECT CAST(AVG(1.0 * x.Cnt) AS DECIMAL(6,2))              AS AvgPerRegisteredPatient,
       CAST(AVG(1.0 * NULLIF(x.Cnt, 0)) AS DECIMAL(6,2))   AS AvgPerPatientWithAppointments
FROM (SELECT p.PatientID, COUNT(a.AppointmentID) AS Cnt
      FROM dbo.Patients AS p
      LEFT JOIN dbo.Appointments AS a ON a.PatientID = p.PatientID
      GROUP BY p.PatientID) AS x;
GO
