import { after, beforeEach, test } from 'node:test';
import { readFile } from 'node:fs/promises';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  doc,
  getDoc,
  runTransaction,
  serverTimestamp,
  setDoc,
  updateDoc,
} from 'firebase/firestore';

const projectId = 'demo-connectbook';
const testEnv = await initializeTestEnvironment({
  projectId,
  firestore: {
    rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8'),
  },
});

after(async () => testEnv.cleanup());
beforeEach(async () => testEnv.clearFirestore());

async function seedDocument(path, data) {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    await setDoc(doc(context.firestore(), path), data);
  });
}

async function acceptCommunityRules(firestore, uid) {
  await setDoc(
    doc(firestore, 'users', uid, 'consents', 'community_rules_2026-12-01'),
    {
      version: '2026-12-01',
      acceptedAt: serverTimestamp(),
    },
  );
}

test('chat participants cannot add members and nonparticipants cannot read', async () => {
  await seedDocument('chats/alice_bob', {
    participants: ['alice', 'bob'],
    lastMessage: 'Hello',
    updatedAt: new Date(),
  });
  await seedDocument('chats/alice_bob/messages/message-1', {
    authorId: 'alice',
    text: 'Private message',
    createdAt: new Date(),
  });

  const aliceDb = testEnv.authenticatedContext('alice').firestore();
  const malloryDb = testEnv.authenticatedContext('mallory').firestore();
  await acceptCommunityRules(aliceDb, 'alice');
  const chat = doc(aliceDb, 'chats/alice_bob');

  await assertSucceeds(
    updateDoc(chat, {
      lastMessage: 'Updated message',
      updatedAt: serverTimestamp(),
    }),
  );
  await assertFails(
    updateDoc(chat, {
      participants: ['alice', 'bob', 'mallory'],
      updatedAt: serverTimestamp(),
    }),
  );
  await assertFails(
    getDoc(doc(malloryDb, 'chats/alice_bob/messages/message-1')),
  );
  await assertSucceeds(
    setDoc(doc(aliceDb, 'chats/alice_charlie'), {
      participants: ['alice', 'charlie'],
      updatedAt: serverTimestamp(),
    }),
  );
  await assertFails(
    setDoc(doc(aliceDb, 'chats/alice_mallory'), {
      participants: ['alice', 'mallory'],
      extraMember: 'bob',
      updatedAt: serverTimestamp(),
    }),
  );
});

test('user directory writes reject private and privileged fields', async () => {
  const aliceDb = testEnv.authenticatedContext('alice').firestore();
  await assertSucceeds(
    setDoc(doc(aliceDb, 'users/alice'), {
      displayName: 'Alice',
      createdAt: serverTimestamp(),
    }),
  );
  await assertSucceeds(
    updateDoc(doc(aliceDb, 'users/alice'), {
      displayName: 'Alice updated',
    }),
  );
  const bobDb = testEnv.authenticatedContext('bob').firestore();
  await assertFails(
    setDoc(doc(bobDb, 'users/bob'), {
      displayName: 'Alice',
      email: 'alice@example.invalid',
      createdAt: serverTimestamp(),
    }),
  );
  await assertFails(
    updateDoc(doc(aliceDb, 'users/alice'), {
      role: 'admin',
    }),
  );
});

test('post like counts require a matching per-user like mutation', async () => {
  await seedDocument('posts/post-1', {
    uid: 'author',
    authorName: 'Author',
    text: 'A post',
    likes: 0,
    comments: 0,
    createdAt: new Date(),
  });

  const aliceDb = testEnv.authenticatedContext('alice').firestore();
  await acceptCommunityRules(aliceDb, 'alice');
  const post = doc(aliceDb, 'posts/post-1');
  const like = doc(aliceDb, 'posts/post-1/likes/alice');

  await assertFails(updateDoc(post, { likes: 50 }));
  await assertSucceeds(
    runTransaction(aliceDb, async (transaction) => {
      const postSnapshot = await transaction.get(post);
      transaction.set(like, {
        uid: 'alice',
        createdAt: serverTimestamp(),
      });
      transaction.update(post, {
        likes: postSnapshot.data().likes + 1,
      });
    }),
  );
  await assertSucceeds(
    runTransaction(aliceDb, async (transaction) => {
      const postSnapshot = await transaction.get(post);
      transaction.delete(like);
      transaction.update(post, {
        likes: postSnapshot.data().likes - 1,
      });
    }),
  );
  await assertFails(updateDoc(post, { likes: -1 }));
});

test('new posts reject extra client-controlled fields', async () => {
  const aliceDb = testEnv.authenticatedContext('alice').firestore();
  await acceptCommunityRules(aliceDb, 'alice');
  await assertSucceeds(
    setDoc(doc(aliceDb, 'posts/post-1'), {
      uid: 'alice',
      authorName: 'Alice',
      text: 'A post',
      likes: 0,
      comments: 0,
      createdAt: serverTimestamp(),
    }),
  );
  await assertFails(
    setDoc(doc(aliceDb, 'posts/post-2'), {
      uid: 'alice',
      authorName: 'Alice',
      text: 'A post',
      likes: 0,
      comments: 0,
      verified: true,
      createdAt: serverTimestamp(),
    }),
  );
});

