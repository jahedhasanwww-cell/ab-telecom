-- ============================================================================
-- AB Telecom Double-Entry Ledger PostgreSQL Schema (Steps 4, 8, 10)
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- User roles
DO $$ BEGIN
  CREATE TYPE user_role AS ENUM ('USER', 'APPROVER', 'SUPER_ADMIN');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- Account types
DO $$ BEGIN
  CREATE TYPE account_type AS ENUM ('USER_WALLET', 'SYSTEM_TREASURY', 'SYSTEM_FEE', 'EXTERNAL_SETTLEMENT');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- Transaction types & statuses
DO $$ BEGIN
  CREATE TYPE tx_type AS ENUM ('TRANSFER_REQUEST', 'TOPUP_SANDBOX', 'WITHDRAWAL_REQUEST');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE tx_status AS ENUM ('PENDING', 'SUCCESS', 'REJECTED');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- Double-entry direction
DO $$ BEGIN
  CREATE TYPE entry_direction AS ENUM ('DEBIT', 'CREDIT');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- 1. USERS TABLE (Step 4 & Step 8: Account Lockout after 5 failed attempts)
CREATE TABLE IF NOT EXISTS users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  full_name VARCHAR(120) NOT NULL,
  phone VARCHAR(30) UNIQUE NOT NULL,
  email VARCHAR(160) UNIQUE NOT NULL,
  password_hash TEXT NOT NULL,
  role user_role NOT NULL DEFAULT 'USER',
  fcm_token TEXT,
  failed_login_attempts INT NOT NULL DEFAULT 0,
  locked_until TIMESTAMPTZ,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. REFRESH TOKENS TABLE (Step 8: 7-day refresh tokens)
CREATE TABLE IF NOT EXISTS refresh_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  token_hash TEXT NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL,
  revoked_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_refresh_tokens_user_id ON refresh_tokens(user_id);

-- 3. ACCOUNTS TABLE (Step 4: Balance is NEVER stored directly; only pending_hold_minor is held)
CREATE TABLE IF NOT EXISTS accounts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID UNIQUE REFERENCES users(id) ON DELETE RESTRICT,
  code VARCHAR(64) UNIQUE NOT NULL,
  account_type account_type NOT NULL DEFAULT 'USER_WALLET',
  currency CHAR(3) NOT NULL DEFAULT 'BDT',
  pending_hold_minor BIGINT NOT NULL DEFAULT 0 CHECK (pending_hold_minor >= 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 4. TRANSACTIONS TABLE (Step 4 & Step 10: Idempotency Key)
CREATE TABLE IF NOT EXISTS transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  idempotency_key VARCHAR(128) UNIQUE NOT NULL,
  tx_type tx_type NOT NULL,
  status tx_status NOT NULL DEFAULT 'PENDING',
  source_account_id UUID NOT NULL REFERENCES accounts(id),
  destination_account_id UUID REFERENCES accounts(id),
  recipient_name VARCHAR(120),
  recipient_phone VARCHAR(30),
  amount_minor BIGINT NOT NULL CHECK (amount_minor > 0),
  fee_minor BIGINT NOT NULL DEFAULT 0 CHECK (fee_minor >= 0),
  note TEXT,
  rejection_reason TEXT,
  approved_by UUID REFERENCES users(id),
  approved_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_transactions_source_status ON transactions(source_account_id, status);
CREATE INDEX IF NOT EXISTS idx_transactions_created_at ON transactions(created_at DESC);

-- 5. ENTRIES TABLE (Step 4: Double-Entry Ledger — Immutable)
CREATE TABLE IF NOT EXISTS entries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  transaction_id UUID NOT NULL REFERENCES transactions(id) ON DELETE RESTRICT,
  account_id UUID NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
  direction entry_direction NOT NULL,
  amount_minor BIGINT NOT NULL CHECK (amount_minor > 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_entries_account_id ON entries(account_id);
CREATE INDEX IF NOT EXISTS idx_entries_transaction_id ON entries(transaction_id);

-- 6. AUDIT LOGS TABLE (Step 8: Append-Only Immutable Log)
CREATE TABLE IF NOT EXISTS audit_logs (
  id BIGSERIAL PRIMARY KEY,
  actor_id UUID REFERENCES users(id),
  actor_role VARCHAR(32) NOT NULL,
  action VARCHAR(80) NOT NULL,
  entity_type VARCHAR(60) NOT NULL,
  entity_id VARCHAR(128) NOT NULL,
  details JSONB NOT NULL DEFAULT '{}'::jsonb,
  ip_address VARCHAR(64),
  correlation_id VARCHAR(128),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at ON audit_logs(created_at DESC);

-- Prevent UPDATE and DELETE on entries and audit_logs (Immutability enforcement)
CREATE OR REPLACE FUNCTION prevent_mutation()
RETURNS TRIGGER AS $$
BEGIN
  RAISE EXCEPTION 'Table % is append-only and immutable', TG_TABLE_NAME;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_entries_immutable ON entries;
CREATE TRIGGER trg_entries_immutable
BEFORE UPDATE OR DELETE ON entries
FOR EACH ROW EXECUTE FUNCTION prevent_mutation();

DROP TRIGGER IF EXISTS trg_audit_logs_immutable ON audit_logs;
CREATE TRIGGER trg_audit_logs_immutable
BEFORE UPDATE OR DELETE ON audit_logs
FOR EACH ROW EXECUTE FUNCTION prevent_mutation();

-- Seed System Accounts (Treasury, Fee Collection, External Settlement)
INSERT INTO accounts (code, account_type, currency)
VALUES
  ('SYSTEM_TREASURY', 'SYSTEM_TREASURY', 'BDT'),
  ('SYSTEM_FEE', 'SYSTEM_FEE', 'BDT'),
  ('EXTERNAL_SETTLEMENT', 'EXTERNAL_SETTLEMENT', 'BDT')
ON CONFLICT (code) DO NOTHING;

-- Seed Default Super Admin (admin@abtelecom.app / Admin@123456)
-- Hash generated with bcryptjs cost 10
INSERT INTO users (full_name, phone, email, password_hash, role)
VALUES (
  'Super Admin',
  '+8801700000000',
  'admin@abtelecom.app',
  crypt('Admin@123456', gen_salt('bf', 10)),
  'SUPER_ADMIN'
)
ON CONFLICT (email) DO NOTHING;
