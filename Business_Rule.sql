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