test('messages require the signed-in author and a bounded text payload', async () => {
  await seedDocument('chats/alice_bob', {
    participants: ['alice', 'bob'],
    updatedAt: new Date(),
  });
  const aliceDb = testEnv.authenticatedContext('alice').firestore();
  await acceptCommunityRules(aliceDb, 'alice');
  await assertSucceeds(
    setDoc(doc(aliceDb, 'chats/alice_bob/messages/message-1'), {
      authorId: 'alice',
      text: 'Hello',
      createdAt: serverTimestamp(),
    }),
  );
  await assertFails(
    setDoc(doc(aliceDb, 'chats/alice_bob/messages/message-2'), {
      authorId: 'bob',
      text: 'Impersonated',
      createdAt: serverTimestamp(),
    }),
  );
});

test('community rules acceptance is required and cannot be forged or edited', async () => {
  const aliceDb = testEnv.authenticatedContext('alice').firestore();
  const post = {
    uid: 'alice',
    authorName: 'Alice',
    text: 'A post',
    likes: 0,
    comments: 0,
    createdAt: serverTimestamp(),
  };

  await assertFails(setDoc(doc(aliceDb, 'posts/post-before-consent'), post));
  await assertFails(
    setDoc(doc(aliceDb, 'users/alice/consents/community_rules_2026-12-01'), {
      version: 'future-version',
      acceptedAt: serverTimestamp(),
    }),
  );
  await acceptCommunityRules(aliceDb, 'alice');
  await assertSucceeds(setDoc(doc(aliceDb, 'posts/post-after-consent'), post));
  await assertFails(
    updateDoc(
      doc(aliceDb, 'users/alice/consents/community_rules_2026-12-01'),
      {version: 'future-version'},
    ),
  );
});

test('comments require consent and accept only the defined public fields', async () => {
  await seedDocument('posts/post-1', {
    uid: 'author',
    authorName: 'Author',
    text: 'A post',
    likes: 0,
    comments: 0,
    createdAt: new Date(),
  });
  const aliceDb = testEnv.authenticatedContext('alice').firestore();
  const comment = doc(aliceDb, 'posts/post-1/comments/comment-1');
  await assertFails(
    setDoc(comment, {
      authorId: 'alice',
      text: 'A comment',
      createdAt: serverTimestamp(),
    }),
  );
  await acceptCommunityRules(aliceDb, 'alice');
  await assertSucceeds(
    setDoc(comment, {
      authorId: 'alice',
      text: 'A comment',
      createdAt: serverTimestamp(),
    }),
  );
  await assertFails(
    setDoc(doc(aliceDb, 'posts/post-1/comments/comment-2'), {
      authorId: 'alice',
      authorName: 'Alice',
      text: 'Extra client-controlled field',
      createdAt: serverTimestamp(),
    }),
  );
});

test('reports are private and only moderators can update review fields', async () => {
  const aliceDb = testEnv.authenticatedContext('alice').firestore();
  const bobDb = testEnv.authenticatedContext('bob').firestore();
  const report = doc(aliceDb, 'reports/report-1');
  await assertSucceeds(
    setDoc(report, {
      reporterUid: 'alice',
      targetType: 'post',
      targetId: 'post-1',
      reason: 'spam',
      details: 'Repeated unwanted posts',
      status: 'open',
      createdAt: serverTimestamp(),
    }),
  );
  await assertSucceeds(getDoc(report));
  await assertFails(getDoc(doc(bobDb, 'reports/report-1')));
  await assertFails(updateDoc(report, {status: 'resolved'}));

  const moderatorDb = testEnv
    .authenticatedContext('moderator', {moderator: true})
    .firestore();
  await assertSucceeds(
    updateDoc(doc(moderatorDb, 'reports/report-1'), {
      status: 'reviewing',
      reviewedBy: 'moderator',
      reviewedAt: serverTimestamp(),
      moderationNote: 'Reviewed',
    }),
  );
  await assertFails(
    updateDoc(doc(moderatorDb, 'reports/report-1'), {
      reporterUid: 'moderator',
    }),
  );
});

