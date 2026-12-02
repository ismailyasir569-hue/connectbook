const { createHash } = require('node:crypto');
const { FieldPath, FieldValue } = require('firebase-admin/firestore');

const pageSize = 300;
const withdrawalFieldsToRetain = [
  'amount',
  'currency',
  'network',
  'status',
  'createdAt',
];

function deletedAccountToken(uid) {
  const hash = createHash('sha256').update(uid).digest('hex').slice(0, 24);
  return `deleted-${hash}`;
}

function archivedChatId(chatId) {
  const hash = createHash('sha256').update(chatId).digest('hex').slice(0, 32);
  return `archived-${hash}`;
}

function requireRecentAuth(auth, nowSeconds = Math.floor(Date.now() / 1000)) {
  if (!auth?.uid) {
    const error = new Error('Sign in before deleting your account.');
    error.code = 'unauthenticated';
    throw error;
  }

  const authTime = auth.token?.auth_time;
  if (
    typeof authTime !== 'number' ||
    authTime > nowSeconds + 60 ||
    nowSeconds - authTime > 300
  ) {
    const error = new Error('Sign in again before deleting your account.');
    error.code = 'failed-precondition';
    throw error;
  }

  return auth.uid;
}

async function archiveChats(db, uid, deletedToken) {
  const query = db
    .collection('chats')
    .where('participants', 'array-contains', uid);

  while (true) {
    const snapshot = await query.limit(100).get();
    if (snapshot.empty) return;

    for (const chat of snapshot.docs) {
      const participants = chat.data().participants;
      const remaining = participants.filter((participant) => participant !== uid);
      if (remaining.length !== 1) {
        throw new Error('A direct conversation has an unexpected participant list.');
      }

      const archive = db
        .collection('chats')
        .doc(archivedChatId(chat.id));
      await chat.ref.update({ status: 'archiving' });
      await archive.set({
        participants: [deletedToken, remaining[0]],
        status: 'archived',
        lastMessage: 'Conversation archived after account deletion.',
        updatedAt: FieldValue.serverTimestamp(),
      });

      await applyToQuery(
        db,
        chat.ref.collection('messages'),
        (writer, message) => {
          if (message.data().authorId !== uid) {
            writer.set(archive.collection('messages').doc(message.id), message.data());
          }
        },
      );
      await db.recursiveDelete(chat.ref);
    }
  }
}

async function anonymizeExternalBlocks(db, uid, deletedToken) {
  await applyToQuery(
    db,
    db.collectionGroup('blocks').where('blockedUid', '==', uid),
    (writer, block) => {
      const owner = block.ref.parent.parent;
      if (!owner) {
        throw new Error('A block record has an unexpected path.');
      }
      writer.set(owner.collection('blocks').doc(deletedToken), {
        ...block.data(),
        blockedUid: deletedToken,
      });
      writer.delete(block.ref);
    },
  );
}

async function applyToQuery(db, query, apply) {
  let cursor;
  while (true) {
    let page = query.orderBy(FieldPath.documentId()).limit(pageSize);
    if (cursor) page = page.startAfter(cursor);

    const snapshot = await page.get();
    if (snapshot.empty) return;

    const writer = db.bulkWriter();
    for (const document of snapshot.docs) {
      apply(writer, document);
    }
    await writer.close();

    if (snapshot.size < pageSize) return;
    cursor = snapshot.docs[snapshot.docs.length - 1];
  }
}

async function deleteAccountData(uid, { db, deleteAuthUser }) {
  if (!uid || !db || typeof deleteAuthUser !== 'function') {
    throw new TypeError('A user ID, Firestore instance, and Auth deletion function are required.');
  }

  const deletedToken = deletedAccountToken(uid);
  await db.collection('userModeration').doc(uid).set({
    status: 'suspended',
    reason: 'Account deletion in progress',
    moderatedBy: 'system',
    moderatedAt: FieldValue.serverTimestamp(),
  });

  await applyToQuery(
    db,
    db.collection('posts').where('uid', '==', uid),
    (writer, document) =>
      writer.update(document.ref, {
        uid: FieldValue.delete(),
        authorName: 'Deleted account',
      }),
  );
  await applyToQuery(
    db,
    db.collectionGroup('comments').where('authorId', '==', uid),
    (writer, document) =>
      writer.update(document.ref, {
        authorId: FieldValue.delete(),
        authorName: 'Deleted account',
      }),
  );
  await applyToQuery(
    db,
    db.collectionGroup('likes').where('uid', '==', uid),
    (writer, document) => writer.delete(document.ref),
  );
  await applyToQuery(
    db,
    db.collectionGroup('messages').where('authorId', '==', uid),
    (writer, document) => writer.delete(document.ref),
  );
  await anonymizeExternalBlocks(db, uid, deletedToken);
  await archiveChats(db, uid, deletedToken);

  for (const [collection, membershipField] of [
    ['groups', 'members'],
    ['events', 'attendees'],
  ]) {
    await applyToQuery(
      db,
      db
        .collection(collection)
        .where(membershipField, 'array-contains', uid),
      (writer, document) =>
        writer.update(document.ref, {
          [membershipField]: FieldValue.arrayRemove(uid),
        }),
    );
    await applyToQuery(
      db,
      db.collection(collection).where('authorId', '==', uid),
      (writer, document) =>
        writer.update(document.ref, {
          authorId: FieldValue.delete(),
          authorName: 'Deleted account',
          [membershipField]: FieldValue.arrayRemove(uid),
        }),
    );
  }

  await applyToQuery(
    db,
    db.collection('shorts').where('authorId', '==', uid),
    (writer, document) =>
      writer.update(document.ref, {
        authorId: FieldValue.delete(),
        authorName: 'Deleted account',
      }),
  );
  for (const collection of ['marketplace', 'liveRooms']) {
    await applyToQuery(
      db,
      db.collection(collection).where('authorId', '==', uid),
      (writer, document) => writer.delete(document.ref),
    );
  }

  const ownedJobs = db.collection('jobs').where('authorId', '==', uid);
  while (true) {
    const jobs = await ownedJobs.limit(100).get();
    if (jobs.empty) break;
    for (const job of jobs.docs) {
      await db.recursiveDelete(job.ref);
    }
  }
  await applyToQuery(
    db,
    db.collectionGroup('applications').where('uid', '==', uid),
    (writer, document) => writer.delete(document.ref),
  );

  for (const field of ['reporterUid', 'targetUid']) {
    await applyToQuery(
      db,
      db.collection('reports').where(field, '==', uid),
      (writer, document) => writer.delete(document.ref),
    );
  }

  await applyToQuery(
    db,
    db.collection('withdrawalRequests').where('uid', '==', uid),
    (writer, document) => {
      const data = document.data();
      const retained = Object.fromEntries(
        withdrawalFieldsToRetain
          .filter((field) => Object.hasOwn(data, field))
          .map((field) => [field, data[field]]),
      );
      writer.set(document.ref, {
        ...retained,
        anonymizedAt: FieldValue.serverTimestamp(),
      });
    },
  );

  await db.collection('wallets').doc(uid).delete();
  await db.recursiveDelete(db.collection('users').doc(uid));
  await deleteAuthUser(uid);
  await db.collection('userModeration').doc(uid).delete();
}

module.exports = {
  archivedChatId,
  deleteAccountData,
  deletedAccountToken,
  requireRecentAuth,
};
