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
    HotelName           VARCHAR(100) NOT NULL,
    Country             VARCHAR(50) NOT NULL,
    StandardCheckInTime TIME NOT NULL,
    CheckInDeadline     TIME NOT NULL
);
GO

CREATE TABLE RoomCategory (
    CategoryID   INT IDENTITY(1,1) PRIMARY KEY,
    CategoryName VARCHAR(50) NOT NULL,
);
GO

CREATE TABLE Room (
    RoomID       INT IDENTITY(1,1) PRIMARY KEY,
    HotelID      INT NOT NULL REFERENCES Hotel(HotelID),
    CategoryID   INT NOT NULL REFERENCES RoomCategory(CategoryID),
    RoomNumber   VARCHAR(10) NOT NULL,
    MaxOccupancy INT NOT NULL,
    IsAccessible BIT NOT NULL,
);
GO

CREATE TABLE RoomRate (
    HotelID             INT NOT NULL REFERENCES Hotel(HotelID),
    CategoryID          INT NOT NULL REFERENCES RoomCategory(CategoryID),
    WeekdayRatePerNight DECIMAL(10,2) NOT NULL,
    WeekendRatePerNight DECIMAL(10,2) NOT NULL,
    PRIMARY KEY (HotelID, CategoryID)
);
GO

CREATE TABLE Maintenance (
    MaintenanceID   INT IDENTITY(1,1) PRIMARY KEY,
    RoomID          INT NOT NULL REFERENCES Room(RoomID),
    StartDate       DATE NOT NULL,
    ExpectedEndDate DATE NOT NULL,
    ActualEndDate   DATE NULL,
    Reason          VARCHAR(100) NOT NULL,
    HotelName       VARCHAR(100) NOT NULL,
    RoomNumber      VARCHAR(10) NOT NULL
);
GO

------------ Guests and reservations ----------
CREATE TABLE Guest (
    GuestID      INT IDENTITY(1,1) PRIMARY KEY,
    GuestName    VARCHAR(100) NOT NULL,
    DateOfBirth  DATE NOT NULL,
    EmailAddress VARCHAR(100),
    PhoneNumber  VARCHAR(20),
    GuestStatus  VARCHAR(10)
);
GO

CREATE TABLE RatePlan (
    RatePlanID           INT IDENTITY(1,1) PRIMARY KEY,
    PlanName             VARCHAR(50) NOT NULL,
    NoShowChargePercent  DECIMAL(5,2) NOT NULL,
    ChildDiscountPercent DECIMAL(5,2) NOT NULL
);
GO

-- The primary key is NONCLUSTERED because the clustered index below must
-- contain PlannedCheckInDate, the partitioning column
CREATE TABLE Reservation (
    ReservationID          INT IDENTITY(1,1) PRIMARY KEY NONCLUSTERED ON [PRIMARY],
    BookedByGuestID        INT NOT NULL REFERENCES Guest(GuestID),
    HotelID                INT NOT NULL REFERENCES Hotel(HotelID),
    RatePlanID             INT NOT NULL REFERENCES RatePlan(RatePlanID),
    BookingDateTime        DATETIME NOT NULL,
    PlannedCheckInDate     DATE NOT NULL,
    PlannedCheckOutDate    DATE NOT NULL,
    Status                 VARCHAR(20) NOT NULL,
    ActualCheckInDateTime  DATETIME NULL,
    ActualCheckOutDateTime DATETIME NULL,
    DiscountAmount        DECIMAL(10,2) NOT NULL,
    CancellationReason    VARCHAR(20) NULL,
    CancellationDateTime  DATETIME NULL,
    CancellationCharge    DECIMAL(10,2) NULL
) ON PS_CheckInYear (PlannedCheckInDate);
GO

CREATE CLUSTERED INDEX CIX_Reservation_PlannedCheckInDate
ON Reservation (PlannedCheckInDate, ReservationID)
ON PS_CheckInYear (PlannedCheckInDate);
GO

