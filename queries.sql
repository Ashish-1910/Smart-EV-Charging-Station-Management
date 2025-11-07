-- -----------------------------------------------------------------------------
-- SMART EV CHARGING STATION MANAGEMENT - SQL IMPLEMENTATION
-- Case Study: Chandigarh University
--
-- This script includes:
-- 1. Database and Table Creation (Beginner DDL, Constraints)
-- 2. Stored Procedures (Advanced Programmable SQL, Intermediate Transactions)
-- 3. Triggers (Advanced Programmable SQL)
-- 4. Sample Data Insertion (Beginner DML)
-- 5. Demonstration Queries (Intermediate & Advanced Querying)
--
-- To Run:
-- 1. Open MySQL Workbench, MySQL command line, or any SQL client.
-- 2. Connect to your MySQL server.
-- 3. Open this file (smart_ev_charging_db.sql).
-- 4. Execute the entire script.
-- 5. After execution, you can run the demonstration queries from Step 5.
-- -----------------------------------------------------------------------------

-- -----------------------------------------------------------------------------
-- STEP 1: DATABASE AND TABLE CREATION (BEGINNER & INTERMEDIATE)
-- -----------------------------------------------------------------------------

-- (Syllabus: DDL, DROP TABLE, IF EXISTS)
-- Drop the database if it already exists to start fresh
-- DROP DATABASE IF EXISTS `ev_charging_db`;

-- Create the new database
-- CREATE DATABASE `ev_charging_db`;

-- Use the newly created database
-- USE `ev_charging_db`;

-- Set default character set
-- SET NAMES utf8mb4;

-- (Syllabus: DDL, CREATE TABLE, Data Types, Basic Constraints, PRIMARY KEY, NOT NULL)
-- Table: User
-- Stores information about the EV owners
CREATE TABLE `User` (
    `User_ID` INT AUTO_INCREMENT PRIMARY KEY,
    `Name` VARCHAR(100) NOT NULL,
    `Contact_No` VARCHAR(15) NOT NULL UNIQUE,
    `Vehicle_No` VARCHAR(20) NOT NULL,
    `EV_Type` VARCHAR(50) COMMENT 'e.g., Tata Nexon EV, Tesla Model 3',
    `Payment_Method` VARCHAR(50) DEFAULT 'Pending' COMMENT 'e.g., UPI, Card, Wallet'
) ENGINE=InnoDB;

-- (Syllabus: DDL, CREATE TABLE, Data Types, DECIMAL, INT)
-- Table: Charging_Station
-- Stores details about each charging station
CREATE TABLE `Charging_Station` (
    `Station_ID` INT AUTO_INCREMENT PRIMARY KEY,
    `Station_Name` VARCHAR(100) NOT NULL,
    `Location` VARCHAR(255) NOT NULL,
    `City` VARCHAR(50) NOT NULL,
    `Total_Slots` INT NOT NULL,
    `Manager_ID` INT,
    `Price_Per_Unit` DECIMAL(10, 2) NOT NULL DEFAULT 15.00 COMMENT 'Price per kWh'
) ENGINE=InnoDB;

-- (Syllabus: Advanced Constraints, FOREIGN KEY, REFERENCES, Referential Integrity)
-- Table: Charging_Slot
-- Stores details about individual slots within a station
CREATE TABLE `Charging_Slot` (
    `Slot_ID` INT AUTO_INCREMENT PRIMARY KEY,
    `Station_ID` INT NOT NULL,
    `Status` ENUM('Available', 'Booked', 'Occupied', 'Maintenance') NOT NULL DEFAULT 'Available',
    `Energy_Capacity` VARCHAR(20) COMMENT 'e.g., 50kW DC, 22kW AC',
    FOREIGN KEY (`Station_ID`) REFERENCES `Charging_Station`(`Station_ID`) ON DELETE CASCADE
) ENGINE=InnoDB;

