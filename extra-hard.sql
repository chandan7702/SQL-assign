use asql2;


-- Users (Admin, Vendor, Customer roles)
CREATE TABLE Users (
  UserID INT PRIMARY KEY AUTO_INCREMENT,
  Name VARCHAR(100) NOT NULL,
  Email VARCHAR(255) UNIQUE NOT NULL,
  Role ENUM('Admin', 'Vendor', 'Customer') NOT NULL
);

-- Vendors linked to Users
CREATE TABLE Vendors (
  VendorID INT PRIMARY KEY AUTO_INCREMENT,
  UserID INT UNIQUE,
  CompanyName VARCHAR(255),
  Rating DECIMAL(3,2) DEFAULT 0,
  FOREIGN KEY (UserID) REFERENCES Users(UserID)
);

-- Products linked to Vendors
CREATE TABLE Products (
  ProductID INT PRIMARY KEY AUTO_INCREMENT,
  VendorID INT,
  Name VARCHAR(255),
  Price DECIMAL(10,2),
  StockQty INT,
  Category VARCHAR(100),
  AvgRating DECIMAL(3,2) DEFAULT 0,
  FOREIGN KEY (VendorID) REFERENCES Vendors(VendorID)
);

-- Orders by Customers
CREATE TABLE Orders (
  OrderID INT PRIMARY KEY AUTO_INCREMENT,
  CustomerID INT,
  OrderDate DATETIME,
  Status ENUM('Pending', 'Shipped', 'Delivered', 'Cancelled'),
  FOREIGN KEY (CustomerID) REFERENCES Users(UserID)
);

-- OrderItems linked to Orders and Products
CREATE TABLE OrderItems (
  OrderItemID INT PRIMARY KEY AUTO_INCREMENT,
  OrderID INT,
  ProductID INT,
  Quantity INT,
  ItemPrice DECIMAL(10,2),
  FOREIGN KEY (OrderID) REFERENCES Orders(OrderID),
  FOREIGN KEY (ProductID) REFERENCES Products(ProductID)
);

-- Payments linked to Orders
CREATE TABLE Payments (
  PaymentID INT PRIMARY KEY AUTO_INCREMENT,
  OrderID INT,
  Amount DECIMAL(10,2),
  Method ENUM('CreditCard', 'DebitCard', 'UPI', 'Wallet'),
  Status ENUM('Pending', 'Completed', 'Failed'),
  FOREIGN KEY (OrderID) REFERENCES Orders(OrderID)
);

-- Reviews by Customers on Products
CREATE TABLE Reviews (
  ReviewID INT PRIMARY KEY AUTO_INCREMENT,
  ProductID INT,
  CustomerID INT,
  Rating INT CHECK(Rating BETWEEN 1 AND 5),
  Comment TEXT,
  ReviewDate DATETIME,
  FOREIGN KEY (ProductID) REFERENCES Products(ProductID),
  FOREIGN KEY (CustomerID) REFERENCES Users(UserID)
);

-- Commissions for Vendors monthly
CREATE TABLE Commissions (
  CommissionID INT PRIMARY KEY AUTO_INCREMENT,
  VendorID INT,
  Month DATE,
  TotalSales DECIMAL(12,2),
  CommissionAmount DECIMAL(12,2),
  FOREIGN KEY (VendorID) REFERENCES Vendors(VendorID)
);

-- Audit log for actions
CREATE TABLE AuditLog (
  LogID INT PRIMARY KEY AUTO_INCREMENT,
  UserID INT,
  Action VARCHAR(50),
  TableAffected VARCHAR(100),
  Timestamp DATETIME DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (UserID) REFERENCES Users(UserID)
);



