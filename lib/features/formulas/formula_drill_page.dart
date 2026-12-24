import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/theme.dart';
import '../../core/api/api_client.dart';
import '../../ui/widgets.dart';
import '../daily/daily_page.dart';
import '../question/katex_webview.dart';

enum FormulaDrillKind { daily, match }

class FormulaDailyPage extends StatelessWidget {
  const FormulaDailyPage({
    super.key,
    this.initialCodes = const [],
    this.initialType = 'choice',
    this.initialCount,
    this.autoStart = false,
    this.todayTaskId = '',
  });

  final List<String> initialCodes;
  final String initialType;
  final int? initialCount;
  final bool autoStart;
  final String todayTaskId;

  @override
  Widget build(BuildContext context) => FormulaDrillPage(
        kind: FormulaDrillKind.daily,
        initialCodes: initialCodes,
        initialType: initialType,
        initialCount: initialCount,
        autoStart: autoStart,
        todayTaskId: todayTaskId,
      );
}

class FormulaMatchPage extends StatelessWidget {
  const FormulaMatchPage({super.key});

  @override
  Widget build(BuildContext context) => const FormulaDrillPage(kind: FormulaDrillKind.match);
}

class FormulaDrillPage extends StatefulWidget {
  const FormulaDrillPage({
    super.key,
    required this.kind,
    this.initialCodes = const [],
    this.initialType = 'choice',
    this.initialCount,
    this.autoStart = false,
    this.todayTaskId = '',
  });

  final FormulaDrillKind kind;
  final List<String> initialCodes;
  final String initialType;
  final int? initialCount;
  final bool autoStart;
  final String todayTaskId;

  @override
  State<FormulaDrillPage> createState() => _FormulaDrillPageState();
}

class _FormulaDrillPageState extends State<FormulaDrillPage> {
  bool loading = true;
  String? error;
  String status = '正在准备…';
  String questionType = 'choice';
  String semester = '';
  String selectedCode = '';
  final selectedCodes = <String>{};
  int chosenCount = 5;
  final countCtrl = TextEditingController(text: '5');
  final filterCtrl = TextEditingController();
  List<dynamic> semesters = [];
  List<dynamic> points = [];
  List<dynamic> weakPoints = [];
  Map<String, dynamic>? drill;
  String picked = '';
  String savedSession = '';

