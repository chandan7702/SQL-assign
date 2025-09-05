
USE asql;

CREATE TABLE Patients (
  PatientID INT PRIMARY KEY AUTO_INCREMENT,
  Name VARCHAR(100) NOT NULL,
  DOB DATE,
  Gender ENUM('M', 'F', 'O'),
  ContactInfo VARCHAR(255)
);



INSERT INTO Patients (Name, DOB, Gender, ContactInfo) VALUES
('ganesh', '1985-07-15', 'M', 'ganesh@gmail.com, +91-9876543210'),
('Shiva', '1990-12-02', 'M', 'shiva@gmail.com, +91-9123456780'),
('Ramu', '1978-03-25', 'M', 'ramu@gmail.com, +91-9988776655'),
('Gita', '2001-11-10', 'F', 'gita@gmail.com, +91-9012345678'),
('Parvati', '2001-01-10', 'F', 'parvati@gmail.com, +91-9012334678');





SELECT * FROM Patients;



CREATE TABLE Doctors (
  DoctorID INT PRIMARY KEY AUTO_INCREMENT,
  Name VARCHAR(100) NOT NULL,
  Specialty VARCHAR(100),
  AvailableSlots INT NOT NULL DEFAULT 0
);

-- Insert into Doctors
INSERT INTO Doctors (Name, Specialty, AvailableSlots) VALUES
('Dr. Alice Johnson', 'Cardiologist', 5),
('Dr. Robert Wilson', 'Dermatologist', 3),
('Dr. Sarah Lee', 'Psychiatrist', 4),
('Dr. James Smith', 'Endocrinologist', 2);


CREATE TABLE Appointments (
  AppointmentID INT PRIMARY KEY AUTO_INCREMENT,
  PatientID INT,
  DoctorID INT,
  AppointmentDate DATETIME,
  Status ENUM('scheduled', 'completed', 'missed'),
  FOREIGN KEY (PatientID) REFERENCES Patients(PatientID),
  FOREIGN KEY (DoctorID) REFERENCES Doctors(DoctorID)
);


-- Insert into Appointments
INSERT INTO Appointments (PatientID, DoctorID, AppointmentDate, Status) VALUES
(1, 1, '2025-09-10 10:00:00', 'scheduled'),
(2, 2, '2025-09-11 11:30:00', 'completed'),
(3, 3, '2025-09-12 09:00:00', 'missed'),
(4, 1, '2025-09-13 14:00:00', 'scheduled');





CREATE TABLE Treatments (
  TreatmentID INT PRIMARY KEY AUTO_INCREMENT,
  AppointmentID INT,
  TreatmentType VARCHAR(100),
  Cost DECIMAL(10,2),
  Notes TEXT,
  FOREIGN KEY (AppointmentID) REFERENCES Appointments(AppointmentID)
);

-- Insert into Treatments
INSERT INTO Treatments (AppointmentID, TreatmentType, Cost, Notes) VALUES
(1, 'ECG', 1500.00, 'Normal ECG test'),
(2, 'Skin Biopsy', 3500.00, 'Biopsy from left arm'),
(4, 'Hormone Therapy', 5000.00, 'Monthly injectable therapy');




CREATE TABLE Billing (
  BillID INT PRIMARY KEY AUTO_INCREMENT,
  PatientID INT,
  TotalAmount DECIMAL(10,2) DEFAULT 0,
  PaymentStatus ENUM('unpaid', 'paid'),
  FOREIGN KEY (PatientID) REFERENCES Patients(PatientID)
);


-- Insert into Billing
INSERT INTO Billing (PatientID, TotalAmount, PaymentStatus) VALUES
(1, 1500.00, 'unpaid'),
(2, 3500.00, 'paid'),
(3, 0.00, 'unpaid'),
(4, 5000.00, 'unpaid');