-- PlaceOrder procedure (simplified)
DELIMITER //
CREATE PROCEDURE PlaceOrder(IN p_CustomerID INT, IN p_ProductID INT, IN p_Quantity INT)
BEGIN
  DECLARE current_stock INT;
  DECLARE order_id INT;
  DECLARE item_price DECIMAL(10, 2);

  -- Check stock
  SELECT StockQty, Price INTO current_stock, item_price FROM Products WHERE ProductID = p_ProductID;
  IF current_stock < p_Quantity THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient stock';
  END IF;

  -- Start transaction
  START TRANSACTION;

  -- Create order
  INSERT INTO Orders(CustomerID, OrderDate, Status) VALUES(p_CustomerID, NOW(), 'Pending');
  SET order_id = LAST_INSERT_ID();

  -- Insert order item
  INSERT INTO OrderItems(OrderID, ProductID, Quantity, ItemPrice) VALUES(order_id, p_ProductID, p_Quantity, item_price);

  -- Update stock
  UPDATE Products SET StockQty = StockQty - p_Quantity WHERE ProductID = p_ProductID;

  -- Log action
  INSERT INTO AuditLog (UserID, Action, TableAffected) VALUES(p_CustomerID, CONCAT('Placed order ', order_id), 'Orders');

  COMMIT;
END //
DELIMITER ;

call.

-- CalculateCommission procedure
CREATE PROCEDURE CalculateCommission(IN p_VendorID INT, IN p_Month DATE)
BEGIN
  DECLARE total_sales DECIMAL(12,2);
  DECLARE commission_amt DECIMAL(12,2);

  SELECT IFNULL(SUM(oi.Quantity * oi.ItemPrice), 0) INTO total_sales 
  FROM OrderItems oi
  JOIN Orders o ON oi.OrderID = o.OrderID
  JOIN Products p ON oi.ProductID = p.ProductID
  WHERE p.VendorID = p_VendorID
    AND DATE_FORMAT(o.OrderDate, '%Y-%m') = DATE_FORMAT(p_Month, '%Y-%m')
    AND o.Status = 'Delivered';

  SET commission_amt = total_sales * 0.10;

  INSERT INTO Commissions (VendorID, Month, TotalSales, CommissionAmount) 
  VALUES(p_VendorID, p_Month, total_sales, commission_amt);
END 
DELIMITER;





-- AddReview procedure

CREATE PROCEDURE AddReview(IN p_CustomerID INT, IN p_ProductID INT, IN p_Rating INT, IN p_Comment TEXT)
BEGIN
  DECLARE purchase_count INT;

  SELECT COUNT(*) INTO purchase_count 
  FROM Orders o 
  JOIN OrderItems oi ON o.OrderID = oi.OrderID
  WHERE o.CustomerID = p_CustomerID
    AND oi.ProductID = p_ProductID
    AND o.Status = 'Delivered';

  IF purchase_count = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cannot review without purchase';
  END IF;

  INSERT INTO Reviews (ProductID, CustomerID, Rating, Comment, ReviewDate)
  VALUES (p_ProductID, p_CustomerID, p_Rating, p_Comment, NOW());
END 







-- Deduct stock and prevent insert if insufficient stock

CREATE TRIGGER before_orderitem_insert
BEFORE INSERT ON OrderItems
FOR EACH ROW
BEGIN
  DECLARE stock INT;
  SELECT StockQty INTO stock FROM Products WHERE ProductID = NEW.ProductID;
  IF stock < NEW.Quantity THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Insufficient stock for product';
  END IF;
END 


-- Log Products updates by Vendors or Admins

CREATE TRIGGER after_product_update
AFTER UPDATE ON Products
FOR EACH ROW
BEGIN
  -- Example: Assuming user context available via session variable @current_user_id and @current_user_role
  IF @current_user_role IN ('Admin', 'Vendor') THEN
    INSERT INTO AuditLog(UserID, Action, TableAffected)
    VALUES(@current_user_id, CONCAT('Updated Product ', NEW.ProductID), 'Products');
  END IF;
END 

-- Update Product average rating after review insert
DELIMITER //
CREATE TRIGGER after_review_insert
AFTER INSERT ON Reviews
FOR EACH ROW
BEGIN
  DECLARE avg_rating DECIMAL(3,2);
  SELECT AVG(Rating) INTO avg_rating FROM Reviews WHERE ProductID = NEW.ProductID;
  UPDATE Products SET AvgRating = avg_rating WHERE ProductID = NEW.ProductID;
END 