  bool get isDaily => widget.kind == FormulaDrillKind.daily;
  String get storeKey => isDaily ? 'formula-daily-session' : 'formula-match-session';
  String get apiRoot => isDaily ? '/api/app/formula-daily' : '/api/app/formula-match';
  String get title => isDaily ? '每日背公式' : '知识点对应公式';
  bool get picking => drill == null;
  bool get ended => drill?['ended'] == true;
  bool get dictation => drill?['question_type'] == 'dictation';
  Map<String, dynamic> get prompt => (drill?['prompt'] as Map?)?.cast<String, dynamic>() ?? {};
  Map<String, dynamic> get progress => (drill?['progress'] as Map?)?.cast<String, dynamic>() ?? {};
  Map<String, dynamic> get reveal => (drill?['reveal'] as Map?)?.cast<String, dynamic>() ?? {};
  List<dynamic> get options => drill?['options'] as List? ?? [];
  String get sessionId => '${drill?['session_id'] ?? ''}';
  String? get cssUrl => drill?['katex'] is Map ? (drill!['katex'] as Map)['css_url'] as String? : null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    countCtrl.dispose();
    filterCtrl.dispose();
    super.dispose();
  }

  String _displayLatex(String latex) {
    final value = latex.trim();
    if (value.isEmpty) return '';
    if (value.startsWith(r'$$') || value.startsWith(r'$')) return value;
    return '\$\$$value\$\$';
  }

  Widget _math(String latex, {double minHeight = 48}) {
    final source = _displayLatex(latex);
    if (source.isEmpty) return const SizedBox.shrink();
    return KatexWebView(markdown: source, cssUrl: cssUrl, minHeight: minHeight);
  }

  Future<void> _saveSession(String id) async {
    final prefs = await SharedPreferences.getInstance();
    savedSession = id;
    if (id.isEmpty) {
      await prefs.remove(storeKey);
    } else {
      await prefs.setString(storeKey, id);
    }
  }

  Future<void> _loadWeak() async {
    final data = await context.read<ApiClient>().get('/api/app/formula-memory');
    weakPoints = data['weak_points'] as List? ?? [];
  }

  Future<void> _load() async {
    final api = context.read<ApiClient>();
    try {
      if (isDaily) {
        final semesterData = await api.get('/api/app/formula-daily/semesters');
        semesters = semesterData['semesters'] as List? ?? [];
        await _loadDailyPoints();
      } else {
        final pointData = await api.get('/api/app/formula-match/knowledge-points');
        points = pointData['knowledge_points'] as List? ?? [];
      }
      await _loadWeak();
      final prefs = await SharedPreferences.getInstance();
      savedSession = prefs.getString(storeKey) ?? '';
      if (widget.initialType.isNotEmpty) questionType = widget.initialType;
      if (widget.initialCount != null) {
        chosenCount = widget.initialCount!;
        countCtrl.text = '${widget.initialCount}';
      }
      if (widget.initialCodes.isNotEmpty) {
        selectedCodes
          ..clear()
          ..addAll(widget.initialCodes);
        selectedCode = widget.initialCodes.first;
      }
      status = isDaily ? '先选择学期、知识点和题型，再选择今天要背几条。' : '请选择一个有公式的知识点和题型。';
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
    if (widget.autoStart && mounted) await _start();
  }

  Future<void> _loadDailyPoints() async {
    final query = semester.isEmpty ? '' : '?semester=${Uri.encodeQueryComponent(semester)}';
    final data = await context.read<ApiClient>().get('/api/app/formula-daily/knowledge-points$query');
    points = data['knowledge_points'] as List? ?? [];
    selectedCodes.clear();
  }

  void _apply(Map<String, dynamic> data) {
    drill = data;
    picked = '';
    status = '${data['message'] ?? prompt['ask'] ?? status}';
  }

  Future<void> _resume() async {
    if (savedSession.isEmpty) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final data = await context.read<ApiClient>().get('$apiRoot?session_id=${Uri.encodeQueryComponent(savedSession)}');
      if (data['ended'] == true) {
        await _saveSession('');
        status = '上次的练习已经结束，请重新选择。';
      } else {
        _apply(data);
      }
    } catch (e) {
      await _saveSession('');
      error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _start() async {
    setState(() {
      loading = true;
      error = null;
      status = '正在准备公式…';
    });
    try {
      final body = isDaily
          ? {
              'count': int.tryParse(countCtrl.text.trim()) ?? chosenCount,
              'semester': semester,
              'knowledge_codes': selectedCodes.toList(),
              'question_type': questionType,
            }
          : {
              'code': selectedCode,
              'question_type': questionType,
            };
      final data = await context.read<ApiClient>().post('$apiRoot/start', body);
      if ('${data['session_id'] ?? ''}'.isNotEmpty) await _saveSession('${data['session_id']}');
      setState(() => _apply(data));
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _post(String action, [Map<String, dynamic>? extra]) async {
    try {
      final data = await context.read<ApiClient>().post('$apiRoot/$action', {
        'session_id': sessionId,
        ...?extra,
      });
      setState(() => _apply(data));
      if (data['ended'] == true) {
        await _loadWeak();
        if (widget.todayTaskId.isNotEmpty && mounted) {
          await context.read<ApiClient>().post('/api/app/today/done', {'task_id': widget.todayTaskId});
        }
      }
    } catch (e) {
      setState(() => status = e.toString());
    }
  }

  Future<void> _openFollowUp(Map<String, dynamic> follow) async {
    final questionId = '${follow['question_id'] ?? ''}';
    final code = '${follow['knowledge_code'] ?? ''}';
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DailyPage(
          initialCount: 1,
          questionIds: questionId.isEmpty ? const [] : [questionId],
          knowledgeCode: questionId.isEmpty ? code : '',
          title: '公式小题',
        ),
      ),
    );
  }

  Future<void> _again() async {
    await _saveSession('');
    setState(() {
      drill = null;
      picked = '';
      status = isDaily ? '再选一次学期、知识点和今天要背的数量。' : '请选择一个有公式的知识点和题型。';
    });
    await _loadWeak();
    if (mounted) setState(() {});
  }

  List<Map<String, dynamic>> get visiblePoints {
    final q = filterCtrl.text.trim();
    return points.map((raw) => (raw as Map).cast<String, dynamic>()).where((item) {
      if (!isDaily && semester.isNotEmpty && '${item['semester'] ?? ''}' != semester) return false;
      final blob = [item['code'], item['minor_category'], item['major_category'], item['semester']].join(' ');
      return q.isEmpty || blob.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                Text(
                  isDaily
                      ? '先选择学期、知识点和题型，再选择今天要背几条。选择题从选项里选出正确写法；默写公式则先在纸上默写，显示答案后自行勾选是否正确。'
                      : '先选一个知识点和题型。选择题给出公式的文字信息，你从多个公式里选出正确写法；默写公式则先在纸上默写，显示答案后自行勾选是否正确。',
                  style: const TextStyle(color: AppTheme.muted, height: 1.5),
                ),
                const SizedBox(height: 8),
                Text(error ?? status, style: TextStyle(color: error == null ? AppTheme.muted : AppTheme.danger)),
                if (picking || ended) ...[
                  const SizedBox(height: 12),
                  _weakCard(),
                ],
                if (picking) ...[
                  const SizedBox(height: 12),
                  _pickerCard(),
                ],
                if (!picking && !ended) ...[
                  const SizedBox(height: 12),
                  _quizCard(),
                ],
                if (ended)
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('这一轮 ${progress['total'] ?? drill?['summary']?['total'] ?? ''} 条公式都完成了。', style: const TextStyle(fontWeight: FontWeight.w800)),
                        if ((drill?['follow_up'] as Map?) != null) ...[
                          const SizedBox(height: 8),
                          Text('${(drill!['follow_up'] as Map)['text'] ?? '公式对上了。接着用这条公式做 1 道小题。'}'),
                          const SizedBox(height: 8),
                          FilledButton(
                            onPressed: () => _openFollowUp((drill!['follow_up'] as Map).cast<String, dynamic>()),
                            child: const Text('接着做 1 道小题'),
                          ),
                        ],
                        const SizedBox(height: 12),
                        FilledButton(onPressed: _again, child: Text(isDaily ? '再选学期、知识点和数量' : '换知识点')),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _weakCard() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('公式记忆薄弱的知识点', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (weakPoints.isEmpty)
            const Text('完成默写并勾选后，这里会列出记忆薄弱的知识点。', style: TextStyle(color: AppTheme.muted))
          else
            ...weakPoints.map((raw) {
              final item = (raw as Map).cast<String, dynamic>();
              return Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('${item['label'] ?? item['code']} · 默写 ${item['total'] ?? 0} 次，不正确 ${item['incorrect'] ?? 0} 次'),
              );
            }),
        ],
      ),
    );
  }

  Widget _pickerCard() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('选择题型', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(label: const Text('选择题'), selected: questionType == 'choice', onSelected: (_) => setState(() => questionType = 'choice')),
              ChoiceChip(label: const Text('默写公式'), selected: questionType == 'dictation', onSelected: (_) => setState(() => questionType = 'dictation')),
            ],
          ),
          if (isDaily) ...[
            const SizedBox(height: 16),
            const Text('选择学期', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('全部学期'),
                  selected: semester.isEmpty,
                  onSelected: (_) async {
                    setState(() => semester = '');
                    try {
                      await _loadDailyPoints();
                    } catch (e) {
                      error = e.toString();
                    }
                    if (mounted) setState(() {});
                  },
                ),
                ...semesters.map((raw) {
                  final item = (raw as Map).cast<String, dynamic>();
                  final name = '${item['semester'] ?? ''}';
                  return ChoiceChip(
                    label: Text('$name（${item['count'] ?? 0}）'),
                    selected: semester == name,
                    onSelected: (_) async {
                      setState(() => semester = name);
                      try {
                        await _loadDailyPoints();
                      } catch (e) {
                        error = e.toString();
                      }
                      if (mounted) setState(() {});
                    },
                  );
                }),
              ],
            ),
          ] else ...[
            const SizedBox(height: 16),
            TextField(
              controller: filterCtrl,
              decoration: const InputDecoration(hintText: '搜索编号、名称或知识范畴'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              key: ValueKey(semester),
              initialValue: semester,
              items: [
                const DropdownMenuItem(value: '', child: Text('全部学期')),
                ...{
                  for (final raw in points) '${(raw as Map)['semester'] ?? ''}': true,
                }.keys.where((item) => item.isNotEmpty).map((name) => DropdownMenuItem(value: name, child: Text(name))),
              ],
              onChanged: (value) => setState(() => semester = value ?? ''),
            ),
          ],
          const SizedBox(height: 16),
          Text(isDaily ? '选择知识点' : '选择知识点', style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (isDaily)
            ChoiceChip(
              label: Text(semester.isEmpty ? '全部知识点' : '该学期全部知识点'),
              selected: selectedCodes.isEmpty,
              onSelected: (_) => setState(selectedCodes.clear),
            ),
          ...visiblePoints.map((item) {
            final code = '${item['code'] ?? ''}';
            final selected = isDaily ? selectedCodes.contains(code) : selectedCode == code;
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ChoiceChip(
                label: Text('$code ${item['minor_category'] ?? item['description'] ?? ''}（${item['formula_count'] ?? 0}）'),
                selected: selected,
                onSelected: (_) => setState(() {
                  if (isDaily) {
                    if (selectedCodes.contains(code)) {
                      selectedCodes.remove(code);
                    } else {
                      selectedCodes.add(code);
                    }
                  } else {
                    selectedCode = code;
                  }
                }),
              ),
            );
          }),
          if (isDaily) ...[
            const SizedBox(height: 16),
            const Text('选择公式数量', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [3, 5, 10].map((count) {
                return ChoiceChip(
                  label: Text('$count 条'),
                  selected: chosenCount == count,
                  onSelected: (_) => setState(() {
                    chosenCount = count;
                    countCtrl.text = '$count';
                  }),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: countCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: '自己填 1 到 20 条'),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton(
            onPressed: (!isDaily && selectedCode.isEmpty) ? null : _start,
            child: const Text('开始'),
          ),
          if (savedSession.isNotEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _resume, child: const Text('继续上次的练习')),
          ],
        ],
      ),
    );
  }

  Widget _quizCard() {
    final currentNo = progress['current_no'] ?? 1;
    final total = progress['total'] ?? 1;
    final mastered = progress['mastered'] == true;
    final revealed = progress['revealed'] == true;
    final checked = progress['checked'] == true;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              if ('${drill?['semester'] ?? ''}'.isNotEmpty) '${drill?['semester']}',
              if ('${drill?['knowledge_scope'] ?? ''}'.isNotEmpty) '${drill?['knowledge_scope']}',
              '第 $currentNo / $total 条',
            ].join(' · '),
            style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text('${prompt['knowledge_label'] ?? ''} · ${prompt['title'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 6),
          Text('${prompt['ask'] ?? ''}', style: const TextStyle(color: AppTheme.muted, height: 1.45)),
          if (!dictation)
            ...options.map((raw) {
              final opt = (raw as Map).cast<String, dynamic>();
              final id = '${opt['id'] ?? ''}';
              final on = picked == id;
              final good = reveal['correct_id'] == id && mastered;
              return Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Material(
                  color: good ? AppTheme.successSoft : (on ? AppTheme.accentSoft : const Color(0xFFF8FBFA)),
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: mastered ? null : () => setState(() => picked = id),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('$id.', style: const TextStyle(fontWeight: FontWeight.w800)),
                          _math('${opt['formula_latex'] ?? ''}'),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          if ('${reveal['formula_latex'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('正确公式：', style: TextStyle(fontWeight: FontWeight.w700)),
            _math('${reveal['formula_latex']}'),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!dictation && !mastered) OutlinedButton(onPressed: () => _post('hint'), child: const Text('看提示')),
              if (!dictation && !mastered)
                FilledButton(
                  onPressed: () {
                    if (picked.isEmpty) {
                      setState(() => status = '先选一条公式。');
                      return;
                    }
                    _post('check', {'option_id': picked});
                  },
                  child: const Text('提交'),
                ),
              if (dictation && !revealed) FilledButton(onPressed: () => _post('show-answer'), child: const Text('显示答案')),
              if (dictation && revealed && !checked) FilledButton(onPressed: () => _post('self-check', {'self_correct': true}), child: const Text('默写正确')),
              if (dictation && revealed && !checked) OutlinedButton(onPressed: () => _post('self-check', {'self_correct': false}), child: const Text('默写不正确')),
              if (mastered) FilledButton(onPressed: () => _post('next'), child: Text(currentNo >= total ? '完成本轮' : '下一条')),
              if (mastered && (drill?['follow_up'] as Map?) != null)
                FilledButton(
                  onPressed: () => _openFollowUp((drill!['follow_up'] as Map).cast<String, dynamic>()),
                  child: const Text('接着做 1 道小题'),
                ),
              OutlinedButton(onPressed: _again, child: Text(isDaily ? '重新选择范围' : '结束本轮')),
            ],
          ),
        ],
      ),
    );
  }
}
