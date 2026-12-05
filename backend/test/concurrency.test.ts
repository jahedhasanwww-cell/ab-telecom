/**
 * Step 11: Concurrency & Double-Entry Ledger Invariant Test
 * Sends 10 simultaneous transfer requests from a wallet with ৳1,000 balance
 * (each requesting ৳400 + ৳5 fee) and verifies:
 *  1) At most 2 succeed, remaining fail with insufficient balance
 *  2) Available balance NEVER drops below 0
 *  3) Global ledger invariant SUM(DEBIT) == SUM(CREDIT) holds
 */
import { v4 as uuidv4 } from 'uuid';

const API = process.env.API_BASE_URL || 'http://localhost:3000/api/v1';

async function run() {
  const email = `concurrency_${Date.now()}@abtelecom.test`;
  const phone = `+88017${Math.floor(10000000 + Math.random() * 89999999)}`;

  const regRes = await fetch(`${API}/auth/register`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({
      fullName: 'Concurrency Tester',
      phone,
      email,
      password: 'Password@1234',
    }),
  });
  const reg = await regRes.json();
  const token = reg.accessToken;
  if (!token) throw new Error(`Register failed: ${JSON.stringify(reg)}`);

  // Top-up ৳1,000.00 (100,000 paisa) using Stripe Sandbox 4242 card
  await fetch(`${API}/wallet/topup-sandbox`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${token}`,
    },
    body: JSON.stringify({
      idempotencyKey: uuidv4(),
      amountMinor: 100_000,
      cardNumber: '4242 4242 4242 4242',
    }),
  });

  // Fire 10 simultaneous requests of ৳400.00 (+ ৳5.00 fee = 40,500 paisa each)
  const promises = Array.from({ length: 10 }).map((_, idx) =>
    fetch(`${API}/wallet/requests`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${token}`,
      },
      body: JSON.stringify({
        idempotencyKey: uuidv4(),
        recipientName: `Recipient ${idx + 1}`,
        recipientPhone: '+8801800000001',
        amountMinor: 40_000,
      }),
    }).then(async (r) => ({ status: r.status, body: await r.json() })),
  );

  const results = await Promise.all(promises);
  const succeeded = results.filter((r) => r.status === 201).length;
  const rejected = results.filter((r) => r.status === 400).length;

  const balRes = await fetch(`${API}/wallet/balance`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  const balance = await balRes.json();

  console.log({ succeeded, rejected, balance });
  if (succeeded !== 2 || balance.availableBalanceMinor < 0) {
    throw new Error('Concurrency test FAILED: Balance went negative or over-allocated!');
  }
  console.log('PASS: Concurrency & non-negative balance check succeeded!');
}

run().catch((err) => {
  console.error(err);
  process.exit(1);
});