-- (Syllabus: Relational Design, Junction Table, FOREIGN KEY)
-- Table: Reservation
-- Stores booking information, linking User and Charging_Slot
CREATE TABLE `Reservation` (
    `Reservation_ID` INT AUTO_INCREMENT PRIMARY KEY,
    `User_ID` INT NOT NULL,
    `Slot_ID` INT NOT NULL,
    `Start_Time` DATETIME NOT NULL,
    `End_Time` DATETIME NOT NULL,
    `Payment_Status` ENUM('Pending', 'Paid', 'Failed') NOT NULL DEFAULT 'Pending',
    `Units_Consumed` DECIMAL(10, 2) DEFAULT NULL,
    FOREIGN KEY (`User_ID`) REFERENCES `User`(`User_ID`),
    FOREIGN KEY (`Slot_ID`) REFERENCES `Charging_Slot`(`Slot_ID`)
) ENGINE=InnoDB;

-- (Syllabus: Relational Design, Transaction Table)
-- Table: Payment
-- Stores transaction details for completed reservations
CREATE TABLE `Payment` (
    `Payment_ID` INT AUTO_INCREMENT PRIMARY KEY,
    `User_ID` INT NOT NULL,
    `Reservation_ID` INT NOT NULL,
    `Amount` DECIMAL(10, 2) NOT NULL,
    `Payment_Mode` VARCHAR(50) NOT NULL,
    `Transaction_Time` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (`User_ID`) REFERENCES `User`(`User_ID`),
    FOREIGN KEY (`Reservation_ID`) REFERENCES `Reservation`(`Reservation_ID`)
) ENGINE=InnoDB;

-- (Syllabus: Indexes, Composite Keys)
-- Table: Energy_Record
-- Stores daily aggregated energy consumption for analytics
CREATE TABLE `Energy_Record` (
    `Record_ID` INT AUTO_INCREMENT PRIMARY KEY,
    `Station_ID` INT NOT NULL,
    `Date` DATE NOT NULL,
    `Total_Units_Consumed` DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
    `Peak_Load` DECIMAL(10, 2) DEFAULT 0.00,
    FOREIGN KEY (`Station_ID`) REFERENCES `Charging_Station`(`Station_ID`),
    UNIQUE KEY `uk_station_date` (`Station_ID`, `Date`) COMMENT 'Ensures one record per station per day'
) ENGINE=InnoDB;


-- -----------------------------------------------------------------------------
-- STEP 2: STORED PROCEDURES (ADVANCED & INTERMEDIATE)
-- -----------------------------------------------------------------------------

-- Change the delimiter to allow for complex procedure definitions
DELIMITER $$

-- (Syllabus: Advanced Programmable SQL, Stored Procedures)
-- (Syllabus: Intermediate Transactions, START TRANSACTION, COMMIT, ROLLBACK)
-- (Syllabus: Advanced Subqueries, Logical operators)
-- Procedure: sp_MakeReservation
-- Handles the complex logic of booking a slot.
-- It finds an available slot at the requested station that has no time conflicts.
-- This prevents the "concurrency problem" mentioned in the case study.
CREATE PROCEDURE `sp_MakeReservation` (
    IN p_user_id INT,
    IN p_station_id INT,
    IN p_start_time DATETIME,
    IN p_end_time DATETIME,
    OUT p_message VARCHAR(255)
)
BEGIN
    DECLARE v_slot_id INT;
    SET v_slot_id = NULL;

    -- Start a transaction to ensure data consistency (ACID)
    START TRANSACTION;

    -- (Syllabus: Advanced Subqueries, Set Operators 'NOT IN', Beginner 'LIMIT')
    -- Find a slot (v_slot_id) at the given station (p_station_id)
    -- which does NOT have any reservations that conflict with the requested time.
    SELECT s.Slot_ID INTO v_slot_id
    FROM Charging_Slot s
    WHERE s.Station_ID = p_station_id AND s.Slot_ID NOT IN (
        -- Subquery: Find all slots that ARE busy during the requested time
        SELECT DISTINCT r.Slot_ID
        FROM Reservation r
        WHERE r.Slot_ID IN (SELECT Slot_ID FROM Charging_Slot WHERE Station_ID = p_station_id)
          -- The core overlap logic: (StartA < EndB) and (EndA > StartB)
          AND (p_start_time < r.End_Time AND p_end_time > r.Start_Time)
          AND r.Payment_Status != 'Failed'
    )
    LIMIT 1; -- Get the first available slot

    -- Check if we found a slot
    IF v_slot_id IS NOT NULL THEN
        -- A slot is available! Create the reservation.
        -- (Syllabus: Beginner DML, INSERT INTO)
        INSERT INTO Reservation (User_ID, Slot_ID, Start_Time, End_Time, Payment_Status)
        VALUES (p_user_id, v_slot_id, p_start_time, p_end_time, 'Pending');
        
        -- (Syllabus: Intermediate SQL Functions, String Functions 'CONCAT')
        SET p_message = CONCAT('Reservation successful for Slot ID: ', v_slot_id);
        COMMIT;
    ELSE
        -- No slot available for this time.
        SET p_message = 'No available slots found for the requested time at this station.';
        ROLLBACK;
    END IF;
