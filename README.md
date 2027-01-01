# Database-Hotel-Assignment

Hotel management database for the Global Stay Hotel Group (GSHG), built in Microsoft SQL Server.

| File | What it does |
|---|---|
| `Create_Database.sql` | Creates the database `Assignment_G23_GSHG` and its 18 tables |
| `Insert_Dummy_Data.sql` | Inserts 41,509 rows of made-up data |
| `Check_Data.sql` | Checks that the data is correct |

Run the files in this order, **one time each**. Running `Insert_Dummy_Data.sql` twice duplicates the data.

## 1. Table Explanation

| Table Name | Purpose | Main Data Stored |
|---|---|---|
| **Hotel** | Manages the hotels in the group | Name, country, check-in time, check-in deadline |
| **RoomCategory** | Lists the room types | Standard, Deluxe, Family, Suite |
| **Room** | Manages each physical room | Hotel, category, room number, maximum occupancy, accessibility |
| **RoomRate** | Sets the current room prices | Weekday and weekend rate for each hotel and category |
| **Maintenance** | Tracks rooms that are out of service | Room, start and end dates, reason, hotel name, room number |
| **Guest** | Manages guest details | Name, date of birth, email, phone, guest status |
| **RatePlan** | Sets the pricing rules | No-show charge %, child discount % |
| **Reservation** | Manages each booking from start to end | Guest, hotel, dates, status, discount, cancellation details |
| **ReservationRoom** | Links a booking to its rooms | Category booked, room assigned, agreed rates, number of adults, children and infants |
| **RoomOccupant** | Records who stays in each booked room | Booked room and guest |
| **HotelEquipment** | Manages each hotel's extra beds and baby cots | Equipment type, total quantity, charge per night |
| **ReservationEquipment** | Records equipment requested for a booked room | Equipment, quantity, agreed charge |
| **Service** | Lists the optional services | Service name, type, charging basis, price |
| **ReservationService** | Records services bought by a booking | Service, hotel, date, quantity, agreed price |
| **ReservationDateChange** | Keeps the history of stay date changes | Old and new check-in and check-out dates |
| **RoomCategoryChange** | Keeps the history of room category changes | Old and new category, time of change |
| **AdditionalCharge** | Records other costs | Description and amount, such as damage or late check-out |
| **Payment** | Records payments and refunds | Hotel name, type, amount, method, date paid |

There is no Bill table. The final bill is calculated from `ReservationRoom`, `ReservationEquipment`, `ReservationService`, `AdditionalCharge`, `Reservation` (discount) and `Payment`.

## 2. Data Dictionary

**PK** is the primary key and **FK** is a foreign key. The examples come from the dummy data. All amounts are in Malaysian Ringgit (RM).

### 1. Hotel

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| HotelID | PK | INT | Identifies each hotel | 1 |
| HotelName |  | VARCHAR(100) | Name of the hotel | Global Stay Kuala Lumpur |
| Country |  | VARCHAR(50) | Country where it is located | Malaysia |
| StandardCheckInTime |  | TIME | Standard check-in time | 14:00 |
| CheckInDeadline |  | TIME | Latest check-in time before a guest is a no-show | 22:00 |

### 2. RoomCategory

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| CategoryID | PK | INT | Identifies each category | 1 |
| CategoryName |  | VARCHAR(50) | Name of the room type | Standard |

### 3. Room

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| RoomID | PK | INT | Identifies each room | 1 |
| HotelID | FK | INT | Hotel the room belongs to | 1 |
| CategoryID | FK | INT | Type of room | 1 |
| RoomNumber |  | VARCHAR(10) | Number shown on the door | 101 |
| MaxOccupancy |  | INT | Most people allowed in the room | 2 |
| IsAccessible |  | BIT | Whether it suits guests with disabilities (1 = yes, 0 = no) | 1 |

### 4. RoomRate

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| HotelID | PK, FK | INT | Hotel the price applies to | 1 |
| CategoryID | PK, FK | INT | Category the price applies to | 1 |
| WeekdayRatePerNight |  | DECIMAL(10,2) | Price per night, Sunday to Thursday (RM) | 200.00 |
| WeekendRatePerNight |  | DECIMAL(10,2) | Price per night, Friday and Saturday (RM) | 250.00 |

