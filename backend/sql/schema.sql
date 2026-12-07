CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE SEQUENCE IF NOT EXISTS order_no_seq START WITH 1001;

CREATE TABLE IF NOT EXISTS users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  full_name VARCHAR(120) NOT NULL DEFAULT 'AB User',
  email VARCHAR(160) UNIQUE,
  phone VARCHAR(32) UNIQUE,
  password_hash TEXT NOT NULL,
  pin_hash TEXT NOT NULL,
  role VARCHAR(20) NOT NULL DEFAULT 'USER',
  membership_level VARCHAR(20) NOT NULL DEFAULT 'PREMIUM',
  coin_balance INTEGER NOT NULL DEFAULT 0,
  allow_minus_balance BOOLEAN NOT NULL DEFAULT FALSE,
  minus_limit_minor BIGINT NOT NULL DEFAULT 0,
  device_lock BOOLEAN NOT NULL DEFAULT FALSE,
  two_step BOOLEAN NOT NULL DEFAULT FALSE,
  bound_device_id VARCHAR(128),
  failed_attempts INTEGER NOT NULL DEFAULT 0,
  locked_until TIMESTAMPTZ,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE users ADD COLUMN IF NOT EXISTS allow_minus_balance BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE users ADD COLUMN IF NOT EXISTS minus_limit_minor BIGINT NOT NULL DEFAULT 0;

CREATE UNIQUE INDEX IF NOT EXISTS idx_users_phone_unique ON users(phone) WHERE phone IS NOT NULL;

