const assert = require('node:assert/strict');
const { randomBytes, randomUUID } = require('node:crypto');
const { test } = require('node:test');
const { deleteApp, initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');

const emulatorTestEnabled =
  process.env.RUN_DELETE_ACCOUNT_EMULATOR_TESTS === '1';

test(
  'callable deletes Firebase Auth user and anonymizes Firestore content',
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
      throw new Error('Deletion integration tests require a demo project ID.');
    }
    for (const host of [authEmulatorHost, firestoreEmulatorHost]) {
      if (new URL(`http://${host}`).hostname !== '127.0.0.1') {
        throw new Error('Deletion integration tests require local emulators.');
      }
    }

    const app = initializeApp(
      { projectId },
      `delete-account-callable-${randomUUID()}`,
    );
    const auth = getAuth(app);
    const db = getFirestore(app);
    const email = `delete-${randomUUID()}@connectbook.test`;
    const password = randomBytes(24).toString('base64url');
    let uid;
    let postReference;

    t.after(async () => {
      if (postReference) await postReference.delete();
      if (uid) {
        try {
          await auth.deleteUser(uid);
        } catch (error) {
          if (error.code !== 'auth/user-not-found') throw error;
        }
      }
      await deleteApp(app);
    });

    const user = await auth.createUser({ email, password });
    uid = user.uid;
    postReference = db.collection('posts').doc(`callable-${uid}`);
    await postReference.set({
      uid,
      authorName: 'Callable test user',
      text: 'Keep content and remove identity.',
      likes: 0,
      comments: 0,
    });

    const signInResponse = await fetch(
      `http://${authEmulatorHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-api-key`,
      {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          email,
          password,
          returnSecureToken: true,
        }),
      },
    );
    const signIn = await signInResponse.json();
    assert.equal(signInResponse.ok, true, JSON.stringify(signIn));

    const callableResponse = await fetch(
      `http://127.0.0.1:5001/${projectId}/us-central1/deleteAccount`,
      {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${signIn.idToken}`,
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({ data: {} }),
      },
    );
    const callable = await callableResponse.json();
    assert.equal(callableResponse.ok, true, JSON.stringify(callable));
    assert.deepEqual(callable.result, { deleted: true });

    const [post, deletedUser] = await Promise.all([
      postReference.get(),
      auth.getUser(uid).then(
        () => false,
        (error) => {
          if (error.code !== 'auth/user-not-found') throw error;
          return true;
        },
      ),
    ]);
    assert.equal(post.data().authorName, 'Deleted account');
    assert.equal(Object.hasOwn(post.data(), 'uid'), false);
    assert.equal(deletedUser, true);
  },
);