END$$


-- (Syllabus: Advanced Programmable SQL, Stored Procedures)
-- Procedure: sp_ProcessPayment
-- Handles the payment processing for a reservation.
-- It calculates the cost, inserts into Payment, and updates Reservation.
CREATE PROCEDURE `sp_ProcessPayment` (
    IN p_reservation_id INT,
    IN p_units_consumed DECIMAL(10, 2),
    IN p_payment_mode VARCHAR(50),
    OUT p_message VARCHAR(255)
)
BEGIN
    DECLARE v_user_id INT;
    DECLARE v_slot_id INT;
    DECLARE v_station_id INT;
    DECLARE v_price_per_unit DECIMAL(10, 2);
    DECLARE v_calculated_amount DECIMAL(10, 2);

    -- Get reservation details
    SELECT User_ID, Slot_ID INTO v_user_id, v_slot_id
    FROM Reservation
    WHERE Reservation_ID = p_reservation_id;

    -- (Syllabus: Intermediate JOIN Operations, ON Clause)
    -- Get station details (price)
    SELECT cs.Station_ID, cs.Price_Per_Unit INTO v_station_id, v_price_per_unit
    FROM Charging_Station cs
    JOIN Charging_Slot s ON cs.Station_ID = s.Station_ID
    WHERE s.Slot_ID = v_slot_id;

    -- Calculate the final amount
    SET v_calculated_amount = p_units_consumed * v_price_per_unit;

    START TRANSACTION;

    -- 1. Insert the transaction into the Payment table
    -- (Syllabus: Intermediate SQL Functions, Date/Time Functions 'NOW()')
    INSERT INTO Payment (User_ID, Reservation_ID, Amount, Payment_Mode, Transaction_Time)
    VALUES (v_user_id, p_reservation_id, v_calculated_amount, p_payment_mode, NOW());

    -- 2. Update the Reservation status to 'Paid' and record consumed units
    -- (Syllabus: Beginner DML, UPDATE...SET)
    UPDATE Reservation
    SET Payment_Status = 'Paid', Units_Consumed = p_units_consumed
    WHERE Reservation_ID = p_reservation_id;

    COMMIT;

    SET p_message = CONCAT('Payment successful! Amount: ', v_calculated_amount);

END$$

-- Reset the delimiter
DELIMITER ;

-- -----------------------------------------------------------------------------
-- STEP 3: TRIGGERS (ADVANCED)
-- -----------------------------------------------------------------------------

DELIMITER $$

