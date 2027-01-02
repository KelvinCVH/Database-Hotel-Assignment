# Business Rules

## Business Rule 1: A room cannot be given to two active bookings for the same night

**Constraint:** `Constraint_CheckOutAfterCheckIn` (on `Reservation`)
Makes sure the check-out date is after the check-in date. Without valid dates, the system cannot tell whether two stays overlap.

**Trigger:** `Trigger_PreventRoomDoubleBooking` (on `ReservationRoom`)
Runs automatically when a room is assigned or changed. If another active booking already has the same room on any of the same nights, the change is cancelled and an error message is shown. Cancelled bookings are ignored.

**Procedure:** `Procedure_AssignRoomToBooking`
Staff enter the booked room and the room they want to assign. The procedure checks that the booking is still active, and that the room is in the correct hotel, is the category the guest booked and is not under maintenance. It then assigns the room.

### How they work together

1. The constraint has already made sure the booking dates are valid.
2. Staff run the procedure to assign a room.
3. The procedure checks the booking, hotel, category and maintenance, then saves the room.
4. The trigger runs by itself and blocks the change if the room is already taken.

### Example

Room 101 is assigned to Ali from 10 to 12 January.

| New booking for Room 101 | Result | Reason |
|---|---|---|
| Siti, 11 to 13 January | Blocked | Both would use the room on the night of 11 January |
| Ben, 12 to 14 January | Allowed | Ali leaves on 12 January, so the room is free that night |

## Business Rule 4: REservation changes and cancellations must be recorded, and late cancellations must be charged 

A cancellation made less than 48 hours before the scheduled check-in is charged the first night's room rate. An earlier cancellation is free.

**Constraint:** `Constraint_CancellationDetails` (on `Reservation`)
Makes sure a cancelled or no-show reservation has a reason, the date and time it was recorded, and a charge of RM0 or more. Any other reservation must have none of these.

**Trigger:** `Trigger_LogReservationDateChange` (on `Reservation`)
Runs automatically when the stay dates of a reservation change. It saves the original and revised dates in `ReservationDateChange`.

**Procedure:** `Procedure_CancelReservation`
Staff enter the reservation they want to cancel. The procedure checks that it is Pending or Confirmed, compares the cancellation time with the scheduled check-in, calculates the charge and cancels the reservation.

### How they work together

1. If a guest changes the stay dates, the trigger saves the old and new dates.
2. If a guest cancels, staff run the procedure.
3. The procedure calculates the charge and saves all the cancellation details.
4. The constraint blocks the change if any cancellation detail is missing or invalid.

### Example

Ali has booked one room. Check-in is on 10 January at 14:00, and the first night costs RM200.

| Ali's action | Result | Reason |
|---|---|---|
| Cancels on 7 January at 10:00 | Charge is RM0 | More than 48 hours before check-in |
| Cancels on 9 January at 10:00 | Charge is RM200 | Only 28 hours before check-in |
| Moves check-in to 11 January | Old and new dates are saved | The trigger records the change |

## Business Rule 5: Every guest staying in a room must be recorded, with at least one adult and no more guests than the room allows

Age is worked out on the planned check-in date. An infant is under 2, a child is 2 to 17, and an adult is 18 or above. All three count towards the maximum occupancy.

**Constraint:** `Constraint_ValidGuestCount` (on `ReservationRoom`)
Makes sure every booked room has at least one adult, and that the number of children and infants is never negative.

**Trigger:** `Trigger_PreventOverOccupancy` (on `ReservationRoom`)
Runs automatically when a booked room is added or changed. If the total number of adults, children and infants is more than the maximum occupancy of the assigned room, the change is cancelled and an error message is shown. If no room is assigned yet, the check is done when a room is assigned.

**Procedure:** `Procedure_AddGuestToRoom`
Staff enter the booked room and the guest they want to add. The procedure checks that the booking is still active, that the guest exists and that the guest is not already recorded in that room. It then records the guest in `RoomOccupant` and updates the number of adults, children and infants.

### How they work together

1. The guest record, reservation and booked room are created first.
2. Staff run the procedure once for each person staying in the room, starting with an adult.
3. The procedure records the guest and counts everyone in the room again.
4. The constraint blocks the change if the room has no adult.
5. The trigger blocks the change if the assigned room has too many guests.
6. If the change is blocked, the guest is not saved.

### Example

Ali has booked one room. The assigned room allows 3 guests, and no one has been recorded yet.

| Action | Result | Reason |
|---|---|---|
| Add Ali's son, aged 9, first | Blocked by the constraint | The room would have no adult |
| Add Ali, aged 40 | Allowed | 1 adult |
| Add Ali's son, aged 9 | Allowed | 1 adult and 1 child |
| Add Ali's daughter, aged 1 | Allowed | 1 adult, 1 child and 1 infant, so the room is full |
| Add Ali's mother, aged 65 | Blocked by the trigger | 4 guests is more than the maximum of 3 |