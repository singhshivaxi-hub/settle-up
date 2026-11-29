// Plain Dart models mirroring the API payloads. Hand-written (no code-gen) to keep
// the build simple; each has a tolerant `fromJson`.
import '../../core/utils/dates.dart';

typedef Json = Map<String, dynamic>;

List<T> _list<T>(dynamic v, T Function(Json) f) => (v as List? ?? const []).map((e) => f(e as Json)).toList();
int _int(dynamic v) => (v as num?)?.toInt() ?? 0;

class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    this.email,
    this.phone,
    required this.avatarColor,
    required this.defaultCurrency,
    required this.isGuest,
  });

  final String id;
  final String name;
  final String? email;
  final String? phone;
  final String avatarColor;
  final String defaultCurrency;
  final bool isGuest;

  factory AppUser.fromJson(Json j) => AppUser(
        id: j['id'] as String,
        name: j['name'] as String,
        email: j['email'] as String?,
        phone: j['phone'] as String?,
        avatarColor: (j['avatarColor'] as String?) ?? '#00897B',
        defaultCurrency: (j['defaultCurrency'] as String?) ?? 'INR',
        isGuest: (j['isGuest'] as bool?) ?? false,
      );

  String get firstName => name.split(' ').first;
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  String get contact => email ?? phone ?? (isGuest ? 'Guest' : '');

  @override
  bool operator ==(Object other) => other is AppUser && other.id == id;
  @override
  int get hashCode => id.hashCode;
}

class Money {
  const Money(this.currency, this.amountMinor);
  final String currency;
  final int amountMinor;

  factory Money.fromJson(Json j) => Money(j['currency'] as String, _int(j['amountMinor']));
  static List<Money> list(dynamic v) => _list(v, Money.fromJson);
}

class Category {
  const Category({required this.id, required this.name, required this.icon, required this.color});
  final String id;
  final String name;
  final String icon;
  final String color;

  factory Category.fromJson(Json j) =>
      Category(id: j['id'] as String, name: j['name'] as String, icon: j['icon'] as String, color: j['color'] as String);

  static const fallback = Category(id: 'general', name: 'General', icon: 'receipt_long', color: '#78909C');
}

class CurrencyRate {
  const CurrencyRate({required this.code, required this.name, required this.symbol, required this.decimals, required this.usdRate});
  final String code;
  final String name;
  final String symbol;
  final int decimals;
  final double usdRate;

  factory CurrencyRate.fromJson(Json j) => CurrencyRate(
        code: j['code'] as String,
        name: j['name'] as String,
        symbol: j['symbol'] as String,
        decimals: _int(j['decimals']),
        usdRate: (j['usdRate'] as num).toDouble(),
      );
}

// ---------------- Friends ----------------
class FriendSummary {
  const FriendSummary({required this.user, required this.balances, required this.total});
  final AppUser user;
  final List<Money> balances;
  final Money total;

  factory FriendSummary.fromJson(Json j) => FriendSummary(
        user: AppUser.fromJson(j['user'] as Json),
        balances: Money.list(j['balances']),
        total: Money.fromJson(j['total'] as Json),
      );
}

class FriendsOverview {
  const FriendsOverview({required this.currency, required this.owedToYou, required this.youOwe, required this.friends});
  final String currency;
  final int owedToYou;
  final int youOwe;
  final List<FriendSummary> friends;

  int get net => owedToYou - youOwe;

  factory FriendsOverview.fromJson(Json j) {
    final s = j['summary'] as Json;
    return FriendsOverview(
      currency: s['currency'] as String,
      owedToYou: _int(s['owedToYouMinor']),
      youOwe: _int(s['youOweMinor']),
      friends: _list(j['friends'], FriendSummary.fromJson),
    );
  }
}

class SharedGroupBalance {
  const SharedGroupBalance({required this.id, required this.name, required this.type, required this.balances});
  final String id;
  final String name;
  final String type;
  final List<Money> balances;

  factory SharedGroupBalance.fromJson(Json j) =>
      SharedGroupBalance(id: j['id'] as String, name: j['name'] as String, type: j['type'] as String, balances: Money.list(j['balances']));
}