test('blocking prevents direct chats in either direction', async () => {
  await seedDocument('chats/alice_bob', {
    participants: ['alice', 'bob'],
    updatedAt: new Date(),
  });
  const aliceDb = testEnv.authenticatedContext('alice').firestore();
  const bobDb = testEnv.authenticatedContext('bob').firestore();
  await acceptCommunityRules(aliceDb, 'alice');
  await acceptCommunityRules(bobDb, 'bob');
  await assertSucceeds(
    setDoc(doc(aliceDb, 'users/alice/blocks/bob'), {
      blockedUid: 'bob',
      blockedAt: serverTimestamp(),
    }),
  );
  await assertFails(getDoc(doc(aliceDb, 'chats/alice_bob')));
  await assertFails(
    setDoc(doc(aliceDb, 'chats/alice_bob/messages/blocked-message'), {
      authorId: 'alice',
      text: 'This message must be denied',
      createdAt: serverTimestamp(),
    }),
  );
  await assertFails(
    setDoc(doc(bobDb, 'chats/alice_bob'), {
      participants: ['alice', 'bob'],
      updatedAt: serverTimestamp(),
    }),
  );
  await assertFails(getDoc(doc(bobDb, 'users/alice/blocks/bob')));
  await assertFails(
    setDoc(doc(aliceDb, 'users/alice/blocks/alice'), {
      blockedUid: 'alice',
      blockedAt: serverTimestamp(),
    }),
  );
});

test('archived direct chats remain readable but reject new messages', async () => {
  await seedDocument('chats/archived_thread', {
    participants: ['deleted-account-token', 'alice'],
    status: 'archived',
    lastMessage: 'Conversation archived after account deletion.',
    updatedAt: new Date(),
  });
  await seedDocument('chats/archived_thread/messages/retained-message', {
    authorId: 'alice',
    text: 'Retained recipient message',
    createdAt: new Date(),
  });
  const aliceDb = testEnv.authenticatedContext('alice').firestore();
  await acceptCommunityRules(aliceDb, 'alice');

  await assertSucceeds(getDoc(doc(aliceDb, 'chats/archived_thread')));
  await assertSucceeds(
    getDoc(
      doc(aliceDb, 'chats/archived_thread/messages/retained-message'),
    ),
  );
  await assertFails(
    setDoc(doc(aliceDb, 'chats/archived_thread/messages/new-message'), {
      authorId: 'alice',
      text: 'Cannot send to a deleted account',
      createdAt: serverTimestamp(),
    }),
  );
  await assertFails(
    updateDoc(doc(aliceDb, 'chats/archived_thread'), {
      lastMessage: 'Cannot continue this conversation',
      updatedAt: serverTimestamp(),
    }),
  );
});

test('moderator suspensions prevent new community content', async () => {
  await seedDocument('users/alice', {
    displayName: 'Alice',
    createdAt: new Date(),
  });
  const aliceDb = testEnv.authenticatedContext('alice').firestore();
  await acceptCommunityRules(aliceDb, 'alice');
  const moderatorDb = testEnv
    .authenticatedContext('moderator', {moderator: true})
    .firestore();
  await assertFails(
    setDoc(doc(aliceDb, 'userModeration/alice'), {
      status: 'suspended',
      reason: 'User cannot self-suspend',
      moderatedBy: 'alice',
      moderatedAt: serverTimestamp(),
    }),
  );
  await assertSucceeds(
    setDoc(doc(moderatorDb, 'userModeration/alice'), {
      status: 'suspended',
      reason: 'Policy violation',
      moderatedBy: 'moderator',
      moderatedAt: serverTimestamp(),
    }),
  );
  await assertFails(
    setDoc(doc(aliceDb, 'posts/suspended-user-post'), {
      uid: 'alice',
      authorName: 'Alice',
      text: 'A post',
      likes: 0,
      comments: 0,
      createdAt: serverTimestamp(),
    }),
  );
  await assertFails(
    updateDoc(doc(aliceDb, 'users/alice'), {
      displayName: 'Changed during suspension',
    }),
  );
  await assertFails(
    setDoc(doc(aliceDb, 'reports/suspended-user-report'), {
      reporterUid: 'alice',
      targetType: 'post',
      targetId: 'post-1',
      reason: 'spam',
      status: 'open',
      createdAt: serverTimestamp(),
    }),
  );
  await assertFails(
    setDoc(doc(aliceDb, 'withdrawalRequests/suspended-user-withdrawal'), {
      uid: 'alice',
      amount: 10,
      currency: 'GHS',
      network: 'MTN Mobile Money',
      phone: '+233000000000',
      status: 'pending',
      createdAt: serverTimestamp(),
    }),
  );
});

test('withdrawal requests cannot be changed by clients, including admins', async () => {
  await seedDocument('withdrawalRequests/pending-review', {
    uid: 'alice',
    amount: 25,
    currency: 'GHS',
    network: 'MTN Mobile Money',
    phone: '+233000000000',
    status: 'pending',
  });

  const memberDb = testEnv.authenticatedContext('alice').firestore();
  const adminDb = testEnv
    .authenticatedContext('admin-user', {admin: true})
    .firestore();

  await assertFails(
    updateDoc(doc(memberDb, 'withdrawalRequests/pending-review'), {
      status: 'rejected',
    }),
  );
  await assertFails(
    updateDoc(doc(adminDb, 'withdrawalRequests/pending-review'), {
      status: 'rejected',
      reviewedBy: 'admin-user',
    }),
  );
  await assertFails(
    updateDoc(doc(adminDb, 'withdrawalRequests/pending-review'), {
      status: 'paid',
      reviewedBy: 'admin-user',
    }),
  );
});
