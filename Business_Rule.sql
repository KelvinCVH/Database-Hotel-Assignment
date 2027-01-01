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
    ReservationID IS NOT NULL
    AND TransactionType IS NOT NULL
    AND TransactionType IN ('Payment', 'Refund')
    AND Amount IS NOT NULL
    AND Amount > 0
    AND Method IS NOT NULL
    AND LEN(TRIM(Method)) > 0
    AND TransactionDateTime IS NOT NULL
);
GO

-- Business Rule 3: Rooms taken out of service for maintenance cannot be assigned to reservations during the maintenance period.
-- TRIGGER: Prevents users from assigning a room to a reservation when the stay overlaps with the room's maintenance period.
CREATE TRIGGER Trigger_ReservationRoom_PreventMaintenanceConflict
ON ReservationRoom
AFTER INSERT, UPDATE
AS
BEGIN
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN Reservation r
            ON i.ReservationID = r.ReservationID
        INNER JOIN Maintenance m
            ON i.AssignedRoomID = m.RoomID
        WHERE r.Status IN ('Pending', 'Confirmed', 'Checked In')
            AND r.PlannedCheckInDate <= COALESCE(
                m.ActualEndDate, m.ExpectedEndDate
            )
            AND r.PlannedCheckOutDate > m.StartDate
    )
    BEGIN
        ROLLBACK TRANSACTION;

        THROW 50001,
            'Room cannot be assigned during a maintenance period.',
            1;
    END;
END;
GO