### 5. Maintenance

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| MaintenanceID | PK | INT | Identifies each maintenance job | 1 |
| RoomID | FK | INT | Room being repaired | 24 |
| StartDate |  | DATE | Date the work starts | 2024-01-15 |
| ExpectedEndDate |  | DATE | Date the work should finish | 2024-01-19 |
| ActualEndDate |  | DATE | Date it really finished (NULL if not finished) | 2024-01-19 |
| Reason |  | VARCHAR(100) | Why the room needs work | Electrical fault |
| HotelName |  | VARCHAR(100) | Copied hotel name, to avoid joins | Global Stay Johor Bahru |
| RoomNumber |  | VARCHAR(10) | Copied room number, to avoid joins | 104 |

### 6. Guest

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| GuestID | PK | INT | Identifies each guest | 1 |
| GuestName |  | VARCHAR(100) | Full name | Grace Rahman |
| DateOfBirth |  | DATE | Used to work out age at check-in | 1968-06-19 |
| EmailAddress |  | VARCHAR(100) | Email address (NULL for children) | guest1@example.com |
| PhoneNumber |  | VARCHAR(20) | Phone number (NULL for children) | +60 18-555 3262 |
| GuestStatus |  | VARCHAR(10) | Whether the guest record is in use | Active |

### 7. RatePlan

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| RatePlanID | PK | INT | Identifies each plan | 1 |
| PlanName |  | VARCHAR(50) | Name of the plan | Flexible |
| NoShowChargePercent |  | DECIMAL(5,2) | % charged if the guest never arrives | 50.00 |
| ChildDiscountPercent |  | DECIMAL(5,2) | % discount for a child | 50.00 |

### 8. Reservation

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| ReservationID | PK | INT | Identifies each booking | 1 |
| BookedByGuestID | FK | INT | Guest who made the booking | 1780 |
| HotelID | FK | INT | Hotel booked | 7 |
| RatePlanID | FK | INT | Rate plan used | 1 |
| BookingDateTime |  | DATETIME | When the booking was made | 2023-10-05 13:03 |
| PlannedCheckInDate |  | DATE | Planned arrival date; also decides the partition | 2024-01-12 |
| PlannedCheckOutDate |  | DATE | Planned departure date | 2024-01-15 |
| Status |  | VARCHAR(20) | Current stage: Pending, Confirmed, Checked In, Checked Out or Cancelled | Checked Out |
| ActualCheckInDateTime |  | DATETIME | When the guest really arrived | 2024-01-12 17:19 |
| ActualCheckOutDateTime |  | DATETIME | When the guest really left | 2024-01-15 11:59 |
| DiscountAmount |  | DECIMAL(10,2) | Discount given (RM) | 0.00 |
| CancellationReason |  | VARCHAR(20) | Cancelled or No-show (NULL if the booking was not cancelled) | No-show * |
| CancellationDateTime |  | DATETIME | When the cancellation or no-show was recorded | 2024-02-14 22:05 * |
| CancellationCharge |  | DECIMAL(10,2) | Cancellation or no-show charge (RM) | 294.80 * |

\* From reservation 27. Reservation 1 was completed normally, so these columns are NULL.

### 9. ReservationRoom

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| ReservationRoomID | PK | INT | Identifies each booked room | 1 |
| ReservationID | FK | INT | Booking it belongs to | 1 |
| BookedCategoryID | FK | INT | Room category the guest booked | 1 |
| AssignedRoomID | FK | INT | Actual room given (NULL until assigned) | 61 |
| AgreedWeekdayRatePerNight |  | DECIMAL(10,2) | Weekday price agreed at booking (RM) | 167.20 |
| AgreedWeekendRatePerNight |  | DECIMAL(10,2) | Weekend price agreed at booking (RM) | 211.20 |
| AdultCount |  | INT | Number of guests aged 18 and above | 2 |
| ChildCount |  | INT | Number of guests aged 2 to 17 | 0 |
| InfantCount |  | INT | Number of guests under 2 | 0 |