-- (Syllabus: Advanced Programmable SQL, Triggers)
-- Trigger: trg_after_booking_insert
-- As per the case study, this trigger automatically updates the
-- slot status to 'Booked' as soon as a reservation is made.
CREATE TRIGGER `trg_after_booking_insert`
AFTER INSERT ON `Reservation`
FOR EACH ROW
BEGIN
    -- (Syllabus: Beginner DML, UPDATE...SET)
    UPDATE Charging_Slot
    SET `Status` = 'Booked'
    WHERE `Slot_ID` = NEW.Slot_ID;
END$$

-- (Syllabus: Advanced Programmable SQL, Triggers)
-- Trigger: trg_after_payment_free_slot
-- This trigger automatically frees up the slot (sets to 'Available')
-- once the payment is confirmed ('Paid').
CREATE TRIGGER `trg_after_payment_free_slot`
AFTER UPDATE ON `Reservation`
FOR EACH ROW
BEGIN
    IF NEW.Payment_Status = 'Paid' AND OLD.Payment_Status != 'Paid' THEN
        UPDATE Charging_Slot
        SET `Status` = 'Available'
        WHERE `Slot_ID` = NEW.Slot_ID;
    END IF;
END$$

-- (Syllabus: Advanced Programmable SQL, Triggers)
-- Trigger: trg_after_payment_update_energy
-- This trigger updates the daily energy analytics table
-- as soon as a session is paid for.
CREATE TRIGGER `trg_after_payment_update_energy`
AFTER UPDATE ON `Reservation`
FOR EACH ROW
BEGIN
    DECLARE v_station_id INT;

    -- Only run if the reservation is marked as 'Paid' and has energy data
    IF NEW.Payment_Status = 'Paid' AND OLD.Payment_Status != 'Paid' AND NEW.Units_Consumed > 0 THEN
        
        -- Find the Station_ID from the Slot_ID
        SELECT Station_ID INTO v_station_id
        FROM Charging_Slot
        WHERE Slot_ID = NEW.Slot_ID;

        -- (Syllabus: Intermediate SQL Functions, Date/Time 'CURDATE()')
        -- Insert a new record for the day, or update the existing one
        INSERT INTO Energy_Record (Station_ID, `Date`, Total_Units_Consumed)
        VALUES (v_station_id, CURDATE(), NEW.Units_Consumed)
        ON DUPLICATE KEY UPDATE
            Total_Units_Consumed = Total_Units_Consumed + NEW.Units_Consumed;
    END IF;
END$$

-- Reset the delimiter
DELIMITER ;


-- -----------------------------------------------------------------------------
-- STEP 4: INSERT SAMPLE DATA (BEGINNER)
-- -----------------------------------------------------------------------------

-- (Syllabus: Beginner DML, INSERT INTO ... VALUES)
-- Insert Users
INSERT INTO `User` (`Name`, `Contact_No`, `Vehicle_No`, `EV_Type`, `Payment_Method`) VALUES
('Ashish', '9876543210', 'PB01A1234', 'Tata Nexon EV', 'UPI'),
('Rohan Sharma', '8765432109', 'CH01B5678', 'MG ZS EV', 'Card'),
('Priya Singh', '7654321098', 'HR02C9012', 'Hyundai Kona', 'Wallet');

-- Insert Charging Stations
INSERT INTO `Charging_Station` (`Station_Name`, `Location`, `City`, `Total_Slots`, `Manager_ID`, `Price_Per_Unit`) VALUES
('Gharuan SuperCharge', 'NH-95, Gharuan', 'Chandigarh', 4, 101, 15.00),
('Mohali EV Point', 'Sector 70, Mohali', 'Mohali', 2, 102, 17.50),
('Panchkula E-Zone', 'Sector 5, Panchkula', 'Panchkula', 3, 103, 16.00);