-- Top 5 products by sales quantity
SELECT p.ProductID, p.Name, SUM(oi.Quantity) AS TotalSold
FROM OrderItems oi
JOIN Products p ON oi.ProductID = p.ProductID
GROUP BY p.ProductID, p.Name
ORDER BY TotalSold DESC
LIMIT 5;

-- Vendor-wise monthly sales and commissions
SELECT v.VendorID, v.CompanyName, DATE_FORMAT(c.Month, '%Y-%m') AS Month,
       c.TotalSales, c.CommissionAmount
FROM Commissions c
JOIN Vendors v ON c.VendorID = v.VendorID
ORDER BY v.VendorID, Month;

-- Customers with most orders and highest spending
SELECT u.UserID, u.Name,
       COUNT(DISTINCT o.OrderID) AS OrdersCount,
       IFNULL(SUM(oi.Quantity * oi.ItemPrice), 0) AS TotalSpent
FROM Users u
LEFT JOIN Orders o ON u.UserID = o.CustomerID
LEFT JOIN OrderItems oi ON o.OrderID = oi.OrderID
WHERE u.Role = 'Customer'
GROUP BY u.UserID, u.Name
ORDER BY TotalSpent DESC, OrdersCount DESC
LIMIT 10;

-- Average rating per product and vendor
SELECT p.ProductID, p.Name AS ProductName, p.AvgRating,
       v.VendorID, v.CompanyName, AVG(p.AvgRating) OVER (PARTITION BY v.VendorID) AS VendorAvgRating
FROM Products p
JOIN Vendors v ON p.VendorID = v.VendorID
ORDER BY VendorAvgRating DESC;







-- Insert Users (Admins, Vendors, Customers)
INSERT INTO Users (Name, Email, Role) VALUES
('Admin User', 'admin@example.com', 'Admin'),
('Vendor One', 'vendor1@example.com', 'Vendor'),
('Vendor Two', 'vendor2@example.com', 'Vendor'),
('Customer One', 'cust1@example.com', 'Customer'),
('Customer Two', 'cust2@example.com', 'Customer');

-- Insert Vendors linked to Vendor Users (assuming UserID 2 and 3)
INSERT INTO Vendors (UserID, CompanyName) VALUES
(2, 'Vendor One Inc.'),
(3, 'Vendor Two Ltd.');




-- Insert Products for Vendors
INSERT INTO Products (VendorID, Name, Price, StockQty, Category) VALUES
(1, 'Product A', 100.00, 50, 'Electronics'),
(1, 'Product B', 150.00, 30, 'Electronics'),
(2, 'Product C', 200.00, 20, 'Books');

-- Insert Orders placed by Customers (UserID 4 and 5)
INSERT INTO Orders (CustomerID, OrderDate, Status) VALUES
(4, '2025-09-01 10:00:00', 'Delivered'),
(5, '2025-09-02 15:00:00', 'Pending');

-- Insert OrderItems linking Orders and Products
INSERT INTO OrderItems (OrderID, ProductID, Quantity, ItemPrice) VALUES
(1, 1, 2, 100.00),
(1, 2, 1, 150.00),
(2, 3, 1, 200.00);

-- Insert Payments for Orders
INSERT INTO Payments (OrderID, Amount, Method, Status) VALUES
(1, 350.00, 'CreditCard', 'Completed'),
(2, 200.00, 'UPI', 'Pending');

-- Insert Reviews by Customers on Products
INSERT INTO Reviews (ProductID, CustomerID, Rating, Comment, ReviewDate) VALUES
(1, 4, 5, 'Great product!', '2025-09-10'),
(2, 4, 4, 'Good value', '2025-09-12'),
(3, 5, 3, 'Average book', '2025-09-13');

-- Insert initial Commissions (dummy placeholders for vendors)
INSERT INTO Commissions (VendorID, Month, TotalSales, CommissionAmount) VALUES
(1, '2025-09-01', 250.00, 25.00),
(2, '2025-09-01', 200.00, 20.00);

-- Insert an Audit Log entry example
INSERT INTO AuditLog (UserID, Action, TableAffected) VALUES
(2, 'Updated product stock', 'Products');






