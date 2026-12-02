const { FieldValue } = require('firebase-admin/firestore');
const { HttpsError } = require('firebase-functions/v2/https');

async function rejectWithdrawalRequest({ db, adminUid, requestId, reason }) {
  if (
    typeof requestId !== 'string' ||
    requestId.trim().length === 0 ||
    requestId.length > 128 ||
    typeof reason !== 'string' ||
    reason.trim().length === 0 ||
    reason.trim().length > 500
  ) {
    throw new HttpsError(
      'invalid-argument',
      'A request ID and a reason of 1 to 500 characters are required.',
    );
  }

  const requestRef = db.collection('withdrawalRequests').doc(requestId);
  await db.runTransaction(async (transaction) => {
    const request = await transaction.get(requestRef);
    if (!request.exists) {
      throw new HttpsError('not-found', 'Withdrawal request not found.');
    }
    if (request.data().status !== 'pending') {
      throw new HttpsError(
        'failed-precondition',
        'Only pending withdrawal requests can be rejected.',
      );
    }

    transaction.update(requestRef, {
      status: 'rejected',
      rejectionReason: reason.trim(),
      reviewedAt: FieldValue.serverTimestamp(),
      reviewedBy: adminUid,
    });
  });

  return { status: 'rejected' };
}

module.exports = { rejectWithdrawalRequest };
