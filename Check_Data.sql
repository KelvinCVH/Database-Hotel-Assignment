USE Assignment_G23_GSHG;
GO

-- PART 1: business rules. Every result should be 0.

-- 1. Overlapping active stays in the same room
SELECT COUNT(*) AS OverlappingStays
FROM ReservationRoom a
INNER JOIN Reservation ra ON a.ReservationID = ra.ReservationID
INNER JOIN ReservationRoom b ON a.AssignedRoomID = b.AssignedRoomID AND a.ReservationRoomID < b.ReservationRoomID
INNER JOIN Reservation rb ON b.ReservationID = rb.ReservationID
WHERE ra.Status <> 'Cancelled' AND rb.Status <> 'Cancelled'
AND ra.PlannedCheckInDate < rb.PlannedCheckOutDate AND rb.PlannedCheckInDate < ra.PlannedCheckOutDate;

-- 2. Stays in a room that is under maintenance
SELECT COUNT(*) AS StaysDuringMaintenance
FROM Maintenance m
INNER JOIN ReservationRoom rr ON m.RoomID = rr.AssignedRoomID
INNER JOIN Reservation r ON rr.ReservationID = r.ReservationID
WHERE r.Status <> 'Cancelled'
AND r.PlannedCheckInDate <= m.ExpectedEndDate AND r.PlannedCheckOutDate > m.StartDate;

-- 3. Rooms with more people than the maximum
SELECT COUNT(*) AS OverOccupiedRooms
FROM ReservationRoom rr
INNER JOIN Room rm ON rr.AssignedRoomID = rm.RoomID
WHERE rm.MaxOccupancy < (SELECT COUNT(*) FROM RoomOccupant o WHERE o.ReservationRoomID = rr.ReservationRoomID);

-- 4. Booked rooms without an adult (18 or above)
SELECT COUNT(*) AS RoomsWithoutAdult
FROM ReservationRoom rr
INNER JOIN Reservation r ON rr.ReservationID = r.ReservationID
WHERE NOT EXISTS (SELECT * FROM RoomOccupant o INNER JOIN Guest g ON o.GuestID = g.GuestID
                  WHERE o.ReservationRoomID = rr.ReservationRoomID
                  AND DATEADD(YEAR, 18, g.DateOfBirth) <= r.PlannedCheckInDate);

-- 5. Reservations without a room
SELECT COUNT(*) AS ReservationsWithoutRoom
FROM Reservation
WHERE ReservationID NOT IN (SELECT ReservationID FROM ReservationRoom);
GO

-- PART 2: number of rows
SELECT COUNT(*) AS TotalGuests FROM Guest;                 -- 1885
SELECT COUNT(*) AS TotalReservations FROM Reservation;     -- 6061
SELECT COUNT(*) AS TotalPayments FROM Payment;             -- 9290
GO

-- PART 3: the copied and combined columns are correct. Every result should be 0.

-- 1. AdultCount, ChildCount and InfantCount match the number of occupants
SELECT COUNT(*) AS WrongGuestCount
FROM ReservationRoom rr
WHERE rr.AdultCount + rr.ChildCount + rr.InfantCount <>
      (SELECT COUNT(*) FROM RoomOccupant o WHERE o.ReservationRoomID = rr.ReservationRoomID);

-- 2. HotelID in ReservationService matches Reservation
SELECT COUNT(*) AS WrongServiceHotel
FROM ReservationService s
INNER JOIN Reservation r ON s.ReservationID = r.ReservationID
WHERE s.HotelID <> r.HotelID;

-- 3. Only cancelled reservations have a cancellation reason
SELECT COUNT(*) AS WrongCancellationReason
FROM Reservation
WHERE (Status = 'Cancelled' AND CancellationReason IS NULL)
OR (Status <> 'Cancelled' AND CancellationReason IS NOT NULL);

-- 4. HotelName and RoomNumber in Maintenance match Hotel and Room
SELECT COUNT(*) AS WrongMaintenanceName
FROM Maintenance m
INNER JOIN Room rm ON m.RoomID = rm.RoomID
INNER JOIN Hotel h ON rm.HotelID = h.HotelID
WHERE m.HotelName <> h.HotelName OR m.RoomNumber <> rm.RoomNumber;

-- 5. HotelName in Payment matches Hotel
SELECT COUNT(*) AS WrongPaymentHotel
FROM Payment p
INNER JOIN Reservation r ON p.ReservationID = r.ReservationID
INNER JOIN Hotel h ON r.HotelID = h.HotelID
WHERE p.HotelName <> h.HotelName;
GO

-- PART 4: number of rows in each year's partition
SELECT partition_number, rows
FROM sys.partitions
WHERE object_id = OBJECT_ID('Reservation') AND index_id = 1;
GO
