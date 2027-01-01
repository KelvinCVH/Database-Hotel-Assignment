CREATE DATABASE Assignment_G23_GSHG;
GO

USE Assignment_G23_GSHG;
GO

-- One partition for each check-in year: 2024 or earlier, 2025, 2026, 2027 or later
CREATE PARTITION FUNCTION PF_CheckInYear (DATE)
AS RANGE RIGHT FOR VALUES ('2025-01-01', '2026-01-01', '2027-01-01');
GO

CREATE PARTITION SCHEME PS_CheckInYear
AS PARTITION PF_CheckInYear ALL TO ([PRIMARY]);
GO

------------ Hotel and rooms ----------
CREATE TABLE Hotel (
    HotelID             INT IDENTITY(1,1) PRIMARY KEY,
    HotelName           VARCHAR(100),
    Country             VARCHAR(50),
    StandardCheckInTime TIME,
    CheckInDeadline     TIME
);
GO

CREATE TABLE RoomCategory (
    CategoryID   INT IDENTITY(1,1) PRIMARY KEY,
    CategoryName VARCHAR(50)
);
GO

CREATE TABLE Room (
    RoomID       INT IDENTITY(1,1) PRIMARY KEY,
    HotelID      INT REFERENCES Hotel(HotelID),
    CategoryID   INT REFERENCES RoomCategory(CategoryID),
    RoomNumber   VARCHAR(10),
    MaxOccupancy INT,
    IsAccessible BIT
);
GO

CREATE TABLE RoomRate (
    HotelID             INT REFERENCES Hotel(HotelID),
    CategoryID          INT REFERENCES RoomCategory(CategoryID),
    WeekdayRatePerNight DECIMAL(10,2),
    WeekendRatePerNight DECIMAL(10,2),
    PRIMARY KEY (HotelID, CategoryID)
);
GO

CREATE TABLE Maintenance (
    MaintenanceID   INT IDENTITY(1,1) PRIMARY KEY,
    RoomID          INT REFERENCES Room(RoomID),
    StartDate       DATE,
    ExpectedEndDate DATE,
    ActualEndDate   DATE,
    Reason          VARCHAR(100),
    HotelName       VARCHAR(100),
    RoomNumber      VARCHAR(10)
);
GO

------------ Guests and reservations ----------
CREATE TABLE Guest (
    GuestID      INT IDENTITY(1,1) PRIMARY KEY,
    GuestName    VARCHAR(100),
    DateOfBirth  DATE,
    EmailAddress VARCHAR(100),
    PhoneNumber  VARCHAR(20),
    GuestStatus  VARCHAR(10)
);
GO

CREATE TABLE RatePlan (
    RatePlanID           INT IDENTITY(1,1) PRIMARY KEY,
    PlanName             VARCHAR(50),
    NoShowChargePercent  DECIMAL(5,2),
    ChildDiscountPercent DECIMAL(5,2)
);
GO

-- The primary key is NONCLUSTERED because the clustered index below must
-- contain PlannedCheckInDate, the partitioning column
CREATE TABLE Reservation (
    ReservationID          INT IDENTITY(1,1) PRIMARY KEY NONCLUSTERED ON [PRIMARY],
    BookedByGuestID        INT REFERENCES Guest(GuestID),
    HotelID                INT REFERENCES Hotel(HotelID),
    RatePlanID             INT REFERENCES RatePlan(RatePlanID),
    BookingDateTime        DATETIME,
    PlannedCheckInDate     DATE,
    PlannedCheckOutDate    DATE,
    Status                 VARCHAR(20),
    ActualCheckInDateTime  DATETIME,
    ActualCheckOutDateTime DATETIME,
    DiscountAmount         DECIMAL(10,2),
    CancellationReason     VARCHAR(20),
    CancellationDateTime   DATETIME,
    CancellationCharge     DECIMAL(10,2)
) ON PS_CheckInYear (PlannedCheckInDate);
GO

CREATE CLUSTERED INDEX CIX_Reservation_PlannedCheckInDate
ON Reservation (PlannedCheckInDate, ReservationID)
ON PS_CheckInYear (PlannedCheckInDate);
GO

