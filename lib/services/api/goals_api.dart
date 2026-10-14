part of '../api_service.dart';

class GoalsApi {
  static Future<List<Goal>> fetchGoals() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/goals'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchGoals');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => Goal.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Creates a goal. A savings goal needs [targetAmount]; a pay-down goal ([type] paydown) takes
  /// its target and date from the debt, named by [amanahId] or created alongside as [newDebt].
  static Future<Goal> createGoal({
    required String name,
    String? emoji,
    double targetAmount = 0,
    double allocationPercent = 0,
    double initialAmount = 0,
    int? priority,
    DateTime? targetDate,
    GoalType type = GoalType.save,
    String? icon,
    List<String>? accountScope,
    List<GoalFundingLine> funding = const [],
    String? amanahId,
    NewDebtDraft? newDebt,
    String? currency,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/goals'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'name': name,
        if (emoji != null) 'emoji': emoji,
        'targetAmount': targetAmount,
        if (currency != null) 'currency': currency,
        'allocationPercent': allocationPercent,
        'initialAmount': initialAmount,
        if (priority != null) 'priority': priority,
        if (targetDate != null) 'targetDate': formatIsoDate(targetDate),
        'type': type.wire,
        if (icon != null) 'icon': icon,
        if (accountScope != null) 'accountScope': accountScope,
        if (funding.isNotEmpty) 'funding': funding.map((f) => f.toJson()).toList(),
        if (amanahId != null) 'amanahId': amanahId,
        if (newDebt != null)
          'newDebt': {
            if (newDebt.description != null) 'description': newDebt.description,
            'counterparty': newDebt.counterparty,
            'amount': newDebt.amount,
            if (newDebt.currency != null) 'currency': newDebt.currency,
            if (newDebt.dueDate != null) 'dueDate': formatIsoDate(newDebt.dueDate!),
          },
      }),
    );
    if (res.statusCode != 201) throw ApiException.fromResponse(res, 'createGoal');
    return Goal.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `GET /api/goals/{id}/outlook` — this month's portion and how it is going, the months ahead,
  /// and when the goal is projected to land.
  static Future<GoalOutlook> fetchGoalOutlook(String goalId) async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/goals/${Uri.encodeComponent(goalId)}/outlook'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchGoalOutlook');
    return GoalOutlook.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `GET /api/goals/{id}/outlook/upcoming` — a page of the months coming up (page 0 is the first page
  /// that ships with the outlook). A page past the end is empty.
  static Future<OutlookUpcomingPage> fetchGoalUpcoming(String goalId, {required int page, int pageSize = kUpcomingPageSize}) async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/goals/${Uri.encodeComponent(goalId)}/outlook/upcoming')
          .replace(queryParameters: {'page': '$page', 'pageSize': '$pageSize'}),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchGoalUpcoming');
    return OutlookUpcomingPage.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `POST /api/goals/preview` — "can I afford this?" for a goal that does not exist yet. Writes nothing.
  static Future<GoalPreview> previewGoal(GoalPreviewRequest request) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/goals/preview'),
      headers: await _authHeaders(json: true),
      body: jsonEncode(request.toJson()),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'previewGoal');
    return GoalPreview.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `GET /api/goals/earmarks` — each account's balance, what live goals have claimed from it, and
  /// what is free to put toward a new goal.
  static Future<List<AccountEarmark>> fetchAccountEarmarks() async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/goals/earmarks'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchAccountEarmarks');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => AccountEarmark.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// `GET /api/goals/set-aside` — what goals and debts reserve out of a month, and what is safe to
  /// spend after it. Defaults to the current month.
  static Future<SetAside> fetchSetAside({int? year, int? month}) async {
    final q = <String, String>{
      if (year != null) 'year': '$year',
      if (month != null) 'month': '$month',
    };
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/goals/set-aside').replace(queryParameters: q.isEmpty ? null : q),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchSetAside');
    return SetAside.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Sparse PATCH — omitted fields are left alone. In particular, omitting
  /// [completed] never reopens a completed goal.
  static Future<Goal> updateGoal(
    String id, {
    String? name,
    String? emoji,
    double? targetAmount,
    double? allocationPercent,
    double? initialAmount,
    int? priority,
    bool? completed,
    DateTime? targetDate,
    bool clearTargetDate = false,
    String? icon,
    List<String>? accountScope,
    bool clearAccountScope = false,
  }) async {
    final body = <String, dynamic>{};
    if (name != null) body['name'] = name;
    if (emoji != null) body['emoji'] = emoji;
    if (icon != null) body['icon'] = icon;
    if (accountScope != null) body['accountScope'] = accountScope;
    if (clearAccountScope) body['clearAccountScope'] = true;
    if (targetAmount != null) body['targetAmount'] = targetAmount;
    if (allocationPercent != null)
      body['allocationPercent'] = allocationPercent;
    if (initialAmount != null) body['initialAmount'] = initialAmount;
    if (priority != null) body['priority'] = priority;
    if (completed != null) body['completed'] = completed;
    if (targetDate != null) body['targetDate'] = formatIsoDate(targetDate);
    if (clearTargetDate) body['clearTargetDate'] = true;
    final res = await _patch(
      Uri.parse('${AppConfig.baseUrl}/api/goals/$id'),
      headers: await _authHeaders(json: true),
      body: jsonEncode(body),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'updateGoal');
    return Goal.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> deleteGoal(String id) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/goals/$id'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) throw ApiException.fromResponse(res, 'deleteGoal');
  }

  static Future<List<GoalMonthlyContribution>> fetchGoalHistory(
    String goalId, {
    int page = 0,
    int pageSize = kGoalHistoryPageSize,
  }) async {
    final res = await _get(
      Uri.parse(
        '${AppConfig.baseUrl}/api/goals/$goalId/history?page=$page&pageSize=$pageSize',
      ),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200)
      throw ApiException.fromResponse(res, 'fetchGoalHistory');
    return (jsonDecode(res.body) as List<dynamic>)
        .map((e) => GoalMonthlyContribution.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  /// Records money paid toward a goal from outside any linked account.
  ///
  /// This only ever moves the goal's *spent* total — never its saved progress, and
  /// never the transaction ledger, insights, or budgets.
  static Future<GoalLinkedTransaction> createGoalSpend(
    String goalId, {
    required String name,
    required double amount,
    required DateTime date,
  }) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/goals/$goalId/spends'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({
        'name': name,
        'amount': amount,
        'date': formatIsoDate(date),
      }),
    );
    if (res.statusCode != 201)
      throw ApiException.fromResponse(res, 'createGoalSpend');
    return GoalLinkedTransaction.fromJson(
      jsonDecode(res.body) as Map<String, dynamic>,
    );
  }

  static Future<void> deleteGoalSpend(String goalId, String spendId) async {
    final res = await _delete(
      Uri.parse(
        '${AppConfig.baseUrl}/api/goals/$goalId/spends/${Uri.encodeComponent(spendId)}',
      ),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204)
      throw ApiException.fromResponse(res, 'deleteGoalSpend');
  }

  /// `GET /api/goals/{id}/contributions` — everything that went into a goal, newest first, a page at a time.
  /// A savings goal: what it started with, what the system added each month, what the user added. A
  /// pay-down goal: the payments to the person, and what each month set aside to hand over (not a payment).
  static Future<GoalContributionsPage> fetchGoalContributions(String goalId, {int page = 0, int pageSize = kTransactionPageSize}) async {
    final res = await _get(
      Uri.parse('${AppConfig.baseUrl}/api/goals/${Uri.encodeComponent(goalId)}/contributions')
          .replace(queryParameters: {'page': '$page', 'pageSize': '$pageSize'}),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchGoalContributions');
    return GoalContributionsPage.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// `POST /api/goals/{id}/contributions` — money the user put toward a savings goal by hand. [date] is
  /// today or earlier; absent means today.
  static Future<GoalContribution> addGoalContribution(String goalId, double amount, {DateTime? date, String? note}) async {
    final res = await _post(
      Uri.parse('${AppConfig.baseUrl}/api/goals/${Uri.encodeComponent(goalId)}/contributions'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'amount': amount, if (date != null) 'date': formatIsoDate(date), if (note != null) 'note': note}),
    );
    if (res.statusCode != 201) throw ApiException.fromResponse(res, 'addGoalContribution');
    return GoalContribution.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  static Future<void> deleteGoalContribution(String goalId, String contributionId) async {
    final res = await _delete(
      Uri.parse('${AppConfig.baseUrl}/api/goals/${Uri.encodeComponent(goalId)}/contributions/${Uri.encodeComponent(contributionId)}'),
      headers: await _authHeaders(),
    );
    if (res.statusCode != 204) throw ApiException.fromResponse(res, 'deleteGoalContribution');
  }

  /// Whether the optional goal emails are on, read off `/auth/me` (on when the server doesn't say).
  static Future<bool> fetchGoalEmailsEnabled() async {
    final res = await http
        .get(Uri.parse('${AppConfig.baseUrl}/api/auth/me?categoriesVersion=0'), headers: await _authHeaders())
        .timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'fetchGoalEmailsEnabled');
    return (jsonDecode(res.body) as Map<String, dynamic>)['goalEmailsEnabled'] as bool? ?? true;
  }

  /// `PUT /api/auth/me/goal-emails` — switches the optional goal emails (the monthly summary) on or off.
  static Future<bool> setGoalEmailsEnabled(bool enabled) async {
    final res = await _put(
      Uri.parse('${AppConfig.baseUrl}/api/auth/me/goal-emails'),
      headers: await _authHeaders(json: true),
      body: jsonEncode({'enabled': enabled}),
    );
    if (res.statusCode != 200) throw ApiException.fromResponse(res, 'setGoalEmailsEnabled');
    return (jsonDecode(res.body) as Map<String, dynamic>)['enabled'] as bool? ?? enabled;
  }
}
