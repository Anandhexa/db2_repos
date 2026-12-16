-- =====================================================================
-- File 05: NO CREATE TABLE - only stored functions/procedures,
--          standalone DML, and callers of the functions/procedures.
-- Requires: 01 (customers, products, orders, order_items),
--           02 (audit_log), 03 (employees), 04 (inventory, sp_adjust_stock)
-- =====================================================================

-- ---------------------------------------------------------------------
-- Standalone DML (outside of any routine)
-- ---------------------------------------------------------------------
INSERT INTO customers (first_name, last_name, email, phone) VALUES
    ('John', 'Doe',   'john.doe@example.com',   '555-0101'),
    ('Jane', 'Roe',   'jane.roe@example.com',   '555-0102')
ON CONFLICT (email) DO NOTHING;

INSERT INTO products (category_id, sku, name, price)
SELECT category_id, 'ELEC-002', 'USB-C Keyboard', 49.50
  FROM categories WHERE name = 'Electronics'
ON CONFLICT (sku) DO NOTHING;

UPDATE customers
   SET phone = '555-9999'
 WHERE email = 'jane.roe@example.com';

-- ---------------------------------------------------------------------
-- FUNCTION: compute order total from its line items
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_calc_order_total(p_order_id INT)
RETURNS NUMERIC(12, 2)
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN COALESCE(
        (SELECT SUM(quantity * unit_price)
           FROM order_items
          WHERE order_id = p_order_id),
        0);
END;
$$;

-- ---------------------------------------------------------------------
-- FUNCTION: total amount a customer has spent on PAID/SHIPPED orders
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_customer_lifetime_value(p_customer_id INT)
RETURNS NUMERIC(12, 2)
LANGUAGE sql
AS $$
    SELECT COALESCE(SUM(total_amount), 0)
      FROM orders
     WHERE customer_id = p_customer_id
       AND status IN ('PAID', 'SHIPPED');
$$;

-- ---------------------------------------------------------------------
-- PROCEDURE: create an empty order, returns new id via INOUT param
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_create_order(p_customer_id INT, INOUT p_order_id INT DEFAULT NULL)
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO orders (customer_id)
    VALUES (p_customer_id)
    RETURNING order_id INTO p_order_id;

    INSERT INTO audit_log (table_name, operation, record_id, details)
    VALUES ('orders', 'INSERT', p_order_id, 'Order created');
END;
$$;

-- ---------------------------------------------------------------------
-- PROCEDURE: add an item to an order
--   - calls sp_adjust_stock (procedure from file 04)
--   - calls fn_calc_order_total (function) to refresh the total
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_add_order_item(p_order_id INT, p_product_id INT, p_qty INT)
LANGUAGE plpgsql
AS $$
DECLARE
    v_price NUMERIC(10, 2);
BEGIN
    SELECT price INTO v_price
      FROM products
     WHERE product_id = p_product_id AND is_active;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Product % not found or inactive', p_product_id;
    END IF;

    CALL sp_adjust_stock(p_product_id, -p_qty);       -- procedure calling procedure

    INSERT INTO order_items (order_id, product_id, quantity, unit_price)
    VALUES (p_order_id, p_product_id, p_qty, v_price);

    UPDATE orders
       SET total_amount = fn_calc_order_total(p_order_id)   -- procedure calling function
     WHERE order_id = p_order_id;
END;
$$;

-- ---------------------------------------------------------------------
-- PROCEDURE: mark order as paid
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_pay_order(p_order_id INT)
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE orders
       SET status = 'PAID'
     WHERE order_id = p_order_id AND status = 'PENDING';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order % is not in PENDING state', p_order_id;
    END IF;

    INSERT INTO audit_log (table_name, operation, record_id, details)
    VALUES ('orders', 'UPDATE', p_order_id, 'Order paid');
END;
$$;

-- ---------------------------------------------------------------------
-- PROCEDURE: department-wide salary raise (works on employees, file 03)
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_give_raise(p_department VARCHAR, p_percent NUMERIC)
LANGUAGE plpgsql
AS $$
BEGIN
    UPDATE employees
       SET salary = ROUND(salary * (1 + p_percent / 100.0), 2)
     WHERE department = p_department
       AND is_active;
END;
$$;

-- =====================================================================
-- CALLERS
-- =====================================================================

-- Restock the new product (calls procedure from file 04)
CALL sp_adjust_stock((SELECT product_id FROM products WHERE sku = 'ELEC-002'), 30);

-- Simple CALL with INOUT parameter (result returned as a row)
CALL sp_create_order((SELECT customer_id FROM customers WHERE email = 'jane.roe@example.com'), NULL);

-- Full order flow inside an anonymous block
DO $$
DECLARE
    v_customer_id INT;
    v_order_id    INT;
BEGIN
    SELECT customer_id INTO v_customer_id
      FROM customers WHERE email = 'john.doe@example.com';

    CALL sp_create_order(v_customer_id, v_order_id);

    CALL sp_add_order_item(v_order_id, (SELECT product_id FROM products WHERE sku = 'ELEC-001'), 2);
    CALL sp_add_order_item(v_order_id, (SELECT product_id FROM products WHERE sku = 'ELEC-002'), 1);

    CALL sp_pay_order(v_order_id);

    RAISE NOTICE 'Order % total = %', v_order_id, fn_calc_order_total(v_order_id);
END;
$$;

-- Salary raise for Sales
CALL sp_give_raise('Sales', 5);

-- Function callers in SELECT statements
SELECT c.customer_id,
       c.first_name || ' ' || c.last_name         AS customer,
       fn_customer_lifetime_value(c.customer_id)  AS lifetime_value
  FROM customers c
 ORDER BY lifetime_value DESC;

SELECT o.order_id, o.status, o.total_amount,
       fn_calc_order_total(o.order_id) AS recalculated_total
  FROM orders o
 ORDER BY o.order_id;

SELECT p.sku, p.name,
       fn_get_stock(p.product_id)     AS stock,
       fn_needs_reorder(p.product_id) AS needs_reorder
  FROM products p
 ORDER BY p.sku;
