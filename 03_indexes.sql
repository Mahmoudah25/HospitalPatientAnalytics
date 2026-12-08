/* =============================================================================
   Hospital Patient Analytics | 03 - Indexes
   Target: Microsoft SQL Server 2016 SP1 or later (SSMS)
   ============================================================================= */
USE HospitalPatientAnalytics;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;   -- required for filtered indexes (sqlcmd defaults to OFF)
GO

/* Primary keys and UNIQUE constraints already create indexes, so columns that lead one of
   those (for example Appointments' patient slot below) are not indexed twice. */

/* ---------- Business rules enforced by filtered unique indexes ------------- */
CREATE UNIQUE INDEX UX_Appointments_DoctorSlot
    ON dbo.Appointments (DoctorID, AppointmentDate, AppointmentTime) WHERE AppointmentStatus <> 'Cancelled';
CREATE UNIQUE INDEX UX_Appointments_PatientSlot
    ON dbo.Appointments (PatientID, AppointmentDate, AppointmentTime) WHERE AppointmentStatus <> 'Cancelled';
CREATE UNIQUE INDEX UX_Admissions_OneOpenStay
    ON dbo.Admissions (PatientID) WHERE DischargeDate IS NULL;
CREATE UNIQUE INDEX UX_Patients_Email
    ON dbo.Patients (Email) WHERE Email IS NOT NULL;

/* ---------- Foreign key and query indexes ---------------------------------- */
CREATE INDEX IX_Patients_Name             ON dbo.Patients (LastName, FirstName);
CREATE INDEX IX_Patients_RegistrationDate ON dbo.Patients (RegistrationDate);
CREATE INDEX IX_Doctors_DepartmentID      ON dbo.Doctors (DepartmentID);
-- Unfiltered: the filtered slot indexes cannot serve queries that include cancelled rows.
CREATE INDEX IX_Appointments_PatientID    ON dbo.Appointments (PatientID, AppointmentDate) INCLUDE (AppointmentStatus);
CREATE INDEX IX_Appointments_DoctorID     ON dbo.Appointments (DoctorID, AppointmentDate) INCLUDE (AppointmentStatus);
CREATE INDEX IX_Appointments_Date_Status  ON dbo.Appointments (AppointmentDate, AppointmentStatus);
CREATE INDEX IX_MedicalRecords_DoctorID   ON dbo.MedicalRecords (DoctorID);
CREATE INDEX IX_Diagnoses_PatientID       ON dbo.Diagnoses (PatientID, DiagnosisDate);
CREATE INDEX IX_Diagnoses_DoctorID        ON dbo.Diagnoses (DoctorID);
CREATE INDEX IX_Diagnoses_Code            ON dbo.Diagnoses (DiagnosisCode) INCLUDE (PatientID);
CREATE INDEX IX_Treatments_DoctorID       ON dbo.Treatments (DoctorID);
CREATE INDEX IX_Prescriptions_DoctorID    ON dbo.Prescriptions (DoctorID);
CREATE INDEX IX_PrescriptionMedications_MedicationID ON dbo.PrescriptionMedications (MedicationID) INCLUDE (Quantity);
CREATE INDEX IX_LabTests_DoctorID         ON dbo.LabTests (DoctorID);
CREATE INDEX IX_LabTests_Date_Status      ON dbo.LabTests (TestDate, TestStatus);
CREATE INDEX IX_Admissions_DepartmentID   ON dbo.Admissions (DepartmentID, AdmissionDate);
CREATE INDEX IX_Admissions_AdmissionDate  ON dbo.Admissions (AdmissionDate) INCLUDE (DischargeDate);
GO
