import 'package:flutter_test/flutter_test.dart';
import 'package:sinavist/features/auth/data/apple_token_revocation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

User _user({
  Map<String, dynamic> appMetadata = const {},
  List<UserIdentity>? identities,
}) => User(
  id: 'u1',
  appMetadata: appMetadata,
  userMetadata: const {},
  aud: 'authenticated',
  createdAt: '2026-12-05T00:00:00Z',
  identities: identities,
);

UserIdentity _identity(String provider) => UserIdentity(
  id: 'i-$provider',
  userId: 'u1',
  identityData: const {},
  identityId: 'iid-$provider',
  provider: provider,
  createdAt: '2026-12-05T00:00:00Z',
  lastSignInAt: '2026-12-05T00:00:00Z',
);

void main() {
  group('TASK-192: AppleTokenRevocation.isAppleUser', () {
    test('kullanıcı yoksa false', () {
      expect(AppleTokenRevocation.isAppleUser(null), isFalse);
    });

    test('Apple kimliği bağlıysa true', () {
      expect(
        AppleTokenRevocation.isAppleUser(
          _user(identities: [_identity('email'), _identity('apple')]),
        ),
        isTrue,
      );
    });

    test('app_metadata.providers Apple içeriyorsa true', () {
      expect(
        AppleTokenRevocation.isAppleUser(
          _user(
            appMetadata: {
              'provider': 'google',
              'providers': ['google', 'apple'],
            },
          ),
        ),
        isTrue,
      );
    });

    test('yalnızca Google / e-posta hesabında false', () {
      expect(
        AppleTokenRevocation.isAppleUser(
          _user(
            appMetadata: {
              'provider': 'google',
              'providers': ['google'],
            },
            identities: [_identity('google')],
          ),
        ),
        isFalse,
      );
    });
  });
}
