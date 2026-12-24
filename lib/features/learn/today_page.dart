import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/theme.dart';
import '../../core/api/api_client.dart';
import '../../ui/widgets.dart';
import '../daily/daily_page.dart';
import '../formulas/formula_drill_page.dart';
import '../practice/practice_page.dart';
import 'student_weekly_page.dart';
import 'weekly_page.dart';
import 'wrong_book_page.dart';

class TodayPage extends StatefulWidget {
  const TodayPage({super.key});

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  bool loading = true;
  String? error;
  Map<String, dynamic>? plan;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      plan = await context.read<ApiClient>().get('/api/app/today');
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _open(Map<String, dynamic> task) async {
    final kind = '${task['kind'] ?? ''}';
    final code = '${task['knowledge_code'] ?? ''}';
    Widget page;
    final taskId = '${task['id'] ?? ''}';
    if (kind == 'formula_dictation') {
      page = FormulaDailyPage(
        initialCodes: code.isEmpty ? const [] : [code],
        initialType: 'dictation',
        initialCount: 3,
        autoStart: true,
        todayTaskId: taskId.isEmpty ? 'formula' : taskId,
      );
    } else if (kind == 'practice') {
      page = PracticePage(initialCode: code, autoStart: code.isNotEmpty, todayTaskId: taskId.isEmpty ? 'practice' : taskId);
    } else if (kind == 'wrong_review') {
      page = DailyPage(
        questionIds: ['${task['question_id'] ?? ''}'].where((id) => id.isNotEmpty).toList(),
        reviewItemId: '${task['item_id'] ?? ''}',
        todayTaskId: taskId.isEmpty ? 'review' : taskId,
        title: '回看错题',
      );
    } else {
      page = DailyPage(initialCount: _int(task['count']) == 0 ? 1 : _int(task['count']), todayTaskId: taskId.isEmpty ? 'review' : taskId);
    }
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (mounted) await _load();
  }

