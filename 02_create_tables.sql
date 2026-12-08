/* =============================================================================
   Hospital Patient Analytics | 02 - Tables, primary keys, foreign keys, constraints
   Target: Microsoft SQL Server 2016 SP1 or later (SSMS)
   ============================================================================= */
USE HospitalPatientAnalytics;
GO
SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;   -- required for filtered indexes (sqlcmd defaults to OFF)
GO

/* Design rules used throughout
   - Every foreign key is ON DELETE NO ACTION: a parent with clinical history cannot be deleted.
     Patients, doctors and medications are retired with IsActive = 0 instead.
   - IDENTITY keys are never updated, so ON UPDATE NO ACTION. The one natural key
     (DiagnosisCode) uses ON UPDATE CASCADE.
   - NVARCHAR for text (supports Arabic and other non-Latin names).
*/

/* ---------- 1. Reference tables ------------------------------------------- */
CREATE TABLE dbo.Departments (
    DepartmentID    INT IDENTITY(1,1) NOT NULL,
    DepartmentName  NVARCHAR(100)     NOT NULL,
    Description     NVARCHAR(500)     NULL,
    Location        NVARCHAR(100)     NOT NULL,
    CONSTRAINT PK_Departments PRIMARY KEY (DepartmentID),
    CONSTRAINT UQ_Departments_Name UNIQUE (DepartmentName)
);

-- Added for 3NF: DiagnosisName depends on DiagnosisCode, not on DiagnosisID.
CREATE TABLE dbo.DiagnosisCodes (
    DiagnosisCode   VARCHAR(10)       NOT NULL,   -- ICD-10 style
    DiagnosisName   NVARCHAR(200)     NOT NULL,
    CONSTRAINT PK_DiagnosisCodes PRIMARY KEY (DiagnosisCode),
    CONSTRAINT UQ_DiagnosisCodes_Name UNIQUE (DiagnosisName),
    CONSTRAINT CK_DiagnosisCodes_Format CHECK (DiagnosisCode LIKE '[A-Z][0-9][0-9]%')
);

CREATE TABLE dbo.Medications (
    MedicationID    INT IDENTITY(1,1) NOT NULL,
    MedicationName  NVARCHAR(150)     NOT NULL,   -- includes strength
    Description     NVARCHAR(500)     NULL,
    Manufacturer    NVARCHAR(150)     NOT NULL,
    UnitPrice       DECIMAL(10,2)     NOT NULL,   -- current list price
    IsActive        BIT               NOT NULL CONSTRAINT DF_Medications_IsActive DEFAULT (1),
    CONSTRAINT PK_Medications PRIMARY KEY (MedicationID),
    CONSTRAINT UQ_Medications_Name_Maker UNIQUE (MedicationName, Manufacturer),
    CONSTRAINT CK_Medications_UnitPrice CHECK (UnitPrice >= 0)
);

/* ---------- 2. People ------------------------------------------------------ */
CREATE TABLE dbo.Patients (
    PatientID        INT IDENTITY(1,1) NOT NULL,
    FirstName        NVARCHAR(50)      NOT NULL,
    LastName         NVARCHAR(50)      NOT NULL,
    DateOfBirth      DATE              NOT NULL,   -- age is derived, never stored
    Gender           VARCHAR(10)       NOT NULL,
    PhoneNumber      VARCHAR(20)       NOT NULL,
    Email            NVARCHAR(254)     NULL,
    Address          NVARCHAR(250)     NULL,
    BloodType        VARCHAR(3)        NULL,       -- NULL = not yet typed
    RegistrationDate DATE              NOT NULL CONSTRAINT DF_Patients_RegDate DEFAULT (CAST(SYSDATETIME() AS DATE)),
    IsActive         BIT               NOT NULL CONSTRAINT DF_Patients_IsActive DEFAULT (1),
    CONSTRAINT PK_Patients PRIMARY KEY (PatientID),
    CONSTRAINT UQ_Patients_Identity UNIQUE (FirstName, LastName, DateOfBirth, PhoneNumber),
    CONSTRAINT CK_Patients_Gender CHECK (Gender IN ('Male','Female','Unknown')),
    CONSTRAINT CK_Patients_BloodType CHECK (BloodType IN ('A+','A-','B+','B-','AB+','AB-','O+','O-')),
    CONSTRAINT CK_Patients_DOB CHECK (DateOfBirth >= '1900-01-01' AND DateOfBirth <= CAST(SYSDATETIME() AS DATE)),
    CONSTRAINT CK_Patients_RegDate CHECK (RegistrationDate >= DateOfBirth AND RegistrationDate <= CAST(SYSDATETIME() AS DATE)),
    CONSTRAINT CK_Patients_Email CHECK (Email LIKE N'%_@_%._%')
);

