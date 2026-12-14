CREATE DATABASE IF NOT EXISTS slowtest;
USE slowtest;

CREATE TABLE orders (
    id INT AUTO_INCREMENT PRIMARY KEY,
    user_id INT NOT NULL,
    status VARCHAR(20) NOT NULL,
    amount DECIMAL(10,2) NOT NULL,
    created_at DATETIME NOT NULL,
    remark VARCHAR(200),
    INDEX idx_user_id (user_id)
) ENGINE=InnoDB;

DELIMITER $$
CREATE PROCEDURE generate_orders()
BEGIN
    DECLARE i INT DEFAULT 1;
    WHILE i <= 1000000 DO
        INSERT INTO orders (user_id, status, amount, created_at, remark)
        VALUES (
            FLOOR(1 + RAND() * 10000),
            ELT(FLOOR(1 + RAND() * 4), 'pending', 'paid', 'shipped', 'cancelled'),
            ROUND(RAND() * 1000, 2),
            DATE_SUB(NOW(), INTERVAL FLOOR(RAND() * 365) DAY),
            CONCAT('remark_', FLOOR(RAND() * 1000))
        );
        SET i = i + 1;
    END WHILE;
END$$
DELIMITER ;

CALL generate_orders();