class FriendDetail {
  const FriendDetail({
    required this.user,
    required this.isFriend,
    required this.balances,
    required this.total,
    required this.sharedGroups,
    required this.nonGroupBalances,
    required this.items,
    required this.people,
  });
  final AppUser user;
  final Map<String, AppUser> people;
  final bool isFriend;
  final List<Money> balances;
  final Money total;
  final List<SharedGroupBalance> sharedGroups;
  final List<Money> nonGroupBalances;
  final List<TimelineItem> items;

  factory FriendDetail.fromJson(Json j) => FriendDetail(
        user: AppUser.fromJson(j['user'] as Json),
        isFriend: (j['isFriend'] as bool?) ?? false,
        balances: Money.list(j['balances']),
        total: Money.fromJson(j['total'] as Json),
        sharedGroups: _list(j['sharedGroups'], SharedGroupBalance.fromJson),
        nonGroupBalances: Money.list(j['nonGroupBalances']),
        items: _list(j['items'], TimelineItem.fromJson),
        people: ((j['people'] as Map?) ?? const {}).map((k, v) => MapEntry(k as String, AppUser.fromJson(v as Json))),
      );
}

// ---------------- Groups ----------------
class Group {
  const Group({
    required this.id,
    required this.name,
    required this.type,
    required this.simplifyDebts,
    required this.defaultCurrency,
    required this.createdById,
  });
  final String id;
  final String name;
  final String type;
  final bool simplifyDebts;
  final String defaultCurrency;
  final String createdById;

  factory Group.fromJson(Json j) => Group(
        id: j['id'] as String,
        name: j['name'] as String,
        type: (j['type'] as String?) ?? 'OTHER',
        simplifyDebts: (j['simplifyDebts'] as bool?) ?? true,
        defaultCurrency: (j['defaultCurrency'] as String?) ?? 'INR',
        createdById: (j['createdById'] as String?) ?? '',
      );
}

class GroupSummary {
  const GroupSummary({required this.group, required this.memberCount, required this.members, required this.myBalances, required this.myTotal});
  final Group group;
  final int memberCount;
  final List<AppUser> members;
  final List<Money> myBalances;
  final Money myTotal;

  factory GroupSummary.fromJson(Json j) => GroupSummary(
        group: Group.fromJson(j),
        memberCount: _int(j['memberCount']),
        members: _list(j['members'], AppUser.fromJson),
        myBalances: Money.list(j['myBalances']),
        myTotal: Money.fromJson(j['myTotal'] as Json),
      );
}

class GroupMember {
  const GroupMember({required this.user, required this.role, required this.balances});
  final AppUser user;
  final String role;
  final List<Money> balances;

  bool get isAdmin => role == 'ADMIN';

  factory GroupMember.fromJson(Json j) =>
      GroupMember(user: AppUser.fromJson(j['user'] as Json), role: j['role'] as String, balances: Money.list(j['balances']));
}

class Transfer {
  const Transfer({required this.from, required this.to, required this.amountMinor, required this.currency});
  final String from;
  final String to;
  final int amountMinor;
  final String currency;

  factory Transfer.fromJson(Json j) =>
      Transfer(from: j['from'] as String, to: j['to'] as String, amountMinor: _int(j['amountMinor']), currency: j['currency'] as String);
}

class GroupDetail {
  const GroupDetail({
    required this.group,
    required this.members,
    required this.myBalances,
    required this.myTotal,
    required this.transfers,
    required this.spent,
    required this.myShare,
    required this.expenseCount,
  });
  final Group group;
  final List<GroupMember> members;
  final List<Money> myBalances;
  final Money myTotal;
  final List<Transfer> transfers;
  final List<Money> spent;
  final List<Money> myShare;
  final int expenseCount;

  AppUser? user(String id) {
    for (final m in members) {
      if (m.user.id == id) return m.user;
    }
    return null;
  }

  factory GroupDetail.fromJson(Json j) {
    final totals = (j['totals'] as Json?) ?? const {};
    return GroupDetail(
      group: Group.fromJson(j['group'] as Json),
      members: _list(j['members'], GroupMember.fromJson),
      myBalances: Money.list(j['myBalances']),
      myTotal: Money.fromJson(j['myTotal'] as Json),
      transfers: _list(j['transfers'], Transfer.fromJson),
      spent: Money.list(totals['spent']),
      myShare: Money.list(totals['myShare']),
      expenseCount: _int(totals['expenseCount']),
    );
  }
}