CREATE TABLE dbo.Doctors (
    DoctorID        INT IDENTITY(1,1) NOT NULL,
    FirstName       NVARCHAR(50)      NOT NULL,
    LastName        NVARCHAR(50)      NOT NULL,
    Email           NVARCHAR(254)     NOT NULL,
    PhoneNumber     VARCHAR(20)       NOT NULL,
    Specialization  NVARCHAR(100)     NOT NULL,
    DepartmentID    INT               NOT NULL,
    HireDate        DATE              NOT NULL,
    IsActive        BIT               NOT NULL CONSTRAINT DF_Doctors_IsActive DEFAULT (1),
    CONSTRAINT PK_Doctors PRIMARY KEY (DoctorID),
    CONSTRAINT UQ_Doctors_Email UNIQUE (Email),
    CONSTRAINT FK_Doctors_Departments FOREIGN KEY (DepartmentID) REFERENCES dbo.Departments (DepartmentID),
    CONSTRAINT CK_Doctors_HireDate CHECK (HireDate >= '1950-01-01'),
    CONSTRAINT CK_Doctors_Email CHECK (Email LIKE N'%_@_%._%')
);

/* ---------- 3. Encounters -------------------------------------------------- */
CREATE TABLE dbo.Appointments (
    AppointmentID     INT IDENTITY(1,1) NOT NULL,
    PatientID         INT               NOT NULL,
    DoctorID          INT               NOT NULL,
    BookingDate       DATE              NOT NULL CONSTRAINT DF_Appointments_Booking DEFAULT (CAST(SYSDATETIME() AS DATE)),  -- gives lead time for no-show analysis
    AppointmentDate   DATE              NOT NULL,
    AppointmentTime   TIME(0)           NOT NULL,
    AppointmentStatus VARCHAR(10)       NOT NULL CONSTRAINT DF_Appointments_Status DEFAULT ('Scheduled'),
    Reason            NVARCHAR(250)     NOT NULL,
    Notes             NVARCHAR(1000)    NULL,
    CONSTRAINT PK_Appointments PRIMARY KEY (AppointmentID),
    CONSTRAINT FK_Appointments_Patients FOREIGN KEY (PatientID) REFERENCES dbo.Patients (PatientID),
    CONSTRAINT FK_Appointments_Doctors FOREIGN KEY (DoctorID) REFERENCES dbo.Doctors (DoctorID),
    CONSTRAINT CK_Appointments_Status CHECK (AppointmentStatus IN ('Scheduled','Completed','Cancelled','NoShow')),
    CONSTRAINT CK_Appointments_Booking CHECK (BookingDate <= AppointmentDate),
    -- A future visit cannot already be completed or missed.
    CONSTRAINT CK_Appointments_Outcome CHECK (AppointmentStatus IN ('Scheduled','Cancelled') OR AppointmentDate <= CAST(SYSDATETIME() AS DATE))
);

CREATE TABLE dbo.MedicalRecords (
    RecordID        INT IDENTITY(1,1) NOT NULL,
    PatientID       INT               NOT NULL,
    DoctorID        INT               NOT NULL,
    RecordDate      DATE              NOT NULL CONSTRAINT DF_MedicalRecords_Date DEFAULT (CAST(SYSDATETIME() AS DATE)),
    MedicalHistory  NVARCHAR(MAX)     NULL,
    Allergies       NVARCHAR(500)     NULL,        -- free-text snapshot at the time of the record
    Notes           NVARCHAR(MAX)     NULL,
    CONSTRAINT PK_MedicalRecords PRIMARY KEY (RecordID),
    CONSTRAINT UQ_MedicalRecords_Visit UNIQUE (PatientID, DoctorID, RecordDate),
    CONSTRAINT UQ_MedicalRecords_Record_Patient UNIQUE (RecordID, PatientID),  -- target of composite FK below
    CONSTRAINT FK_MedicalRecords_Patients FOREIGN KEY (PatientID) REFERENCES dbo.Patients (PatientID),
    CONSTRAINT FK_MedicalRecords_Doctors FOREIGN KEY (DoctorID) REFERENCES dbo.Doctors (DoctorID),
    CONSTRAINT CK_MedicalRecords_Date CHECK (RecordDate <= CAST(SYSDATETIME() AS DATE))
);

