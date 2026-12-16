-- =====================================================================
-- File 03: CREATE TABLE followed by DML (INSERT / UPDATE / DELETE)
-- =====================================================================

CREATE TABLE IF NOT EXISTS employees (
    employee_id   SERIAL PRIMARY KEY,
    full_name     VARCHAR(100)   NOT NULL,
    department    VARCHAR(50)    NOT NULL,
    salary        NUMERIC(10, 2) NOT NULL CHECK (salary > 0),
    hire_date     DATE           NOT NULL DEFAULT CURRENT_DATE,
    is_active     BOOLEAN        NOT NULL DEFAULT TRUE
);

-- DML 1: INSERT
INSERT INTO employees (full_name, department, salary, hire_date) VALUES
    ('Alice Johnson', 'Engineering', 95000.00, '2021-03-15'),
    ('Bob Smith',     'Sales',       62000.00, '2020-07-01'),
    ('Carol White',   'Engineering', 105000.00, '2019-11-20'),
    ('David Brown',   'HR',          58000.00, '2022-01-10');

-- DML 2: UPDATE - 10% raise for Engineering
UPDATE employees
   SET salary = salary * 1.10
 WHERE department = 'Engineering';

-- DML 3: DELETE - remove HR employee
DELETE FROM employees
 WHERE full_name = 'David Brown';

-- Verify
SELECT employee_id, full_name, department, salary
  FROM employees
 ORDER BY employee_id;
