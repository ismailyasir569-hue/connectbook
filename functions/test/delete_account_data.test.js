const assert = require('node:assert/strict');
const { after, test } = require('node:test');
const { initializeApp, deleteApp } = require('firebase-admin/app');
const { getFirestore, Timestamp } = require('firebase-admin/firestore');
const {
  archivedChatId,
  deleteAccountData,
  deletedAccountToken,
  requireRecentAuth,
} = require('../delete_account_data');

if (!process.env.FIRESTORE_EMULATOR_HOST) {
  throw new Error('Set FIRESTORE_EMULATOR_HOST to a non-production Firestore Emulator.');
}

const app = initializeApp({ projectId: 'demo-connectbook-deletion' }, 'deletion-tests');
const db = getFirestore(app);
const uid = `deleted-${Date.now()}`;
const otherUid = `other-${Date.now()}`;
const chatId = [uid, otherUid].sort().join('_');
const deletedToken = deletedAccountToken(uid);
const archiveId = archivedChatId(chatId);

after(async () => {
  await db.recursiveDelete(db.collection('users').doc(uid));
  await db.recursiveDelete(db.collection('posts').doc(`owned-${uid}`));
  await db.recursiveDelete(db.collection('posts').doc(`other-${uid}`));
  await db.recursiveDelete(db.collection('shorts').doc(`short-${uid}`));
  await db.recursiveDelete(db.collection('groups').doc(`owned-${uid}`));
  await db.recursiveDelete(db.collection('groups').doc(`member-${uid}`));
  await db.recursiveDelete(db.collection('events').doc(`owned-${uid}`));
  await db.recursiveDelete(db.collection('events').doc(`member-${uid}`));
  await db.recursiveDelete(db.collection('marketplace').doc(`listing-${uid}`));
  await db.recursiveDelete(db.collection('liveRooms').doc(`room-${uid}`));
  await db.recursiveDelete(db.collection('jobs').doc(`job-${uid}`));
  await db.recursiveDelete(db.collection('jobs').doc(`other-job-${uid}`));
  await db.recursiveDelete(db.collection('chats').doc(chatId));
  await db.recursiveDelete(db.collection('chats').doc(archiveId));
  await db.recursiveDelete(db.collection('users').doc(otherUid));
  await db.recursiveDelete(db.collection('reports').doc(`reporter-${uid}`));
  await db.recursiveDelete(db.collection('reports').doc(`target-${uid}`));
  await db.recursiveDelete(db.collection('reports').doc(`unrelated-${uid}`));
  await db.recursiveDelete(
    db.collection('withdrawalRequests').doc(`withdrawal-${uid}`),
  );
  await db.recursiveDelete(db.collection('wallets').doc(uid));
  await db.recursiveDelete(db.collection('userModeration').doc(uid));
  await deleteApp(app);
});

test('requires a signed-in user and a recent authentication timestamp', () => {
  assert.throws(() => requireRecentAuth(null), { code: 'unauthenticated' });
  assert.throws(
    () => requireRecentAuth({ uid, token: { auth_time: 100 } }, 500),
    { code: 'failed-precondition' },
  );
  assert.equal(
    requireRecentAuth({ uid, token: { auth_time: 400 } }, 500),
    uid,
  );
});

