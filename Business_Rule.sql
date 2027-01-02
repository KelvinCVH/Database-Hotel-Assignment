USE Assignment_G23_GSHG;
GO

-- Business Rule 1: A room cannot be given to two active bookings for the same night

-- 1. CONSTRAINT: check-out must be after check-in
ALTER TABLE Reservation
ADD CONSTRAINT Constraint_CheckOutAfterCheckIn
CHECK (PlannedCheckOutDate > PlannedCheckInDate);
GO

-- 2. TRIGGER: block a room that is already taken by another active booking
CREATE TRIGGER Trigger_PreventRoomDoubleBooking
ON ReservationRoom
AFTER INSERT, UPDATE
AS
BEGIN
    IF EXISTS (
        SELECT *
        FROM inserted i
        INNER JOIN Reservation NewBooking ON i.ReservationID = NewBooking.ReservationID
        INNER JOIN ReservationRoom rr ON i.AssignedRoomID = rr.AssignedRoomID
                                     AND i.ReservationRoomID <> rr.ReservationRoomID
        INNER JOIN Reservation OldBooking ON rr.ReservationID = OldBooking.ReservationID
        WHERE NewBooking.Status <> 'Cancelled'
        AND OldBooking.Status <> 'Cancelled'
        AND NewBooking.PlannedCheckInDate < OldBooking.PlannedCheckOutDate
        AND OldBooking.PlannedCheckInDate < NewBooking.PlannedCheckOutDate
    )
    BEGIN
        PRINT 'Room is already taken by another active booking on these dates.'
        ROLLBACK TRANSACTION
    END
END;
GO

-- 3. PROCEDURE: assign a room to a booking
CREATE PROCEDURE Procedure_AssignRoomToBooking
    @ReservationRoomID INT,
    @RoomID INT
AS
BEGIN
    -- The booking must exist and still be active
    IF NOT EXISTS (
        SELECT *
        FROM ReservationRoom rr
        INNER JOIN Reservation r ON rr.ReservationID = r.ReservationID
        WHERE rr.ReservationRoomID = @ReservationRoomID
        AND r.Status IN ('Pending', 'Confirmed', 'Checked In')
    )
        PRINT 'Booking not found or no longer active.'

    -- The room must be in the same hotel and the category that was booked
    ELSE IF NOT EXISTS (
        SELECT *
        FROM ReservationRoom rr
        INNER JOIN Reservation r ON rr.ReservationID = r.ReservationID
        INNER JOIN Room rm ON rm.HotelID = r.HotelID AND rm.CategoryID = rr.BookedCategoryID
        WHERE rr.ReservationRoomID = @ReservationRoomID
        AND rm.RoomID = @RoomID
    )
        PRINT 'Room is not in the correct hotel or category.'

    -- The room must not be under maintenance during the stay
    ELSE IF EXISTS (
        SELECT *
        FROM ReservationRoom rr
        INNER JOIN Reservation r ON rr.ReservationID = r.ReservationID
        INNER JOIN Maintenance m ON m.RoomID = @RoomID
        WHERE rr.ReservationRoomID = @ReservationRoomID
        AND m.ActualEndDate IS NULL
        AND r.PlannedCheckInDate <= m.ExpectedEndDate
        AND r.PlannedCheckOutDate > m.StartDate
    )
        PRINT 'Room is under maintenance during this stay.'

    -- All checks passed. The trigger then checks for double booking
    ELSE
    BEGIN
        UPDATE ReservationRoom
        SET AssignedRoomID = @RoomID
        WHERE ReservationRoomID = @ReservationRoomID

        PRINT 'Room assigned successfully.'
    END
END;
GO

-- Business Rule 2: Payments and refunds must be recorded so that the outstanding balance can be determined
-- CONSTRAINT: Ensure integrity of transactions to support accurate calculations and reporting
ALTER TABLE Payment
ADD CONSTRAINT Constraint_Payment_TransactionIntegrity
CHECK (
    AND TransactionType IN ('Payment', 'Refund')
    AND Amount > 0
    AND LEN(TRIM(Method)) > 0
);
GO

-- PROCEDURE: Help user process payments / transactions.
CREATE PROCEDURE Procedure_ProcessPayment
    @ReservationID INT,
    @TransactionType VARCHAR(10),
    @Amount DECIMAL(10,2),
    @Method VARCHAR(20)