CREATE TABLE IF NOT EXISTS accounts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES users(id) ON DELETE CASCADE,
  account_code VARCHAR(80) UNIQUE NOT NULL,
  account_type VARCHAR(30) NOT NULL DEFAULT 'WALLET',
  currency VARCHAR(10) NOT NULL DEFAULT 'BDT',
  balance_minor BIGINT NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS ledger_transactions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reference_code VARCHAR(64) UNIQUE NOT NULL,
  tx_type VARCHAR(40) NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  metadata_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS ledger_entries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  transaction_id UUID NOT NULL REFERENCES ledger_transactions(id) ON DELETE CASCADE,
  account_id UUID NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
  direction VARCHAR(10) NOT NULL CHECK (direction IN ('DEBIT', 'CREDIT')),
  amount_minor BIGINT NOT NULL CHECK (amount_minor > 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS service_orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_no INTEGER DEFAULT nextval('order_no_seq'),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  order_type VARCHAR(30) NOT NULL,
  provider VARCHAR(60) NOT NULL DEFAULT '',
  target_phone VARCHAR(40) NOT NULL DEFAULT '',
  amount_minor BIGINT NOT NULL DEFAULT 0,
  discount_minor BIGINT NOT NULL DEFAULT 0,
  member_discount_minor BIGINT NOT NULL DEFAULT 0,
  commission_minor BIGINT NOT NULL DEFAULT 0,
  cost_minor BIGINT NOT NULL DEFAULT 0,
  coin_reward INTEGER NOT NULL DEFAULT 0,
  status VARCHAR(20) NOT NULL DEFAULT 'PENDING',
  trnx_note TEXT NOT NULL DEFAULT '',
  receipt_image TEXT NOT NULL DEFAULT '',
  meta_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  ledger_tx_id UUID REFERENCES ledger_transactions(id),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE service_orders ADD COLUMN IF NOT EXISTS order_no INTEGER DEFAULT nextval('order_no_seq');
ALTER TABLE service_orders ADD COLUMN IF NOT EXISTS discount_minor BIGINT NOT NULL DEFAULT 0;
ALTER TABLE service_orders ADD COLUMN IF NOT EXISTS member_discount_minor BIGINT NOT NULL DEFAULT 0;
ALTER TABLE service_orders ADD COLUMN IF NOT EXISTS receipt_image TEXT NOT NULL DEFAULT '';

CREATE TABLE IF NOT EXISTS add_balance_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  gateway VARCHAR(40) NOT NULL,
  sender_number VARCHAR(40) NOT NULL,
  amount_minor BIGINT NOT NULL CHECK (amount_minor > 0),
  trx_id VARCHAR(80) NOT NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'PENDING',
  admin_note TEXT NOT NULL DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS notices (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title VARCHAR(200) NOT NULL,
  body TEXT NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  sort_order INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS user_notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  title VARCHAR(200) NOT NULL,
  body TEXT NOT NULL,
  category VARCHAR(40) NOT NULL DEFAULT 'ORDER',
  is_read BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS app_services (
  code VARCHAR(40) PRIMARY KEY,
  title VARCHAR(80) NOT NULL,
  icon_key VARCHAR(40) NOT NULL DEFAULT 'apps',
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  is_custom_slot BOOLEAN NOT NULL DEFAULT FALSE,
  config_json JSONB NOT NULL DEFAULT '{}'::jsonb
);

CREATE TABLE IF NOT EXISTS operators (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  code VARCHAR(40) UNIQUE NOT NULL,
  name VARCHAR(80) NOT NULL,
  logo_url TEXT NOT NULL DEFAULT '',
  brand_color VARCHAR(20) NOT NULL DEFAULT '#1565C0',
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  sort_order INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS offers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  operator_id UUID NOT NULL REFERENCES operators(id) ON DELETE CASCADE,
  offer_type VARCHAR(30) NOT NULL DEFAULT 'Internet',
  name VARCHAR(200) NOT NULL,
  price_minor BIGINT NOT NULL,
  discount_minor BIGINT NOT NULL DEFAULT 0,
  sell_price_minor BIGINT NOT NULL,
  coin_reward INTEGER NOT NULL DEFAULT 0,
  validity_days INTEGER NOT NULL DEFAULT 30,
  image_url TEXT NOT NULL DEFAULT '',
  description TEXT NOT NULL DEFAULT '',
  expires_at TIMESTAMPTZ,
  is_top BOOLEAN NOT NULL DEFAULT FALSE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  extra_commission_json JSONB NOT NULL DEFAULT '{"PREMIUM":0,"PRO":0}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS shop_products (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name VARCHAR(200) NOT NULL,
  description TEXT NOT NULL DEFAULT '',
  price_minor BIGINT NOT NULL,
  discount_minor BIGINT NOT NULL DEFAULT 0,
  sell_price_minor BIGINT,
  image_url TEXT NOT NULL DEFAULT '',
  stock INTEGER NOT NULL DEFAULT 10,
  coin_reward INTEGER NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE shop_products ADD COLUMN IF NOT EXISTS coin_reward INTEGER NOT NULL DEFAULT 0;
ALTER TABLE shop_products ADD COLUMN IF NOT EXISTS discount_minor BIGINT NOT NULL DEFAULT 0;
ALTER TABLE shop_products ADD COLUMN IF NOT EXISTS sell_price_minor BIGINT;
UPDATE shop_products SET sell_price_minor = GREATEST(100, price_minor - COALESCE(discount_minor, 0)) WHERE sell_price_minor IS NULL;

CREATE TABLE IF NOT EXISTS membership_plans (
  code VARCHAR(20) PRIMARY KEY,
  title VARCHAR(60) NOT NULL,
  price_minor BIGINT NOT NULL DEFAULT 0,
  recharge_commission_pct NUMERIC(5,2) NOT NULL DEFAULT 2.50,
  mbanking_charge_pct NUMERIC(5,2) NOT NULL DEFAULT 0.00,
  mbanking_commission_pct NUMERIC(5,2) NOT NULL DEFAULT 0.00,
  offer_commission_pct NUMERIC(5,2) NOT NULL DEFAULT 0.00,
  shop_commission_pct NUMERIC(5,2) NOT NULL DEFAULT 0.00,
  offer_extra_discount_minor BIGINT NOT NULL DEFAULT 0,
  icon_key VARCHAR(30) NOT NULL DEFAULT 'crown',
  benefits_json JSONB NOT NULL DEFAULT '[]'::jsonb
);

ALTER TABLE membership_plans ADD COLUMN IF NOT EXISTS mbanking_commission_pct NUMERIC(5,2) NOT NULL DEFAULT 0.00;
ALTER TABLE membership_plans ADD COLUMN IF NOT EXISTS offer_commission_pct NUMERIC(5,2) NOT NULL DEFAULT 0.00;
ALTER TABLE membership_plans ADD COLUMN IF NOT EXISTS shop_commission_pct NUMERIC(5,2) NOT NULL DEFAULT 0.00;

CREATE TABLE IF NOT EXISTS app_settings (
  setting_key VARCHAR(60) PRIMARY KEY,
  value_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS user_devices (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  device_id VARCHAR(128) NOT NULL,
  device_name VARCHAR(120) NOT NULL DEFAULT 'Android Device',
  last_ip VARCHAR(64) NOT NULL DEFAULT '',
  fcm_token TEXT NOT NULL DEFAULT '',
  last_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE(user_id, device_id)
);

ALTER TABLE user_devices ADD COLUMN IF NOT EXISTS fcm_token TEXT NOT NULL DEFAULT '';

CREATE TABLE IF NOT EXISTS audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_user_id UUID REFERENCES users(id) ON DELETE SET NULL,
  action VARCHAR(80) NOT NULL,
  target_type VARCHAR(60) NOT NULL DEFAULT '',
  target_id VARCHAR(80) NOT NULL DEFAULT '',
  details_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);


ALTER TABLE users ADD COLUMN IF NOT EXISTS token_version INTEGER NOT NULL DEFAULT 1;
ALTER TABLE users ADD COLUMN IF NOT EXISTS pin_failed_attempts INTEGER NOT NULL DEFAULT 0;
ALTER TABLE users ADD COLUMN IF NOT EXISTS pin_locked_until TIMESTAMPTZ;

CREATE TABLE IF NOT EXISTS idempotency_keys (
  key VARCHAR(128) PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  endpoint VARCHAR(80) NOT NULL DEFAULT '',
  response_json JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_idempotency_created ON idempotency_keys(created_at);