  Future<void> _setGoal(String goalId) async {
    try {
      plan = await context.read<ApiClient>().post('/api/app/today/goal', {'goal': goalId});
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> _choose(String choice) async {
    try {
      plan = await context.read<ApiClient>().post('/api/app/today/choose', {'choice': choice});
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    }
  }

  Future<void> _openKnowledge(String code) async {
    if (code.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PracticePage(initialCode: code, autoStart: true)),
    );
    if (mounted) await _load();
  }

  String _pct(dynamic value) {
    if (value == null) return '—';
    final number = value is num ? value.toDouble() : double.tryParse('$value');
    if (number == null) return '—';
    return '${(number * 100).round()}%';
  }

  int _int(dynamic value) => value is num ? value.toInt() : int.tryParse('$value') ?? 0;

  @override
  Widget build(BuildContext context) {
    final tasks = (plan?['tasks'] as List? ?? []).whereType<Map>().map((item) => item.cast<String, dynamic>()).toList();
    final dashboard = (plan?['dashboard'] as Map?)?.cast<String, dynamic>() ?? {};
    final overview = (dashboard['overview'] as Map?)?.cast<String, dynamic>() ?? {};
    final days = (dashboard['days'] as List? ?? []).whereType<Map>().map((item) => item.cast<String, dynamic>()).toList();
    final knowledge = (dashboard['knowledge'] as List? ?? []).whereType<Map>().map((item) => item.cast<String, dynamic>()).toList();
    final balance = (dashboard['balance'] as Map?)?.cast<String, dynamic>() ?? {};
    final current = (plan?['current'] as Map?)?.cast<String, dynamic>();
    final doneCount = _int(plan?['done_count']);
    final goal = (plan?['goal'] as Map?)?.cast<String, dynamic>() ?? {};
    final choices = (plan?['choices'] as List? ?? []).whereType<Map>().map((item) => item.cast<String, dynamic>()).toList();
    final completion = (plan?['completion'] as Map?)?.cast<String, dynamic>();
    final thirdDone = tasks.length >= 3 && tasks[2]['done'] == true;
    final goalTarget = _int(goal['target']) == 0 ? 1 : _int(goal['target']);
    final peakDay = days.fold<int>(1, (max, item) => _int(item['total']) > max ? _int(item['total']) : max);
    final peakPoint = knowledge.fold<int>(1, (max, item) {
      final total = _int(item['attempts']) + _int(item['formula_total']);
      return total > max ? total : max;
    });
    final suggestCode = '${balance['suggest_code'] ?? ''}';
    final suggestLabel = '${balance['suggest_label'] ?? ''}';

    return Scaffold(
      appBar: AppBar(title: const Text('今日学习')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                const Text(
                  '先看自己的积累和知识点是否均衡。前两件按顺序完成，第三件可以自己选，并给今天定一个小目标。',
                  style: TextStyle(color: AppTheme.muted, height: 1.5),
                ),
                const SizedBox(height: 8),
                Text(
                  error ?? '已完成 $doneCount / 3。${plan?['message'] ?? ''}',
                  style: TextStyle(color: error == null ? AppTheme.muted : AppTheme.danger),
                ),
                const SizedBox(height: 12),
                if (completion != null)
                  AppCard(
                    color: AppTheme.successSoft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('今天做成了', style: TextStyle(color: AppTheme.success, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        Text('${completion['message'] ?? '今天的 3 件事做完了。'}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 6),
                        Text(
                          '今天独立做对 ${_int(completion['independent_today'])} 道，拿掉 ${_int(completion['cleared_today'])} 道错题。'
                          '${completion['goal_done'] == true ? ' 小目标也完成了。' : ''}'
                          '${'${completion['tomorrow'] ?? ''}'.isEmpty ? '' : ' 明天建议先补 ${completion['tomorrow']}。'}',
                          style: const TextStyle(color: AppTheme.muted, height: 1.45),
                        ),
                      ],
                    ),
                  ),
                if (goal['id'] != null)
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('今天的小目标', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        Text('${goal['title'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 6),
                        Text('${goal['detail'] ?? ''}', style: const TextStyle(color: AppTheme.muted, height: 1.45)),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(
                            value: _int(goal['progress']) / goalTarget,
                            minHeight: 8,
                            backgroundColor: AppTheme.line,
                            color: AppTheme.accent,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text('${goal['message'] ?? ''}', style: const TextStyle(color: AppTheme.muted)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: ((goal['options'] as List?) ?? []).whereType<Map>().map((raw) {
                            final item = raw.cast<String, dynamic>();
                            final id = '${item['id'] ?? ''}';
                            return ChoiceChip(
                              label: Text('${item['title'] ?? ''}'),
                              selected: id == '${goal['id'] ?? ''}',
                              onSelected: (_) => _setGoal(id),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                AppCard(
                  color: AppTheme.accentSoft,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 92,
                        height: 92,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            CircularProgressIndicator(
                              value: doneCount / 3,
                              strokeWidth: 8,
                              backgroundColor: Colors.white,
                              color: AppTheme.accent,
                            ),
                            Text('$doneCount / 3', style: const TextStyle(fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              current == null ? '今天的任务已完成' : '下一步 · 第 ${current['order']} 件',
                              style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              current == null ? '今天的 3 件事已完成' : '${current['title'] ?? '开始今日学习'}',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              current == null
                                  ? '${completion?['message'] ?? '可以看看下面的积累，或去补一个还不够均衡的知识点。'}'
                                  : '${current['detail'] ?? ''}',
                              style: const TextStyle(color: AppTheme.muted, height: 1.45),
                            ),
                            if (current != null) ...[
                              const SizedBox(height: 12),
                              FilledButton(onPressed: () => _open(current), child: const Text('开始今日学习')),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final width = (constraints.maxWidth - 8) / 2;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        SizedBox(width: width, child: _stat('学习天数', '${_int(overview['study_days'])}')),
                        SizedBox(width: width, child: _stat('做过的题', '${_int(overview['question_count'])}')),
                        SizedBox(width: width, child: _stat('独立做对', _pct(overview['independent_rate']))),
                        SizedBox(width: width, child: _stat('公式正确', _pct(overview['formula_rate']))),
                        SizedBox(width: width, child: _stat('练过的知识点', '${_int(overview['knowledge_count'])}')),
                        SizedBox(width: width, child: _stat('需加强', '${_int(overview['weak_count'])}')),
                        SizedBox(width: width, child: _stat('待巩固错题', '${_int(overview['wrong_pending'])}')),
                        SizedBox(width: width, child: _stat('已拿掉错题', '${_int(overview['wrong_cleared'])}')),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('近 14 天学习量', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      const Row(
                        children: [
                          _LegendDot(color: AppTheme.accent, label: '做题'),
                          SizedBox(width: 14),
                          _LegendDot(color: AppTheme.gold, label: '公式'),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 132,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: days.map((item) {
                            final questions = _int(item['questions']);
                            final formulas = _int(item['formulas']);
                            final qh = questions == 0 ? 0.0 : 6.0 + (questions / peakDay) * 78;
                            final fh = formulas == 0 ? 0.0 : 6.0 + (formulas / peakDay) * 78;
                            return Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  if (questions == 0 && formulas == 0)
                                    Container(
                                      width: 14,
                                      height: 4,
                                      decoration: BoxDecoration(
                                        color: AppTheme.line,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    )
                                  else ...[
                                    if (formulas > 0)
                                      Container(
                                        width: 14,
                                        height: fh,
                                        decoration: const BoxDecoration(
                                          color: AppTheme.gold,
                                          borderRadius: BorderRadius.vertical(top: Radius.circular(6)),
                                        ),
                                      ),
                                    if (questions > 0)
                                      Container(
                                        width: 14,
                                        height: qh,
                                        decoration: BoxDecoration(
                                          color: AppTheme.accent,
                                          borderRadius: BorderRadius.vertical(
                                            top: formulas > 0 ? Radius.zero : const Radius.circular(6),
                                            bottom: const Radius.circular(6),
                                          ),
                                        ),
                                      ),
                                  ],
                                  const SizedBox(height: 4),
                                  Text('${item['label'] ?? ''}', style: const TextStyle(fontSize: 9, color: AppTheme.muted)),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                  ),
                ),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('知识点是否均衡', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Text('${balance['message'] ?? ''}', style: const TextStyle(color: AppTheme.muted, height: 1.45)),
                      if (suggestCode.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => _openKnowledge(suggestCode),
                          child: Text('去补 ${suggestLabel.isEmpty ? '这个知识点' : suggestLabel}'),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (knowledge.isEmpty)
                        const Text('还没有知识点练习记录。', style: TextStyle(color: AppTheme.muted))
                      else
                        ...knowledge.map((item) {
                          final total = _int(item['attempts']) + _int(item['formula_total']);
                          final status = '${item['status'] ?? ''}';
                          final tone = status == '需加强'
                              ? ChipTone.warn
                              : status == '较稳'
                                  ? ChipTone.ok
                                  : ChipTone.neutral;
                          return InkWell(
                            onTap: () => _openKnowledge('${item['code'] ?? ''}'),
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(child: Text('${item['label'] ?? item['code'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700))),
                                      StatusChip(label: '$status · $total 次', tone: tone),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '做题 ${_int(item['attempts'])} · 独立做对 ${_pct(item['question_rate'])} · 公式 ${_pct(item['formula_rate'])}',
                                    style: const TextStyle(color: AppTheme.muted, fontSize: 12),
                                  ),
                                  const SizedBox(height: 6),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(99),
                                    child: LinearProgressIndicator(
                                      value: total / peakPoint,
                                      minHeight: 8,
                                      backgroundColor: AppTheme.line,
                                      color: status == '需加强' ? AppTheme.gold : AppTheme.accent,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
                if (!thirdDone)
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('第三件可以自己选', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 6),
                        const Text('前两件按顺序完成。第三件从下面选一件。', style: TextStyle(color: AppTheme.muted, height: 1.45)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: choices.map((item) {
                            final id = '${item['id'] ?? ''}';
                            return ChoiceChip(
                              label: Text('${item['title'] ?? ''}'),
                              selected: id == '${plan?['choice'] ?? ''}',
                              onSelected: (_) => _choose(id),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                const Text('今天的 3 件事', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 8),
                ...tasks.map((task) {
                  final done = task['done'] == true;
                  return AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '第 ${task['order']} 件${done ? ' · 已完成' : ''}',
                          style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text('${task['title'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 6),
                        Text('${task['detail'] ?? ''}', style: const TextStyle(color: AppTheme.muted, height: 1.45)),
                        if (!done) ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            children: [
                              FilledButton(onPressed: () => _open(task), child: const Text('开始这一件')),
                              OutlinedButton(
                                onPressed: () async {
                                  await context.read<ApiClient>().post('/api/app/today/done', {'task_id': task['id']});
                                  await _load();
                                },
                                child: const Text('这项做完了'),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  );
                }),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StudentWeeklyPage())),
                      child: const Text('我的一周'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WrongBookPage())),
                      child: const Text('错题本'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WeeklyPage())),
                      child: const Text('家长周报'),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _stat(String label, String value) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, style: const TextStyle(color: AppTheme.muted, fontSize: 12)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(color: AppTheme.muted, fontSize: 12)),
      ],
    );
  }
}
