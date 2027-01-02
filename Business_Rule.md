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

## Business Rule 6: Guests can buy optional services during their stay, and each service must be recorded under the correct hotel and charged per person, per room or per reservation

**Constraint:** `Constraint_ValidServiceCharge` (on `Service`)
Makes sure every service is charged Per Person, Per Room or Per Reservation, and has a price above RM0. Without a valid charging basis and price, the system cannot calculate the charge.

**Trigger:** `Trigger_ValidateReservationService` (on `ReservationService`)
Runs automatically when a service is added to a reservation or changed. If the `HotelID` is not the hotel of the reservation, or the service date is outside the stay, the change is cancelled and an error message is shown. The check-in day and the check-out day both count as part of the stay.

**Procedure:** `Procedure_AddServiceToReservation`
Staff enter the reservation, the service, the date and the number of days. The procedure checks that the reservation is still active, copies its `HotelID`, works out the quantity to charge and saves the service.

| Charging basis | Quantity |
|---|---|
| Per Person | Adults and children x number of days (infants under 2 are not charged) |
| Per Room | Booked rooms x number of days |
| Per Reservation | Always 1 |

### How they work together

1. The constraint has already made sure the service has a valid charging basis and price.
2. Staff run the procedure to add a service.
3. The procedure copies the `HotelID`, works out the quantity and saves the service.
4. The trigger runs by itself and blocks the change if the hotel or the date is wrong.

### Why this supports the optimization strategy

`HotelID` is copied from `Reservation` into `ReservationService`, so service sales by hotel can be found without joining `Reservation`. A copied value can become wrong. The procedure fills it in correctly, and the trigger blocks a wrong value even if someone inserts the row without using the procedure.

### Example

Ali has booked one room at hotel 9 from 2 to 4 April, for 2 adults and 1 infant.

| Action | Result | Reason |
|---|---|---|
| Add Buffet Breakfast (RM35) for 2 days | Quantity 4, RM140 | 2 people x 2 days |
| Add Covered Parking (RM20) for 2 days | Quantity 2, RM40 | 1 room x 2 days |
| Add Private Airport Pickup (RM120) | Quantity 1, RM120 | Charged once per reservation |
| Save Ali's breakfast under hotel 2 | Blocked by the trigger | The reservation is at hotel 9 |
| Add breakfast on 10 April | Blocked by the trigger | Ali leaves on 4 April |
| Create a service charged Per Kilogram | Blocked by the constraint | Not one of the three charging bases |