CREATE TABLE ReservationRoom (
    ReservationRoomID INT IDENTITY(1,1) PRIMARY KEY,
    ReservationID     INT NOT NULL REFERENCES Reservation(ReservationID),
    BookedCategoryID  INT NOT NULL REFERENCES RoomCategory(CategoryID),
    AssignedRoomID    INT REFERENCES Room(RoomID),
    BookingPrice      DECIMAL(10,2) NOT NULL,
    AdultCount        INT NOT NULL,
    ChildCount        INT NOT NULL,
    InfantCount       INT NOT NULL
);
GO

CREATE TABLE RoomOccupant (
    ReservationRoomID INT NOT NULL REFERENCES ReservationRoom(ReservationRoomID),
    GuestID           INT NOT NULL REFERENCES Guest(GuestID),
    PRIMARY KEY (ReservationRoomID, GuestID)
);
GO

------------ Equipment and services ----------
CREATE TABLE HotelEquipment (
    HotelEquipmentID   INT IDENTITY(1,1) PRIMARY KEY,
    HotelID            INT NOT NULL REFERENCES Hotel(HotelID),
    EquipmentType      VARCHAR(20) NOT NULL,
    TotalQuantityOwned INT NOT NULL,
    ChargePerNight     DECIMAL(10,2) NOT NULL
);
GO

CREATE TABLE ReservationEquipment (
    ReservationRoomID INT NOT NULL REFERENCES ReservationRoom(ReservationRoomID),
    HotelEquipmentID  INT NOT NULL REFERENCES HotelEquipment(HotelEquipmentID),
    QuantityRequested INT NOT NULL,
    PRIMARY KEY (ReservationRoomID, HotelEquipmentID)
);
GO

CREATE TABLE Service (
    ServiceID     INT IDENTITY(1,1) PRIMARY KEY,
    ServiceName   VARCHAR(100) NOT NULL,
    ServiceType   VARCHAR(50) NOT NULL,
    ChargingBasis VARCHAR(20) NOT NULL,
    UnitPrice     DECIMAL(10,2) NOT NULL
);
GO

CREATE TABLE ReservationService (
    ReservationServiceID INT IDENTITY(1,1) PRIMARY KEY,
    ReservationID        INT NOT NULL REFERENCES Reservation(ReservationID),
    HotelID              INT NOT NULL REFERENCES Hotel(HotelID),
    ServiceID            INT NOT NULL REFERENCES Service(ServiceID),
    ServiceDate          DATE NOT NULL,
    QuantityPurchased    INT NOT NULL
);
GO

------------ Changes and billing ----------
CREATE TABLE ReservationDateChange (
    DateChangeID    INT IDENTITY(1,1) PRIMARY KEY,
    ReservationID   INT NOT NULL REFERENCES Reservation(ReservationID),
    ChangeDateTime  DATETIME NOT NULL,
    OldCheckInDate  DATE NOT NULL,
    NewCheckInDate  DATE NOT NULL,
    OldCheckOutDate DATE NOT NULL,
    NewCheckOutDate DATE NOT NULL
);
GO

CREATE TABLE RoomCategoryChange (
    CategoryChangeID  INT IDENTITY(1,1) PRIMARY KEY,
    ReservationRoomID INT NOT NULL REFERENCES ReservationRoom(ReservationRoomID),
    OldCategoryID     INT NOT NULL REFERENCES RoomCategory(CategoryID),
    NewCategoryID     INT NOT NULL REFERENCES RoomCategory(CategoryID),
    ChangeDateTime    DATETIME NOT NULL
);
GO


CREATE TABLE AdditionalCharge (
    ChargeID      INT IDENTITY(1,1) PRIMARY KEY,
    ReservationID INT NOT NULL REFERENCES Reservation(ReservationID),
    Description   VARCHAR(100) NOT NULL,
    Amount        DECIMAL(10,2) NOT NULL
);
GO

CREATE TABLE Payment (
    PaymentID           INT IDENTITY(1,1) PRIMARY KEY,
    ReservationID       INT NOT NULL REFERENCES Reservation(ReservationID),
    HotelName           VARCHAR(100) NOT NULL,
    TransactionType     VARCHAR(10) NOT NULL,
    Amount              DECIMAL(10,2) NOT NULL,
    Method              VARCHAR(20) NOT NULL,
    TransactionDateTime DATETIME NOT NULL
);
GO

PRINT '18 tables have been created.'
GO
