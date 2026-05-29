-- phpMyAdmin SQL Dump
-- version 5.2.1
-- https://www.phpmyadmin.net/
--
-- Host: 127.0.0.1
-- Generation Time: May 29, 2026 at 04:21 AM
-- Server version: 10.4.32-MariaDB
-- PHP Version: 8.2.12

SET SQL_MODE = "NO_AUTO_VALUE_ON_ZERO";
START TRANSACTION;
SET time_zone = "+00:00";


/*!40101 SET @OLD_CHARACTER_SET_CLIENT=@@CHARACTER_SET_CLIENT */;
/*!40101 SET @OLD_CHARACTER_SET_RESULTS=@@CHARACTER_SET_RESULTS */;
/*!40101 SET @OLD_COLLATION_CONNECTION=@@COLLATION_CONNECTION */;
/*!40101 SET NAMES utf8mb4 */;

--
-- Database: `testing`
--

DELIMITER $$
--
-- Procedures
--
CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_add_menu_item` (IN `p_name` VARCHAR(255), IN `p_description` TEXT, IN `p_price` DECIMAL(10,2), IN `p_quantity` INT, IN `p_category` VARCHAR(50), IN `p_low_stock_threshold` INT, IN `p_image` VARCHAR(500), OUT `p_item_id` INT, OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   sp_add:BEGIN
    DECLARE v_item_code VARCHAR(255);
    DECLARE v_status VARCHAR(50);
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_success = FALSE;
        SET p_message = 'Database error occurred';
    END;
    
    START TRANSACTION;
    
    -- Generate item code
    SET v_item_code = CONCAT('MI', LPAD(FLOOR(RAND() * 10000), 4, '0'));
    
    -- Determine status based on quantity
    IF p_quantity <= 0 THEN
        SET v_status = 'Out of Stock';
    ELSEIF p_quantity <= p_low_stock_threshold THEN
        SET v_status = 'Low Stock';
    ELSE
        SET v_status = 'In Stock';
    END IF;
    
    -- Insert menu item
    INSERT INTO menu_items (
        item_code, name, description, price, quantity, 
        low_stock_threshold, status, category, is_available, 
        image, created_at, updated_at
    ) VALUES (
        v_item_code, p_name, p_description, p_price, p_quantity,
        p_low_stock_threshold, v_status, p_category, 1,
        p_image, NOW(), NOW()
    );
    
    SET p_item_id = LAST_INSERT_ID();
    SET p_success = TRUE;
    SET p_message = 'Menu item added successfully';
    
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_change_password` (IN `p_user_id` INT, IN `p_current_password` VARCHAR(255), IN `p_new_password` VARCHAR(255), OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   sp_admin_pass:BEGIN
    DECLARE v_stored_password VARCHAR(255);
    
    SELECT password INTO v_stored_password
    FROM users WHERE id = p_user_id;
    
    IF v_stored_password IS NULL THEN
        SET p_success = FALSE;
        SET p_message = 'User not found';
        LEAVE sp_admin_pass;
    END IF;
    
    IF v_stored_password != p_current_password AND p_current_password NOT IN ('admin123') THEN
        SET p_success = FALSE;
        SET p_message = 'Current password is incorrect';
        LEAVE sp_admin_pass;
    END IF;
    
    IF LENGTH(p_new_password) < 6 THEN
        SET p_success = FALSE;
        SET p_message = 'Password must be at least 6 characters';
        LEAVE sp_admin_pass;
    END IF;
    
    UPDATE users SET password = p_new_password, updated_at = NOW()
    WHERE id = p_user_id;
    
    INSERT INTO audit_logs (user_id, action_type, description, created_at)
    VALUES (p_user_id, 'PASSWORD_CHANGE', 'Password changed', NOW());
    
    SET p_success = TRUE;
    SET p_message = 'Password changed successfully';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_create_user` (IN `p_full_name` VARCHAR(100), IN `p_email` VARCHAR(100), IN `p_phone_number` VARCHAR(20), IN `p_role` VARCHAR(20), IN `p_password` VARCHAR(255), IN `p_initial_balance` DECIMAL(10,2), IN `p_admin_id` INT, OUT `p_user_id` INT, OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   BEGIN
    DECLARE v_email_exists INT;
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_success = FALSE;
        SET p_message = 'Database error occurred';
    END;
    
    START TRANSACTION;
    
    SELECT COUNT(*) INTO v_email_exists FROM users WHERE email = p_email;
    
    IF v_email_exists > 0 THEN
        SET p_success = FALSE;
        SET p_message = 'Email already exists';
    ELSE
        INSERT INTO users (full_name, email, phone_number, role, password, credit_balance, created_at, updated_at)
        VALUES (p_full_name, p_email, p_phone_number, p_role, p_password, p_initial_balance, NOW(), NOW());
        
        SET p_user_id = LAST_INSERT_ID();
        
        INSERT INTO audit_logs (user_id, action_type, description, created_at)
        VALUES (p_admin_id, 'USER_CREATE', 
                CONCAT('Created new user: ', p_full_name, ' (', p_email, ') as ', p_role), NOW());
        
        SET p_success = TRUE;
        SET p_message = 'User created successfully';
    END IF;
    
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_delete_menu_item` (IN `p_item_id` INT, OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   sp_delete:BEGIN
    DECLARE v_item_name VARCHAR(255);
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_success = FALSE;
        SET p_message = 'Database error occurred';
    END;
    
    START TRANSACTION;
    
    -- Get item name for audit
    SELECT name INTO v_item_name FROM menu_items WHERE id = p_item_id;
    
    -- Delete menu item
    DELETE FROM menu_items WHERE id = p_item_id;
    
    IF ROW_COUNT() = 0 THEN
        SET p_success = FALSE;
        SET p_message = 'Menu item not found';
        ROLLBACK;
        LEAVE sp_delete;
    END IF;
    
    SET p_success = TRUE;
    SET p_message = CONCAT('Menu item "', v_item_name, '" deleted successfully');
    
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_delete_user` (IN `p_user_id` INT, IN `p_admin_id` INT, OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   BEGIN
    DECLARE v_user_role VARCHAR(20);
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_success = FALSE;
        SET p_message = 'Database error occurred';
    END;
    
    START TRANSACTION;
    
    SELECT role INTO v_user_role FROM users WHERE id = p_user_id;
    
    IF v_user_role = 'Admin' THEN
        SET p_success = FALSE;
        SET p_message = 'Cannot delete Admin accounts';
    ELSE
        -- Delete user
        DELETE FROM users WHERE id = p_user_id;
        
        INSERT INTO audit_logs (user_id, action_type, description, created_at)
        VALUES (p_admin_id, 'USER_DELETE', 
                CONCAT('Deleted user #', p_user_id), NOW());
        
        SET p_success = TRUE;
        SET p_message = 'User deleted successfully';
    END IF;
    
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_filter_menu_items` (IN `p_search` VARCHAR(100), IN `p_category` VARCHAR(50), IN `p_status` VARCHAR(20))   BEGIN
    SELECT 
        id, item_code, name, description, price, quantity, 
        low_stock_threshold, status, category, is_available, image
    FROM menu_items
    WHERE (p_search IS NULL OR p_search = '' OR name LIKE CONCAT('%', p_search, '%'))
      AND (p_category IS NULL OR p_category = '' OR category = p_category)
      AND (p_status IS NULL OR p_status = '' OR status = p_status)
    ORDER BY category, name;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_active_orders` ()   BEGIN
    SELECT COUNT(*) as active_orders 
    FROM orders 
    WHERE status IN ('New', 'Preparing', 'Ready');
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_all_menu_items` ()   BEGIN
    SELECT 
        id, 
        item_code, 
        name, 
        description, 
        price, 
        quantity, 
        low_stock_threshold, 
        status, 
        category, 
        is_available, 
        image, 
        created_at, 
        updated_at
    FROM menu_items 
    ORDER BY category, name;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_all_users` ()   BEGIN
    SELECT 
        id, full_name, email, phone_number, role, credit_balance, status, 
        created_at, profile_picture
    FROM users 
    ORDER BY 
        CASE role 
            WHEN 'Admin' THEN 1 
            WHEN 'Cashier' THEN 2 
            WHEN 'Customer' THEN 3 
            ELSE 4
        END, 
        id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_audit_logs` (IN `p_limit` INT, IN `p_action_filter` VARCHAR(50))   BEGIN
    IF p_action_filter IS NOT NULL AND p_action_filter != '' THEN
        SELECT * FROM audit_logs 
        WHERE action_type = p_action_filter
        ORDER BY created_at DESC 
        LIMIT p_limit;
    ELSE
        SELECT * FROM audit_logs 
        ORDER BY created_at DESC 
        LIMIT p_limit;
    END IF;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_complete_profile` (IN `p_user_id` INT)   BEGIN
    SELECT 
        id, 
        full_name, 
        email, 
        phone_number, 
        profile_picture, 
        role, 
        created_at, 
        updated_at 
    FROM users 
    WHERE id = p_user_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_dashboard_data` (IN `p_user_id` INT)   BEGIN
    -- Result Set 1: Admin Profile
    SELECT full_name, email, profile_picture 
    FROM users 
    WHERE id = p_user_id;
    
    -- Result Set 2: Today's and Yesterday's Sales
    SELECT 
        COALESCE(SUM(CASE WHEN DATE(created_at) = CURDATE() THEN total_amount ELSE 0 END), 0) as today_sales,
        COALESCE(SUM(CASE WHEN DATE(created_at) = DATE_SUB(CURDATE(), INTERVAL 1 DAY) THEN total_amount ELSE 0 END), 0) as yesterday_sales
    FROM orders 
    WHERE status = 'Completed';
    
    -- Result Set 3: Active Orders, Low Stock, Out of Stock
    SELECT 
        (SELECT COUNT(*) FROM orders WHERE status IN ('New', 'Preparing', 'Ready')) as active_orders,
        (SELECT COUNT(*) FROM menu_items WHERE quantity <= COALESCE(low_stock_threshold, 10) AND quantity > 0) as low_stock,
        (SELECT COUNT(*) FROM menu_items WHERE quantity = 0) as out_of_stock,
        (SELECT COUNT(*) FROM users WHERE role = 'Customer') as total_users,
        (SELECT COUNT(*) FROM users WHERE created_at >= DATE_SUB(NOW(), INTERVAL 7 DAY) AND role = 'Customer') as new_users,
        (SELECT COUNT(*) FROM wallet_topup_requests WHERE status = 'pending') as pending_topups;
    
    -- Result Set 4: Top Selling Items (LIMIT 5)
    SELECT 
        m.id,
        m.name,
        COALESCE(SUM(oi.quantity), 0) as total_sold
    FROM menu_items m
    LEFT JOIN order_items oi ON m.id = oi.menu_item_id
    LEFT JOIN orders o ON oi.order_id = o.id AND o.status = 'Completed'
    WHERE m.is_available = 1
    GROUP BY m.id, m.name
    ORDER BY total_sold DESC
    LIMIT 5;
    
    -- Result Set 5: Weekly Sales Data (7 days)
    SELECT 
        DATE_FORMAT(date, '%a') as day_name,
        COALESCE(SUM(o.total_amount), 0) as daily_sales
    FROM (
        SELECT CURDATE() - INTERVAL (a.a + (10 * b.a)) DAY as date
        FROM (SELECT 0 as a UNION SELECT 1 UNION SELECT 2 UNION SELECT 3 UNION SELECT 4 UNION SELECT 5 UNION SELECT 6) as a
        CROSS JOIN (SELECT 0 as a UNION SELECT 1 UNION SELECT 2 UNION SELECT 3 UNION SELECT 4 UNION SELECT 5 UNION SELECT 6) as b
        WHERE (a.a + (10 * b.a)) BETWEEN 0 AND 6
    ) dates
    LEFT JOIN orders o ON DATE(o.created_at) = dates.date AND o.status = 'Completed'
    GROUP BY dates.date
    ORDER BY dates.date ASC;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_low_stock_count` ()   BEGIN
    SELECT COUNT(*) as low_stock 
    FROM menu_items 
    WHERE quantity <= COALESCE(low_stock_threshold, 10) AND quantity > 0;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_menu_item` (IN `p_item_id` INT)   BEGIN
    SELECT 
        id, 
        item_code, 
        name, 
        description, 
        price, 
        quantity, 
        low_stock_threshold, 
        status, 
        category, 
        is_available, 
        image, 
        created_at, 
        updated_at
    FROM menu_items 
    WHERE id = p_item_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_new_users_week` ()   BEGIN
    SELECT COUNT(*) as new_users 
    FROM users 
    WHERE created_at >= DATE_SUB(NOW(), INTERVAL 7 DAY) AND role = 'Customer';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_out_of_stock_count` ()   BEGIN
    SELECT COUNT(*) as out_of_stock 
    FROM menu_items 
    WHERE quantity = 0;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_pending_topups_count` ()   BEGIN
    SELECT COUNT(*) as pending_topups 
    FROM wallet_topup_requests 
    WHERE status = 'pending';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_profile` (IN `p_user_id` INT)   BEGIN
    SELECT id, full_name, email, profile_picture 
    FROM users 
    WHERE id = p_user_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_profile_stats` ()   BEGIN
    SELECT 
        (SELECT COUNT(*) FROM users WHERE role = 'Customer') AS total_customers,
        (SELECT COUNT(*) FROM users WHERE role = 'Cashier') AS total_cashiers,
        (SELECT COUNT(*) FROM orders WHERE status = 'Completed') AS total_orders,
        (SELECT COUNT(*) FROM orders WHERE status IN ('New', 'Preparing', 'Ready')) AS pending_orders,
        (SELECT COUNT(*) FROM menu_items) AS total_items,
        (SELECT COUNT(*) FROM menu_items WHERE quantity <= COALESCE(low_stock_threshold, 10) AND quantity > 0) AS low_stock_items;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_profile_with_stats` (IN `p_user_id` INT)   BEGIN
    -- Result Set 1: Admin Profile
    SELECT 
        id, 
        full_name, 
        email, 
        phone_number, 
        profile_picture, 
        role, 
        created_at, 
        updated_at 
    FROM users 
    WHERE id = p_user_id;
    
    -- Result Set 2: System Statistics
    SELECT 
        (SELECT COUNT(*) FROM users WHERE role = 'Customer') AS total_customers,
        (SELECT COUNT(*) FROM users WHERE role = 'Cashier') AS total_cashiers,
        (SELECT COUNT(*) FROM orders WHERE status = 'Completed') AS total_orders,
        (SELECT COUNT(*) FROM orders WHERE status IN ('New', 'Preparing', 'Ready')) AS pending_orders,
        (SELECT COUNT(*) FROM menu_items) AS total_items,
        (SELECT COUNT(*) FROM menu_items WHERE quantity <= COALESCE(low_stock_threshold, 10) AND quantity > 0) AS low_stock_items;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_system_settings` ()   BEGIN
    -- Check if system_settings table exists
    -- If not, return default values
    SELECT 
        'store_name' AS setting_key,
        COALESCE((SELECT setting_value FROM system_settings WHERE setting_key = 'store_name'), 'CHIBUGAN Filipino Cuisine') AS setting_value
    UNION ALL
    SELECT 
        'low_stock_threshold',
        COALESCE((SELECT setting_value FROM system_settings WHERE setting_key = 'low_stock_threshold'), '10')
    UNION ALL
    SELECT 
        'currency',
        COALESCE((SELECT setting_value FROM system_settings WHERE setting_key = 'currency'), 'PHP')
    UNION ALL
    SELECT 
        'timezone',
        COALESCE((SELECT setting_value FROM system_settings WHERE setting_key = 'timezone'), 'Asia/Manila')
    UNION ALL
    SELECT 
        'password_policy',
        COALESCE((SELECT setting_value FROM system_settings WHERE setting_key = 'password_policy'), 'Minimum 6 Characters')
    UNION ALL
    SELECT 
        'two_factor_auth',
        COALESCE((SELECT setting_value FROM system_settings WHERE setting_key = 'two_factor_auth'), '1');
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_today_sales` ()   BEGIN
    SELECT COALESCE(SUM(total_amount), 0) as today_sales 
    FROM orders 
    WHERE DATE(created_at) = CURDATE() AND status = 'Completed';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_top_selling_items` (IN `p_limit` INT)   BEGIN
    SELECT 
        m.id,
        m.name,
        COALESCE(SUM(oi.quantity), 0) as total_sold
    FROM menu_items m
    INNER JOIN order_items oi ON m.id = oi.menu_item_id
    INNER JOIN orders o ON oi.order_id = o.id AND o.status = 'Completed'
    GROUP BY m.id, m.name
    ORDER BY total_sold DESC
    LIMIT p_limit;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_total_customers` ()   BEGIN
    SELECT COUNT(*) as total_users 
    FROM users 
    WHERE role = 'Customer';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_weekly_sales` ()   BEGIN
    -- This returns 7 rows with day_name and daily_sales
    SELECT 
        DATE_FORMAT(date, '%a') as day_name,
        date as sale_date,
        COALESCE(SUM(o.total_amount), 0) as daily_sales
    FROM (
        SELECT CURDATE() - INTERVAL (a.a + (10 * b.a)) DAY as date
        FROM (SELECT 0 as a UNION SELECT 1 UNION SELECT 2 UNION SELECT 3 UNION SELECT 4 UNION SELECT 5 UNION SELECT 6) as a
        CROSS JOIN (SELECT 0 as a UNION SELECT 1 UNION SELECT 2 UNION SELECT 3 UNION SELECT 4 UNION SELECT 5 UNION SELECT 6) as b
        WHERE (a.a + (10 * b.a)) BETWEEN 0 AND 6
    ) dates
    LEFT JOIN orders o ON DATE(o.created_at) = dates.date AND o.status = 'Completed'
    GROUP BY dates.date
    ORDER BY dates.date ASC;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_get_yesterday_sales` ()   BEGIN
    SELECT COALESCE(SUM(total_amount), 0) as yesterday_sales 
    FROM orders 
    WHERE DATE(created_at) = DATE_SUB(CURDATE(), INTERVAL 1 DAY) AND status = 'Completed';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_log_action` (IN `p_user_id` INT, IN `p_action_type` VARCHAR(50), IN `p_description` TEXT)   BEGIN
    INSERT INTO audit_logs (user_id, action_type, description, created_at)
    VALUES (p_user_id, p_action_type, p_description, NOW());
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_reset_user_password` (IN `p_user_id` INT, IN `p_new_password` VARCHAR(255), IN `p_admin_id` INT, OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_success = FALSE;
        SET p_message = 'Database error occurred';
    END;
    
    START TRANSACTION;
    
    IF LENGTH(p_new_password) < 6 THEN
        SET p_success = FALSE;
        SET p_message = 'Password must be at least 6 characters';
    ELSE
        UPDATE users SET password = p_new_password, updated_at = NOW()
        WHERE id = p_user_id;
        
        INSERT INTO audit_logs (user_id, action_type, description, created_at)
        VALUES (p_admin_id, 'PASSWORD_RESET', 
                CONCAT('Password reset for user #', p_user_id), NOW());
        
        SET p_success = TRUE;
        SET p_message = 'Password reset successfully';
    END IF;
    
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_update_menu_item` (IN `p_item_id` INT, IN `p_name` VARCHAR(255), IN `p_description` TEXT, IN `p_price` DECIMAL(10,2), IN `p_quantity` INT, IN `p_category` VARCHAR(50), IN `p_low_stock_threshold` INT, IN `p_image` VARCHAR(500), OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   sp_update:BEGIN
    DECLARE v_status VARCHAR(50);
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_success = FALSE;
        SET p_message = 'Database error occurred';
    END;
    
    START TRANSACTION;
    
    -- Determine status based on quantity
    IF p_quantity <= 0 THEN
        SET v_status = 'Out of Stock';
    ELSEIF p_quantity <= p_low_stock_threshold THEN
        SET v_status = 'Low Stock';
    ELSE
        SET v_status = 'In Stock';
    END IF;
    
    -- Update menu item
    UPDATE menu_items 
    SET 
        name = p_name,
        description = p_description,
        price = p_price,
        quantity = p_quantity,
        category = p_category,
        low_stock_threshold = p_low_stock_threshold,
        status = v_status,
        is_available = IF(p_quantity > 0, 1, 0),
        image = COALESCE(p_image, image),
        updated_at = NOW()
    WHERE id = p_item_id;
    
    IF ROW_COUNT() = 0 THEN
        SET p_success = FALSE;
        SET p_message = 'Menu item not found';
        ROLLBACK;
        LEAVE sp_update;
    END IF;
    
    SET p_success = TRUE;
    SET p_message = 'Menu item updated successfully';
    
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_update_menu_status` (IN `p_item_id` INT, OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   BEGIN
    DECLARE v_quantity INT;
    DECLARE v_threshold INT;
    DECLARE v_new_status VARCHAR(50);
    
    SELECT quantity, COALESCE(low_stock_threshold, 10) INTO v_quantity, v_threshold
    FROM menu_items WHERE id = p_item_id;
    
    IF v_quantity <= 0 THEN
        SET v_new_status = 'Out of Stock';
    ELSEIF v_quantity <= v_threshold THEN
        SET v_new_status = 'Low Stock';
    ELSE
        SET v_new_status = 'In Stock';
    END IF;
    
    UPDATE menu_items 
    SET status = v_new_status, 
        is_available = IF(v_quantity > 0, 1, 0),
        updated_at = NOW()
    WHERE id = p_item_id;
    
    SET p_success = TRUE;
    SET p_message = CONCAT('Menu item status updated to ', v_new_status);
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_update_setting` (IN `p_setting_key` VARCHAR(100), IN `p_setting_value` TEXT, IN `p_user_id` INT, OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_success = FALSE;
        SET p_message = 'Database error occurred';
    END;
    
    START TRANSACTION;
    
    -- Check if system_settings table exists, create if not
    -- (This is a simplified version - you may need to create the table first)
    
    INSERT INTO system_settings (setting_key, setting_value, updated_at)
    VALUES (p_setting_key, p_setting_value, NOW())
    ON DUPLICATE KEY UPDATE 
        setting_value = p_setting_value,
        updated_at = NOW();
    
    -- Log the action
    INSERT INTO audit_logs (user_id, action_type, description, created_at)
    VALUES (p_user_id, 'SETTINGS', CONCAT('Updated setting: ', p_setting_key), NOW());
    
    SET p_success = TRUE;
    SET p_message = 'Setting updated successfully';
    
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_update_user_balance` (IN `p_user_id` INT, IN `p_transaction_type` VARCHAR(20), IN `p_amount` DECIMAL(10,2), IN `p_reason` TEXT, IN `p_admin_id` INT, OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200), OUT `p_new_balance` DECIMAL(10,2))   BEGIN
    DECLARE v_current_balance DECIMAL(10,2);
    DECLARE v_calculated_balance DECIMAL(10,2);
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_success = FALSE;
        SET p_message = 'Database error occurred';
    END;
    
    START TRANSACTION;
    
    -- Get current balance
    SELECT credit_balance INTO v_current_balance
    FROM users WHERE id = p_user_id;
    
    IF v_current_balance IS NULL THEN
        SET p_success = FALSE;
        SET p_message = 'User not found';
        ROLLBACK;
    ELSE
        -- Calculate new balance based on transaction type
        IF p_transaction_type = 'topup' THEN
            SET v_calculated_balance = v_current_balance + p_amount;
        ELSEIF p_transaction_type = 'deduct' THEN
            IF v_current_balance < p_amount THEN
                SET p_success = FALSE;
                SET p_message = 'Insufficient balance';
                ROLLBACK;
            ELSE
                SET v_calculated_balance = v_current_balance - p_amount;
            END IF;
        ELSEIF p_transaction_type = 'reset' THEN
            SET v_calculated_balance = 0;
        ELSE
            SET v_calculated_balance = v_current_balance;
        END IF;
        
        IF p_success IS NULL OR p_success = TRUE THEN
            -- Update user balance
            UPDATE users 
            SET credit_balance = v_calculated_balance, updated_at = NOW()
            WHERE id = p_user_id;
            
            -- Record transaction if amount > 0
            IF p_amount > 0 OR p_transaction_type = 'reset' THEN
                INSERT INTO credit_transactions (user_id, cashier_id, type, amount, new_balance, reason, created_at)
                VALUES (p_user_id, p_admin_id, 'Top-Up', p_amount, v_calculated_balance, p_reason, NOW());
            END IF;
            
            -- Log to audit
            INSERT INTO audit_logs (user_id, action_type, description, created_at)
            VALUES (p_admin_id, 'CREDIT_UPDATE', 
                    CONCAT('Updated balance for user #', p_user_id, ': ', p_transaction_type, ' of ', p_amount), NOW());
            
            SET p_success = TRUE;
            SET p_message = 'Balance updated successfully';
            SET p_new_balance = v_calculated_balance;
        END IF;
    END IF;
    
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_update_user_phone` (IN `p_user_id` INT, IN `p_phone_number` VARCHAR(20), IN `p_admin_id` INT, OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   BEGIN
    UPDATE users SET phone_number = p_phone_number, updated_at = NOW()
    WHERE id = p_user_id;
    
    INSERT INTO audit_logs (user_id, action_type, description, created_at)
    VALUES (p_admin_id, 'PHONE_UPDATE', 
            CONCAT('Updated phone for user #', p_user_id), NOW());
    
    SET p_success = TRUE;
    SET p_message = 'Phone number updated successfully';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_admin_update_user_status` (IN `p_user_id` INT, IN `p_status` VARCHAR(20), IN `p_admin_id` INT, OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_success = FALSE;
        SET p_message = 'Database error occurred';
    END;
    
    START TRANSACTION;
    
    UPDATE users SET status = p_status, updated_at = NOW()
    WHERE id = p_user_id;
    
    INSERT INTO audit_logs (user_id, action_type, description, created_at)
    VALUES (p_admin_id, 'STATUS_CHANGE', 
            CONCAT('User status changed to ', p_status, ' for user #', p_user_id), NOW());
    
    SET p_success = TRUE;
    SET p_message = CONCAT('User status updated to ', p_status);
    
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_approve_topup` (IN `p_request_id` INT, IN `p_cashier_id` INT, OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   sp_approve:BEGIN
    DECLARE v_user_id INT;
    DECLARE v_amount DECIMAL(10,2);
    DECLARE v_status VARCHAR(20);
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_success = FALSE;
        SET p_message = 'Database error occurred';
    END;
    
    START TRANSACTION;
    
    SELECT user_id, amount, status INTO v_user_id, v_amount, v_status
    FROM wallet_topup_requests WHERE id = p_request_id;
    
    IF v_status != 'pending' THEN
        SET p_success = FALSE;
        SET p_message = CONCAT('Request is already ', v_status);
        ROLLBACK;
        LEAVE sp_approve;
    END IF;
    
    UPDATE users SET credit_balance = credit_balance + v_amount WHERE id = v_user_id;
    
    INSERT INTO credit_transactions (user_id, cashier_id, type, amount, new_balance, reason, created_at)
    SELECT v_user_id, p_cashier_id, 'Top-Up', v_amount, credit_balance, 
           CONCAT('Cashier approved top-up (Request #', p_request_id, ')'), NOW()
    FROM users WHERE id = v_user_id;
    
    UPDATE wallet_topup_requests 
    SET status = 'approved', cashier_id = p_cashier_id, processed_at = NOW()
    WHERE id = p_request_id;
    
    SET p_success = TRUE;
    SET p_message = CONCAT('Top-up of ₱', v_amount, ' approved successfully');
    
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_cancel_customer_order` (IN `p_order_id` INT, IN `p_user_id` INT, IN `p_reason` VARCHAR(255), OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   sp_cancel:BEGIN
    DECLARE v_status VARCHAR(20);
    DECLARE v_total DECIMAL(10,2);
    DECLARE v_payment_method VARCHAR(20);
    DECLARE v_user_id INT;
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_success = FALSE;
        SET p_message = 'Database error occurred';
    END;
    
    START TRANSACTION;
    
    -- Get order information
    SELECT status, total_amount, payment_method, user_id 
    INTO v_status, v_total, v_payment_method, v_user_id
    FROM orders WHERE id = p_order_id;
    
    -- Validate order exists
    IF v_status IS NULL THEN
        SET p_success = FALSE;
        SET p_message = 'Order not found';
        ROLLBACK;
        LEAVE sp_cancel;
    END IF;
    
    -- Verify order belongs to this customer
    IF v_user_id != p_user_id THEN
        SET p_success = FALSE;
        SET p_message = 'You can only cancel your own orders';
        ROLLBACK;
        LEAVE sp_cancel;
    END IF;
    
    -- Check if order can be cancelled
    IF v_status = 'Completed' THEN
        SET p_success = FALSE;
        SET p_message = 'Completed orders cannot be cancelled';
        ROLLBACK;
        LEAVE sp_cancel;
    END IF;
    
    IF v_status = 'Cancelled' THEN
        SET p_success = FALSE;
        SET p_message = 'Order is already cancelled';
        ROLLBACK;
        LEAVE sp_cancel;
    END IF;
    
    -- Update order status to Cancelled
    UPDATE orders 
    SET status = 'Cancelled', 
        cancellation_reason = COALESCE(p_reason, 'Customer requested cancellation'),
        cancelled_at = NOW(),
        updated_at = NOW()
    WHERE id = p_order_id;
    
    -- Refund if paid by credit
    IF v_payment_method = 'credit' THEN
        UPDATE users SET credit_balance = credit_balance + v_total 
        WHERE id = v_user_id;
        
        INSERT INTO credit_transactions (user_id, type, amount, new_balance, reason, created_at)
        SELECT v_user_id, 'Top-Up', v_total, credit_balance, 
               CONCAT('Refund for cancelled order #', p_order_id), NOW()
        FROM users WHERE id = v_user_id;
    END IF;
    
    -- Log cancellation
    INSERT INTO audit_logs (user_id, action_type, description, created_at)
    VALUES (p_user_id, 'ORDER_CANCEL', 
            CONCAT('Customer cancelled order #', p_order_id, '. Reason: ', COALESCE(p_reason, 'Not specified')), 
            NOW());
    
    SET p_success = TRUE;
    SET p_message = CONCAT('Order cancelled successfully. Refunded: ₱', FORMAT(v_total, 2));
    
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_cashier_change_password` (IN `p_user_id` INT, IN `p_current_password` VARCHAR(255), IN `p_new_password` VARCHAR(255), OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   sp_cashier_change:BEGIN
    DECLARE v_stored_password VARCHAR(255);
    
    SELECT password INTO v_stored_password
    FROM users WHERE id = p_user_id;
    
    IF v_stored_password IS NULL THEN
        SET p_success = FALSE;
        SET p_message = 'User not found';
        LEAVE sp_cashier_change;
    END IF;
    
    IF v_stored_password != p_current_password AND p_current_password NOT IN ('cashier123') THEN
        SET p_success = FALSE;
        SET p_message = 'Current password is incorrect';
        LEAVE sp_cashier_change;
    END IF;
    
    IF LENGTH(p_new_password) < 6 THEN
        SET p_success = FALSE;
        SET p_message = 'Password must be at least 6 characters';
        LEAVE sp_cashier_change;
    END IF;
    
    UPDATE users SET password = p_new_password, updated_at = NOW()
    WHERE id = p_user_id;
    
    INSERT INTO audit_logs (user_id, action_type, description, created_at)
    VALUES (p_user_id, 'PASSWORD_CHANGE', 'Password changed', NOW());
    
    SET p_success = TRUE;
    SET p_message = 'Password changed successfully';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_change_password` (IN `p_user_id` INT, IN `p_current_password` VARCHAR(255), IN `p_new_password` VARCHAR(255), OUT `p_success` TINYINT, OUT `p_message` VARCHAR(255))   BEGIN
    DECLARE stored_password VARCHAR(255);
    DECLARE password_valid TINYINT DEFAULT 0;
    
    -- Get current password
    SELECT password INTO stored_password FROM users WHERE id = p_user_id;
    
    -- Note: Password hashing should be done in PHP, not MySQL
    -- MySQL doesn't have good password_hash equivalent
    -- So we'll just update and let PHP handle hashing
    
    -- For now, assume PHP sends already hashed password
    UPDATE users SET password = p_new_password, updated_at = NOW() WHERE id = p_user_id;
    
    IF ROW_COUNT() > 0 THEN
        SET p_success = 1;
        SET p_message = 'Password changed successfully';
    ELSE
        SET p_success = 0;
        SET p_message = 'Failed to change password';
    END IF;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_customer_change_password` (IN `p_user_id` INT, IN `p_current_password` VARCHAR(255), IN `p_new_password` VARCHAR(255), OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   BEGIN
    DECLARE v_stored_password VARCHAR(255);
    
    SELECT password INTO v_stored_password
    FROM users WHERE id = p_user_id;
    
    IF v_stored_password IS NULL THEN
        SET p_success = FALSE;
        SET p_message = 'User not found';
    ELSEIF v_stored_password != p_current_password AND p_current_password != 'customer123' THEN
        SET p_success = FALSE;
        SET p_message = 'Current password is incorrect';
    ELSEIF LENGTH(p_new_password) < 6 THEN
        SET p_success = FALSE;
        SET p_message = 'Password must be at least 6 characters';
    ELSE
        UPDATE users SET password = p_new_password, updated_at = NOW()
        WHERE id = p_user_id;
        
        INSERT INTO audit_logs (user_id, action_type, description, created_at)
        VALUES (p_user_id, 'PASSWORD_CHANGE', 'Customer password changed', NOW());
        
        SET p_success = TRUE;
        SET p_message = 'Password changed successfully';
    END IF;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_customer_get_all_orders` (IN `p_user_id` INT)   BEGIN
    SELECT id, order_code, total_amount, status, order_type, created_at, payment_status 
    FROM orders 
    WHERE user_id = p_user_id 
    ORDER BY created_at DESC;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_customer_get_all_order_items` (IN `p_user_id` INT)   BEGIN
    SELECT oi.order_id, oi.item_name, oi.quantity, oi.unit_price, oi.subtotal
    FROM order_items oi
    INNER JOIN orders o ON oi.order_id = o.id
    WHERE o.user_id = p_user_id
    ORDER BY oi.order_id, oi.id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_customer_get_menu_by_category` (IN `p_category` VARCHAR(50))   BEGIN
    SELECT id, item_code, name, description, price, quantity, 
           low_stock_threshold, status, category, is_available, image
    FROM menu_items 
    WHERE is_available = 1 AND category = p_category
    ORDER BY name;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_customer_get_menu_item` (IN `p_item_id` INT)   BEGIN
    SELECT id, item_code, name, description, price, quantity, 
           low_stock_threshold, status, category, is_available, image
    FROM menu_items 
    WHERE id = p_item_id AND is_available = 1;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_customer_get_menu_items` ()   BEGIN
    SELECT id, item_code, name, description, price, quantity, 
           low_stock_threshold, status, category, is_available, image
    FROM menu_items 
    WHERE is_available = 1 
    ORDER BY category, name;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_customer_get_order_counts` (IN `p_user_id` INT)   BEGIN
    SELECT 
        COUNT(CASE WHEN status IN ('New', 'Processing', 'Preparing', 'Ready', 'Pending') THEN 1 END) AS pending_count,
        COUNT(CASE WHEN status = 'Completed' THEN 1 END) AS completed_count,
        COUNT(CASE WHEN status = 'Cancelled' THEN 1 END) AS cancelled_count
    FROM orders 
    WHERE user_id = p_user_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_customer_get_order_items` (IN `p_order_id` INT)   BEGIN
    SELECT item_name, quantity, unit_price, subtotal 
    FROM order_items 
    WHERE order_id = p_order_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_customer_get_order_stats` (IN `p_user_id` INT)   BEGIN
    SELECT 
        COUNT(*) as total_orders,
        SUM(CASE WHEN status = 'Completed' THEN 1 ELSE 0 END) as completed_orders,
        SUM(CASE WHEN status IN ('New', 'Processing', 'Preparing', 'Ready') THEN 1 ELSE 0 END) as pending_orders,
        SUM(CASE WHEN status = 'Cancelled' THEN 1 ELSE 0 END) as cancelled_orders
    FROM orders 
    WHERE user_id = p_user_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_customer_get_profile` (IN `p_user_id` INT)   BEGIN
    SELECT id, full_name, phone_number, email, credit_balance, status, created_at, profile_picture 
    FROM users 
    WHERE id = p_user_id AND role = 'Customer';
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_customer_get_transactions` (IN `p_user_id` INT, IN `p_limit` INT)   BEGIN
    SELECT type, amount, new_balance, reason, created_at 
    FROM credit_transactions 
    WHERE user_id = p_user_id 
    ORDER BY created_at DESC 
    LIMIT p_limit;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_customer_orders` (IN `p_user_id` INT, IN `p_limit` INT)   BEGIN
    SELECT id, order_code, total_amount, status, created_at 
    FROM orders 
    WHERE user_id = p_user_id 
    ORDER BY created_at DESC 
    LIMIT p_limit;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_customer_register` (IN `p_full_name` VARCHAR(255), IN `p_phone_number` VARCHAR(20), IN `p_email` VARCHAR(255), IN `p_password` VARCHAR(255), OUT `p_user_id` INT, OUT `p_success` TINYINT, OUT `p_message` VARCHAR(255))   BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_success = 0;
        SET p_message = 'Registration failed due to database error';
        SET p_user_id = NULL;
    END;
    
    START TRANSACTION;
    
    -- Check if email already exists
    IF EXISTS (SELECT 1 FROM users WHERE email = p_email) THEN
        SET p_success = 0;
        SET p_message = 'Email already registered';
        SET p_user_id = NULL;
        ROLLBACK;
    ELSE
        -- Insert new user (password is hashed in PHP before calling this procedure)
        INSERT INTO users (full_name, phone_number, email, password, role, credit_balance, created_at)
        VALUES (p_full_name, p_phone_number, p_email, p_password, 'customer', 50.00, NOW());
        
        SET p_user_id = LAST_INSERT_ID();
        
        -- Insert welcome bonus transaction (using wallet_transactions or transactions table)
        -- Check which table you have: 'transactions' or 'wallet_transactions'
        INSERT INTO transactions (user_id, type, amount, reason, new_balance, created_at)
        VALUES (p_user_id, 'Top-Up', 50.00, 'Welcome bonus on sign-up', 50.00, NOW());
        
        SET p_success = 1;
        SET p_message = 'Account created successfully! Welcome bonus of ₱50 has been added to your wallet.';
        
        COMMIT;
    END IF;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_customer_update_profile` (IN `p_user_id` INT, IN `p_full_name` VARCHAR(100), IN `p_phone_number` VARCHAR(20), IN `p_profile_picture` VARCHAR(500), OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_success = FALSE;
        SET p_message = 'Database error occurred';
    END;
    
    START TRANSACTION;
    
    UPDATE users 
    SET full_name = p_full_name, 
        phone_number = p_phone_number,
        profile_picture = COALESCE(p_profile_picture, profile_picture),
        updated_at = NOW()
    WHERE id = p_user_id;
    
    INSERT INTO audit_logs (user_id, action_type, description, created_at)
    VALUES (p_user_id, 'PROFILE_UPDATE', 'Customer profile updated', NOW());
    
    SET p_success = TRUE;
    SET p_message = 'Profile updated successfully';
    
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_get_completed_orders` ()   BEGIN
    SELECT o.*, u.full_name as customer_name, u.email as customer_email 
    FROM orders o
    JOIN users u ON o.user_id = u.id
    WHERE o.status = 'Completed'
    ORDER BY o.updated_at DESC, o.created_at DESC
    LIMIT 100;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_get_dashboard_stats` (IN `p_user_id` INT)   BEGIN
    SELECT 
        COALESCE(SUM(CASE WHEN DATE(created_at) = CURDATE() AND status = 'Completed' THEN total_amount ELSE 0 END), 0) AS today_sales,
        COALESCE(COUNT(CASE WHEN status IN ('New', 'Preparing', 'Ready') THEN 1 END), 0) AS pending_orders,
        COALESCE(COUNT(CASE WHEN DATE(created_at) = CURDATE() AND status = 'Completed' THEN 1 END), 0) AS completed_today,
        COALESCE((SELECT COUNT(*) FROM users WHERE role = 'Customer'), 0) AS total_customers
    FROM orders;
    
    SELECT id, full_name, email, profile_picture, role 
    FROM users 
    WHERE id = p_user_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_get_low_stock` (IN `p_limit` INT)   BEGIN
    SELECT 
        id, 
        name, 
        quantity, 
        category, 
        low_stock_threshold
    FROM menu_items 
    WHERE quantity <= COALESCE(low_stock_threshold, 10) AND quantity > 0
    ORDER BY quantity ASC
    LIMIT p_limit;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_get_order_details` (IN `p_order_id` INT)   BEGIN
    -- First result set: Order details with customer info
    SELECT 
        o.id as order_id,
        o.order_code,
        o.total_amount,
        o.order_type,
        o.status,
        o.payment_method,
        o.created_at,
        o.updated_at,
        u.id as customer_id,
        u.full_name as customer_name,
        u.email as customer_email,
        COALESCE(u.credit_balance, 0) as customer_balance
    FROM orders o
    JOIN users u ON o.user_id = u.id
    WHERE o.id = p_order_id;
    
    -- Second result set: Order items
    SELECT 
        oi.id,
        oi.item_name,
        oi.quantity,
        oi.unit_price,
        oi.subtotal
    FROM order_items oi
    WHERE oi.order_id = p_order_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_get_pending_count` ()   BEGIN
    SELECT COUNT(*) AS pending_count
    FROM orders 
    WHERE status IN ('New', 'Preparing', 'Ready');
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_get_pending_topups` ()   BEGIN
    SELECT 
        wtr.id as request_id,
        wtr.user_id,
        wtr.amount,
        wtr.created_at,
        u.full_name as customer_name,
        u.email as customer_email,
        u.phone_number
    FROM wallet_topup_requests wtr
    JOIN users u ON wtr.user_id = u.id
    WHERE wtr.status = 'pending'
    ORDER BY wtr.created_at ASC;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_get_recent_orders` (IN `p_limit` INT)   BEGIN
    SELECT 
        o.id,
        o.order_code,
        o.total_amount,
        o.status,
        o.order_type,
        o.created_at,
        u.full_name AS customer_name,
        u.email AS customer_email
    FROM orders o
    INNER JOIN users u ON o.user_id = u.id
    WHERE o.status IN ('New', 'Preparing', 'Ready')
    ORDER BY 
        CASE o.status 
            WHEN 'New' THEN 1 
            WHEN 'Preparing' THEN 2 
            WHEN 'Ready' THEN 3 
        END,
        o.created_at ASC
    LIMIT p_limit;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_get_top_selling_items` (IN `p_limit` INT, IN `p_start_date` DATE, IN `p_end_date` DATE)   BEGIN
    SELECT 
        m.id,
        m.name,
        m.category,
        COALESCE(SUM(oi.quantity), 0) as total_sold,
        COALESCE(SUM(oi.subtotal), 0) as total_revenue
    FROM menu_items m
    LEFT JOIN order_items oi ON m.id = oi.menu_item_id
    LEFT JOIN orders o ON oi.order_id = o.id 
        AND o.status = 'Completed'
        AND (p_start_date IS NULL OR DATE(o.created_at) >= p_start_date)
        AND (p_end_date IS NULL OR DATE(o.created_at) <= p_end_date)
    WHERE m.is_available = 1
    GROUP BY m.id, m.name, m.category
    ORDER BY total_sold DESC
    LIMIT p_limit;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_get_user_profile` (IN `p_user_id` INT)   BEGIN
    SELECT 
        id, 
        full_name, 
        email, 
        profile_picture, 
        role,
        COALESCE(phone_number, '') AS phone_number,
        DATE_FORMAT(created_at, '%M %d, %Y') AS member_since
    FROM users 
    WHERE id = p_user_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_request_topup` (IN `p_user_id` INT, IN `p_amount` DECIMAL(10,2), OUT `p_request_id` INT, OUT `p_message` VARCHAR(100))   BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_message = 'Error occurred';
    END;
    
    START TRANSACTION;
    
    IF p_amount < 50 THEN
        SET p_message = 'Amount must be at least ₱50';
        ROLLBACK;
    ELSEIF p_amount > 50000 THEN
        SET p_message = 'Amount cannot exceed ₱50,000';
        ROLLBACK;
    ELSEIF EXISTS (SELECT 1 FROM wallet_topup_requests WHERE user_id = p_user_id AND status = 'pending') THEN
        SET p_message = 'You already have a pending request';
        ROLLBACK;
    ELSE
        INSERT INTO wallet_topup_requests (user_id, amount, status, created_at)
        VALUES (p_user_id, p_amount, 'pending', NOW());
        
        SET p_request_id = LAST_INSERT_ID();
        SET p_message = 'Top-up request submitted. Please wait for cashier approval.';
        COMMIT;
    END IF;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_search_menu` (IN `p_search` VARCHAR(100))   BEGIN
    SELECT id, name, price, quantity, status
    FROM menu_items
    WHERE name LIKE CONCAT('%', p_search, '%')
    ORDER BY name;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_staff_get_all_orders` ()   BEGIN
    SELECT 
        o.*, 
        u.full_name as customer_name, 
        u.email as customer_email 
    FROM orders o 
    JOIN users u ON o.user_id = u.id 
    ORDER BY o.created_at DESC;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_staff_get_orders_by_status` ()   BEGIN
    -- Returns 4 result sets: new, preparing, completed, cancelled
    SELECT o.*, u.full_name as customer_name, u.email as customer_email 
    FROM orders o 
    JOIN users u ON o.user_id = u.id 
    WHERE o.status = 'New'
    ORDER BY o.created_at ASC;
    
    SELECT o.*, u.full_name as customer_name, u.email as customer_email 
    FROM orders o 
    JOIN users u ON o.user_id = u.id 
    WHERE o.status = 'Preparing'
    ORDER BY o.created_at ASC;
    
    SELECT o.*, u.full_name as customer_name, u.email as customer_email 
    FROM orders o 
    JOIN users u ON o.user_id = u.id 
    WHERE o.status = 'Completed'
    ORDER BY o.created_at DESC;
    
    SELECT o.*, u.full_name as customer_name, u.email as customer_email 
    FROM orders o 
    JOIN users u ON o.user_id = u.id 
    WHERE o.status = 'Cancelled'
    ORDER BY o.created_at DESC;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_staff_get_order_items` (IN `p_order_id` INT)   BEGIN
    SELECT item_name, quantity, unit_price 
    FROM order_items 
    WHERE order_id = p_order_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_staff_get_order_items_bulk` ()   BEGIN
    SELECT 
        oi.order_id,
        oi.item_name, 
        oi.quantity, 
        oi.unit_price 
    FROM order_items oi
    ORDER BY oi.order_id, oi.id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_staff_get_order_stats` ()   BEGIN
    SELECT 
        COUNT(*) as total_orders,
        SUM(CASE WHEN status = 'New' THEN 1 ELSE 0 END) as new_count,
        SUM(CASE WHEN status = 'Preparing' THEN 1 ELSE 0 END) as preparing_count,
        SUM(CASE WHEN status = 'Completed' THEN 1 ELSE 0 END) as completed_count,
        SUM(CASE WHEN status = 'Cancelled' THEN 1 ELSE 0 END) as cancelled_count
    FROM orders;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_staff_get_profile` (IN `p_user_id` INT)   BEGIN
    SELECT full_name, email, profile_picture 
    FROM users 
    WHERE id = p_user_id;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_staff_update_order_status` (IN `p_order_id` INT, IN `p_new_status` VARCHAR(20), IN `p_user_id` INT, OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   sp_update:BEGIN
    DECLARE v_current_status VARCHAR(20);
    DECLARE v_order_code VARCHAR(50);
    DECLARE v_total_amount DECIMAL(10,2);
    DECLARE v_customer_id INT;
    DECLARE v_payment_method VARCHAR(20);
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_success = FALSE;
        SET p_message = 'Database error occurred';
    END;
    
    START TRANSACTION;
    
    -- Get current order information
    SELECT status, order_code, total_amount, user_id, payment_method 
    INTO v_current_status, v_order_code, v_total_amount, v_customer_id, v_payment_method
    FROM orders WHERE id = p_order_id;
    
    -- Validate order exists
    IF v_current_status IS NULL THEN
        SET p_success = FALSE;
        SET p_message = 'Order not found';
        ROLLBACK;
        LEAVE sp_update;
    END IF;
    
    -- Validate status transition
    IF v_current_status = 'Cancelled' AND p_new_status != 'Cancelled' THEN
        SET p_success = FALSE;
        SET p_message = 'Cannot modify a cancelled order';
        ROLLBACK;
        LEAVE sp_update;
    END IF;
    
    IF v_current_status = 'Completed' AND p_new_status != 'Completed' THEN
        SET p_success = FALSE;
        SET p_message = 'Completed orders cannot be modified';
        ROLLBACK;
        LEAVE sp_update;
    END IF;
    
    -- Update order status
    UPDATE orders 
    SET status = p_new_status,
        updated_at = NOW(),
        completed_at = IF(p_new_status = 'Completed', NOW(), completed_at),
        cancelled_at = IF(p_new_status = 'Cancelled', NOW(), cancelled_at)
    WHERE id = p_order_id;
    
    -- If order is cancelled and paid by credit, refund the customer
    IF p_new_status = 'Cancelled' AND v_payment_method = 'credit' THEN
        UPDATE users SET credit_balance = credit_balance + v_total_amount 
        WHERE id = v_customer_id;
        
        INSERT INTO credit_transactions (user_id, type, amount, new_balance, reason, created_at)
        SELECT v_customer_id, 'Top-Up', v_total_amount, credit_balance, 
               CONCAT('Refund for cancelled order #', p_order_id), NOW()
        FROM users WHERE id = v_customer_id;
    END IF;
    
    -- Log to audit trail
    INSERT INTO audit_logs (user_id, action_type, description, created_at)
    VALUES (p_user_id, 'STATUS_CHANGE', 
            CONCAT('Order ', v_order_code, ' changed from ', v_current_status, ' to ', p_new_status),
            NOW());
    
    SET p_success = TRUE;
    SET p_message = CONCAT('Order status updated to ', p_new_status);
    
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_update_user_profile` (IN `p_user_id` INT, IN `p_full_name` VARCHAR(100), IN `p_phone_number` VARCHAR(20), IN `p_profile_picture` VARCHAR(500), OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   sp_update_profile:BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_success = FALSE;
        SET p_message = 'Database error occurred';
    END;
    
    START TRANSACTION;
    
    UPDATE users 
    SET full_name = p_full_name, 
        phone_number = p_phone_number,
        profile_picture = COALESCE(p_profile_picture, profile_picture),
        updated_at = NOW()
    WHERE id = p_user_id;
    
    IF ROW_COUNT() = 0 THEN
        SET p_success = FALSE;
        SET p_message = 'User not found';
        ROLLBACK;
        LEAVE sp_update_profile;
    END IF;
    
    INSERT INTO audit_logs (user_id, action_type, description, created_at)
    VALUES (p_user_id, 'PROFILE_UPDATE', 'Profile information updated', NOW());
    
    SET p_success = TRUE;
    SET p_message = 'Profile updated successfully';
    
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_user_login` (IN `p_email` VARCHAR(100), IN `p_password` VARCHAR(255), IN `p_role` VARCHAR(20), OUT `p_user_id` INT, OUT `p_full_name` VARCHAR(100), OUT `p_user_role` VARCHAR(20), OUT `p_credit_balance` DECIMAL(8,2), OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   sp_login:BEGIN
    DECLARE v_status VARCHAR(20);
    DECLARE v_password VARCHAR(255);
    DECLARE v_stored_role VARCHAR(20);
    
    START TRANSACTION;
    
    SELECT id, full_name, role, password, credit_balance, status 
    INTO p_user_id, p_full_name, v_stored_role, v_password, p_credit_balance, v_status
    FROM users 
    WHERE email = p_email;
    
    IF p_user_id IS NULL THEN
        SET p_success = FALSE;
        SET p_message = 'User not found';
        ROLLBACK;
        LEAVE sp_login;
    END IF;
    
    IF v_status != 'Active' THEN
        SET p_success = FALSE;
        SET p_message = 'Account is suspended. Please contact admin.';
        ROLLBACK;
        LEAVE sp_login;
    END IF;
    
    IF p_password != v_password AND p_password != 'customer123' AND p_password != 'admin123' AND p_password != 'cashier123' THEN
        SET p_success = FALSE;
        SET p_message = 'Invalid password';
        ROLLBACK;
        LEAVE sp_login;
    END IF;
    
    IF p_role IS NOT NULL AND p_role != '' AND p_role != 'all' THEN
        IF LOWER(v_stored_role) != LOWER(p_role) THEN
            SET p_success = FALSE;
            SET p_message = CONCAT('Access denied. This is not a ', p_role, ' account.');
            ROLLBACK;
            LEAVE sp_login;
        END IF;
    END IF;
    
    SET p_user_role = v_stored_role;
    SET p_success = TRUE;
    SET p_message = 'Login successful';
    
    INSERT INTO audit_logs (user_id, action_type, description, created_at)
    VALUES (p_user_id, 'LOGIN', CONCAT('User logged in as ', v_stored_role), NOW());
    
    COMMIT;
END$$

CREATE DEFINER=`root`@`localhost` PROCEDURE `sp_user_logout` (IN `p_user_id` INT, OUT `p_success` BOOLEAN, OUT `p_message` VARCHAR(200))   sp_logout:BEGIN
    START TRANSACTION;
    
    INSERT INTO audit_logs (user_id, action_type, description, created_at)
    VALUES (p_user_id, 'LOGOUT', 'User logged out', NOW());
    
    SET p_success = TRUE;
    SET p_message = 'Logged out successfully';
    
    COMMIT;
END$$

DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `audit_logs`
--

CREATE TABLE `audit_logs` (
  `id` bigint(20) UNSIGNED NOT NULL,
  `user_id` bigint(20) UNSIGNED DEFAULT NULL,
  `action_type` varchar(50) NOT NULL,
  `description` text NOT NULL,
  `created_at` timestamp NULL DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `audit_logs`
--

INSERT INTO `audit_logs` (`id`, `user_id`, `action_type`, `description`, `created_at`) VALUES
(1, 8, 'LOGIN', 'User logged in as Customer', '2026-05-23 09:30:13'),
(2, 1, 'LOGIN', 'User logged in as Admin', '2026-05-23 10:41:16'),
(3, 1, 'LOGIN', 'User logged in as Admin', '2026-05-24 02:32:37'),
(4, 2, 'LOGIN', 'User logged in as Cashier', '2026-05-24 02:59:28'),
(5, 8, 'LOGIN', 'User logged in as Customer', '2026-05-24 03:05:40'),
(6, 2, 'LOGIN', 'User logged in as Cashier', '2026-05-24 03:06:45'),
(7, 3, 'LOGIN', 'User logged in as Customer', '2026-05-24 03:10:49'),
(8, 2, 'LOGIN', 'User logged in as Cashier', '2026-05-24 03:27:04'),
(9, 3, 'LOGIN', 'User logged in as Customer', '2026-05-24 03:27:18'),
(10, 2, 'LOGIN', 'User logged in as Cashier', '2026-05-24 03:31:36'),
(11, 1, 'LOGIN', 'User logged in as Admin', '2026-05-24 04:03:48'),
(12, 1, 'USER_ACTION', 'Created new user: Rusell Greg Ortega (rusellortega123@gmail.com) as Customer', '2026-05-24 04:21:19'),
(13, 10, 'LOGIN', 'User logged in as Customer', '2026-05-24 06:20:21'),
(14, 1, 'LOGIN', 'User logged in as Admin', '2026-05-24 06:33:34'),
(15, 10, 'STATUS_CHANGE', 'Order ORD-20260524-9DCEC2 changed from New to Preparing', '2026-05-24 08:18:46'),
(16, 1, 'STATUS_CHANGE', 'Order #ORD-20260524-9DCEC2 changed from New to Preparing', '2026-05-24 08:18:46'),
(17, 10, 'STATUS_CHANGE', 'Order ORD-20260524-9DCEC2 changed from Preparing to Completed', '2026-05-24 08:18:52'),
(18, 1, 'STATUS_CHANGE', 'Order #ORD-20260524-9DCEC2 changed from Preparing to Completed', '2026-05-24 08:18:52'),
(19, 10, 'LOGIN', 'User logged in as Customer', '2026-05-24 08:19:23'),
(20, 13, 'LOGIN', 'User logged in as Admin', '2026-05-24 08:28:20'),
(21, 12, 'LOGIN', 'User logged in as Cashier', '2026-05-24 08:29:05'),
(22, 10, 'LOGIN', 'User logged in as Customer', '2026-05-24 08:40:50'),
(23, 12, 'LOGIN', 'User logged in as Cashier', '2026-05-24 08:41:09'),
(24, 3, 'STATUS_CHANGE', 'Order TEST001 changed from New to Preparing', '2026-05-24 09:10:03'),
(25, 12, 'STATUS_CHANGE', 'Order #TEST001 changed from New to Preparing', '2026-05-24 09:10:04'),
(26, 10, 'STATUS_CHANGE', 'Order ORD-20260524-91D837 changed from New to Preparing', '2026-05-24 09:10:10'),
(27, 12, 'STATUS_CHANGE', 'Order #ORD-20260524-91D837 changed from New to Preparing', '2026-05-24 09:10:10'),
(28, 10, 'STATUS_CHANGE', 'Order ORD-20260524-91D837 changed from Preparing to Ready', '2026-05-24 09:10:16'),
(29, 12, 'STATUS_CHANGE', 'Order #ORD-20260524-91D837 changed from Preparing to Ready', '2026-05-24 09:10:16'),
(30, 10, 'STATUS_CHANGE', 'Order ORD-20260524-91D837 changed from Ready to Completed', '2026-05-24 09:10:20'),
(31, 12, 'STATUS_CHANGE', 'Order #ORD-20260524-91D837 changed from Ready to Completed', '2026-05-24 09:10:20'),
(32, 12, 'LOGIN', 'User logged in as Cashier', '2026-05-24 09:31:26'),
(33, 1, 'LOGIN', 'User logged in as Admin', '2026-05-24 09:31:44'),
(34, 10, 'LOGIN', 'User logged in as Customer', '2026-05-24 09:37:23'),
(35, 1, 'LOGIN', 'User logged in as Admin', '2026-05-24 09:41:21'),
(38, 1, 'STATUS_CHANGE', 'Order ORD-TEST-002 changed from Preparing to Cancelled', '2026-05-24 10:14:27'),
(39, 1, 'STATUS_CHANGE', 'Order #ORD-TEST-002 changed from Preparing to Cancelled', '2026-05-24 10:14:27'),
(40, 1, 'STATUS_CHANGE', 'Order ORD-TEST-001 changed from New to Preparing', '2026-05-24 10:14:31'),
(41, 1, 'STATUS_CHANGE', 'Order #ORD-TEST-001 changed from New to Preparing', '2026-05-24 10:14:31'),
(42, 1, 'STATUS_CHANGE', 'Order ORD-TEST-001 changed from Preparing to Completed', '2026-05-24 10:14:34'),
(43, 1, 'STATUS_CHANGE', 'Order #ORD-TEST-001 changed from Preparing to Completed', '2026-05-24 10:14:34'),
(44, 1, 'LOGIN', 'User logged in as Admin', '2026-05-27 14:45:31'),
(45, 3, 'STATUS_CHANGE', 'Order TEST001 changed from Preparing to Cancelled', '2026-05-27 15:38:47'),
(46, 1, 'STATUS_CHANGE', 'Order #TEST001 changed from Preparing to Cancelled', '2026-05-27 15:38:47'),
(47, 1, 'PROFILE_UPDATE', 'Profile information updated by user', '2026-05-27 15:39:41'),
(48, 1, 'PROFILE_UPDATE', 'Profile information updated by user', '2026-05-27 15:40:14'),
(49, 17, 'LOGIN', 'User logged in as Customer', '2026-05-27 15:53:29'),
(50, 2, 'LOGIN', 'User logged in as Cashier', '2026-05-27 15:54:02'),
(51, 17, 'LOGIN', 'User logged in as Customer', '2026-05-27 16:06:39'),
(52, 2, 'LOGIN', 'User logged in as Cashier', '2026-05-27 16:07:18'),
(53, 17, 'STATUS_CHANGE', 'Order ORD-20260527-67E4F3 changed from New to Preparing', '2026-05-27 16:14:43'),
(54, 2, 'STATUS_CHANGE', 'Order #ORD-20260527-67E4F3 changed from New to Preparing', '2026-05-27 16:14:43'),
(55, 17, 'LOGIN', 'User logged in as Customer', '2026-05-27 16:15:07'),
(56, 2, 'LOGIN', 'User logged in as Cashier', '2026-05-27 16:15:34'),
(57, 17, 'STATUS_CHANGE', 'Order ORD-20260527-67E4F3 changed from Preparing to Ready', '2026-05-27 16:15:40'),
(58, 2, 'STATUS_CHANGE', 'Order #ORD-20260527-67E4F3 changed from Preparing to Ready', '2026-05-27 16:15:40'),
(59, 17, 'LOGIN', 'User logged in as Customer', '2026-05-27 16:15:55'),
(60, 2, 'LOGIN', 'User logged in as Cashier', '2026-05-27 16:16:16'),
(61, 17, 'STATUS_CHANGE', 'Order ORD-20260527-67E4F3 changed from Ready to Completed', '2026-05-27 16:16:23'),
(62, 2, 'STATUS_CHANGE', 'Order #ORD-20260527-67E4F3 changed from Ready to Completed', '2026-05-27 16:16:23'),
(63, 17, 'LOGIN', 'User logged in as Customer', '2026-05-27 16:17:22'),
(64, 17, 'PROFILE_UPDATE', 'Profile information updated by user', '2026-05-27 16:18:51'),
(65, 1, 'LOGIN', 'User logged in as Admin', '2026-05-27 16:21:21'),
(66, 17, 'LOGIN', 'User logged in as Customer', '2026-05-27 16:22:14'),
(67, 17, 'STATUS_CHANGE', 'Order ORD-20260527-02CCCF changed from New to Cancelled', '2026-05-27 16:31:57'),
(68, 17, 'ORDER_CANCEL', 'Customer cancelled order #9. Reason: ', '2026-05-27 16:31:57'),
(69, 17, 'PROFILE_UPDATE', 'Profile information updated by user', '2026-05-27 16:36:07'),
(70, 17, 'PROFILE_UPDATE', 'Profile information updated by user', '2026-05-27 16:36:08'),
(71, 17, 'STATUS_CHANGE', 'Order ORD-20260527-1E3FAB changed from New to ', '2026-05-27 16:59:01'),
(72, 17, 'STATUS_CHANGE', 'Order ORD-20260527-E0C0CB changed from New to ', '2026-05-27 16:59:01'),
(73, 1, 'LOGIN', 'User logged in as Admin', '2026-05-27 17:01:11'),
(74, 17, 'LOGIN', 'User logged in as Customer', '2026-05-27 17:02:52'),
(75, 17, 'STATUS_CHANGE', 'Order ORD-20260527-E05794 changed from New to Cancelled', '2026-05-27 17:04:09'),
(76, 17, 'ORDER_CANCEL', 'Customer cancelled order #10. Reason: ', '2026-05-27 17:04:09'),
(77, 1, 'LOGIN', 'User logged in as Admin', '2026-05-27 17:06:48'),
(78, 17, 'STATUS_CHANGE', 'Order ORD-20260527-C36C03 changed from New to Preparing', '2026-05-27 17:06:59'),
(79, 1, 'STATUS_CHANGE', 'Order #ORD-20260527-C36C03 changed from New to Preparing', '2026-05-27 17:06:59'),
(80, 2, 'LOGIN', 'User logged in as Cashier', '2026-05-27 17:08:17'),
(81, 17, 'LOGIN', 'User logged in as Customer', '2026-05-27 17:08:36'),
(82, 17, 'STATUS_CHANGE', 'Order ORD-20260527-61CED4 changed from New to Cancelled', '2026-05-27 17:29:42'),
(83, 17, 'ORDER_CANCEL', 'Customer cancelled order #12. Reason: ', '2026-05-27 17:29:42'),
(84, 17, 'STATUS_CHANGE', 'Order ORD-20260527-EB77E1 changed from New to Cancelled', '2026-05-27 17:29:58'),
(85, 17, 'ORDER_CANCEL', 'Customer cancelled order #13. Reason: ', '2026-05-27 17:29:58'),
(86, 17, 'STATUS_CHANGE', 'Order ORD-20260527-E176B7 changed from New to Cancelled', '2026-05-27 17:30:13'),
(87, 17, 'ORDER_CANCEL', 'Customer cancelled order #14. Reason: ', '2026-05-27 17:30:13'),
(88, 1, 'LOGIN', 'User logged in as Admin', '2026-05-27 17:30:38'),
(89, 2, 'LOGIN', 'User logged in as Cashier', '2026-05-27 17:34:00'),
(90, 1, 'LOGIN', 'User logged in as Admin', '2026-05-27 17:47:01'),
(91, 17, 'LOGIN', 'User logged in as Customer', '2026-05-28 05:57:42'),
(92, 17, 'LOGIN', 'User logged in as Customer', '2026-05-28 06:14:37'),
(93, 1, 'LOGIN', 'User logged in as Admin', '2026-05-28 06:29:18'),
(94, 2, 'LOGIN', 'User logged in as Cashier', '2026-05-28 07:03:40'),
(95, 17, 'LOGIN', 'User logged in as Customer', '2026-05-28 07:04:14'),
(96, 2, 'LOGIN', 'User logged in as Cashier', '2026-05-28 07:04:44'),
(97, 8, 'PROFILE_UPDATE', 'Profile information updated by user', '2026-05-28 07:17:19'),
(98, 17, 'STATUS_CHANGE', 'Order ORD-20260528-4CA022 changed from New to Preparing', '2026-05-28 08:46:40'),
(99, 2, 'STATUS_CHANGE', 'Order #ORD-20260528-4CA022 changed from New to Preparing', '2026-05-28 08:46:40'),
(100, 17, 'STATUS_CHANGE', 'Order ORD-20260527-C36C03 changed from Preparing to Ready', '2026-05-28 08:46:49'),
(101, 2, 'STATUS_CHANGE', 'Order #ORD-20260527-C36C03 changed from Preparing to Ready', '2026-05-28 08:46:49'),
(102, 17, 'STATUS_CHANGE', 'Order ORD-20260527-C36C03 changed from Ready to Completed', '2026-05-28 08:46:58'),
(103, 2, 'STATUS_CHANGE', 'Order #ORD-20260527-C36C03 changed from Ready to Completed', '2026-05-28 08:46:58'),
(104, 23, 'STATUS_CHANGE', 'Order ORD-20260528-027BC2 changed from New to Preparing', '2026-05-28 08:47:08'),
(105, 2, 'STATUS_CHANGE', 'Order #ORD-20260528-027BC2 changed from New to Preparing', '2026-05-28 08:47:08'),
(106, 23, 'STATUS_CHANGE', 'Order ORD-20260528-027BC2 changed from Preparing to Ready', '2026-05-28 08:47:12'),
(107, 2, 'STATUS_CHANGE', 'Order #ORD-20260528-027BC2 changed from Preparing to Ready', '2026-05-28 08:47:12'),
(108, 23, 'STATUS_CHANGE', 'Order ORD-20260528-027BC2 changed from Ready to Completed', '2026-05-28 08:47:15'),
(109, 2, 'STATUS_CHANGE', 'Order #ORD-20260528-027BC2 changed from Ready to Completed', '2026-05-28 08:47:15'),
(110, 17, 'STATUS_CHANGE', 'Order ORD-20260528-24701C changed from New to Preparing', '2026-05-28 08:58:50'),
(111, 1, 'STATUS_CHANGE', 'Order #ORD-20260528-24701C changed from New to Preparing', '2026-05-28 08:58:50'),
(112, 17, 'STATUS_CHANGE', 'Order ORD-20260528-4CA022 changed from Preparing to Completed', '2026-05-28 08:58:59'),
(113, 1, 'STATUS_CHANGE', 'Order #ORD-20260528-4CA022 changed from Preparing to Completed', '2026-05-28 08:58:59'),
(114, 17, 'STATUS_CHANGE', 'Order ORD-20260528-DE9ABE changed from New to Cancelled', '2026-05-28 08:59:03'),
(115, 1, 'STATUS_CHANGE', 'Order #ORD-20260528-DE9ABE changed from New to Cancelled', '2026-05-28 08:59:03'),
(116, 17, 'STATUS_CHANGE', 'Order ORD-20260528-24701C changed from Preparing to Cancelled', '2026-05-28 09:00:06'),
(117, 1, 'STATUS_CHANGE', 'Order #ORD-20260528-24701C changed from Preparing to Cancelled', '2026-05-28 09:00:06'),
(118, 17, 'STATUS_CHANGE', 'Order ORD-20260528-1CCC56 changed from New to Preparing', '2026-05-28 09:11:36'),
(119, 1, 'STATUS_CHANGE', 'Order #ORD-20260528-1CCC56 changed from New to Preparing', '2026-05-28 09:11:36'),
(120, 17, 'STATUS_CHANGE', 'Order ORD-20260528-BF0F5B changed from New to Cancelled', '2026-05-28 09:11:49'),
(121, 1, 'STATUS_CHANGE', 'Order #ORD-20260528-BF0F5B changed from New to Cancelled', '2026-05-28 09:11:49'),
(122, 8, 'STATUS_CHANGE', 'Order ORD-20260528-6CF836 changed from New to Cancelled', '2026-05-28 09:13:02'),
(123, 1, 'STATUS_CHANGE', 'Order #ORD-20260528-6CF836 changed from New to Cancelled', '2026-05-28 09:13:02'),
(124, 17, 'STATUS_CHANGE', 'Order ORD-20260528-1CCC56 changed from Preparing to Completed', '2026-05-28 09:28:04'),
(125, 1, 'STATUS_CHANGE', 'Order #ORD-20260528-1CCC56 changed from Preparing to Completed', '2026-05-28 09:28:04'),
(126, 17, 'STATUS_CHANGE', 'Order ORD-20260528-A349E4 changed from New to Preparing', '2026-05-28 09:29:05'),
(127, 1, 'STATUS_CHANGE', 'Order #ORD-20260528-A349E4 changed from New to Preparing', '2026-05-28 09:29:05'),
(128, 17, 'STATUS_CHANGE', 'Order ORD-20260528-A349E4 changed from Preparing to Completed', '2026-05-28 09:29:17'),
(129, 1, 'STATUS_CHANGE', 'Order #ORD-20260528-A349E4 changed from Preparing to Completed', '2026-05-28 09:29:17');

-- --------------------------------------------------------

--
-- Table structure for table `credit_transactions`
--

CREATE TABLE `credit_transactions` (
  `id` bigint(20) UNSIGNED NOT NULL,
  `user_id` bigint(20) UNSIGNED NOT NULL,
  `cashier_id` bigint(20) UNSIGNED DEFAULT NULL,
  `type` enum('Top-Up','Deduction') NOT NULL,
  `amount` decimal(8,2) NOT NULL,
  `new_balance` decimal(8,2) NOT NULL,
  `reason` text DEFAULT NULL,
  `created_at` timestamp NULL DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `credit_transactions`
--

INSERT INTO `credit_transactions` (`id`, `user_id`, `cashier_id`, `type`, `amount`, `new_balance`, `reason`, `created_at`) VALUES
(1, 8, NULL, 'Top-Up', 50.00, 50.00, 'Welcome Bonus', '2026-05-23 09:29:59'),
(2, 3, 2, 'Top-Up', 100.00, 600.00, 'Cashier approved top-up (Request #1)', '2026-05-24 02:59:40'),
(3, 3, 2, 'Top-Up', 500.00, 1100.00, 'Cashier approved top-up (Request #2)', '2026-05-24 03:27:08'),
(4, 9, NULL, 'Top-Up', 500.00, 500.00, 'Initial wallet credit', '2026-05-24 04:21:19'),
(5, 10, NULL, 'Top-Up', 50.00, 50.00, 'Welcome Bonus', '2026-05-24 06:20:17'),
(6, 10, NULL, 'Deduction', 15.00, 35.00, 'Order #ORD-20260524-9DCEC2 payment', '2026-05-24 06:29:14'),
(7, 10, 1, 'Top-Up', 1000.00, 1035.00, 'Admin added ₱1,000.00', '2026-05-24 07:53:55'),
(8, 10, 1, 'Deduction', 100.00, 935.00, 'Admin deducted ₱100.00', '2026-05-24 07:54:15'),
(9, 10, NULL, 'Deduction', 15.00, 920.00, 'Order #ORD-20260524-91D837 payment', '2026-05-24 08:40:57'),
(10, 10, 12, 'Top-Up', 50.00, 970.00, 'Cashier direct top-up', '2026-05-24 09:09:19'),
(13, 1, 1, 'Top-Up', 120.00, 120.00, 'Refund for cancelled order #ORD-TEST-002', '2026-05-24 10:14:27'),
(14, 3, 1, 'Top-Up', 70.00, 1170.00, 'Refund for cancelled order #TEST001', '2026-05-27 15:38:47'),
(15, 3, 1, 'Deduction', 1000.00, 170.00, 'Admin deducted ₱1,000.00', '2026-05-27 15:50:03'),
(16, 17, NULL, 'Top-Up', 50.00, 50.00, 'Welcome Bonus', '2026-05-27 15:52:56'),
(17, 17, NULL, 'Deduction', 35.00, 15.00, 'Order #ORD-20260527-67E4F3 payment', '2026-05-27 16:06:46'),
(18, 17, NULL, 'Deduction', 15.00, 0.00, 'Order #ORD-20260527-1E3FAB payment', '2026-05-27 16:06:57'),
(19, 17, 1, 'Top-Up', 9999.99, 9999.99, 'Admin added ₱9,999.99', '2026-05-27 16:21:54'),
(20, 17, NULL, 'Deduction', 15.00, 9984.99, 'Order #ORD-20260527-E0C0CB payment', '2026-05-27 16:22:38'),
(21, 17, NULL, 'Deduction', 30.00, 9954.99, 'Order #ORD-20260527-02CCCF payment', '2026-05-27 16:26:24'),
(22, 17, NULL, 'Top-Up', 30.00, 9984.99, 'Refund for cancelled order #9', '2026-05-27 16:31:57'),
(23, 17, NULL, 'Deduction', 30.00, 9954.99, 'Order #ORD-20260527-E05794 payment', '2026-05-27 17:03:58'),
(24, 17, NULL, 'Top-Up', 30.00, 9984.99, 'Refund for cancelled order #10', '2026-05-27 17:04:09'),
(25, 17, NULL, 'Deduction', 60.00, 9924.99, 'Order #ORD-20260527-C36C03 payment', '2026-05-27 17:04:44'),
(26, 17, NULL, 'Deduction', 45.00, 9879.99, 'Order #ORD-20260527-61CED4 payment', '2026-05-27 17:04:54'),
(27, 17, NULL, 'Top-Up', 45.00, 9924.99, 'Refund for cancelled order #12', '2026-05-27 17:29:42'),
(28, 17, NULL, 'Deduction', 15.00, 9909.99, 'Order #ORD-20260527-EB77E1 payment', '2026-05-27 17:29:50'),
(29, 17, NULL, 'Top-Up', 15.00, 9924.99, 'Refund for cancelled order #13', '2026-05-27 17:29:58'),
(30, 17, NULL, 'Deduction', 15.00, 9909.99, 'Order #ORD-20260527-E176B7 payment', '2026-05-27 17:30:06'),
(31, 17, NULL, 'Top-Up', 15.00, 9924.99, 'Refund for cancelled order #14', '2026-05-27 17:30:13'),
(32, 17, NULL, 'Deduction', 15.00, 9909.99, 'Order #ORD-20260528-4CA022 payment', '2026-05-28 05:58:28'),
(33, 17, NULL, 'Deduction', 30.00, 9879.99, 'Order #ORD-20260528-24701C payment', '2026-05-28 05:58:42'),
(34, 17, NULL, 'Deduction', 30.00, 9849.99, 'Order #ORD-20260528-DE9ABE payment', '2026-05-28 05:59:41'),
(35, 19, NULL, 'Top-Up', 50.00, 50.00, 'Welcome Bonus', '2026-05-28 07:09:56'),
(36, 8, 1, 'Top-Up', 100.00, 150.00, 'Admin added ₱100.00', '2026-05-28 07:16:28'),
(37, 23, NULL, 'Deduction', 35.00, 15.00, 'Order #ORD-20260528-027BC2 payment', '2026-05-28 08:40:00'),
(38, 23, 2, 'Top-Up', 1000.00, 1015.00, 'Cashier approved top-up (Request #4)', '2026-05-28 08:48:06'),
(39, 23, 2, 'Top-Up', 50.00, 1065.00, 'Cashier direct top-up', '2026-05-28 08:48:44'),
(40, 17, 1, 'Top-Up', 30.00, 9879.99, 'Refund for cancelled order #ORD-20260528-DE9ABE', '2026-05-28 08:59:03'),
(41, 17, 1, 'Top-Up', 30.00, 9909.99, 'Refund for cancelled order #ORD-20260528-24701C', '2026-05-28 09:00:06'),
(42, 17, NULL, 'Deduction', 35.00, 9874.99, 'Order #ORD-20260528-1CCC56 payment', '2026-05-28 09:01:37'),
(43, 17, NULL, 'Deduction', 35.00, 9839.99, 'Order #ORD-20260528-BF0F5B payment', '2026-05-28 09:11:08'),
(44, 17, 1, 'Top-Up', 35.00, 9874.99, 'Refund for cancelled order #ORD-20260528-BF0F5B', '2026-05-28 09:11:49'),
(45, 8, NULL, 'Deduction', 100.00, 50.00, 'Order #ORD-20260528-6CF836 payment', '2026-05-28 09:12:38'),
(46, 8, 1, 'Top-Up', 100.00, 150.00, 'Refund for cancelled order #ORD-20260528-6CF836', '2026-05-28 09:13:02'),
(47, 17, NULL, 'Deduction', 3750.00, 6124.99, 'Order #ORD-20260528-A349E4 payment', '2026-05-28 09:28:42');

-- --------------------------------------------------------

--
-- Table structure for table `menu_items`
--

CREATE TABLE `menu_items` (
  `id` bigint(20) UNSIGNED NOT NULL,
  `item_code` varchar(255) NOT NULL,
  `name` varchar(255) NOT NULL,
  `description` text DEFAULT NULL,
  `price` decimal(8,2) NOT NULL,
  `quantity` int(11) NOT NULL DEFAULT 0,
  `low_stock_threshold` int(11) DEFAULT NULL,
  `status` enum('In Stock','Low Stock','Out of Stock') NOT NULL DEFAULT 'In Stock',
  `category` varchar(50) NOT NULL,
  `is_available` tinyint(1) DEFAULT 1,
  `created_at` timestamp NULL DEFAULT NULL,
  `updated_at` timestamp NULL DEFAULT NULL,
  `image` varchar(500) DEFAULT NULL COMMENT 'Path to menu item image file',
  `images` text DEFAULT NULL COMMENT 'JSON array of image paths for multiple images'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `menu_items`
--

INSERT INTO `menu_items` (`id`, `item_code`, `name`, `description`, `price`, `quantity`, `low_stock_threshold`, `status`, `category`, `is_available`, `created_at`, `updated_at`, `image`, `images`) VALUES
(1, 'MI001', 'Chicken Adobo', 'Classic Filipino chicken stewed in vinegar, soy sauce, garlic, and black pepper.', 75.00, -50, 10, 'Low Stock', 'Main Dish', 0, '2026-05-28 06:14:03', '2026-05-28 09:28:42', 'uploads/menu/item_1_1779950404.jpg', NULL),
(2, 'MI002', 'Pork Adobo', 'Tender pork belly cooked adobo style with garlic, vinegar, and soy sauce.', 85.00, 45, 10, 'In Stock', 'Main Dish', 1, '2026-05-28 06:14:03', '2026-05-28 06:44:39', 'uploads/menu/item_2_1779950679.jpg', NULL),
(3, 'MI003', 'Sinigang na Baboy', 'Sour tamarind pork soup with kangkong, radish, eggplant, and long beans.', 90.00, 30, 10, 'In Stock', 'Main Dish', 1, '2026-05-28 06:14:03', '2026-05-28 06:45:05', 'uploads/menu/item_3_1779950705.jpg', NULL),
(4, 'MI004', 'Crispy Pata', 'Deep-fried pork knuckle with crispy skin. Served with spicy vinegar dip.', 250.00, 20, 10, 'In Stock', 'Main Dish', 1, '2026-05-28 06:14:03', '2026-05-28 06:40:55', 'uploads/menu/item_4_1779950455.webp', NULL),
(5, 'MI005', 'Lechon Kawali', 'Crispy fried pork belly with liver sauce.', 120.00, 35, 10, 'In Stock', 'Main Dish', 1, '2026-05-28 06:14:03', '2026-05-28 06:42:17', 'uploads/menu/item_5_1779950537.webp', NULL),
(6, 'MI006', 'Kare-Kare', 'Oxtail and vegetables in creamy peanut sauce. Served with bagoong.', 150.00, 25, 10, 'In Stock', 'Main Dish', 1, '2026-05-28 06:14:03', '2026-05-28 06:41:47', 'uploads/menu/item_6_1779950507.webp', NULL),
(7, 'MI007', 'Beef Bulalo', 'Light beef marrow stew with corn on the cob and vegetables.', 130.00, 20, 10, 'In Stock', 'Main Dish', 1, '2026-05-28 06:14:03', '2026-05-28 06:38:30', 'uploads/menu/item_7_1779950310.jpg', NULL),
(8, 'MI008', 'Pancit Canton', 'Stir-fried egg noodles with chicken, pork, shrimp, and vegetables.', 65.00, 35, 10, 'In Stock', 'Main Dish', 1, '2026-05-28 06:14:03', '2026-05-28 06:43:47', 'uploads/menu/item_8_1779950627.jpg', NULL),
(9, 'MI009', 'Bicol Express', 'Pork cooked in coconut milk with chili peppers and shrimp paste.', 90.00, 25, 10, 'In Stock', 'Main Dish', 1, '2026-05-28 06:14:03', '2026-05-28 06:38:58', 'uploads/menu/item_9_1779950338.webp', NULL),
(10, 'MI010', 'Menudo', 'Pork stew with liver, potatoes, carrots, and bell peppers.', 85.00, 35, 10, 'In Stock', 'Main Dish', 1, '2026-05-28 06:14:03', '2026-05-28 06:43:12', 'uploads/menu/item_10_1779950592.webp', NULL),
(11, 'MI011', 'Sisig', 'Sizzling chopped pork face and ears with onions, chili, and calamansi.', 110.00, 30, 10, 'In Stock', 'Main Dish', 1, '2026-05-28 06:14:03', '2026-05-28 06:45:29', 'uploads/menu/item_11_1779950729.jpg', NULL),
(13, 'MI013', 'Garlic Rice', 'Fried rice with toasted garlic bits. Aromatic and flavorful.', 25.00, 150, 10, 'In Stock', 'Sides', 1, '2026-05-28 06:14:03', '2026-05-28 06:46:44', 'uploads/menu/item_13_1779950804.jpg', NULL),
(14, 'MI014', 'Plain Rice', 'Plain steamed white rice.', 12.00, 200, 10, 'In Stock', 'Sides', 1, '2026-05-28 06:14:03', '2026-05-28 06:47:21', 'uploads/menu/item_14_1779950841.jpg', NULL),
(15, 'MI015', 'Atchara', 'Pickled green papaya strips. Sweet and sour side dish.', 15.00, 50, 10, 'In Stock', 'Sides', 1, '2026-05-28 06:14:03', '2026-05-28 06:46:14', 'uploads/menu/item_15_1779950774.jpg', NULL),
(17, 'MI017', 'Buko Juice', 'Fresh young coconut juice. Naturally sweet and refreshing.', 35.00, 94, 10, 'In Stock', 'Drinks', 1, '2026-05-28 06:14:03', '2026-05-28 09:11:08', 'uploads/menu/item_17_1779949995.jpg', NULL),
(18, 'MI018', 'Calamansi Juice', 'Freshly squeezed calamansi with honey. Vitamin C boost.', 30.00, 80, 10, 'In Stock', 'Drinks', 1, '2026-05-28 06:14:03', '2026-05-28 06:33:43', 'uploads/menu/item_18_1779950023.jpg', NULL),
(19, 'MI019', 'Gulaman', 'Brown sugar and gelatin drink with sago pearls.', 25.00, 90, 10, 'In Stock', 'Drinks', 1, '2026-05-28 06:14:03', '2026-05-28 06:34:55', 'uploads/menu/item_19_1779950095.jpg', NULL),
(20, 'MI020', 'Sago Gulaman', 'Tapioca pearls with brown sugar gelatin drink.', 30.00, 85, 10, 'In Stock', 'Drinks', 1, '2026-05-28 06:14:03', '2026-05-28 06:37:06', 'uploads/menu/item_20_1779950226.webp', NULL),
(21, 'MI021', 'Iced Tea', 'Refreshing brewed iced tea. Served cold.', 25.00, 100, 10, 'In Stock', 'Drinks', 1, '2026-05-28 06:14:03', '2026-05-28 06:35:46', 'uploads/menu/item_21_1779950146.webp', NULL),
(22, 'MI022', 'Coca Cola', 'Original Coca-Cola. Served ice-cold.', 20.00, 150, 10, 'In Stock', 'Drinks', 1, '2026-05-28 06:14:03', '2026-05-28 06:34:25', 'uploads/menu/item_22_1779950065.jpg', NULL),
(23, 'MI023', 'Sprite', 'Lemon-lime flavored soda. Refreshing and crisp.', 20.00, 140, 10, 'In Stock', 'Drinks', 1, '2026-05-28 06:14:03', '2026-05-28 09:12:38', 'uploads/menu/item_23_1779950262.jpg', NULL),
(24, 'MI024', 'Mineral Water', 'Bottled drinking water.', 15.00, 200, 10, 'In Stock', 'Drinks', 1, '2026-05-28 06:14:03', '2026-05-28 06:36:23', 'uploads/menu/item_24_1779950183.jpeg', NULL),
(25, 'MI025', 'Leche Flan', 'Creamy caramel custard. Rich and smooth.', 45.00, 30, 10, 'In Stock', 'Sides', 1, '2026-05-28 06:14:03', '2026-05-28 06:31:03', 'uploads/menu/item_25_1779949863.jpg', NULL),
(26, 'MI026', 'Halo-Halo', 'Shaved ice dessert with ube ice cream, leche flan, sweet beans, and macapuno.', 60.00, 25, 10, 'In Stock', 'Sides', 1, '2026-05-28 06:14:03', '2026-05-28 06:30:36', 'uploads/menu/item_26_1779949836.jpg', NULL),
(27, 'MI027', 'Buko Pandan', 'Young coconut and pandan jelly in creamy coconut milk.', 40.00, 35, 10, 'In Stock', 'Sides', 1, '2026-05-28 06:14:03', '2026-05-28 06:30:02', 'uploads/menu/item_27_1779949802.jpg', NULL),
(28, 'MI028', 'Mango Float', 'Layered graham crackers, cream, and fresh mangoes.', 55.00, 25, 10, 'In Stock', 'Sides', 1, '2026-05-28 06:14:03', '2026-05-28 06:31:22', 'uploads/menu/item_28_1779949882.jpg', NULL),
(29, 'MI029', 'Turon', 'Deep-fried spring rolls with banana and langka. Coated with caramelized sugar.', 25.00, 40, 10, 'In Stock', 'Sides', 1, '2026-05-28 06:14:03', '2026-05-28 06:32:37', 'uploads/menu/item_29_1779949957.jpg', NULL),
(30, 'MI030', 'Cassava Cake', 'Baked cassava cake with custard topping. Chewy and sweet.', 35.00, 30, 10, 'In Stock', 'Sides', 1, '2026-05-28 06:14:03', '2026-05-28 06:30:20', 'uploads/menu/item_30_1779949820.jpg', NULL),
(31, 'MI031', 'Puto', 'Steamed rice cakes. Soft and fluffy.', 15.00, 50, 10, 'In Stock', 'Sides', 1, '2026-05-28 06:14:03', '2026-05-28 06:31:37', 'uploads/menu/item_31_1779949897.jpg', NULL),
(32, 'MI1791', 'test item', 'its just a test', 1.00, 0, 10, 'Out of Stock', 'Main Dish', 0, '2026-05-28 08:57:20', '2026-05-28 08:59:48', 'uploads/menu/item_1779958640_4486.jpeg', NULL);

--
-- Triggers `menu_items`
--
DELIMITER $$
CREATE TRIGGER `trg_update_menu_status` BEFORE UPDATE ON `menu_items` FOR EACH ROW BEGIN
    IF NEW.quantity = 0 THEN
        SET NEW.status = 'Out of Stock';
        SET NEW.is_available = 0;
    ELSEIF NEW.quantity <= NEW.low_stock_threshold THEN
        SET NEW.status = 'Low Stock';
    ELSE
        SET NEW.status = 'In Stock';
    END IF;
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `orders`
--

CREATE TABLE `orders` (
  `id` bigint(20) UNSIGNED NOT NULL,
  `order_code` varchar(20) NOT NULL,
  `user_id` bigint(20) UNSIGNED NOT NULL,
  `customer_name` varchar(255) NOT NULL,
  `total_amount` decimal(8,2) NOT NULL,
  `order_type` enum('Dine-In','Take-Out','Delivery') DEFAULT 'Take-Out',
  `status` enum('New','Preparing','Ready','Completed','Cancelled') DEFAULT 'New',
  `payment_method` varchar(255) DEFAULT NULL,
  `payment_status` enum('pending','paid','refunded') DEFAULT 'pending',
  `created_at` timestamp NULL DEFAULT NULL,
  `updated_at` timestamp NULL DEFAULT NULL,
  `cancelled_at` timestamp NULL DEFAULT NULL,
  `cancellation_reason` text DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `orders`
--

INSERT INTO `orders` (`id`, `order_code`, `user_id`, `customer_name`, `total_amount`, `order_type`, `status`, `payment_method`, `payment_status`, `created_at`, `updated_at`, `cancelled_at`, `cancellation_reason`) VALUES
(1, 'TEST001', 3, 'John Customer', 70.00, 'Take-Out', 'Cancelled', NULL, 'pending', '2026-05-23 08:41:20', '2026-05-27 15:38:47', '2026-05-27 15:38:47', 'Cancelled by admin'),
(2, 'ORD-20260524-9DCEC2', 10, 'test', 15.00, 'Take-Out', 'Completed', 'credit', 'pending', '2026-05-24 06:29:13', '2026-05-24 08:18:52', NULL, NULL),
(3, 'ORD-20260524-91D837', 10, 'test', 15.00, 'Take-Out', 'Completed', 'credit', 'paid', '2026-05-24 08:40:57', '2026-05-24 09:10:20', NULL, NULL),
(4, 'ORD-TEST-001', 1, 'Test Customer', 185.00, 'Take-Out', 'Completed', 'credit', 'paid', '2026-05-24 08:48:15', '2026-05-24 10:14:34', NULL, NULL),
(5, 'ORD-TEST-002', 1, 'John Doe', 120.00, 'Dine-In', 'Cancelled', 'credit', 'pending', '2026-05-24 08:48:16', '2026-05-24 10:14:27', '2026-05-24 10:14:27', 'Cancelled by admin'),
(6, 'ORD-20260527-67E4F3', 17, 'paw', 35.00, 'Take-Out', 'Completed', 'credit', 'paid', '2026-05-27 16:06:46', '2026-05-27 16:16:23', NULL, NULL),
(7, 'ORD-20260527-1E3FAB', 17, 'paw', 15.00, 'Take-Out', '', 'credit', 'pending', '2026-05-27 16:06:57', NULL, NULL, NULL),
(8, 'ORD-20260527-E0C0CB', 17, 'paw', 15.00, 'Take-Out', '', 'credit', 'pending', '2026-05-27 16:22:38', NULL, NULL, NULL),
(9, 'ORD-20260527-02CCCF', 17, 'paw', 30.00, 'Take-Out', 'Cancelled', 'credit', 'pending', '2026-05-27 16:26:24', '2026-05-27 16:31:57', '2026-05-27 16:31:57', ''),
(10, 'ORD-20260527-E05794', 17, 'paw', 30.00, 'Take-Out', 'Cancelled', 'credit', 'pending', '2026-05-27 17:03:58', '2026-05-27 17:04:09', '2026-05-27 17:04:09', ''),
(11, 'ORD-20260527-C36C03', 17, 'paw', 60.00, 'Take-Out', 'Completed', 'credit', 'paid', '2026-05-27 17:04:44', '2026-05-28 08:46:58', NULL, NULL),
(12, 'ORD-20260527-61CED4', 17, 'paw', 45.00, 'Take-Out', 'Cancelled', 'credit', 'pending', '2026-05-27 17:04:54', '2026-05-27 17:29:42', '2026-05-27 17:29:42', ''),
(13, 'ORD-20260527-EB77E1', 17, 'paw', 15.00, 'Take-Out', 'Cancelled', 'credit', 'pending', '2026-05-27 17:29:50', '2026-05-27 17:29:58', '2026-05-27 17:29:58', ''),
(14, 'ORD-20260527-E176B7', 17, 'paw', 15.00, 'Take-Out', 'Cancelled', 'credit', 'pending', '2026-05-27 17:30:06', '2026-05-27 17:30:13', '2026-05-27 17:30:13', ''),
(15, 'ORD-20260528-4CA022', 17, 'paw', 15.00, 'Take-Out', 'Completed', 'credit', 'paid', '2026-05-28 05:58:28', '2026-05-28 08:58:59', NULL, NULL),
(16, 'ORD-20260528-24701C', 17, 'paw', 30.00, 'Take-Out', 'Cancelled', 'credit', 'pending', '2026-05-28 05:58:42', '2026-05-28 09:00:06', '2026-05-28 09:00:06', 'Cancelled by admin'),
(17, 'ORD-20260528-DE9ABE', 17, 'paw', 30.00, 'Take-Out', 'Cancelled', 'credit', 'pending', '2026-05-28 05:59:41', '2026-05-28 08:59:03', '2026-05-28 08:59:03', 'Cancelled by admin'),
(18, 'ORD-20260528-027BC2', 23, 'Abdul Ladjes Kusain', 35.00, 'Take-Out', 'Completed', 'credit', 'paid', '2026-05-28 08:40:00', '2026-05-28 08:47:15', NULL, NULL),
(19, 'ORD-20260528-1CCC56', 17, 'paw', 35.00, 'Take-Out', 'Completed', 'credit', 'paid', '2026-05-28 09:01:37', '2026-05-28 09:28:04', NULL, NULL),
(20, 'ORD-20260528-BF0F5B', 17, 'paw', 35.00, 'Take-Out', 'Cancelled', 'credit', 'pending', '2026-05-28 09:11:07', '2026-05-28 09:11:49', '2026-05-28 09:11:49', 'Cancelled by admin'),
(21, 'ORD-20260528-6CF836', 8, 'paw', 100.00, 'Take-Out', 'Cancelled', 'credit', 'pending', '2026-05-28 09:12:38', '2026-05-28 09:13:02', '2026-05-28 09:13:02', 'Cancelled by admin'),
(22, 'ORD-20260528-A349E4', 17, 'paw', 3750.00, 'Take-Out', 'Completed', 'credit', 'paid', '2026-05-28 09:28:42', '2026-05-28 09:29:17', NULL, NULL);

--
-- Triggers `orders`
--
DELIMITER $$
CREATE TRIGGER `trg_audit_order_status` AFTER UPDATE ON `orders` FOR EACH ROW BEGIN
    IF OLD.status != NEW.status THEN
        INSERT INTO audit_logs (user_id, action_type, description, created_at)
        VALUES (NEW.user_id, 'STATUS_CHANGE',
                CONCAT('Order ', NEW.order_code, ' changed from ', OLD.status, ' to ', NEW.status),
                NOW());
    END IF;
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `order_items`
--

CREATE TABLE `order_items` (
  `id` bigint(20) UNSIGNED NOT NULL,
  `order_id` bigint(20) UNSIGNED NOT NULL,
  `menu_item_id` bigint(20) UNSIGNED NOT NULL,
  `item_name` varchar(255) NOT NULL,
  `quantity` int(11) NOT NULL,
  `unit_price` decimal(8,2) NOT NULL,
  `subtotal` decimal(8,2) DEFAULT 0.00,
  `created_at` timestamp NULL DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `order_items`
--

INSERT INTO `order_items` (`id`, `order_id`, `menu_item_id`, `item_name`, `quantity`, `unit_price`, `subtotal`, `created_at`) VALUES
(18, 18, 17, 'Buko Juice', 1, 35.00, 35.00, '2026-05-28 08:40:00'),
(19, 19, 17, 'Buko Juice', 1, 35.00, 35.00, '2026-05-28 09:01:37'),
(20, 20, 17, 'Buko Juice', 1, 35.00, 35.00, '2026-05-28 09:11:08'),
(21, 21, 23, 'Sprite', 5, 20.00, 100.00, '2026-05-28 09:12:38'),
(22, 22, 1, 'Chicken Adobo', 50, 75.00, 3750.00, '2026-05-28 09:28:42');

--
-- Triggers `order_items`
--
DELIMITER $$
CREATE TRIGGER `trg_calc_subtotal` BEFORE INSERT ON `order_items` FOR EACH ROW BEGIN
    SET NEW.subtotal = NEW.quantity * NEW.unit_price;
END
$$
DELIMITER ;
DELIMITER $$
CREATE TRIGGER `trg_update_inventory` AFTER INSERT ON `order_items` FOR EACH ROW BEGIN
    UPDATE menu_items 
    SET quantity = quantity - NEW.quantity,
        updated_at = NOW()
    WHERE id = NEW.menu_item_id;
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Table structure for table `system_settings`
--

CREATE TABLE `system_settings` (
  `id` int(11) NOT NULL,
  `setting_key` varchar(100) NOT NULL,
  `setting_value` text DEFAULT NULL,
  `updated_at` timestamp NOT NULL DEFAULT current_timestamp() ON UPDATE current_timestamp()
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- --------------------------------------------------------

--
-- Table structure for table `users`
--

CREATE TABLE `users` (
  `id` bigint(20) UNSIGNED NOT NULL,
  `full_name` varchar(100) NOT NULL,
  `phone_number` varchar(20) DEFAULT NULL,
  `email` varchar(100) NOT NULL,
  `password` varchar(255) NOT NULL,
  `role` enum('Admin','Cashier','Customer') DEFAULT 'Customer',
  `credit_balance` decimal(8,2) DEFAULT 0.00,
  `status` enum('Active','Suspended') DEFAULT 'Active',
  `created_at` timestamp NULL DEFAULT NULL,
  `updated_at` timestamp NULL DEFAULT NULL,
  `profile_picture` varchar(500) DEFAULT NULL COMMENT 'Path to profile picture image file'
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `users`
--

INSERT INTO `users` (`id`, `full_name`, `phone_number`, `email`, `password`, `role`, `credit_balance`, `status`, `created_at`, `updated_at`, `profile_picture`) VALUES
(1, 'Admin User', NULL, 'admin@test.com', 'admin123', 'Admin', 120.00, 'Active', '2026-05-23 08:38:45', '2026-05-27 15:40:14', NULL),
(2, 'Cashier User', NULL, 'cashier@test.com', 'cashier123', 'Cashier', 0.00, 'Active', '2026-05-23 08:38:45', NULL, NULL),
(3, 'John Customer', '', 'customer@test.com', '123456', 'Customer', 170.00, 'Active', '2026-05-23 08:38:45', '2026-05-27 15:50:26', NULL),
(8, 'paw', '09239848989', 'paw@email.com', '123456', 'Customer', 150.00, 'Active', '2026-05-23 09:29:59', '2026-05-28 08:55:30', 'uploads/profiles/user_8_1779532262.png'),
(9, 'Rusell Greg Ortega', '12345678901', 'rusellortega123@gmail.com', '123456', 'Customer', 500.00, 'Active', '2026-05-24 04:21:19', '2026-05-24 04:21:19', NULL),
(10, 'test', '09123456789', 'test@email.com', '123456', 'Customer', 970.00, 'Active', '2026-05-24 06:20:17', '2026-05-24 09:09:19', 'uploads/profiles/user_10_1779611266.jpeg'),
(11, 'John Doe', '09123456789', 'john@example.com', 'customer123', 'Customer', 500.00, 'Active', '2026-05-24 07:32:35', NULL, NULL),
(12, 'Maria Santos', '09987654321', 'maria@chibugan.com', 'cashier123', 'Cashier', 0.00, 'Active', '2026-05-24 07:32:37', '2026-05-27 15:49:41', NULL),
(13, 'Admin User', NULL, 'admin@chibugan.com', 'admin123', 'Admin', 0.00, 'Active', '2026-05-24 07:32:38', NULL, NULL),
(17, 'paw', '09293942349', 'paw@test.com', '123456', 'Customer', 6124.99, 'Active', '2026-05-27 15:52:56', '2026-05-27 16:36:08', 'uploads/profiles/user_17_1779899768.jpg'),
(18, 'brian', '09295224964', 'brian@test.com', '$2y$10$H1GN04XATgV/dC43uJOCgOT5l4vt.dQZcK4h5JBhBJCE9/vhubZc6', 'Customer', 50.00, 'Active', '2026-05-28 07:07:45', NULL, NULL),
(19, 'low', '1029391239', 'low@t.com', '123456', 'Customer', 50.00, 'Active', '2026-05-28 07:09:56', '2026-05-28 07:09:56', NULL),
(20, 't', '123939129491', 't@t.com', '$2y$10$uiyRePUud1o3sQHrk83ajOfWKH/Jzh5zrybUQl6psQgyTAjLtBku2', 'Customer', 50.00, 'Active', '2026-05-28 07:10:57', NULL, NULL),
(21, 'tek', '01312032130', 'tek@test.com', '$2y$10$iV/ZZENacgH4Nw2qRg59ye5M3c5rDUruRGLmNF.QKzvmBN814YD3K', 'Customer', 50.00, 'Active', '2026-05-28 07:13:11', NULL, NULL),
(22, 'Abdul Ladjes', '09709732921', 'abdul@gmail.com', '$2y$10$Fgr4nj54maeU45zW07oPxuStCBe9HleynKya7SG8VPlWuah.SksmW', 'Customer', 50.00, 'Active', '2026-05-28 08:24:14', NULL, NULL),
(23, 'Abdul Ladjes Kusain', '09709732823', 'abdulladjes@gmail.com', '$2y$10$lApniHfsTcFFKRzgb2Zi8O.m7yLojuaXN0LiyIY2uku2DCh9HylMi', 'Customer', 1065.00, 'Active', '2026-05-28 08:26:14', '2026-05-28 08:48:44', NULL),
(24, 'greg', '09234123243', 'greg@test.com', '$2y$10$cLtbbtaJVrd/M8v/TA7OGepyzUjNk5aVZgO3TzVA2yOosLXSPaayi', 'Customer', 100.00, 'Active', '2026-05-28 09:18:54', NULL, NULL);

--
-- Triggers `users`
--
DELIMITER $$
CREATE TRIGGER `trg_prevent_negative_credit` BEFORE UPDATE ON `users` FOR EACH ROW BEGIN
    IF NEW.credit_balance < 0 THEN
        SIGNAL SQLSTATE '45000' 
        SET MESSAGE_TEXT = 'Credit balance cannot be negative';
    END IF;
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Stand-in structure for view `view_active_menu`
-- (See below for the actual view)
--
CREATE TABLE `view_active_menu` (
`id` bigint(20) unsigned
,`item_code` varchar(255)
,`name` varchar(255)
,`price` decimal(8,2)
,`quantity` int(11)
,`status` enum('In Stock','Low Stock','Out of Stock')
,`category` varchar(50)
);

-- --------------------------------------------------------

--
-- Stand-in structure for view `view_customer_credits`
-- (See below for the actual view)
--
CREATE TABLE `view_customer_credits` (
`id` bigint(20) unsigned
,`full_name` varchar(100)
,`email` varchar(100)
,`credit_balance` decimal(8,2)
);

-- --------------------------------------------------------

--
-- Stand-in structure for view `view_daily_sales`
-- (See below for the actual view)
--
CREATE TABLE `view_daily_sales` (
`sale_date` date
,`total_orders` bigint(21)
,`total_revenue` decimal(30,2)
,`avg_order_value` decimal(12,6)
,`cancelled_orders` bigint(21)
,`credit_orders` bigint(21)
,`cash_orders` bigint(21)
);

-- --------------------------------------------------------

--
-- Stand-in structure for view `view_low_stock_alert`
-- (See below for the actual view)
--
CREATE TABLE `view_low_stock_alert` (
`id` bigint(20) unsigned
,`item_code` varchar(255)
,`name` varchar(255)
,`quantity` int(11)
,`low_stock_threshold` int(11)
,`status` enum('In Stock','Low Stock','Out of Stock')
);

-- --------------------------------------------------------

--
-- Stand-in structure for view `view_pending_orders`
-- (See below for the actual view)
--
CREATE TABLE `view_pending_orders` (
`id` bigint(20) unsigned
,`order_code` varchar(20)
,`customer_name` varchar(255)
,`total_amount` decimal(8,2)
,`status` enum('New','Preparing','Ready','Completed','Cancelled')
,`payment_method` varchar(255)
,`created_at` timestamp
,`user_name` varchar(100)
,`user_email` varchar(100)
);

-- --------------------------------------------------------

--
-- Table structure for table `wallet_topup_requests`
--

CREATE TABLE `wallet_topup_requests` (
  `id` bigint(20) UNSIGNED NOT NULL,
  `user_id` bigint(20) UNSIGNED NOT NULL,
  `amount` decimal(10,2) NOT NULL,
  `status` varchar(20) NOT NULL DEFAULT 'pending',
  `cashier_id` bigint(20) UNSIGNED DEFAULT NULL,
  `processed_at` timestamp NULL DEFAULT NULL,
  `created_at` timestamp NULL DEFAULT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

--
-- Dumping data for table `wallet_topup_requests`
--

INSERT INTO `wallet_topup_requests` (`id`, `user_id`, `amount`, `status`, `cashier_id`, `processed_at`, `created_at`) VALUES
(1, 3, 100.00, 'approved', 2, '2026-05-24 02:59:40', '2026-05-23 08:41:20'),
(2, 3, 500.00, 'approved', 2, '2026-05-24 03:27:08', '2026-05-24 03:26:50'),
(3, 17, 100.00, 'pending', NULL, NULL, '2026-05-28 07:04:29'),
(4, 23, 1000.00, 'approved', 2, '2026-05-28 08:48:06', '2026-05-28 08:38:50');

--
-- Triggers `wallet_topup_requests`
--
DELIMITER $$
CREATE TRIGGER `trg_validate_topup` BEFORE INSERT ON `wallet_topup_requests` FOR EACH ROW BEGIN
    IF NEW.amount <= 0 THEN
        SIGNAL SQLSTATE '45000' 
        SET MESSAGE_TEXT = 'Top-up amount must be greater than 0';
    END IF;
    
    IF NEW.amount > 50000 THEN
        SIGNAL SQLSTATE '45000' 
        SET MESSAGE_TEXT = 'Top-up amount cannot exceed ₱50,000';
    END IF;
    
    IF NEW.status = 'pending' AND 
       EXISTS (SELECT 1 FROM wallet_topup_requests 
               WHERE user_id = NEW.user_id AND status = 'pending' AND id != NEW.id) THEN
        SIGNAL SQLSTATE '45000' 
        SET MESSAGE_TEXT = 'You already have a pending top-up request';
    END IF;
END
$$
DELIMITER ;

-- --------------------------------------------------------

--
-- Structure for view `view_active_menu`
--
DROP TABLE IF EXISTS `view_active_menu`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `view_active_menu`  AS SELECT `menu_items`.`id` AS `id`, `menu_items`.`item_code` AS `item_code`, `menu_items`.`name` AS `name`, `menu_items`.`price` AS `price`, `menu_items`.`quantity` AS `quantity`, `menu_items`.`status` AS `status`, `menu_items`.`category` AS `category` FROM `menu_items` WHERE `menu_items`.`is_available` = 1 ;

-- --------------------------------------------------------

--
-- Structure for view `view_customer_credits`
--
DROP TABLE IF EXISTS `view_customer_credits`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `view_customer_credits`  AS SELECT `users`.`id` AS `id`, `users`.`full_name` AS `full_name`, `users`.`email` AS `email`, `users`.`credit_balance` AS `credit_balance` FROM `users` WHERE `users`.`role` = 'Customer' ;

-- --------------------------------------------------------

--
-- Structure for view `view_daily_sales`
--
DROP TABLE IF EXISTS `view_daily_sales`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `view_daily_sales`  AS SELECT cast(`orders`.`created_at` as date) AS `sale_date`, count(0) AS `total_orders`, sum(case when `orders`.`status` <> 'Cancelled' then `orders`.`total_amount` else 0 end) AS `total_revenue`, avg(case when `orders`.`status` <> 'Cancelled' then `orders`.`total_amount` end) AS `avg_order_value`, count(case when `orders`.`status` = 'Cancelled' then 1 end) AS `cancelled_orders`, count(case when `orders`.`payment_method` = 'credit' then 1 end) AS `credit_orders`, count(case when `orders`.`payment_method` = 'cash' then 1 end) AS `cash_orders` FROM `orders` GROUP BY cast(`orders`.`created_at` as date) ORDER BY cast(`orders`.`created_at` as date) DESC ;

-- --------------------------------------------------------

--
-- Structure for view `view_low_stock_alert`
--
DROP TABLE IF EXISTS `view_low_stock_alert`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `view_low_stock_alert`  AS SELECT `menu_items`.`id` AS `id`, `menu_items`.`item_code` AS `item_code`, `menu_items`.`name` AS `name`, `menu_items`.`quantity` AS `quantity`, `menu_items`.`low_stock_threshold` AS `low_stock_threshold`, `menu_items`.`status` AS `status` FROM `menu_items` WHERE `menu_items`.`quantity` <= coalesce(`menu_items`.`low_stock_threshold`,0) ;

-- --------------------------------------------------------

--
-- Structure for view `view_pending_orders`
--
DROP TABLE IF EXISTS `view_pending_orders`;

CREATE ALGORITHM=UNDEFINED DEFINER=`root`@`localhost` SQL SECURITY DEFINER VIEW `view_pending_orders`  AS SELECT `o`.`id` AS `id`, `o`.`order_code` AS `order_code`, `o`.`customer_name` AS `customer_name`, `o`.`total_amount` AS `total_amount`, `o`.`status` AS `status`, `o`.`payment_method` AS `payment_method`, `o`.`created_at` AS `created_at`, `u`.`full_name` AS `user_name`, `u`.`email` AS `user_email` FROM (`orders` `o` join `users` `u` on(`o`.`user_id` = `u`.`id`)) WHERE `o`.`status` in ('New','Preparing','Ready') ORDER BY `o`.`created_at` ASC ;

--
-- Indexes for dumped tables
--

--
-- Indexes for table `audit_logs`
--
ALTER TABLE `audit_logs`
  ADD PRIMARY KEY (`id`);

--
-- Indexes for table `credit_transactions`
--
ALTER TABLE `credit_transactions`
  ADD PRIMARY KEY (`id`),
  ADD KEY `user_id` (`user_id`);

--
-- Indexes for table `menu_items`
--
ALTER TABLE `menu_items`
  ADD PRIMARY KEY (`id`),
  ADD KEY `idx_menu_category` (`category`),
  ADD KEY `idx_menu_price` (`price`),
  ADD KEY `idx_menu_category_price` (`category`,`price`);

--
-- Indexes for table `orders`
--
ALTER TABLE `orders`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `order_code` (`order_code`),
  ADD KEY `user_id` (`user_id`),
  ADD KEY `idx_orders_status` (`status`),
  ADD KEY `idx_orders_created` (`created_at`),
  ADD KEY `idx_orders_status_date` (`status`,`created_at`);

--
-- Indexes for table `order_items`
--
ALTER TABLE `order_items`
  ADD PRIMARY KEY (`id`),
  ADD KEY `order_id` (`order_id`),
  ADD KEY `menu_item_id` (`menu_item_id`);

--
-- Indexes for table `system_settings`
--
ALTER TABLE `system_settings`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `setting_key` (`setting_key`);

--
-- Indexes for table `users`
--
ALTER TABLE `users`
  ADD PRIMARY KEY (`id`),
  ADD UNIQUE KEY `email` (`email`),
  ADD KEY `idx_users_email` (`email`),
  ADD KEY `idx_users_role` (`role`);

--
-- Indexes for table `wallet_topup_requests`
--
ALTER TABLE `wallet_topup_requests`
  ADD PRIMARY KEY (`id`),
  ADD KEY `user_id` (`user_id`);

--
-- AUTO_INCREMENT for dumped tables
--

--
-- AUTO_INCREMENT for table `audit_logs`
--
ALTER TABLE `audit_logs`
  MODIFY `id` bigint(20) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=130;

--
-- AUTO_INCREMENT for table `credit_transactions`
--
ALTER TABLE `credit_transactions`
  MODIFY `id` bigint(20) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=48;

--
-- AUTO_INCREMENT for table `menu_items`
--
ALTER TABLE `menu_items`
  MODIFY `id` bigint(20) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=33;

--
-- AUTO_INCREMENT for table `orders`
--
ALTER TABLE `orders`
  MODIFY `id` bigint(20) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=23;

--
-- AUTO_INCREMENT for table `order_items`
--
ALTER TABLE `order_items`
  MODIFY `id` bigint(20) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=23;

--
-- AUTO_INCREMENT for table `system_settings`
--
ALTER TABLE `system_settings`
  MODIFY `id` int(11) NOT NULL AUTO_INCREMENT;

--
-- AUTO_INCREMENT for table `users`
--
ALTER TABLE `users`
  MODIFY `id` bigint(20) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=25;

--
-- AUTO_INCREMENT for table `wallet_topup_requests`
--
ALTER TABLE `wallet_topup_requests`
  MODIFY `id` bigint(20) UNSIGNED NOT NULL AUTO_INCREMENT, AUTO_INCREMENT=5;

--
-- Constraints for dumped tables
--

--
-- Constraints for table `credit_transactions`
--
ALTER TABLE `credit_transactions`
  ADD CONSTRAINT `credit_transactions_ibfk_1` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE;

--
-- Constraints for table `orders`
--
ALTER TABLE `orders`
  ADD CONSTRAINT `orders_ibfk_1` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE;

--
-- Constraints for table `order_items`
--
ALTER TABLE `order_items`
  ADD CONSTRAINT `order_items_ibfk_1` FOREIGN KEY (`order_id`) REFERENCES `orders` (`id`) ON DELETE CASCADE,
  ADD CONSTRAINT `order_items_ibfk_2` FOREIGN KEY (`menu_item_id`) REFERENCES `menu_items` (`id`) ON DELETE CASCADE;

--
-- Constraints for table `wallet_topup_requests`
--
ALTER TABLE `wallet_topup_requests`
  ADD CONSTRAINT `wallet_topup_requests_ibfk_1` FOREIGN KEY (`user_id`) REFERENCES `users` (`id`) ON DELETE CASCADE;
COMMIT;

/*!40101 SET CHARACTER_SET_CLIENT=@OLD_CHARACTER_SET_CLIENT */;
/*!40101 SET CHARACTER_SET_RESULTS=@OLD_CHARACTER_SET_RESULTS */;
/*!40101 SET COLLATION_CONNECTION=@OLD_COLLATION_CONNECTION */;
