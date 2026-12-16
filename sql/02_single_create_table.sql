-- =====================================================================
-- File 02: Single CREATE TABLE statement
-- Generic audit log table
-- =====================================================================

CREATE TABLE IF NOT EXISTS audit_log (
    audit_id      BIGSERIAL PRIMARY KEY,
    table_name    VARCHAR(64)  NOT NULL,
    operation     VARCHAR(10)  NOT NULL CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
    record_id     INT          NOT NULL,
    details       TEXT,
    changed_by    VARCHAR(64)  NOT NULL DEFAULT CURRENT_USER,
    changed_at    TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP
);