CREATE TABLE dbo.Diagnoses (
    DiagnosisID     INT IDENTITY(1,1) NOT NULL,
    PatientID       INT               NOT NULL,
    DoctorID        INT               NOT NULL,
    RecordID        INT               NOT NULL,
    DiagnosisCode   VARCHAR(10)       NOT NULL,
    DiagnosisDate   DATE              NOT NULL CONSTRAINT DF_Diagnoses_Date DEFAULT (CAST(SYSDATETIME() AS DATE)),
    Description     NVARCHAR(1000)    NULL,
    CONSTRAINT PK_Diagnoses PRIMARY KEY (DiagnosisID),
    CONSTRAINT UQ_Diagnoses_Record_Code UNIQUE (RecordID, DiagnosisCode),
    CONSTRAINT FK_Diagnoses_Patients FOREIGN KEY (PatientID) REFERENCES dbo.Patients (PatientID),
    CONSTRAINT FK_Diagnoses_Doctors FOREIGN KEY (DoctorID) REFERENCES dbo.Doctors (DoctorID),
    -- PatientID is kept as required; the composite FK guarantees it matches the record's patient.
    CONSTRAINT FK_Diagnoses_MedicalRecords FOREIGN KEY (RecordID, PatientID) REFERENCES dbo.MedicalRecords (RecordID, PatientID),
    CONSTRAINT FK_Diagnoses_DiagnosisCodes FOREIGN KEY (DiagnosisCode) REFERENCES dbo.DiagnosisCodes (DiagnosisCode) ON UPDATE CASCADE,
    CONSTRAINT CK_Diagnoses_Date CHECK (DiagnosisDate <= CAST(SYSDATETIME() AS DATE))
);

CREATE TABLE dbo.Treatments (
    TreatmentID     INT IDENTITY(1,1) NOT NULL,
    DiagnosisID     INT               NOT NULL,    -- patient is derived through the diagnosis
    DoctorID        INT               NOT NULL,
    TreatmentName   NVARCHAR(150)     NOT NULL,
    Description     NVARCHAR(1000)    NULL,
    StartDate       DATE              NOT NULL,
    EndDate         DATE              NULL,
    TreatmentStatus VARCHAR(12)       NOT NULL CONSTRAINT DF_Treatments_Status DEFAULT ('Planned'),
    CONSTRAINT PK_Treatments PRIMARY KEY (TreatmentID),
    CONSTRAINT UQ_Treatments_Course UNIQUE (DiagnosisID, TreatmentName, StartDate),
    CONSTRAINT FK_Treatments_Diagnoses FOREIGN KEY (DiagnosisID) REFERENCES dbo.Diagnoses (DiagnosisID),
    CONSTRAINT FK_Treatments_Doctors FOREIGN KEY (DoctorID) REFERENCES dbo.Doctors (DoctorID),
    CONSTRAINT CK_Treatments_Status CHECK (TreatmentStatus IN ('Planned','Active','Completed','Discontinued')),
    CONSTRAINT CK_Treatments_Dates CHECK (EndDate IS NULL OR EndDate >= StartDate),
    CONSTRAINT CK_Treatments_Closed CHECK (TreatmentStatus IN ('Planned','Active') OR EndDate IS NOT NULL)
);

/* ---------- 4. Prescriptions (many-to-many with Medications) --------------- */
CREATE TABLE dbo.Prescriptions (
    PrescriptionID   INT IDENTITY(1,1) NOT NULL,
    PatientID        INT               NOT NULL,
    DoctorID         INT               NOT NULL,
    PrescriptionDate DATE              NOT NULL CONSTRAINT DF_Prescriptions_Date DEFAULT (CAST(SYSDATETIME() AS DATE)),
    Notes            NVARCHAR(1000)    NULL,
    CONSTRAINT PK_Prescriptions PRIMARY KEY (PrescriptionID),
    CONSTRAINT UQ_Prescriptions_Visit UNIQUE (PatientID, DoctorID, PrescriptionDate),
    CONSTRAINT FK_Prescriptions_Patients FOREIGN KEY (PatientID) REFERENCES dbo.Patients (PatientID),
    CONSTRAINT FK_Prescriptions_Doctors FOREIGN KEY (DoctorID) REFERENCES dbo.Doctors (DoctorID),
    CONSTRAINT CK_Prescriptions_Date CHECK (PrescriptionDate <= CAST(SYSDATETIME() AS DATE))
);

CREATE TABLE dbo.PrescriptionMedications (
    PrescriptionID  INT               NOT NULL,
    MedicationID    INT               NOT NULL,
    Dosage          NVARCHAR(50)      NOT NULL,
    Frequency       NVARCHAR(50)      NOT NULL,
    DurationDays    SMALLINT          NOT NULL,
    Quantity        SMALLINT          NOT NULL,
    UnitPrice       DECIMAL(10,2)     NOT NULL,    -- price at prescribing time (history survives price changes)
    CONSTRAINT PK_PrescriptionMedications PRIMARY KEY (PrescriptionID, MedicationID),
    CONSTRAINT FK_PrescriptionMedications_Prescriptions FOREIGN KEY (PrescriptionID) REFERENCES dbo.Prescriptions (PrescriptionID),
    CONSTRAINT FK_PrescriptionMedications_Medications FOREIGN KEY (MedicationID) REFERENCES dbo.Medications (MedicationID),
    CONSTRAINT CK_PrescriptionMedications_Duration CHECK (DurationDays BETWEEN 1 AND 365),
    CONSTRAINT CK_PrescriptionMedications_Quantity CHECK (Quantity > 0),
    CONSTRAINT CK_PrescriptionMedications_Price CHECK (UnitPrice >= 0)
);