### 10. RoomOccupant

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| ReservationRoomID | PK, FK | INT | Booked room | 1 |
| GuestID | PK, FK | INT | Guest staying in it | 1780 |

### 11. HotelEquipment

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| HotelEquipmentID | PK | INT | Identifies each hotel's equipment type | 1 |
| HotelID | FK | INT | Hotel that owns it | 1 |
| EquipmentType |  | VARCHAR(20) | Extra bed or baby cot | Extra Bed |
| TotalQuantityOwned |  | INT | Total number the hotel owns | 5 |
| ChargePerNight |  | DECIMAL(10,2) | Price per night (RM) | 60.00 |

### 12. ReservationEquipment

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| ReservationRoomID | PK, FK | INT | Booked room that requested it | 9 |
| HotelEquipmentID | PK, FK | INT | Equipment requested | 11 |
| QuantityRequested |  | INT | Number requested | 1 |
| AgreedChargePerNight |  | DECIMAL(10,2) | Price per night agreed at booking (RM) | 114.00 |

### 13. Service

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| ServiceID | PK | INT | Identifies each service | 1 |
| ServiceName |  | VARCHAR(100) | Name of the service | Buffet Breakfast |
| ServiceType |  | VARCHAR(50) | Group it belongs to | Breakfast |
| ChargingBasis |  | VARCHAR(20) | Per Person, Per Room or Per Reservation | Per Person |
| CurrentUnitPrice |  | DECIMAL(10,2) | Current price per unit (RM) | 35.00 |

### 14. ReservationService

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| ReservationServiceID | PK | INT | Identifies each purchase | 1 |
| ReservationID | FK | INT | Booking that bought it | 3 |
| HotelID | FK | INT | Copied hotel ID, to avoid a join | 8 |
| ServiceID | FK | INT | Service bought | 1 |
| ServiceDate |  | DATE | Date of the service | 2024-01-14 |
| QuantityPurchased |  | INT | Units charged (people, rooms or nights already included) | 2 |
| AgreedUnitPrice |  | DECIMAL(10,2) | Price per unit when bought (RM) | 35.00 |

### 15. ReservationDateChange

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| DateChangeID | PK | INT | Identifies each change | 1 |
| ReservationID | FK | INT | Booking that was changed | 2 |
| ChangeDateTime |  | DATETIME | When the change was made | 2023-10-18 07:50 |
| OldCheckInDate |  | DATE | Original check-in date | 2024-01-18 |
| NewCheckInDate |  | DATE | Revised check-in date | 2024-01-19 |
| OldCheckOutDate |  | DATE | Original check-out date | 2024-01-21 |
| NewCheckOutDate |  | DATE | Revised check-out date | 2024-01-22 |

### 16. RoomCategoryChange

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| CategoryChangeID | PK | INT | Identifies each change | 1 |
| ReservationRoomID | FK | INT | Booked room that was changed | 2 |
| OldCategoryID | FK | INT | Category before the change | 2 |
| NewCategoryID | FK | INT | Category after the change | 3 |
| ChangeDateTime |  | DATETIME | When the change was made | 2023-10-18 07:50 |

### 17. AdditionalCharge

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| ChargeID | PK | INT | Identifies each charge | 1 |
| ReservationID | FK | INT | Booking that is charged | 24 |
| Description |  | VARCHAR(100) | What the charge is for | Room damage |
| Amount |  | DECIMAL(10,2) | Amount charged (RM) | 277.00 |

### 18. Payment

| Column Name | Key | Data Type | Purpose | Example |
|---|---|---|---|---|
| PaymentID | PK | INT | Identifies each transaction | 1 |
| ReservationID | FK | INT | Booking it belongs to | 4 |
| HotelName |  | VARCHAR(100) | Copied hotel name, to avoid joins | Global Stay Kuala Lumpur |
| TransactionType |  | VARCHAR(10) | Payment (money in) or Refund (money out) | Payment |
| Amount |  | DECIMAL(10,2) | Amount paid or refunded (RM) | 237.60 |
| Method |  | VARCHAR(20) | How it was paid | Debit Card |
| TransactionDateTime |  | DATETIME | When it was paid or refunded | 2023-10-18 10:08 |
