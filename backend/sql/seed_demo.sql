-- Optional Demo Seed Data: Creates a sample User with ৳ 5,000.00 balance
-- Email: user@abtelecom.app | Password: User@123456

DO $$
DECLARE
  v_user_id UUID;
  v_user_acc_id UUID;
  v_treasury_id UUID;
  v_tx_id UUID;
BEGIN
  INSERT INTO users (full_name, phone, email, password_hash, role)
  VALUES (
    'Demo User',
    '+8801711111111',
    'user@abtelecom.app',
    crypt('User@123456', gen_salt('bf', 10)),
    'USER'
  )
  ON CONFLICT (email) DO NOTHING
  RETURNING id INTO v_user_id;

  IF v_user_id IS NOT NULL THEN
    INSERT INTO accounts (user_id, code, account_type, currency)
    VALUES (v_user_id, 'WALLET_DEMO_USER', 'USER_WALLET', 'BDT')
    RETURNING id INTO v_user_acc_id;

    SELECT id INTO v_treasury_id FROM accounts WHERE code = 'SYSTEM_TREASURY';

    INSERT INTO transactions (
      idempotency_key, tx_type, status, source_account_id, destination_account_id,
      recipient_name, amount_minor, fee_minor, note, approved_at
    )
    VALUES (
      'seed-demo-topup-5000', 'TOPUP_SANDBOX', 'SUCCESS', v_treasury_id, v_user_acc_id,
      'Initial Demo Deposit', 500000, 0, 'Demo ৳ 5,000.00 seed', NOW()
    )
    RETURNING id INTO v_tx_id;

    INSERT INTO entries (transaction_id, account_id, direction, amount_minor)
    VALUES
      (v_tx_id, v_treasury_id, 'DEBIT', 500000),
      (v_tx_id, v_user_acc_id, 'CREDIT', 500000);
  END IF;
END $$;
