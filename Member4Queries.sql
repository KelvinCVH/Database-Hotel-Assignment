USE Assignment_G23_GSHG;
GO

-- MEMBER 4: Changes, cancellations and no-shows
-- Run one query at a time: highlight it, then click Execute.
-- Cancelled bookings and no-shows both have Status = 'Cancelled',
-- so CancellationReason is used to tell them apart.

-- Query i: reservations cancelled less than 48 hours before scheduled check-in
SELECT r.ReservationID,
       g.GuestName,
       h.HotelName,
       CAST(r.PlannedCheckInDate AS DATETIME) + CAST(h.StandardCheckInTime AS DATETIME) AS ScheduledCheckIn,
       r.CancellationDateTime,
       r.CancellationCharge
FROM Reservation r
INNER JOIN Hotel h ON r.HotelID = h.HotelID
INNER JOIN Guest g ON r.BookedByGuestID = g.GuestID
WHERE r.CancellationReason = 'Cancelled'
AND r.CancellationDateTime > DATEADD(HOUR, -48, CAST(r.PlannedCheckInDate AS DATETIME) + CAST(h.StandardCheckInTime AS DATETIME))
ORDER BY r.PlannedCheckInDate, r.ReservationID;
GO

-- Query ii: original and revised stay dates for reservations changed in a specified month
DECLARE @Year INT = 2026;
DECLARE @Month INT = 11;

SELECT d.ReservationID,
       g.GuestName,
       h.HotelName,
       d.ChangeDateTime,
       d.OldCheckInDate  AS OriginalCheckIn,
       d.NewCheckInDate  AS RevisedCheckIn,
       d.OldCheckOutDate AS OriginalCheckOut,
       d.NewCheckOutDate AS RevisedCheckOut
FROM ReservationDateChange d
INNER JOIN Reservation r ON d.ReservationID = r.ReservationID
INNER JOIN Guest g ON r.BookedByGuestID = g.GuestID
INNER JOIN Hotel h ON r.HotelID = h.HotelID
WHERE YEAR(d.ChangeDateTime) = @Year
AND MONTH(d.ChangeDateTime) = @Month
ORDER BY d.ChangeDateTime;
GO

-- Query iii: guests who have cancelled more than one reservation
SELECT g.GuestID,
       g.GuestName,
       COUNT(*) AS TotalCancellations,
       SUM(r.CancellationCharge) AS TotalCharges
FROM Reservation r
INNER JOIN Guest g ON r.BookedByGuestID = g.GuestID
WHERE r.CancellationReason = 'Cancelled'
GROUP BY g.GuestID, g.GuestName
HAVING COUNT(*) > 1
ORDER BY TotalCancellations DESC, g.GuestName;
GO

-- Query iv: number of no-shows at each hotel in a date range, highest first
DECLARE @StartDate DATE = '2026-01-01';
DECLARE @EndDate DATE = '2026-12-31';

SELECT h.HotelName,
       COUNT(r.ReservationID) AS TotalNoShows
FROM Hotel h
LEFT JOIN Reservation r ON h.HotelID = r.HotelID
     AND r.CancellationReason = 'No-show'
     AND r.CancellationDateTime >= @StartDate
     AND r.CancellationDateTime < DATEADD(DAY, 1, @EndDate)
GROUP BY h.HotelID, h.HotelName
ORDER BY TotalNoShows DESC, h.HotelName;
GO

-- Query v: cancellations by hotel and month, with hotel subtotals and a grand total
-- Month = the month in which the booking was cancelled
DECLARE @Year INT = 2026;

SELECT CASE WHEN GROUPING(h.HotelName) = 1 THEN 'GRAND TOTAL'
            ELSE h.HotelName END AS Hotel,
       CASE WHEN GROUPING(h.HotelName) = 1 THEN ''
            WHEN GROUPING(MONTH(r.CancellationDateTime)) = 1 THEN 'Hotel Subtotal'
            ELSE CAST(MONTH(r.CancellationDateTime) AS VARCHAR(2)) END AS CancelMonth,
       COUNT(*) AS TotalCancellations
FROM Reservation r
INNER JOIN Hotel h ON r.HotelID = h.HotelID
WHERE r.CancellationReason = 'Cancelled'
AND YEAR(r.CancellationDateTime) = @Year
GROUP BY ROLLUP (h.HotelName, MONTH(r.CancellationDateTime))
ORDER BY GROUPING(h.HotelName), h.HotelName,
         GROUPING(MONTH(r.CancellationDateTime)), MONTH(r.CancellationDateTime);
GO

-- Query vi: hotel with the highest cancellation rate in a specified year
-- Cancellation rate = cancelled reservations / all reservations x 100,
-- for reservations with a planned check-in date in that year.
-- No-shows count in the total but not as cancellations.
DECLARE @Year INT = 2026;

SELECT TOP 1 WITH TIES
       h.HotelName,
       COUNT(*) AS TotalReservations,
       SUM(CASE WHEN r.CancellationReason = 'Cancelled' THEN 1 ELSE 0 END) AS TotalCancelled,
       CAST(100.0 * SUM(CASE WHEN r.CancellationReason = 'Cancelled' THEN 1 ELSE 0 END)
            / COUNT(*) AS DECIMAL(5,2)) AS CancellationRatePercent
FROM Reservation r
INNER JOIN Hotel h ON r.HotelID = h.HotelID
WHERE r.PlannedCheckInDate >= DATEFROMPARTS(@Year, 1, 1)
AND r.PlannedCheckInDate < DATEFROMPARTS(@Year + 1, 1, 1)
GROUP BY h.HotelID, h.HotelName
ORDER BY CancellationRatePercent DESC;
GO

-- Query vii (extra): average days of notice before cancellation for each hotel,
-- and the percentage cancelled less than 48 hours before check-in
-- 1440 = minutes in a day, 2880 = minutes in 48 hours
DECLARE @Year INT = 2026;

SELECT c.HotelName,
       COUNT(*) AS TotalCancelled,
       CAST(AVG(c.NoticeMinutes / 1440.0) AS DECIMAL(6,2)) AS AvgDaysNotice,
       SUM(CASE WHEN c.NoticeMinutes < 2880 THEN 1 ELSE 0 END) AS LateCancellations,
       CAST(100.0 * SUM(CASE WHEN c.NoticeMinutes < 2880 THEN 1 ELSE 0 END)
            / COUNT(*) AS DECIMAL(5,2)) AS LatePercent
FROM (SELECT h.HotelName,
             DATEDIFF(MINUTE, r.CancellationDateTime,
                      CAST(r.PlannedCheckInDate AS DATETIME) + CAST(h.StandardCheckInTime AS DATETIME)) AS NoticeMinutes
      FROM Reservation r
      INNER JOIN Hotel h ON r.HotelID = h.HotelID
      WHERE r.CancellationReason = 'Cancelled'
      AND r.PlannedCheckInDate >= DATEFROMPARTS(@Year, 1, 1)
      AND r.PlannedCheckInDate < DATEFROMPARTS(@Year + 1, 1, 1)) c
GROUP BY c.HotelName
ORDER BY LatePercent DESC, c.HotelName;
GO