AS
BEGIN
    DECLARE @HotelName VARCHAR(100);
    DECLARE @NetPaid DECIMAL(38,2);

    BEGIN TRY
        BEGIN TRANSACTION;

        -- Retrieve the hotel and lock the reservation
        SELECT @HotelName = h.HotelName
        FROM Reservation r WITH (UPDLOCK)
        INNER JOIN Hotel h ON r.HotelID = h.HotelID
        WHERE r.ReservationID = @ReservationID;

        IF @HotelName IS NULL
            THROW 50001, 'Reservation or hotel not found.', 1;

        -- Validate refund amount
        IF @TransactionType = 'Refund'
        BEGIN
            SELECT @NetPaid = ISNULL(SUM(
                CASE
                    WHEN TransactionType = 'Payment' THEN Amount
                    ELSE -Amount
                END
            ), 0)
            FROM Payment
            WHERE ReservationID = @ReservationID;

            IF @Amount > @NetPaid
                THROW 50002, 'Refund exceeds the net amount paid.', 1;
        END

        -- Record the payment or refund
        INSERT INTO Payment (
            ReservationID,
            HotelName,
            TransactionType,
            Amount,
            Method,
            TransactionDateTime
        )
        VALUES (
            @ReservationID,
            @HotelName,
            @TransactionType,
            @Amount,
            @Method,
            GETDATE()
        );

        COMMIT TRANSACTION;

        PRINT 'Transaction recorded successfully.';
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        THROW;
    END CATCH
END;
GO

-- Business Rule 3: Rooms taken out of service for maintenance cannot be assigned to reservations during the maintenance period.
-- TRIGGER: prevents a room from being scheduled for maintenance when its maintenance period overlaps an active reservation assigned to that room.
CREATE TRIGGER Trigger_PreventMaintenanceConflict
ON Maintenance
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN ReservationRoom rr
            ON i.RoomID = rr.AssignedRoomID
        INNER JOIN Reservation r
            ON rr.ReservationID = r.ReservationID
        WHERE r.Status IN ('Pending', 'Confirmed', 'Checked In')
        AND r.PlannedCheckInDate <= 
            COALESCE(i.ActualEndDate, i.ExpectedEndDate)
        AND r.PlannedCheckOutDate > i.StartDate
    )
    BEGIN
        THROW 50001,
            'Maintenance overlaps with an active room reservation.',
            1;
    END
END;
GO

-- Business Rule 4: Reservation changes and cancellations must be recorded, and a cancellation made
-- less than 48 hours before the scheduled check-in is charged the first night's room rate
-- CONSTRAINT: Ensure cancellation details are complete and match the reservation status
ALTER TABLE Reservation
ADD CONSTRAINT Constraint_CancellationDetails
CHECK (
    (Status = 'Cancelled'
     AND CancellationReason IS NOT NULL
     AND CancellationReason IN ('Cancelled', 'No-show')
     AND CancellationDateTime IS NOT NULL
     AND CancellationCharge IS NOT NULL
     AND CancellationCharge >= 0)
    OR
    (Status <> 'Cancelled'
     AND CancellationReason IS NULL
     AND CancellationDateTime IS NULL
     AND CancellationCharge IS NULL)
);
GO

-- TRIGGER: Keep the original and revised dates when the stay dates of a reservation change
CREATE TRIGGER Trigger_LogReservationDateChange
ON Reservation
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF UPDATE(PlannedCheckInDate) OR UPDATE(PlannedCheckOutDate)
    BEGIN
        -- deleted = the row before the change, inserted = the row after the change
        INSERT INTO ReservationDateChange
            (ReservationID, ChangeDateTime, OldCheckInDate, NewCheckInDate, OldCheckOutDate, NewCheckOutDate)
        SELECT i.ReservationID, GETDATE(),
               d.PlannedCheckInDate, i.PlannedCheckInDate,
               d.PlannedCheckOutDate, i.PlannedCheckOutDate
        FROM inserted i
        INNER JOIN deleted d ON i.ReservationID = d.ReservationID
        WHERE i.PlannedCheckInDate <> d.PlannedCheckInDate
        OR i.PlannedCheckOutDate <> d.PlannedCheckOutDate;
    END
END;
GO

-- PROCEDURE: Help staff cancel a reservation and calculate the cancellation charge
CREATE PROCEDURE dbo.Procedure_CancelReservation
    @ReservationID INT,
    @CancellationDateTime DATETIME = NULL,      -- leave empty to use the current time
    @CancellationCharge DECIMAL(10,2) OUTPUT
