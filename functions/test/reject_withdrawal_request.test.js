const assert = require('node:assert/strict');
const { test } = require('node:test');
const { HttpsError } = require('firebase-functions/v2/https');
const {
  rejectWithdrawalRequest,
} = require('../reject_withdrawal_request');

function createFakeDb(initialData) {
  const data = { ...initialData };
  const db = {
    collection(name) {
      assert.equal(name, 'withdrawalRequests');
      return {
        doc(id) {
          return {
            id,
            async get() {
              return data[id]
                ? { exists: true, data: () => ({ ...data[id] }) }
                : { exists: false };
            },
          };
        },
      };
    },
    async runTransaction(callback) {
      const updates = [];
      const transaction = {
        get: (reference) => reference.get(),
        update: (reference, fields) => updates.push([reference.id, fields]),
      };
      await callback(transaction);
      for (const [id, fields] of updates) {
        data[id] = { ...data[id], ...fields };
      }
    },
  };
  return { db, data };
}

test('rejects a pending request and records the trusted reviewer', async () => {
  const { db, data } = createFakeDb({
    request1: { uid: 'member1', status: 'pending', amount: 25 },
  });

  const result = await rejectWithdrawalRequest({
    db,
    adminUid: 'trusted-admin',
    requestId: 'request1',
    reason: 'Incomplete account details',
  });

  assert.deepEqual(result, { status: 'rejected' });
  assert.equal(data.request1.status, 'rejected');
  assert.equal(data.request1.rejectionReason, 'Incomplete account details');
  assert.equal(data.request1.reviewedBy, 'trusted-admin');
  assert.equal(data.request1.amount, 25);
});

test('rejects invalid input and missing or non-pending requests', async () => {
  const { db } = createFakeDb({
    request1: { uid: 'member1', status: 'paid' },
  });

  await assert.rejects(
    rejectWithdrawalRequest({
      db,
      adminUid: 'trusted-admin',
      requestId: 'request1',
      reason: ' ',
    }),
    (error) => error instanceof HttpsError && error.code === 'invalid-argument',
  );
  await assert.rejects(
    rejectWithdrawalRequest({
      db,
      adminUid: 'trusted-admin',
      requestId: 'missing',
      reason: 'Request is invalid',
    }),
    (error) => error instanceof HttpsError && error.code === 'not-found',
  );
  await assert.rejects(
    rejectWithdrawalRequest({
      db,
      adminUid: 'trusted-admin',
      requestId: 'request1',
      reason: 'Request is invalid',
    }),
    (error) =>
      error instanceof HttpsError && error.code === 'failed-precondition',
  );
});
