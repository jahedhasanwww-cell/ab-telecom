/**
 * Step 11: Stripe Sandbox Card (4242) Payment Flow Test
 */
import { v4 as uuidv4 } from 'uuid';

const API = process.env.API_BASE_URL || 'http://localhost:3000/api/v1';

async function run() {
  const email = `sandbox_${Date.now()}@abtelecom.test`;
  const phone = `+88019${Math.floor(10000000 + Math.random() * 89999999)}`;

  const reg = await (
    await fetch(`${API}/auth/register`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        fullName: 'Sandbox User',
        phone,
        email,
        password: 'Password@1234',
      }),
    })
  ).json();

  const idempotencyKey = uuidv4();
  const payload = {
    idempotencyKey,
    amountMinor: 500_000, // ৳5,000.00
    cardNumber: '4242424242424242',
  };

  // Send twice with same idempotencyKey to verify no double-crediting
  const r1 = await (
    await fetch(`${API}/wallet/topup-sandbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${reg.accessToken}`,
      },
      body: JSON.stringify(payload),
    })
  ).json();

  const r2 = await (
    await fetch(`${API}/wallet/topup-sandbox`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${reg.accessToken}`,
      },
      body: JSON.stringify(payload),
    })
  ).json();

  const bal = await (
    await fetch(`${API}/wallet/balance`, {
      headers: { Authorization: `Bearer ${reg.accessToken}` },
    })
  ).json();

  if (r1.id !== r2.id || bal.availableBalanceMinor !== 500_000) {
    throw new Error('Stripe sandbox or idempotency check FAILED');
  }
  console.log('PASS: Stripe 4242 sandbox top-up & idempotency verified (৳5,000.00)');
}

run().catch((err) => {
  console.error(err);
  process.exit(1);
});
