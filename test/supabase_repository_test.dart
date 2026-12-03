import 'package:connectbook/admin_dashboard.dart';
import 'package:connectbook/supabase_repository.dart';
import 'package:connectbook/supabase_config.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Supabase project configuration requires compile-time values', () {
    expect(isSupabaseConfigured, isFalse);
  });

  group('admin dashboard access', () {
    test('only administrators and moderators enter the dashboard', () {
      expect(isConnectBookAdminRole('admin'), isTrue);
      expect(isConnectBookAdminRole('moderator'), isTrue);
      expect(isConnectBookAdminRole('member'), isFalse);
      expect(isConnectBookAdminRole(null), isFalse);
      expect(canManageConnectBookRoles('admin'), isTrue);
      expect(canManageConnectBookRoles('moderator'), isFalse);
    });

    test(
        'summary parser preserves unavailable revenue instead of fabricating it',
        () {
      final summary = AdminDashboardSummary.fromJson({
        'totalUsers': 12,
        'activeUsers30d': 8,
        'totalPosts': 31,
        'openReports': 2,
        'totalReports': 4,
        'activeSubscriptions': 3,
        'revenueMinor': null,
        'revenueAvailable': false,
      });

      expect(summary.totalUsers, 12);
      expect(summary.openReports, 2);
      expect(summary.revenueMinor, isNull);
      expect(summary.revenueAvailable, isFalse);
    });

    testWidgets('shows an explicit state when Supabase is not configured',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SupabaseAdminDashboardPage(repository: null),
        ),
      );

      expect(find.text('Supabase is not configured'), findsOneWidget);
      expect(find.textContaining('SUPABASE_URL'), findsOneWidget);
    });
  });

  group('SupabaseProfileRepository profile sanitization', () {
    test('allows only user-editable profile fields', () {
      final safeUpdates = SupabaseProfileRepository.sanitizeProfileUpdates({
        'display_name': 'New Name',
        'bio': 'A short bio',
        'location': 'Accra',
        'website': 'https://example.com',
        'visibility': 'public',
        'verified': true,
        'premium': true,
        'is_creator': true,
        'is_business': true,
      });

      expect(safeUpdates, {
        'display_name': 'New Name',
        'bio': 'A short bio',
        'location': 'Accra',
        'website': 'https://example.com',
        'visibility': 'public',
      });
    });

    test('removes all privileged fields', () {
      final safeUpdates = SupabaseProfileRepository.sanitizeProfileUpdates({
        'verified': true,
        'premium': true,
        'is_creator': true,
        'is_business': true,
      });

      expect(safeUpdates, isEmpty);
    });
  });

  group('SupabaseMessagingRepository direct chat response', () {
    test('accepts a UUID returned by the direct chat RPC', () {
      expect(
        SupabaseMessagingRepository.parseDirectChatId(
          '9d5a4ec3-7161-4f82-85fc-2a919fce99d4',
        ),
        '9d5a4ec3-7161-4f82-85fc-2a919fce99d4',
      );
    });

    test('rejects an invalid direct chat response', () {
      expect(
        () => SupabaseMessagingRepository.parseDirectChatId(null),
        throwsFormatException,
      );
      expect(
        () => SupabaseMessagingRepository.parseDirectChatId(''),
        throwsFormatException,
      );
    });
  });

  group('SupabaseAccountDeletionRepository password validation', () {
    test('rejects an empty password', () {
      expect(
        () => SupabaseAccountDeletionRepository.validateDeletionPassword(''),
        throwsFormatException,
      );
    });

    test('accepts a password confirmation', () {
      expect(
        () => SupabaseAccountDeletionRepository.validateDeletionPassword(
            'secret'),
        returnsNormally,
      );
    });
  });
}