// ---------------- Timeline ----------------
class TimelineItem {
  const TimelineItem({
    required this.kind,
    required this.id,
    required this.date,
    this.groupId,
    this.groupName,
    this.description = '',
    this.categoryId = 'general',
    required this.amountMinor,
    required this.currency,
    this.payers = const [],
    this.myNetMinor = 0,
    this.involved = false,
    this.hasReceipt = false,
    this.fromUserId,
    this.toUserId,
    this.method,
    this.note,
  });

  final String kind; // expense | settlement
  final String id;
  final DateTime date;
  final String? groupId;
  final String? groupName;
  final String description;
  final String categoryId;
  final int amountMinor;
  final String currency;
  final List<({String userId, int amountMinor})> payers;
  final int myNetMinor;
  final bool involved;
  final bool hasReceipt;
  final String? fromUserId;
  final String? toUserId;
  final String? method;
  final String? note;

  bool get isExpense => kind == 'expense';

  factory TimelineItem.fromJson(Json j) => TimelineItem(
        kind: j['kind'] as String,
        id: j['id'] as String,
        date: Dates.parse(j['date']),
        groupId: j['groupId'] as String?,
        groupName: j['groupName'] as String?,
        description: (j['description'] as String?) ?? '',
        categoryId: (j['categoryId'] as String?) ?? 'general',
        amountMinor: _int(j['amountMinor']),
        currency: j['currency'] as String,
        payers: (j['payers'] as List? ?? const [])
            .map((p) => (userId: (p as Json)['userId'] as String, amountMinor: _int(p['amountMinor'])))
            .toList(),
        myNetMinor: _int(j['myNetMinor']),
        involved: (j['involved'] as bool?) ?? false,
        hasReceipt: (j['hasReceipt'] as bool?) ?? false,
        fromUserId: j['fromUserId'] as String?,
        toUserId: j['toUserId'] as String?,
        method: j['method'] as String?,
        note: j['note'] as String?,
      );
}

// ---------------- Expense detail ----------------
class ExpensePayer {
  const ExpensePayer(this.user, this.amountMinor);
  final AppUser user;
  final int amountMinor;
}

class ExpenseSplit {
  const ExpenseSplit(this.user, this.owedMinor, this.shareValue);
  final AppUser user;
  final int owedMinor;
  final double? shareValue;
}

class Recurrence {
  const Recurrence({required this.id, required this.frequency, required this.nextRunAt, required this.active});
  final String id;
  final String frequency;
  final DateTime nextRunAt;
  final bool active;
}

class Comment {
  const Comment({required this.id, required this.body, required this.createdAt, required this.user});
  final String id;
  final String body;
  final DateTime createdAt;
  final AppUser user;

  factory Comment.fromJson(Json j) =>
      Comment(id: j['id'] as String, body: j['body'] as String, createdAt: Dates.parse(j['createdAt']), user: AppUser.fromJson(j['user'] as Json));
}

class ExpenseDetail {
  const ExpenseDetail({
    required this.id,
    this.groupId,
    this.groupName,
    required this.description,
    required this.amountMinor,
    required this.currency,
    required this.date,
    this.notes,
    required this.splitType,
    required this.category,
    this.receiptUrl,
    required this.createdBy,
    this.updatedBy,
    required this.createdAt,
    required this.updatedAt,
    this.recurring,
    required this.payers,
    required this.splits,
    required this.comments,
  });

  final String id;
  final String? groupId;
  final String? groupName;
  final String description;
  final int amountMinor;
  final String currency;
  final DateTime date;
  final String? notes;
  final String splitType;
  final Category category;
  final String? receiptUrl;
  final AppUser createdBy;
  final AppUser? updatedBy;
  final DateTime createdAt;
  final DateTime updatedAt;
  final Recurrence? recurring;
  final List<ExpensePayer> payers;
  final List<ExpenseSplit> splits;
  final List<Comment> comments;