test('deletes account data according to the confirmed retention choices', async () => {
  const timestamp = Timestamp.fromDate(new Date('2026-01-01T00:00:00Z'));
  await Promise.all([
    db.collection('users').doc(uid).set({ displayName: 'Private name' }),
    db.collection('users').doc(uid).collection('consents').doc('rules').set({
      version: 'v1',
    }),
    db.collection('users').doc(uid).collection('blocks').doc(otherUid).set({
      blockedUid: otherUid,
      blockedAt: timestamp,
    }),
    db.collection('users').doc(otherUid).collection('blocks').doc(uid).set({
      blockedUid: uid,
      blockedAt: timestamp,
    }),
    db.collection('posts').doc(`owned-${uid}`).set({
      uid,
      authorName: 'Private name',
      text: 'Keep content, remove identity',
    }),
    db.collection('posts').doc(`owned-${uid}`).collection('comments').doc('other').set({
      authorId: otherUid,
      text: 'Other person comment',
    }),
    db.collection('posts').doc(`other-${uid}`).set({
      uid: otherUid,
      authorName: 'Other person',
      text: 'Their post',
    }),
    db.collection('posts').doc(`other-${uid}`).collection('comments').doc('owned').set({
      authorId: uid,
      text: 'Anonymize my comment',
    }),
    db.collection('posts').doc(`other-${uid}`).collection('likes').doc(uid).set({
      uid,
    }),
    db.collection('shorts').doc(`short-${uid}`).set({
      authorId: uid,
      authorName: 'Private name',
      title: 'Keep Short when other users commented',
    }),
    db.collection('shorts').doc(`short-${uid}`).collection('comments').doc('other').set({
      authorId: otherUid,
      text: 'Keep another person comment',
    }),
    db.collection('groups').doc(`owned-${uid}`).set({
      authorId: uid,
      authorName: 'Private name',
      members: [uid, otherUid],
    }),
    db.collection('groups').doc(`member-${uid}`).set({
      authorId: otherUid,
      members: [uid, otherUid],
    }),
    db.collection('events').doc(`owned-${uid}`).set({
      authorId: uid,
      authorName: 'Private name',
      attendees: [uid, otherUid],
    }),
    db.collection('events').doc(`member-${uid}`).set({
      authorId: otherUid,
      attendees: [uid, otherUid],
    }),
    db.collection('marketplace').doc(`listing-${uid}`).set({
      authorId: uid,
      title: 'Delete listing',
    }),
    db.collection('liveRooms').doc(`room-${uid}`).set({
      authorId: uid,
      title: 'Delete room',
    }),
    db.collection('jobs').doc(`job-${uid}`).set({
      authorId: uid,
      title: 'Delete owned job and its applications',
    }),
    db.collection('jobs').doc(`job-${uid}`).collection('applications').doc(otherUid).set({
      uid: otherUid,
      coverLetter: 'Other applicant data',
    }),
    db.collection('jobs').doc(`other-job-${uid}`).set({
      authorId: otherUid,
      title: 'Other job',
    }),
    db.collection('jobs').doc(`other-job-${uid}`).collection('applications').doc(uid).set({
      uid,
      coverLetter: 'My application',
    }),
    db.collection('chats').doc(chatId).set({ participants: [uid, otherUid] }),
    db.collection('chats').doc(chatId).collection('messages').doc('mine').set({
      authorId: uid,
      text: 'Delete my message',
    }),
    db.collection('chats').doc(chatId).collection('messages').doc('theirs').set({
      authorId: otherUid,
      text: 'Keep their message',
    }),
    db.collection('reports').doc(`reporter-${uid}`).set({
      reporterUid: uid,
      targetUid: otherUid,
    }),
    db.collection('reports').doc(`target-${uid}`).set({
      reporterUid: otherUid,
      targetUid: uid,
    }),
    db.collection('reports').doc(`unrelated-${uid}`).set({
      reporterUid: otherUid,
      targetUid: 'unrelated-user',
    }),
    db.collection('withdrawalRequests').doc(`withdrawal-${uid}`).set({
      uid,
      amount: 125,
      currency: 'GHS',
      network: 'MTN Mobile Money',
      phone: '+233000000000',
      status: 'pending',
      createdAt: timestamp,
      internalNote: 'Remove unknown identifying fields too',
    }),
    db.collection('wallets').doc(uid).set({ balance: 500 }),
    db.collection('userModeration').doc(uid).set({ status: 'suspended' }),
  ]);

  let deletedAuthUid;
  await deleteAccountData(uid, {
    db,
    deleteAuthUser: async (id) => {
      deletedAuthUid = id;
    },
  });

  const [post, postComment, unrelatedComment, short, otherShortComment] =
    await Promise.all([
      db.collection('posts').doc(`owned-${uid}`).get(),
      db.collection('posts').doc(`other-${uid}`).collection('comments').doc('owned').get(),
      db.collection('posts').doc(`owned-${uid}`).collection('comments').doc('other').get(),
      db.collection('shorts').doc(`short-${uid}`).get(),
      db.collection('shorts').doc(`short-${uid}`).collection('comments').doc('other').get(),
    ]);
  assert.equal(post.data().authorName, 'Deleted account');
  assert.equal(Object.hasOwn(post.data(), 'uid'), false);
  assert.equal(Object.hasOwn(postComment.data(), 'authorId'), false);
  assert.equal(unrelatedComment.data().authorId, otherUid);
  assert.equal(short.data().authorName, 'Deleted account');
  assert.equal(Object.hasOwn(short.data(), 'authorId'), false);
  assert.equal(otherShortComment.data().text, 'Keep another person comment');

  const [group, memberGroup, event, memberEvent] = await Promise.all([
    db.collection('groups').doc(`owned-${uid}`).get(),
    db.collection('groups').doc(`member-${uid}`).get(),
    db.collection('events').doc(`owned-${uid}`).get(),
    db.collection('events').doc(`member-${uid}`).get(),
  ]);
  assert.equal(group.data().authorName, 'Deleted account');
  assert.deepEqual(group.data().members, [otherUid]);
  assert.deepEqual(memberGroup.data().members, [otherUid]);
  assert.equal(event.data().authorName, 'Deleted account');
  assert.deepEqual(event.data().attendees, [otherUid]);
  assert.deepEqual(memberEvent.data().attendees, [otherUid]);

  const [
    listing,
    room,
    ownedJob,
    otherJobApplication,
    oldChat,
    archivedChat,
    ownMessage,
    otherMessage,
    deletedLike,
    oldBlock,
    anonymizedBlock,
  ] = await Promise.all([
      db.collection('marketplace').doc(`listing-${uid}`).get(),
      db.collection('liveRooms').doc(`room-${uid}`).get(),
      db.collection('jobs').doc(`job-${uid}`).get(),
      db.collection('jobs').doc(`other-job-${uid}`).collection('applications').doc(uid).get(),
      db.collection('chats').doc(chatId).get(),
      db.collection('chats').doc(archiveId).get(),
      db.collection('chats').doc(archiveId).collection('messages').doc('mine').get(),
      db.collection('chats').doc(archiveId).collection('messages').doc('theirs').get(),
      db.collection('posts').doc(`other-${uid}`).collection('likes').doc(uid).get(),
      db.collection('users').doc(otherUid).collection('blocks').doc(uid).get(),
      db.collection('users').doc(otherUid).collection('blocks').doc(deletedToken).get(),
    ]);
  assert.equal(listing.exists, false);
  assert.equal(room.exists, false);
  assert.equal(ownedJob.exists, false);
  assert.equal(otherJobApplication.exists, false);
  assert.equal(oldChat.exists, false);
  assert.deepEqual(archivedChat.data().participants, [deletedToken, otherUid]);
  assert.equal(archivedChat.data().status, 'archived');
  assert.equal(ownMessage.exists, false);
  assert.equal(otherMessage.exists, true);
  assert.equal(deletedLike.exists, false);
  assert.equal(oldBlock.exists, false);
  assert.equal(anonymizedBlock.data().blockedUid, deletedToken);

  const [reporterReport, targetReport, unrelatedReport, withdrawal, wallet, user] =
    await Promise.all([
      db.collection('reports').doc(`reporter-${uid}`).get(),
      db.collection('reports').doc(`target-${uid}`).get(),
      db.collection('reports').doc(`unrelated-${uid}`).get(),
      db.collection('withdrawalRequests').doc(`withdrawal-${uid}`).get(),
      db.collection('wallets').doc(uid).get(),
      db.collection('users').doc(uid).get(),
    ]);
  assert.equal(reporterReport.exists, false);
  assert.equal(targetReport.exists, false);
  assert.equal(unrelatedReport.exists, true);
  assert.deepEqual(Object.keys(withdrawal.data()).sort(), [
    'amount',
    'anonymizedAt',
    'createdAt',
    'currency',
    'network',
    'status',
  ]);
  assert.equal(withdrawal.data().amount, 125);
  assert.equal(wallet.exists, false);
  assert.equal(user.exists, false);
  assert.equal(deletedAuthUid, uid);
});
