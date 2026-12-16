-- =====================================================================
-- File 04: CREATE TABLE + stored FUNCTION + PROCEDURE (+ callers)
-- Requires: 01_multiple_create_tables.sql (products), 02 (audit_log)
-- =====================================================================

CREATE TABLE IF NOT EXISTS inventory (
    inventory_id  SERIAL PRIMARY KEY,
    product_id    INT       NOT NULL UNIQUE REFERENCES products(product_id),
    quantity      INT       NOT NULL DEFAULT 0 CHECK (quantity >= 0),
    reorder_level INT       NOT NULL DEFAULT 10,
    updated_at    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ---------------------------------------------------------------------
-- Stored FUNCTION: returns current stock for a product
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_get_stock(p_product_id INT)
RETURNS INT
LANGUAGE plpgsql
AS $$
DECLARE
    v_qty INT;
BEGIN
    SELECT quantity INTO v_qty
      FROM inventory
     WHERE product_id = p_product_id;

    RETURN COALESCE(v_qty, 0);
END;
$$;

-- ---------------------------------------------------------------------
-- Stored FUNCTION: does the product need reordering?
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_needs_reorder(p_product_id INT)
RETURNS BOOLEAN
LANGUAGE plpgsql
AS $$
DECLARE
    v_qty     INT;
    v_reorder INT;
BEGIN
    SELECT quantity, reorder_level INTO v_qty, v_reorder
      FROM inventory
     WHERE product_id = p_product_id;

    IF NOT FOUND THEN
        RETURN TRUE;
    END IF;

    RETURN v_qty <= v_reorder;
END;
$$;

-- ---------------------------------------------------------------------
-- PROCEDURE: add / remove stock (upsert) and write an audit record
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_adjust_stock(p_product_id INT, p_delta INT)
LANGUAGE plpgsql
AS $$
DECLARE
    v_current INT;
BEGIN
    v_current := fn_get_stock(p_product_id);          -- calls a function

    IF v_current + p_delta < 0 THEN
        RAISE EXCEPTION 'Insufficient stock for product %: have %, requested %',
                        p_product_id, v_current, -p_delta;
    END IF;

    INSERT INTO inventory (product_id, quantity)
    VALUES (p_product_id, GREATEST(p_delta, 0))
    ON CONFLICT (product_id) DO UPDATE
       SET quantity   = inventory.quantity + p_delta,
           updated_at = CURRENT_TIMESTAMP;

    INSERT INTO audit_log (table_name, operation, record_id, details)
    VALUES ('inventory', 'UPDATE', p_product_id,
            format('Stock changed by %s (was %s)', p_delta, v_current));
END;
$$;

-- ---------------------------------------------------------------------
-- Callers
-- ---------------------------------------------------------------------
INSERT INTO categories (name, description)
VALUES ('Electronics', 'Electronic devices')
ON CONFLICT (name) DO NOTHING;

INSERT INTO products (category_id, sku, name, price)
SELECT category_id, 'ELEC-001', 'Wireless Mouse', 25.99
  FROM categories WHERE name = 'Electronics'
ON CONFLICT (sku) DO NOTHING;

CALL sp_adjust_stock((SELECT product_id FROM products WHERE sku = 'ELEC-001'), 50);
CALL sp_adjust_stock((SELECT product_id FROM products WHERE sku = 'ELEC-001'), -45);

SELECT p.sku,
       fn_get_stock(p.product_id)     AS stock,
       fn_needs_reorder(p.product_id) AS needs_reorder
  FROM products p
 WHERE p.sku = 'ELEC-001';