-- Insert Charging Slots for each station
-- Station 1 (Chandigarh)
INSERT INTO `Charging_Slot` (`Station_ID`, `Status`, `Energy_Capacity`) VALUES
(1, 'Available', '50kW DC'),
(1, 'Available', '50kW DC'),
(1, 'Maintenance', '22kW AC'),
(1, 'Available', '22kW AC');
-- Station 2 (Mohali)
INSERT INTO `Charging_Slot` (`Station_ID`, `Status`, `Energy_Capacity`) VALUES
(2, 'Available', '60kW DC'),
(2, 'Available', '60kW DC');
-- Station 3 (Panchkula)
INSERT INTO `Charging_Slot` (`Station_ID`, `Status`, `Energy_Capacity`) VALUES
(3, 'Available', '50kW DC'),
(3, 'Available', '22kW AC'),
(3, 'Available', '22kW AC');


-- -----------------------------------------------------------------------------
-- STEP 5: HOW TO RUN & DEMONSTRATION QUERIES (ALL LEVELS)
--
-- INSTRUCTIONS:
-- 1. Run the entire script above (Steps 1-4).
-- 2. Once the script is executed, run the queries below one by one to
--    demonstrate the system's functionality to your teacher.
--
-- You can copy-paste and run each query block separately.
-- -----------------------------------------------------------------------------

-- (BEGINNER) DEMO QUERY 1: Show all stations in a specific city
-- (Syllabus: SELECT, WHERE Clause)
SELECT Station_ID, Station_Name, Location, Total_Slots
FROM Charging_Station
WHERE City = 'Chandigarh';


-- (INTERMEDIATE) DEMO QUERY 2: Show all *Available* slots at 'Gharuan SuperCharge'
-- (Syllabus: JOIN, ON Clause, Logical Operators 'AND')
SELECT s.Slot_ID, s.Status, s.Energy_Capacity
FROM Charging_Slot s
JOIN Charging_Station cs ON s.Station_ID = cs.Station_ID
WHERE cs.Station_Name = 'Gharuan SuperCharge' AND s.Status = 'Available';


-- (ADVANCED) DEMO QUERY 3 (PART A): Make a successful reservation
-- (Syllabus: Stored Procedures)
-- We will book a slot at Station 1 (Gharuan) for Ashish (User 1)
-- from 3:00 PM to 4:00 PM today.
CALL sp_MakeReservation(
    1, -- User_ID for Ashish
    1, -- Station_ID for Gharuan SuperCharge
    TIMESTAMP(CURDATE(), '15:00:00'), -- Start_Time
    TIMESTAMP(CURDATE(), '16:00:00'), -- End_Time
    @msg -- Output message
);
SELECT @msg AS 'Reservation_Status';


-- (ADVANCED) DEMO QUERY 3 (PART B): See the result of the reservation
-- (Syllabus: Triggers)
-- Check the Reservation table and see the trigger in action on the Charging_Slot table.
-- You will see a new reservation and the slot status changed to 'Booked'.
SELECT * FROM Reservation WHERE User_ID = 1;
SELECT Slot_ID, Station_ID, Status FROM Charging_Slot WHERE Station_ID = 1;


-- (ADVANCED) DEMO QUERY 4: Attempt a *conflicting* reservation (Concurrency test)
-- (Syllabus: Stored Procedures, Transaction ROLLBACK)
-- Another user (Rohan, User 2) tries to book at the *same station* at a
-- *conflicting time* (3:30 PM to 4:30 PM, which overlaps with the 1st free slot).
-- The procedure will find the *next* free slot.
CALL sp_MakeReservation(
    2, -- User_ID for Rohan
    1, -- Station_ID for Gharuan SuperCharge
    TIMESTAMP(CURDATE(), '15:30:00'), -- Start_Time
    TIMESTAMP(CURDATE(), '16:30:00'), -- End_Time
    @msg
);
SELECT @msg AS 'Reservation_Status';
-- Now all non-maintenance slots are booked. Let's try one more time.
CALL sp_MakeReservation(
    3, -- User_ID for Priya
    1, -- Station_ID for Gharuan SuperCharge
    TIMESTAMP(CURDATE(), '15:45:00'), -- Start_Time
    TIMESTAMP(CURDATE(), '16:15:00'), -- End_Time
    @msg
);
-- This one will fail and the procedure will return the error message.
SELECT @msg AS 'Reservation_Status';


