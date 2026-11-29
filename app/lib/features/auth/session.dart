import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/models/models.dart';

/// The signed-in user (null = signed out). Drives router redirects.
class SessionController extends AsyncNotifier<AppUser?> {
  @override
  Future<AppUser?> build() async {
    final tokens = ref.read(tokenStorageProvider);
    if (!tokens.hasSession) return null;
    try {
      return await ref.read(repositoryProvider).me();
    } catch (_) {
      // Server unreachable or token invalid → show login (tokens kept if just offline)
      return null;
    }
  }

  Future<void> _completeAuth(Json payload) async {
    await ref.read(tokenStorageProvider).save(
          accessToken: payload['accessToken'] as String,
          refreshToken: payload['refreshToken'] as String,
        );
    state = AsyncData(AppUser.fromJson(payload['user'] as Json));
  }

  Future<void> login(String email, String password) async {
    await _completeAuth(await ref.read(authRepositoryProvider).login(email, password));
  }

  Future<void> register({required String name, required String email, required String password, String? currency}) async {
    await _completeAuth(await ref.read(authRepositoryProvider).register(name: name, email: email, password: password, currency: currency));
  }

  Future<void> verifyOtp({required String phone, required String code, String? name}) async {
    await _completeAuth(await ref.read(authRepositoryProvider).verifyOtp(phone: phone, code: code, name: name));
  }

  void updateUser(AppUser user) => state = AsyncData(user);

  Future<void> logout() async {
    final tokens = ref.read(tokenStorageProvider);
    final refresh = tokens.refreshToken;
    if (refresh != null) {
      try {
        await ref.read(authRepositoryProvider).logout(refresh);
      } catch (_) {/* best effort */}
    }
    await tokens.clear();
    state = const AsyncData(null);
  }

  /// Called by the API client when the refresh token is no longer valid.
  void expired() {
    if (state.valueOrNull != null) state = const AsyncData(null);
  }
}

final sessionProvider = AsyncNotifierProvider<SessionController, AppUser?>(SessionController.new);

/// Convenience: the current user. Returns a harmless placeholder while signing out
/// so screens that are being torn down never crash on a null user.
final currentUserProvider = Provider<AppUser>((ref) =>
    ref.watch(sessionProvider).valueOrNull ??
    const AppUser(id: '', name: '', avatarColor: '#00897B', defaultCurrency: 'INR', isGuest: false));
