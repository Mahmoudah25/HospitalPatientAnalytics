/* =============================================================================
   Hospital Patient Analytics | 07 - Validation: row counts and cross-table data quality (expect 0 violations)
   Target: Microsoft SQL Server 2016 SP1 or later (SSMS)
   ============================================================================= */
USE HospitalPatientAnalytics;
GO

SELECT t.name AS TableName, SUM(p.rows) AS TotalRows
FROM sys.tables AS t
JOIN sys.partitions AS p ON p.object_id = t.object_id AND p.index_id IN (0,1)
GROUP BY t.name
ORDER BY t.name;

SELECT CheckName, Violations
FROM (
    SELECT 'Appointment before patient registration' AS CheckName, COUNT(*) AS Violations
    FROM dbo.Appointments a JOIN dbo.Patients p ON p.PatientID = a.PatientID
    WHERE a.AppointmentDate < p.RegistrationDate
    UNION ALL
    SELECT 'Appointment before doctor hire date', COUNT(*)
    FROM dbo.Appointments a JOIN dbo.Doctors d ON d.DoctorID = a.DoctorID
    WHERE a.AppointmentDate < d.HireDate
    UNION ALL
    SELECT 'Diagnosis date before its medical record', COUNT(*)
    FROM dbo.Diagnoses d JOIN dbo.MedicalRecords r ON r.RecordID = d.RecordID
    WHERE d.DiagnosisDate < r.RecordDate
    UNION ALL
    SELECT 'Treatment starts before diagnosis', COUNT(*)
    FROM dbo.Treatments t JOIN dbo.Diagnoses d ON d.DiagnosisID = t.DiagnosisID
    WHERE t.StartDate < d.DiagnosisDate
    UNION ALL
    SELECT 'Completed lab test without result', COUNT(*)
    FROM dbo.LabTests t
    WHERE t.TestStatus = 'Completed'
      AND NOT EXISTS (SELECT 1 FROM dbo.LabResults r WHERE r.LabTestID = t.LabTestID)
    UNION ALL
    SELECT 'Prescription without medications', COUNT(*)
    FROM dbo.Prescriptions p
    WHERE NOT EXISTS (SELECT 1 FROM dbo.PrescriptionMedications m WHERE m.PrescriptionID = p.PrescriptionID)
) AS q;
GO