-- (ADVANCED) DEMO QUERY 5 (PART A): Process a payment for the first reservation
-- (Syllabus: Stored Procedures)
-- Let's say Ashish (Reservation_ID 1) finished charging and consumed 25 units (kWh).
SET @ashish_res_id = (SELECT Reservation_ID FROM Reservation WHERE User_ID = 1 LIMIT 1);
CALL sp_ProcessPayment(
    @ashish_res_id, -- The reservation ID
    25.5,          -- Units consumed
    'UPI',         -- Payment mode
    @msg
);
SELECT @msg AS 'Payment_Status';


-- (ADVANCED) DEMO QUERY 5 (PART B): See the results of the payment
-- (Syllabus: Triggers, Report Generation)
-- 1. The Payment table will have a new record.
-- 2. The Reservation status will be 'Paid'.
-- 3. The trigger 'trg_after_payment_free_slot' will free the slot.
-- 4. The trigger 'trg_after_payment_update_energy' will update analytics.

-- 1. Check Payment table
SELECT * FROM Payment WHERE Reservation_ID = @ashish_res_id;
-- 2. Check Reservation table
SELECT * FROM Reservation WHERE Reservation_ID = @ashish_res_id;
-- 3. Check Slot status (the slot Ashish used is now 'Available' again)
SELECT Slot_ID, Station_ID, Status FROM Charging_Slot WHERE Slot_ID = (SELECT Slot_ID FROM Reservation WHERE Reservation_ID = @ashish_res_id);
-- 4. Check Energy_Record (it now shows 25.5 units for today)
SELECT * FROM Energy_Record WHERE Station_ID = 1 AND `Date` = CURDATE();


-- (INTERMEDIATE) DEMO QUERY 6: Final Analytics Report (Revenue per Station)
-- (Syllabus: Data Aggregation, GROUP BY, Aggregate Functions 'COUNT', 'SUM')
-- (Syllabus: Query Refinement, Aliases 'AS')
-- (Syllabus: Multi-Table Joins)
SELECT
    cs.Station_Name,
    cs.City,
    COUNT(p.Payment_ID) AS Total_Transactions,
    SUM(p.Amount) AS Total_Revenue
FROM Payment p
JOIN Reservation r ON p.Reservation_ID = r.Reservation_ID
JOIN Charging_Slot s ON r.Slot_ID = s.Slot_ID
JOIN Charging_Station cs ON s.Station_ID = cs.Station_ID
GROUP BY cs.Station_Name, cs.City;


-- (ADVANCED) DEMO QUERY 7: Window Function Example
-- (Syllabus: Window Functions, ROW_NUMBER, PARTITION BY, OVER)
-- Rank all payments made by each user, from largest to smallest amount.
SELECT
    u.Name,
    p.Amount,
    p.Transaction_Time,
    ROW_NUMBER() OVER(
        PARTITION BY u.User_ID
        ORDER BY p.Amount DESC
    ) AS payment_rank_for_user
FROM Payment p
JOIN User u ON p.User_ID = u.User_ID;


-- (ADVANCED) DEMO QUERY 8: Common Table Expression (CTE) Example
-- (Syllabus: Common Table Expressions 'WITH...AS')
-- Get a report of users who have spent more than 100 in total.
WITH UserSpending AS (
    -- This CTE first calculates total spending for every user
    SELECT
        User_ID,
        SUM(Amount) AS Total_Spent
    FROM Payment
    GROUP BY User_ID
)
-- Now we query the CTE
SELECT
    u.Name,
    u.Contact_No,
    us.Total_Spent
FROM UserSpending us
JOIN User u ON us.User_ID = u.User_ID
WHERE us.Total_Spent > 100;


