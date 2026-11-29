import '../../core/network/api_client.dart';
import '../models/models.dart';

/// Auth endpoints – return the raw payload so the session controller can store tokens.
class AuthRepository {
  AuthRepository(this._api);
  final ApiClient _api;

  Future<Json> login(String email, String password) => _api.post('/auth/login', data: {'email': email, 'password': password}, auth: false);

  Future<Json> register({required String name, required String email, required String password, String? currency}) =>
      _api.post('/auth/register', data: {'name': name, 'email': email, 'password': password, if (currency != null) 'defaultCurrency': currency}, auth: false);

  Future<Json> requestOtp(String phone) => _api.post('/auth/otp/request', data: {'phone': phone}, auth: false);

  Future<Json> verifyOtp({required String phone, required String code, String? name}) =>
      _api.post('/auth/otp/verify', data: {'phone': phone, 'code': code, if (name != null) 'name': name}, auth: false);

  Future<void> logout(String refreshToken) => _api.post('/auth/logout', data: {'refreshToken': refreshToken}, auth: false);
}

/// Everything else the app talks to.
class SettleRepository {
  SettleRepository(this._api);
  final ApiClient _api;

  // ---- me ----
  Future<AppUser> me() async => AppUser.fromJson((await _api.get('/me'))['user'] as Json);

  Future<AppUser> updateMe({String? name, String? defaultCurrency, String? avatarColor}) async {
    final body = <String, dynamic>{};
    if (name != null) body['name'] = name;
    if (defaultCurrency != null) body['defaultCurrency'] = defaultCurrency;
    if (avatarColor != null) body['avatarColor'] = avatarColor;
    return AppUser.fromJson((await _api.patch('/me', data: body))['user'] as Json);
  }

  // ---- meta ----
  Future<List<Category>> categories() async =>
      ((await _api.get('/meta/categories'))['categories'] as List).map((e) => Category.fromJson(e as Json)).toList();

  Future<List<CurrencyRate>> currencies() async =>
      ((await _api.get('/meta/currencies'))['currencies'] as List).map((e) => CurrencyRate.fromJson(e as Json)).toList();

  Future<void> updateRate(String code, double usdRate) => _api.patch('/meta/currencies/$code', data: {'usdRate': usdRate});

  // ---- friends ----
  Future<FriendsOverview> friends() async => FriendsOverview.fromJson(await _api.get('/friends'));

  Future<FriendDetail> friend(String id) async => FriendDetail.fromJson(await _api.get('/friends/$id'));

  Future<AppUser> addFriend({String? name, String? email, String? phone}) async {
    final body = <String, dynamic>{};
    if (name != null && name.isNotEmpty) body['name'] = name;
    if (email != null && email.isNotEmpty) body['email'] = email;
    if (phone != null && phone.isNotEmpty) body['phone'] = phone;
    return AppUser.fromJson((await _api.post('/friends', data: body))['user'] as Json);
  }

  Future<void> removeFriend(String id) => _api.delete('/friends/$id');

  // ---- groups ----
  Future<List<GroupSummary>> groups() async =>
      ((await _api.get('/groups'))['groups'] as List).map((e) => GroupSummary.fromJson(e as Json)).toList();

  Future<GroupDetail> group(String id) async => GroupDetail.fromJson(await _api.get('/groups/$id'));

  Future<List<TimelineItem>> groupTimeline(String id, {int limit = 200}) async =>
      ((await _api.get('/groups/$id/timeline', query: {'limit': limit}))['items'] as List).map((e) => TimelineItem.fromJson(e as Json)).toList();

  Future<Group> createGroup({
    required String name,
    required String type,
    required String currency,
    required bool simplifyDebts,
    required List<Json> members,
  }) async {
    final r = await _api.post('/groups', data: {
      'name': name,
      'type': type,
      'defaultCurrency': currency,
      'simplifyDebts': simplifyDebts,
      'members': members,
    });
    return Group.fromJson(r['group'] as Json);
  }

  Future<Group> updateGroup(String id, Json changes) async => Group.fromJson((await _api.patch('/groups/$id', data: changes))['group'] as Json);

  Future<void> deleteGroup(String id) => _api.delete('/groups/$id');

  Future<void> addMember(String groupId, Json personRef) => _api.post('/groups/$groupId/members', data: personRef);

  Future<void> removeMember(String groupId, String userId) => _api.delete('/groups/$groupId/members/$userId');

  Future<String> exportGroupCsv(String groupId) => _api.getText('/groups/$groupId/export.csv');

  // ---- expenses ----
  Future<ExpenseDetail> expense(String id) async => ExpenseDetail.fromJson(await _api.get('/expenses/$id'));

  Future<ExpenseDetail> createExpense(Json body) async => ExpenseDetail.fromJson(await _api.post('/expenses', data: body));

  Future<ExpenseDetail> updateExpense(String id, Json body) async => ExpenseDetail.fromJson(await _api.put('/expenses/$id', data: body));

  Future<void> deleteExpense(String id) => _api.delete('/expenses/$id');

  Future<void> uploadReceipt(String expenseId, List<int> bytes, String filename) =>
      _api.upload('/expenses/$expenseId/receipt', bytes: bytes, filename: filename);

  Future<void> deleteReceipt(String expenseId) => _api.delete('/expenses/$expenseId/receipt');

  Future<Comment> addComment(String expenseId, String body) async =>
      Comment.fromJson((await _api.post('/expenses/$expenseId/comments', data: {'body': body}))['comment'] as Json);

  Future<void> deleteComment(String expenseId, String commentId) => _api.delete('/expenses/$expenseId/comments/$commentId');

  Future<List<RecurringItem>> recurring() async =>
      ((await _api.get('/recurring'))['recurring'] as List).map((e) => RecurringItem.fromJson(e as Json)).toList();

  Future<void> stopRecurring(String id) => _api.delete('/recurring/$id');

  // ---- settlements ----
  Future<void> recordPayment({
    String? groupId,
    required String fromUserId,
    required String toUserId,
    required int amountMinor,
    required String currency,
    required String method,
    String? note,
    DateTime? date,
  }) =>
      _api.post('/settlements', data: {
        'groupId': groupId,
        'fromUserId': fromUserId,
        'toUserId': toUserId,
        'amountMinor': amountMinor,
        'currency': currency,
        'method': method,
        if (note != null && note.isNotEmpty) 'note': note,
        if (date != null) 'date': date.toUtc().toIso8601String(),
      });

  Future<void> deletePayment(String id) => _api.delete('/settlements/$id');

  // ---- activity / insights ----
  Future<ActivityPage> activity({DateTime? before, int limit = 30}) async =>
      ActivityPage.fromJson(await _api.get('/activity', query: {'limit': limit, 'before': before?.toUtc().toIso8601String()}));

  Future<Insights> insights({int months = 6, String? groupId, String? currency}) async =>
      Insights.fromJson(await _api.get('/insights', query: {'months': months, 'groupId': groupId, 'currency': currency}));
}
