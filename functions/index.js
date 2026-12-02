const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore } = require('firebase-admin/firestore');
const { logger } = require('firebase-functions');
const { HttpsError, onCall } = require('firebase-functions/v2/https');
const { deleteAccountData, requireRecentAuth } = require('./delete_account_data');
const {
  rejectWithdrawalRequest: rejectWithdrawalRequestData,
} = require('./reject_withdrawal_request');

initializeApp();

exports.deleteAccount = onCall(
  { region: 'us-central1', timeoutSeconds: 540, memory: '512MiB' },
  async (request) => {
    let uid;
    try {
      uid = requireRecentAuth(request.auth);
      await deleteAccountData(uid, {
        db: getFirestore(),
        deleteAuthUser: (userId) => getAuth().deleteUser(userId),
      });
      return { deleted: true };
    } catch (error) {
      if (error.code === 'unauthenticated' || error.code === 'failed-precondition') {
        throw new HttpsError(error.code, error.message);
      }
      logger.error('Account deletion failed.', { code: error.code ?? 'unknown' });
      throw new HttpsError(
        'internal',
        'Account deletion could not be completed. Retry or contact support.',
      );
    }
  },
);

exports.rejectWithdrawalRequest = onCall(
  { region: 'us-central1', timeoutSeconds: 60 },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError('unauthenticated', 'Sign in to continue.');
    }
    if (request.auth.token.admin !== true) {
      throw new HttpsError(
        'permission-denied',
        'Owner access is required to reject withdrawal requests.',
      );
    }

    try {
      return await rejectWithdrawalRequestData({
        db: getFirestore(),
        adminUid: request.auth.uid,
        requestId: request.data?.requestId,
        reason: request.data?.reason,
      });
    } catch (error) {
      if (error instanceof HttpsError) throw error;
      logger.error('Withdrawal request rejection failed.', {
        code: error.code ?? 'unknown',
      });
      throw new HttpsError(
        'internal',
        'The withdrawal request could not be rejected.',
      );
    }
  },
);