/* ---------- 5. Laboratory -------------------------------------------------- */
CREATE TABLE dbo.LabTests (
    LabTestID       INT IDENTITY(1,1) NOT NULL,
    PatientID       INT               NOT NULL,
    DoctorID        INT               NOT NULL,    -- ordering doctor
    TestName        NVARCHAR(150)     NOT NULL,
    TestDate        DATE              NOT NULL CONSTRAINT DF_LabTests_Date DEFAULT (CAST(SYSDATETIME() AS DATE)),
    TestStatus      VARCHAR(10)       NOT NULL CONSTRAINT DF_LabTests_Status DEFAULT ('Ordered'),
    CONSTRAINT PK_LabTests PRIMARY KEY (LabTestID),
    CONSTRAINT UQ_LabTests_Order UNIQUE (PatientID, TestName, TestDate),
    CONSTRAINT FK_LabTests_Patients FOREIGN KEY (PatientID) REFERENCES dbo.Patients (PatientID),
    CONSTRAINT FK_LabTests_Doctors FOREIGN KEY (DoctorID) REFERENCES dbo.Doctors (DoctorID),
    CONSTRAINT CK_LabTests_Status CHECK (TestStatus IN ('Ordered','InProgress','Completed','Cancelled'))
);

CREATE TABLE dbo.LabResults (
    LabResultID     INT IDENTITY(1,1) NOT NULL,
    LabTestID       INT               NOT NULL,
    ParameterName   NVARCHAR(100)     NOT NULL,    -- added: one test (panel) can return several values
    ResultValue     NVARCHAR(50)      NOT NULL,    -- text so that 'Negative' is storable
    ResultNumeric   AS TRY_CONVERT(DECIMAL(12,3), ResultValue),  -- ready for analysis
    Unit            NVARCHAR(30)      NULL,
    ReferenceRange  NVARCHAR(50)      NULL,        -- snapshot of the range used for this result
    ResultDate      DATE              NOT NULL CONSTRAINT DF_LabResults_Date DEFAULT (CAST(SYSDATETIME() AS DATE)),
    Notes           NVARCHAR(1000)    NULL,
    CONSTRAINT PK_LabResults PRIMARY KEY (LabResultID),
    CONSTRAINT UQ_LabResults_Parameter UNIQUE (LabTestID, ParameterName),
    CONSTRAINT FK_LabResults_LabTests FOREIGN KEY (LabTestID) REFERENCES dbo.LabTests (LabTestID),
    CONSTRAINT CK_LabResults_Date CHECK (ResultDate <= CAST(SYSDATETIME() AS DATE))
);

/* ---------- 6. Admissions -------------------------------------------------- */
CREATE TABLE dbo.Admissions (
    AdmissionID     INT IDENTITY(1,1) NOT NULL,
    PatientID       INT               NOT NULL,
    DepartmentID    INT               NOT NULL,
    AdmissionDate   DATETIME2(0)      NOT NULL CONSTRAINT DF_Admissions_Date DEFAULT (SYSDATETIME()),
    DischargeDate   DATETIME2(0)      NULL,
    AdmissionReason NVARCHAR(250)     NOT NULL,
    AdmissionStatus VARCHAR(10)       NOT NULL CONSTRAINT DF_Admissions_Status DEFAULT ('Admitted'),
    CONSTRAINT PK_Admissions PRIMARY KEY (AdmissionID),
    CONSTRAINT UQ_Admissions_Patient_Date UNIQUE (PatientID, AdmissionDate),
    CONSTRAINT FK_Admissions_Patients FOREIGN KEY (PatientID) REFERENCES dbo.Patients (PatientID),
    CONSTRAINT FK_Admissions_Departments FOREIGN KEY (DepartmentID) REFERENCES dbo.Departments (DepartmentID),
    CONSTRAINT CK_Admissions_Dates CHECK (DischargeDate IS NULL OR DischargeDate > AdmissionDate),
    CONSTRAINT CK_Admissions_Status CHECK (
        (AdmissionStatus = 'Admitted'   AND DischargeDate IS NULL) OR
        (AdmissionStatus = 'Discharged' AND DischargeDate IS NOT NULL))
);
GO
