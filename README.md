Here is the complete, well-formatted `README.md` file.

-----

````markdown:readme.md
# Smart EV Charging Station - Database Backend

![MySQL](https://img.shields.io/badge/MySQL-4479A1?style=for-the-badge&logo=mysql&logoColor=white)

A complete, standalone MySQL database backend for a **Smart EV Charging Station Management System**. This project uses advanced SQL features like Stored Procedures, Triggers, and Transactions to create a robust, automated, and concurrency-safe system.

This is the foundational database layer for a web or mobile application, providing all the necessary data structures and business logic to manage users, reservations, payments, and real-time station analytics.

## Key Features

* **Automated Reservation System:** A stored procedure (`sp_MakeReservation`) handles new bookings, programmatically preventing all scheduling conflicts and double-bookings.
* **Transactional Integrity (ACID):** All booking and payment operations are wrapped in transactions (`COMMIT`/`ROLLBACK`) to ensure data integrity. If any part of a booking fails, the entire operation is safely cancelled.
* **Real-time Slot Automation:** Database triggers instantly update a charging slot's status to `Booked` when a reservation is made (`trg_after_booking_insert`) and back to `Available` once payment is complete (`trg_after_payment_free_slot`).
* **Live Energy Analytics:** A trigger (`trg_after_payment_update_energy`) automatically aggregates energy consumption data into a separate `Energy_Record` table, providing daily insights for station managers with zero manual effort.
* **Normalized Relational Schema:** A clean, 6-table schema design ensures data integrity, reduces redundancy, and is easily scalable.

---

## Database Schema



The database consists of 6 core tables:

1.  **`User`**: Stores customer information (name, vehicle, etc.).
2.  **`Charging_Station`**: Details for each physical station (location, price per unit).
3.  **`Charging_Slot`**: Individual slots at a station (status, capacity).
4.  **`Reservation`**: A central junction table linking a `User` to a `Slot` for a specific time.
5.  **`Payment`**: Records all financial transactions for completed sessions.
6.  **`Energy_Record`**: An analytics table that stores aggregated daily energy consumption for each station.

---

## Core Logic Explained

The "smart" part of this system is implemented entirely within the database using stored procedures and triggers.

### 1. `sp_MakeReservation` (Booking & Concurrency)

This procedure is the only way a new booking should be made. It takes a user, station, and time as input. Its core logic finds a slot that is *not* 'Maintenance' and does *not* have any booking that overlaps with the requested time.

This query is the heart of the concurrency check:

```sql
-- Find a slot that is NOT in the set of busy slots
SELECT s.Slot_ID INTO v_slot_id
FROM Charging_Slot s
WHERE s.Station_ID = p_station_id AND s.Status != 'Maintenance' AND s.Slot_ID NOT IN (
    -- Subquery: Find all slots that ARE busy during the requested time
    SELECT DISTINCT r.Slot_ID
    FROM Reservation r
    WHERE r.Slot_ID IN (SELECT Slot_ID FROM Charging_Slot WHERE Station_ID = p_station_id)
      -- The core overlap logic: (StartA < EndB) and (EndA > StartB)
      AND (p_start_time < r.End_Time AND p_end_time > r.Start_Time)
      AND r.Payment_Status != 'Failed'
)
LIMIT 1;
````

### 2\. `sp_ProcessPayment` (Billing)

This procedure handles the checkout process. It calculates the total cost, creates a record in the `Payment` table, and updates the `Reservation` status to 'Paid'. The update to the reservation table is what fires the automation triggers.

```sql
-- This multi-step process is wrapped in a transaction
START TRANSACTION;

-- 1. Insert the transaction into the Payment table
INSERT INTO Payment (User_ID, Reservation_ID, Amount, Payment_Mode, Transaction_Time)
VALUES (v_user_id, p_reservation_id, v_calculated_amount, p_payment_mode, NOW());

-- 2. Update the Reservation status to 'Paid' and record consumed units
UPDATE Reservation
SET Payment_Status = 'Paid', Units_Consumed = p_units_consumed
WHERE Reservation_ID = p_reservation_id;

COMMIT;
```

### 3\. Automation Triggers (Real-time Updates)

Three triggers run automatically in response to data changes:

  * **`trg_after_booking_insert`**:

      * **Fires:** After a new `Reservation` is inserted.
      * **Action:** `UPDATE Charging_Slot SET Status = 'Booked' WHERE Slot_ID = ...`

  * **`trg_after_payment_free_slot`**:

      * **Fires:** After a `Reservation` is updated.
      * **Action:** `IF NEW.Payment_Status = 'Paid' THEN UPDATE Charging_Slot SET Status = 'Available' ...`

  * **`trg_after_payment_update_energy`**:

      * **Fires:** After a `Reservation` is updated.
      * **Action:** `IF NEW.Payment_Status = 'Paid' THEN INSERT INTO Energy_Record ... ON DUPLICATE KEY UPDATE Total_Units_Consumed = Total_Units_Consumed + ...`

-----

## How to Use & Demonstrate

You can run this entire system in any MySQL-compatible client (like MySQL Workbench, DBeaver, or command line).

### 1\. Requirements

  * A MySQL Server instance.
  * A MySQL client.

### 2\. Setup

1.  Clone this repository or download the `.sql` script.
2.  Open the script in your MySQL client.
3.  Execute the **entire script**.

This single script will:

  * Create the `ev_charging_db` database.
  * Create all 6 tables with their constraints.
  * Create the 2 stored procedures (`sp_MakeReservation`, `sp_ProcessPayment`).
  * Create the 3 triggers.
  * Insert sample data (users, stations, and slots) to get you started.

### 3\. Run the Demonstration

After setup, run the queries from `STEP 5` in the script one by one to see the system in action.

**Demo 1: Check available slots**

```sql
-- Show all *Available* slots at 'Gharuan SuperCharge'
SELECT s.Slot_ID, s.Status, s.Energy_Capacity
FROM Charging_Slot s
JOIN Charging_Station cs ON s.Station_ID = cs.Station_ID
WHERE cs.Station_Name = 'Gharuan SuperCharge' AND s.Status = 'Available';
```

**Demo 2: Make a successful reservation**

```sql
-- Book a slot for User 1 at Station 1 from 3-4 PM
CALL sp_MakeReservation(1, 1, TIMESTAMP(CURDATE(), '15:00:00'), TIMESTAMP(CURDATE(), '16:00:00'), @msg);
SELECT @msg AS 'Reservation_Status';
```

**Result:** `Reservation successful for Slot ID: 1`

**Demo 3: See the trigger in action**

```sql
-- Check the slot status. The 'trg_after_booking_insert' trigger has fired.
SELECT Slot_ID, Station_ID, Status FROM Charging_Slot WHERE Slot_ID = 1;
```

**Result:** The status for Slot 1 will now be `Booked`.

**Demo 4: Test the concurrency logic**

```sql
-- Try to book another slot at the *same station* and *overlapping time*
CALL sp_MakeReservation(2, 1, TIMESTAMP(CURDATE(), '15:30:00'), TIMESTAMP(CURDATE(), '16:30:00'), @msg);
SELECT @msg AS 'Reservation_Status';
```

**Result:** The procedure will intelligently book the *next available slot* (`Reservation successful for Slot ID: 2`). If all slots are busy for that time, it will return `No available slots found...` and safely `ROLLBACK`.

**Demo 5: Process a payment and see all triggers fire**

```sql
-- Complete Reservation 1's payment
CALL sp_ProcessPayment(1, 25.5, 'UPI', @msg);
SELECT @msg AS 'Payment_Status';
```

**Result:** `Payment successful! Amount: 382.50`

Behind the scenes, three things just happened automatically:

1.  `Payment` table has a new record.
2.  `trg_after_payment_free_slot` fired: Slot 1 is now `Available` again.
3.  `trg_after_payment_update_energy` fired: `Energy_Record` table now shows `25.50` units consumed for today.

**Demo 6: Check the analytics**

```sql
-- Check the daily analytics data
SELECT * FROM Energy_Record WHERE Station_ID = 1 AND `Date` = CURDATE();
```

**Result:** You will see a record for today with `Total_Units_Consumed: 25.50`.

-----

## Future Scope

This database is the perfect starting point for a full-stack application. Next steps would be:

  * **Build a REST API:** Create a RESTful API (e.g., in Node.js, Python/Flask, or Java/Spring Boot) that calls the stored procedures.
      * `POST /api/reservations` -\> `CALL sp_MakeReservation(...)`
      * `POST /api/payments` -\> `CALL sp_ProcessPayment(...)`
  * **Develop a Front-End:** Build a React, Angular, Vue, or mobile (iOS/Android) application that consumes the API.
  * **IoT Integration:** Connect the `Status` field of a `Charging_Slot` to real-world hardware signals.

-----

## License

This project is licensed under the MIT License.

```
```
