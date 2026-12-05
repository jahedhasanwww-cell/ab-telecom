/**
 * Step 9: Firebase Cloud Function onUpdate Trigger
 * Automatically sends an FCM push notification whenever a transaction's status changes
 * in Firestore (if mirroring status events to Firestore).
 */
const { onDocumentUpdated } = require('firebase-functions/v2/firestore');
const admin = require('firebase-admin');

admin.initializeApp();

exports.onTransactionStatusUpdate = onDocumentUpdated(
  'transactions/{txId}',
  async (event) => {
    const before = event.data.before.data();
    const after = event.data.after.data();

    if (!before || !after || before.status === after.status) {
      return null;
    }

    const userDoc = await admin.firestore().collection('users').doc(after.userId).get();
    const fcmToken = userDoc.data()?.fcmToken;
    if (!fcmToken) return null;

    const amountTk = (Number(after.amountMinor) / 100).toFixed(2);
    const isApproved = after.status === 'SUCCESS';

    const message = {
      token: fcmToken,
      notification: {
        title: isApproved ? 'রিকোয়েস্ট অনুমোদিত হয়েছে' : 'আপনার রিকোয়েস্ট বাতিল করা হয়েছে',
        body: isApproved
          ? `আপনার ৳ ${amountTk} লেনদেন সফল হয়েছে।`
          : `আপনার ৳ ${amountTk} রিকোয়েস্ট বাতিল করা হয়েছে।`,
      },
      data: {
        txId: event.params.txId,
        status: after.status,
      },
    };

    return admin.messaging().send(message);
  },
);