AS
BEGIN
    DECLARE @ScheduledCheckIn DATETIME;

    IF @CancellationDateTime IS NULL
        SET @CancellationDateTime = GETDATE();

    -- Only a Pending or Confirmed reservation can be cancelled
    IF NOT EXISTS (
        SELECT *
        FROM dbo.Reservation
        WHERE ReservationID = @ReservationID
        AND Status IN ('Pending', 'Confirmed')
    )
    BEGIN
        RAISERROR('Reservation not found or cannot be cancelled.', 14, 1);
        RETURN -1;
    END

    -- Scheduled check-in = planned date + the hotel's standard check-in time
    SELECT @ScheduledCheckIn = CAST(r.PlannedCheckInDate AS DATETIME) + CAST(h.StandardCheckInTime AS DATETIME)
    FROM dbo.Reservation r
    INNER JOIN dbo.Hotel h ON r.HotelID = h.HotelID
    WHERE r.ReservationID = @ReservationID;

    -- Less than 48 hours: charge the first night of every booked room
    IF @CancellationDateTime > DATEADD(HOUR, -48, @ScheduledCheckIn)
        SELECT @CancellationCharge = SUM(CASE WHEN DATENAME(WEEKDAY, r.PlannedCheckInDate) IN ('Saturday', 'Sunday')
                                              THEN rt.WeekendRatePerNight
                                              ELSE rt.WeekdayRatePerNight END)
        FROM dbo.Reservation r
        INNER JOIN dbo.ReservationRoom rr ON r.ReservationID = rr.ReservationID
        INNER JOIN dbo.RoomRate rt ON rt.HotelID = r.HotelID AND rt.CategoryID = rr.BookedCategoryID
        WHERE r.ReservationID = @ReservationID;
    ELSE
        SET @CancellationCharge = 0;

    UPDATE dbo.Reservation
    SET Status = 'Cancelled',
        CancellationReason = 'Cancelled',
        CancellationDateTime = @CancellationDateTime,
        CancellationCharge = @CancellationCharge
    WHERE ReservationID = @ReservationID;

    RETURN 0;
END;
GO


-- Business Rule 5: Every guest staying in a room must be recorded, each room must have at least
-- one adult, and the number of guests must not exceed the room's maximum occupancy

-- 1. CONSTRAINT: a booked room needs at least one adult, and no count can be negative
ALTER TABLE ReservationRoom
ADD CONSTRAINT Constraint_ValidGuestCount
CHECK (AdultCount >= 1 AND ChildCount >= 0 AND InfantCount >= 0);
GO

-- 2. TRIGGER: block a booked room that has more guests than its assigned room allows
CREATE TRIGGER Trigger_PreventOverOccupancy
ON ReservationRoom
AFTER INSERT, UPDATE
AS
BEGIN

    -- If no room is assigned yet, the INNER JOIN finds nothing and the check is skipped.
    -- It runs again when a room is assigned, because that is also an UPDATE
    IF EXISTS (
        SELECT *
        FROM inserted i
        INNER JOIN Room rm ON i.AssignedRoomID = rm.RoomID
        WHERE i.AdultCount + i.ChildCount + i.InfantCount > rm.MaxOccupancy
    )
    BEGIN
        THROW 50005, 'Number of guests exceeds the maximum occupancy of the room.', 1;
    END
END;
GO

-- 3. PROCEDURE: record a guest in a booked room and update the guest counts
CREATE PROCEDURE Procedure_AddGuestToRoom
    @ReservationRoomID INT,
    @GuestID INT
AS
BEGIN

    DECLARE @CheckInDate DATE;

    BEGIN TRY
        BEGIN TRANSACTION;

        -- The booking must exist and still be active.
        -- UPDLOCK makes a second user wait, so two guests cannot take the last place
        SELECT @CheckInDate = r.PlannedCheckInDate
        FROM ReservationRoom rr WITH (UPDLOCK)
        INNER JOIN Reservation r ON rr.ReservationID = r.ReservationID
        WHERE rr.ReservationRoomID = @ReservationRoomID
        AND r.Status IN ('Pending', 'Confirmed', 'Checked In');

        IF @CheckInDate IS NULL
            THROW 50006, 'Booked room not found or booking is no longer active.', 1;

        IF NOT EXISTS (SELECT * FROM Guest WHERE GuestID = @GuestID)
            THROW 50007, 'Guest not found.', 1;

        IF EXISTS (
            SELECT *
            FROM RoomOccupant
            WHERE ReservationRoomID = @ReservationRoomID
            AND GuestID = @GuestID
        )
            THROW 50008, 'Guest is already recorded in this room.', 1;

        -- Record the guest
        INSERT INTO RoomOccupant (ReservationRoomID, GuestID)
        VALUES (@ReservationRoomID, @GuestID);

        -- Count the recorded guests again, using each guest's age on the check-in date.
        -- This UPDATE is checked by the constraint and the trigger
        UPDATE rr
        SET AdultCount  = c.Adults,
            ChildCount  = c.Children,
            InfantCount = c.Infants
        FROM ReservationRoom rr
        INNER JOIN (
            SELECT o.ReservationRoomID,
                   SUM(CASE WHEN DATEADD(YEAR, 18, g.DateOfBirth) <= @CheckInDate
                            THEN 1 ELSE 0 END) AS Adults,
                   SUM(CASE WHEN DATEADD(YEAR, 18, g.DateOfBirth) > @CheckInDate
                             AND DATEADD(YEAR, 2, g.DateOfBirth) <= @CheckInDate
                            THEN 1 ELSE 0 END) AS Children,
                   SUM(CASE WHEN DATEADD(YEAR, 2, g.DateOfBirth) > @CheckInDate
                            THEN 1 ELSE 0 END) AS Infants
            FROM RoomOccupant o
            INNER JOIN Guest g ON o.GuestID = g.GuestID
            WHERE o.ReservationRoomID = @ReservationRoomID
            GROUP BY o.ReservationRoomID
        ) c ON rr.ReservationRoomID = c.ReservationRoomID;

        COMMIT TRANSACTION;

        PRINT 'Guest added successfully.';
    END TRY
    BEGIN CATCH
        -- If the constraint or trigger blocks the change, the guest is not saved either
        IF @@TRANCOUNT > 0
            ROLLBACK TRANSACTION;

        THROW;
    END CATCH