CREATE TABLE ReservationRoom (
    ReservationRoomID         INT IDENTITY(1,1) PRIMARY KEY,
    ReservationID             INT REFERENCES Reservation(ReservationID),
    BookedCategoryID          INT REFERENCES RoomCategory(CategoryID),
    AssignedRoomID            INT REFERENCES Room(RoomID),
    AgreedWeekdayRatePerNight DECIMAL(10,2),
    AgreedWeekendRatePerNight DECIMAL(10,2),
    AdultCount                INT,
    ChildCount                INT,
    InfantCount               INT
);
GO

CREATE TABLE RoomOccupant (
    ReservationRoomID INT REFERENCES ReservationRoom(ReservationRoomID),
    GuestID           INT REFERENCES Guest(GuestID),
    PRIMARY KEY (ReservationRoomID, GuestID)
);
GO

------------ Equipment and services ----------
CREATE TABLE HotelEquipment (
    HotelEquipmentID   INT IDENTITY(1,1) PRIMARY KEY,
    HotelID            INT REFERENCES Hotel(HotelID),
    EquipmentType      VARCHAR(20),
    TotalQuantityOwned INT,
    ChargePerNight     DECIMAL(10,2)
);
GO

CREATE TABLE ReservationEquipment (
    ReservationRoomID    INT REFERENCES ReservationRoom(ReservationRoomID),
    HotelEquipmentID     INT REFERENCES HotelEquipment(HotelEquipmentID),
    QuantityRequested    INT,
    AgreedChargePerNight DECIMAL(10,2),
    PRIMARY KEY (ReservationRoomID, HotelEquipmentID)
);
GO

CREATE TABLE Service (
    ServiceID        INT IDENTITY(1,1) PRIMARY KEY,
    ServiceName      VARCHAR(100),
    ServiceType      VARCHAR(50),
    ChargingBasis    VARCHAR(20),
    CurrentUnitPrice DECIMAL(10,2)
);
GO

CREATE TABLE ReservationService (
    ReservationServiceID INT IDENTITY(1,1) PRIMARY KEY,
    ReservationID        INT REFERENCES Reservation(ReservationID),
    HotelID              INT REFERENCES Hotel(HotelID),
    ServiceID            INT REFERENCES Service(ServiceID),
    ServiceDate          DATE,
    QuantityPurchased    INT,
    AgreedUnitPrice      DECIMAL(10,2)
);
GO

------------ Changes and billing ----------
CREATE TABLE ReservationDateChange (
    DateChangeID    INT IDENTITY(1,1) PRIMARY KEY,
    ReservationID   INT REFERENCES Reservation(ReservationID),
    ChangeDateTime  DATETIME,
    OldCheckInDate  DATE,
    NewCheckInDate  DATE,
    OldCheckOutDate DATE,
    NewCheckOutDate DATE
);
GO

CREATE TABLE RoomCategoryChange (
    CategoryChangeID  INT IDENTITY(1,1) PRIMARY KEY,
    ReservationRoomID INT REFERENCES ReservationRoom(ReservationRoomID),
    OldCategoryID     INT REFERENCES RoomCategory(CategoryID),
    NewCategoryID     INT REFERENCES RoomCategory(CategoryID),
    ChangeDateTime    DATETIME
);
GO


CREATE TABLE AdditionalCharge (
    ChargeID      INT IDENTITY(1,1) PRIMARY KEY,
    ReservationID INT REFERENCES Reservation(ReservationID),
    Description   VARCHAR(100),
    Amount        DECIMAL(10,2)
);
GO

CREATE TABLE Payment (
    PaymentID           INT IDENTITY(1,1) PRIMARY KEY,
    ReservationID       INT REFERENCES Reservation(ReservationID),
    HotelName           VARCHAR(100),
    TransactionType     VARCHAR(10),
    Amount              DECIMAL(10,2),
    Method              VARCHAR(20),
    TransactionDateTime DATETIME
);
GO

PRINT '18 tables have been created.'
GO