  factory ExpenseDetail.fromJson(Json root) {
    final j = root['expense'] as Json;
    final group = j['group'] as Json?;
    final rec = j['recurring'] as Json?;
    return ExpenseDetail(
      id: j['id'] as String,
      groupId: j['groupId'] as String?,
      groupName: group?['name'] as String?,
      description: j['description'] as String,
      amountMinor: _int(j['amountMinor']),
      currency: j['currency'] as String,
      date: Dates.parse(j['date']),
      notes: j['notes'] as String?,
      splitType: j['splitType'] as String,
      category: j['category'] == null ? Category.fallback : Category.fromJson(j['category'] as Json),
      receiptUrl: j['receiptUrl'] as String?,
      createdBy: AppUser.fromJson(j['createdBy'] as Json),
      updatedBy: j['updatedBy'] == null ? null : AppUser.fromJson(j['updatedBy'] as Json),
      createdAt: Dates.parse(j['createdAt']),
      updatedAt: Dates.parse(j['updatedAt']),
      recurring: rec == null
          ? null
          : Recurrence(id: rec['id'] as String, frequency: rec['frequency'] as String, nextRunAt: Dates.parse(rec['nextRunAt']), active: rec['active'] as bool),
      payers: (j['payers'] as List).map((p) => ExpensePayer(AppUser.fromJson((p as Json)['user'] as Json), _int(p['amountMinor']))).toList(),
      splits: (j['splits'] as List)
          .map((s) => ExpenseSplit(AppUser.fromJson((s as Json)['user'] as Json), _int(s['owedMinor']), (s['shareValue'] as num?)?.toDouble()))
          .toList(),
      comments: _list(root['comments'], Comment.fromJson),
    );
  }
}

// ---------------- Activity ----------------
class ActivityItem {
  const ActivityItem({
    required this.id,
    required this.type,
    required this.actor,
    required this.isMine,
    this.groupId,
    this.expenseId,
    this.settlementId,
    required this.data,
    required this.createdAt,
  });
  final String id;
  final String type;
  final AppUser actor;
  final bool isMine;
  final String? groupId;
  final String? expenseId;
  final String? settlementId;
  final Json data;
  final DateTime createdAt;

  factory ActivityItem.fromJson(Json j) => ActivityItem(
        id: j['id'] as String,
        type: j['type'] as String,
        actor: AppUser.fromJson(j['actor'] as Json),
        isMine: (j['isMine'] as bool?) ?? false,
        groupId: j['groupId'] as String?,
        expenseId: j['expenseId'] as String?,
        settlementId: j['settlementId'] as String?,
        data: (j['data'] as Json?) ?? const {},
        createdAt: Dates.parse(j['createdAt']),
      );
}

class ActivityPage {
  const ActivityPage(this.items, this.nextBefore);
  final List<ActivityItem> items;
  final DateTime? nextBefore;

  factory ActivityPage.fromJson(Json j) => ActivityPage(_list(j['items'], ActivityItem.fromJson), Dates.tryParse(j['nextBefore']));
}

// ---------------- Insights ----------------
class Insights {
  const Insights({required this.currency, required this.myShare, required this.iPaid, required this.totalSpend, required this.byMonth, required this.byCategory});
  final String currency;
  final int myShare;
  final int iPaid;
  final int totalSpend;
  final List<({DateTime month, int amountMinor})> byMonth;
  final List<({Category category, int amountMinor})> byCategory;

  factory Insights.fromJson(Json j) {
    final t = j['totals'] as Json;
    return Insights(
      currency: j['currency'] as String,
      myShare: _int(t['myShareMinor']),
      iPaid: _int(t['iPaidMinor']),
      totalSpend: _int(t['totalSpendMinor']),
      byMonth: (j['byMonth'] as List)
          .map((m) => (month: DateTime.parse('${(m as Json)['month']}-01'), amountMinor: _int(m['amountMinor'])))
          .toList(),
      byCategory: (j['byCategory'] as List)
          .map((c) => (
                category: (c as Json)['category'] == null ? Category.fallback : Category.fromJson(c['category'] as Json),
                amountMinor: _int(c['amountMinor']),
              ))
          .toList(),
    );
  }
}

class RecurringItem {
  const RecurringItem({
    required this.id,
    required this.frequency,
    required this.nextRunAt,
    this.groupName,
    required this.description,
    required this.amountMinor,
    required this.currency,
    required this.categoryId,
  });
  final String id;
  final String frequency;
  final DateTime nextRunAt;
  final String? groupName;
  final String description;
  final int amountMinor;
  final String currency;
  final String categoryId;

  factory RecurringItem.fromJson(Json j) => RecurringItem(
        id: j['id'] as String,
        frequency: j['frequency'] as String,
        nextRunAt: Dates.parse(j['nextRunAt']),
        groupName: j['groupName'] as String?,
        description: j['description'] as String,
        amountMinor: _int(j['amountMinor']),
        currency: j['currency'] as String,
        categoryId: (j['categoryId'] as String?) ?? 'general',
      );
}