CREATE TABLE Medications (
  MedicationID INT PRIMARY KEY AUTO_INCREMENT,
  TreatmentID INT,
  MedicationName VARCHAR(100),
  Dosage VARCHAR(100),
  FOREIGN KEY (TreatmentID) REFERENCES Treatments(TreatmentID)
);

SHOW TABLES;

SELECT * FROM Patients;
SELECT * FROM Doctors;
SELECT * FROM Appointments;
SELECT * FROM Treatments;
SELECT * FROM Billing;


  
-- BookAppointment procedure
DELIMITER //
CREATE PROCEDURE BookAppointment(IN p_PatientID INT, IN p_DoctorID INT, IN p_Date DATETIME)
BEGIN
  DECLARE slots INT;
 
  SELECT AvailableSlots INTO slots FROM Doctors WHERE DoctorID = p_DoctorID;
  IF slots > 0 THEN
    INSERT INTO Appointments(PatientID, DoctorID, AppointmentDate, Status)
      VALUES(p_PatientID, p_DoctorID, p_Date, 'scheduled');
    SELECT 'Appointment booked' AS Confirmation;
  ELSE
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Doctor not available';
  END IF;
END //
DELIMITER ;

CALL BookAppointment(2, 2, '2025-09-20 10:00:00');



DELIMITER //
CREATE PROCEDURE GenerateBill(IN p_PatientID INT)
BEGIN
  DECLARE total DECIMAL(10,2);
  SELECT IFNULL(SUM(Cost), 0) INTO total FROM Treatments
    JOIN Appointments USING(AppointmentID)
    WHERE Appointments.PatientID = p_PatientID;
  INSERT INTO Billing(PatientID, TotalAmount, PaymentStatus) VALUES
    (p_PatientID, total, 'unpaid');
END //
DELIMITER ;

CALL GenerateBill(1);

DELIMITER //
CREATE TRIGGER after_appointment_insert
AFTER INSERT ON Appointments
FOR EACH ROW
BEGIN
  UPDATE Doctors SET AvailableSlots = AvailableSlots - 1
    WHERE DoctorID = NEW.DoctorID;
END //
DELIMITER ;

select * from Treatments;

-- After inserting into Treatments, update patient's Billing
DELIMITER //
CREATE TRIGGER after_treatment_insert
AFTER INSERT ON Treatments
FOR EACH ROW
BEGIN
  UPDATE Billing SET TotalAmount = TotalAmount + NEW.Cost
    WHERE PatientID = (SELECT PatientID FROM Appointments WHERE AppointmentID = NEW.AppointmentID);
END //
DELIMITER ;


START TRANSACTION;
-- Example appointment and treatment flow
CALL BookAppointment(1, 2, NOW());
-- If successful, add treatment:
INSERT INTO Treatments(AppointmentID, TreatmentType, Cost, Notes) VALUES (LAST_INSERT_ID(), 'X-ray', 500, 'Chest X-ray');
-- If any step fails, use ROLLBACK; otherwise, COMMIT;
COMMIT;

SELECT a.AppointmentID, a.AppointmentDate, p.Name AS Patient, d.Name AS Doctor, a.Status
FROM Appointments a
  JOIN Patients p ON a.PatientID = p.PatientID
  JOIN Doctors d ON a.DoctorID = d.DoctorID;

SELECT p.Name, b.TotalAmount, b.PaymentStatus
FROM Billing b
  JOIN Patients p ON b.PatientID = p.PatientID;














CREATE TABLE MissedAppointmentLog (
  LogID INT PRIMARY KEY AUTO_INCREMENT,
  AppointmentID INT,
  MissedAt DATETIME DEFAULT CURRENT_TIMESTAMP
);


DELIMITER //
CREATE TRIGGER after_appointment_missed
AFTER UPDATE ON Appointments
FOR EACH ROW
BEGIN
  IF NEW.Status = 'missed' THEN
    INSERT INTO MissedAppointmentLog(AppointmentID) VALUES (NEW.AppointmentID);
  END IF;
END //
DELIMITER ;










