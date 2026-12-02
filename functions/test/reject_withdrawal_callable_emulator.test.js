const assert = require('node:assert/strict');
const { randomBytes, randomUUID } = require('node:crypto');
const { test } = require('node:test');
const { deleteApp, initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');

const emulatorTestEnabled =
  process.env.RUN_DELETE_ACCOUNT_EMULATOR_TESTS === '1';

async function signIn(authEmulatorHost, email, password) {
  const response = await fetch(
    `http://${authEmulatorHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`,
    {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, returnSecureToken: true }),
    },
  );
  const body = await response.json();
  assert.equal(response.ok, true, JSON.stringify(body));
  return body.idToken;
}

test(
  'only an admin-claim callable can reject a pending withdrawal request',
  { skip: !emulatorTestEnabled },
  async (t) => {
    const projectId = process.env.GCLOUD_PROJECT;
    const authEmulatorHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
    const firestoreEmulatorHost = process.env.FIRESTORE_EMULATOR_HOST;
    if (!projectId || !authEmulatorHost || !firestoreEmulatorHost) {
      throw new Error(
        'Run with Auth, Firestore, and Functions emulators enabled.',
      );
    }
    if (!projectId.startsWith('demo-')) {
      throw new Error('Callable integration tests require a demo project ID.');
    }
    for (const host of [authEmulatorHost, firestoreEmulatorHost]) {
      if (new URL(`http://${host}`).hostname !== '127.0.0.1') {
        throw new Error('Callable integration tests require local emulators.');
      }
    }

    const app = initializeApp(
      { projectId },
      `reject-withdrawal-callable-${randomUUID()}`,
    );
    const auth = getAuth(app);
    const db = getFirestore(app);
    const password = randomBytes(24).toString('base64url');
    const adminEmail = `admin-${randomUUID()}@connectbook.test`;
    const memberEmail = `member-${randomUUID()}@connectbook.test`;
    const admin = await auth.createUser({ email: adminEmail, password });
    const member = await auth.createUser({ email: memberEmail, password });
    const requestId = `callable-${randomUUID()}`;
    const requestReference = db
      .collection('withdrawalRequests')
      .doc(requestId);

    t.after(async () => {
      await requestReference.delete();
      await Promise.all([auth.deleteUser(admin.uid), auth.deleteUser(member.uid)]);
      await deleteApp(app);
    });

    await auth.setCustomUserClaims(admin.uid, { admin: true });
    await requestReference.set({
      uid: member.uid,
      amount: 25,
      currency: 'GHS',
      network: 'MTN Mobile Money',
      phone: '+233000000000',
      status: 'pending',
    });

    const memberToken = await signIn(authEmulatorHost, memberEmail, password);
    const deniedResponse = await fetch(
      `http://127.0.0.1:5001/${projectId}/us-central1/rejectWithdrawalRequest`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${memberToken}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          data: { requestId, reason: 'Invalid request' },
        }),
      },
    );
    const denied = await deniedResponse.json();
    assert.equal(denied.error?.status, 'PERMISSION_DENIED', JSON.stringify(denied));

    const adminToken = await signIn(authEmulatorHost, adminEmail, password);
    const acceptedResponse = await fetch(
      `http://127.0.0.1:5001/${projectId}/us-central1/rejectWithdrawalRequest`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${adminToken}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          data: {
            requestId,
            reason: 'Incomplete account details',
            status: 'paid',
          },
        }),
      },
    );
    const accepted = await acceptedResponse.json();
    assert.equal(acceptedResponse.ok, true, JSON.stringify(accepted));
    assert.deepEqual(accepted.result, { status: 'rejected' });

    const updatedRequest = (await requestReference.get()).data();
    assert.equal(updatedRequest.status, 'rejected');
    assert.equal(updatedRequest.rejectionReason, 'Incomplete account details');
    assert.equal(updatedRequest.reviewedBy, admin.uid);
    assert.equal(updatedRequest.amount, 25);
  },
);