END;
GO


-- Business Rule 6: Guests can buy optional services during their stay, and each service must be
-- recorded under the correct hotel and charged per person, per room or per reservation

-- 1. CONSTRAINT: a service must use one of the three charging bases and have a price
ALTER TABLE Service
ADD CONSTRAINT Constraint_ValidServiceCharge
CHECK (
    ChargingBasis IN ('Per Person', 'Per Room', 'Per Reservation')
    AND UnitPrice > 0
);
GO

-- 2. TRIGGER: block a service saved under the wrong hotel or dated outside the stay.
-- Runs when a row is added or changed. The check-out day counts as part of the stay
CREATE TRIGGER Trigger_ValidateReservationService
ON ReservationService
AFTER INSERT, UPDATE
AS
BEGIN
    -- HotelID is copied from Reservation (the optimization strategy), so the copy must match
    IF EXISTS (
        SELECT *
        FROM inserted i
        INNER JOIN Reservation r ON i.ReservationID = r.ReservationID
        WHERE i.HotelID <> r.HotelID
    )
    BEGIN
        THROW 50009, 'HotelID does not match the hotel of the reservation.', 1;
    END

    IF EXISTS (
        SELECT *
        FROM inserted i
        INNER JOIN Reservation r ON i.ReservationID = r.ReservationID
        WHERE i.ServiceDate < r.PlannedCheckInDate
        OR i.ServiceDate > r.PlannedCheckOutDate
    )
    BEGIN
        THROW 50010, 'Service date is outside the stay.', 1;
    END
END;
GO

-- 3. PROCEDURE: add a service to a reservation and work out the quantity to charge
CREATE PROCEDURE Procedure_AddServiceToReservation
    @ReservationID INT,
    @ServiceID INT,
    @ServiceDate DATE,
    @NumberOfDays INT
AS
BEGIN
    DECLARE @HotelID INT, @ChargingBasis VARCHAR(20), @People INT, @Rooms INT, @Quantity INT;

    -- Step 1: get the hotel of the reservation
    SELECT @HotelID = HotelID
    FROM Reservation
    WHERE ReservationID = @ReservationID
    AND Status IN ('Pending', 'Confirmed', 'Checked In');

    IF @HotelID IS NULL
        THROW 50011, 'Reservation not found or no longer active.', 1;

    -- Step 2: get how the service is charged
    SELECT @ChargingBasis = ChargingBasis
    FROM Service
    WHERE ServiceID = @ServiceID;

    -- Step 3: count the people and rooms. Infants are not charged
    SELECT @People = SUM(AdultCount + ChildCount),
           @Rooms = COUNT(*)
    FROM ReservationRoom
    WHERE ReservationID = @ReservationID;

    -- Step 4: work out the quantity
    IF @ChargingBasis = 'Per Person'
        SET @Quantity = @People * @NumberOfDays;
    ELSE IF @ChargingBasis = 'Per Room'
        SET @Quantity = @Rooms * @NumberOfDays;
    ELSE
        SET @Quantity = 1;

    -- Step 5: save the service. The trigger checks this row
    INSERT INTO ReservationService (ReservationID, HotelID, ServiceID, ServiceDate, QuantityPurchased)
    VALUES (@ReservationID, @HotelID, @ServiceID, @ServiceDate, @Quantity);
END;
GO