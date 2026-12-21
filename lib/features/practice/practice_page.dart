import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/theme.dart';
import '../../core/api/api_client.dart';
import '../../ui/widgets.dart';
import '../question/katex_html.dart';
import '../question/katex_webview.dart';

class PracticePage extends StatefulWidget {
  const PracticePage({super.key});

  @override
  State<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends State<PracticePage> {
  static const _storeKey = 'knowledge-practice-session';

  bool loading = true;
  String? error;
  String status = '正在读取知识点…';
  List<dynamic> points = [];
  String selected = '';
  String filter = '';
  String semester = '';
  Map<String, dynamic>? session;
  String picked = '';
  String explain = '';
  final blank = TextEditingController();
  final filterCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    blank.dispose();
    filterCtrl.dispose();
    super.dispose();
  }

  Map<String, dynamic> get question =>
      (session?['question'] as Map?)?.cast<String, dynamic>() ?? {};
  List<dynamic> get options => question['options'] as List? ?? [];
  Map<String, dynamic> get progress =>
      (session?['progress'] as Map?)?.cast<String, dynamic>() ?? {};
  bool get submitted => progress['submitted'] == true;
  bool get ended => session?['ended'] == true;

  Widget _math(String source, {double minHeight = 36}) {
    if (source.trim().isEmpty) return const SizedBox.shrink();
    return KatexWebView(html: markdownHtml(source), minHeight: minHeight);
  }

  Future<void> _load() async {
    final api = context.read<ApiClient>();
    try {
      final data = await api.get('/api/app/practice/knowledge-points');
      points = data['knowledge_points'] as List? ?? [];
      final prefs = await SharedPreferences.getInstance();
      final savedId = prefs.getString(_storeKey) ?? '';
      if (savedId.isNotEmpty) {
        try {
          final resumed = await api.get('/api/app/practice/session/$savedId');
          if (resumed['ok'] == true && resumed['ended'] != true) {
            session = resumed;
            status = '已回到上次做到的题目。';
          }
        } catch (_) {}
      }
      if (session == null) status = '请选择一个知识点，然后开始本轮。';
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  List<Map<String, dynamic>> get visiblePoints {
    final q = filter.trim();
    return points.whereType<Map>().map((raw) => raw.cast<String, dynamic>()).where((item) {
      if (semester.isNotEmpty && '${item['semester'] ?? ''}' != semester) return false;
      if (q.isEmpty) return true;
      final blob = [
        item['code'],
        item['description'],
        item['major_category'],
        item['minor_category'],
        item['semester'],
      ].join(' ');
      return blob.contains(q);
    }).toList();
  }

  List<String> get semesters {
    final seen = <String>{};
    for (final raw in points) {
      final value = '${(raw as Map)['semester'] ?? ''}';
      if (value.isNotEmpty) seen.add(value);
    }
    return seen.toList();
  }

  Future<void> _remember(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    final id = '${data['session_id'] ?? ''}';
    if (id.isEmpty) {
      await prefs.remove(_storeKey);
    } else {
      await prefs.setString(_storeKey, id);
    }
  }

  Future<void> _start() async {
    if (selected.isEmpty) {
      setState(() => status = '请先选择一个知识点。');
      return;
    }
    setState(() {
      error = null;
      status = '正在生成本轮题目…';
    });
    try {
      final data = await context.read<ApiClient>().post('/api/app/practice/start', {
        'code': selected,
        'session_id': '',
      });
      await _remember(data);
      if (!mounted) return;
      setState(() {
        session = data;
        picked = '';
        explain = '';
        blank.clear();
        status = data['ended'] == true ? '本轮结束。' : '先做这一题，提交后再选择是否进入下一题。';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e.toString());
    }
  }

  Future<void> _submit() async {
    final id = '${session?['session_id'] ?? ''}';
    if (id.isEmpty) return;
    final answer = options.isNotEmpty ? picked : blank.text;
    try {
      final data = await context.read<ApiClient>().post(
        '/api/app/practice/session/$id/submit',
        {'answer': answer},
      );
      final result = data['result'] as Map? ?? data['last_result'] as Map? ?? {};
      if (!mounted) return;
      setState(() {
        session = data;
        explain = '';
        status = result['correct'] == true ? '这一题对了。' : '这一题还不对。可以看提示或详解，再决定是否进入下一题。';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e.toString());
    }
  }

  Future<void> _explain({required bool full}) async {
    final id = '${session?['session_id'] ?? ''}';
    if (id.isEmpty) return;
    try {
      final data = await context.read<ApiClient>().get('/api/app/practice/session/$id/explain');
      final parts = <String>[];
      if (!full) {
        parts.add('${data['hint'] ?? ''}');
      } else {
        if ('${data['answer_md'] ?? ''}'.trim().isNotEmpty) parts.add('答案：${data['answer_md']}');
        if ('${data['analysis_md'] ?? ''}'.trim().isNotEmpty) parts.add('${data['analysis_md']}');
        if ('${data['solution_md'] ?? ''}'.trim().isNotEmpty) parts.add('${data['solution_md']}');
      }
      if (!mounted) return;
      setState(() => explain = parts.where((item) => item.trim().isNotEmpty).join('\n\n'));
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e.toString());
    }
  }

  Future<void> _next() async {
    final id = '${session?['session_id'] ?? ''}';
    if (id.isEmpty) return;
    try {
      final data = await context.read<ApiClient>().post('/api/app/practice/session/$id/next');
      await _remember(data);
      if (!mounted) return;
      setState(() {
        session = data;
        picked = '';
        explain = '';
        blank.clear();
        status = data['ended'] == true ? '本轮结束。可以再练一轮，或换一个知识点。' : '先做这一题，提交后再选择是否进入下一题。';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e.toString());
    }
  }

  Future<void> _finish() async {
    final id = '${session?['session_id'] ?? ''}';
    if (id.isEmpty) return;
    try {
      final data = await context.read<ApiClient>().post('/api/app/practice/session/$id/finish');
      if (!mounted) return;
      setState(() {
        session = data;
        status = '本轮结束。可以再练一轮，或换一个知识点。';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e.toString());
    }
  }

  void _backToPick() {
    setState(() {
      session = null;
      picked = '';
      explain = '';
      blank.clear();
      status = '请选择一个知识点，然后开始本轮。';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('知识点专项训练')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                const Text(
                  '先选一个知识点。系统会打乱该知识点下的题目，一次只出一道。做完后由你决定是否进入下一题。',
                  style: TextStyle(color: AppTheme.muted, height: 1.5),
                ),
                const SizedBox(height: 8),
                Text(error ?? status, style: TextStyle(color: error == null ? AppTheme.muted : AppTheme.danger)),
                const SizedBox(height: 12),
                if (session == null) _pickCard(),
                if (session != null && !ended) _quizCard(),
                if (session != null && ended) _doneCard(),
              ],
            ),
    );
  }

  Widget _pickCard() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('选择知识点', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          TextField(
            controller: filterCtrl,
            decoration: const InputDecoration(hintText: '搜索编号、名称、大类或小类'),
            onChanged: (value) => setState(() => filter = value),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            key: ValueKey(semester),
            initialValue: semester,
            items: [
              const DropdownMenuItem(value: '', child: Text('全部学期')),
              ...semesters.map((item) => DropdownMenuItem(value: item, child: Text(item))),
            ],
            onChanged: (value) => setState(() => semester = value ?? ''),
          ),
          const SizedBox(height: 8),
          ...visiblePoints.map((item) {
            final code = '${item['code'] ?? ''}';
            final on = selected == code;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  backgroundColor: on ? const Color(0xFFE7F5EF) : null,
                ),
                onPressed: () => setState(() => selected = code),
                child: Text('$code  ${item['description'] ?? ''}  ·  ${item['question_count'] ?? 0} 题'),
              ),
            );
          }),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: selected.isEmpty ? null : _start,
            child: const Text('开始本轮'),
          ),
        ],
      ),
    );
  }

  Widget _quizCard() {
    final knowledge = (session?['knowledge'] as Map?)?.cast<String, dynamic>() ?? {};
    final currentNo = progress['current_no'] ?? 0;
    final total = progress['total'] ?? 0;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '第 $currentNo / $total 题 · 已对 ${progress['correct_count'] ?? 0} 题',
            style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text('${knowledge['code'] ?? ''}  ${knowledge['description'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          _math('${question['stem_md'] ?? ''}', minHeight: 48),
          const SizedBox(height: 8),
          if (options.isNotEmpty)
            ...options.map((raw) {
              final opt = (raw as Map).cast<String, dynamic>();
              final label = '${opt['label'] ?? ''}';
              final on = picked == label;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    backgroundColor: on ? const Color(0xFFE7F5EF) : null,
                  ),
                  onPressed: submitted ? null : () => setState(() => picked = label),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$label.  ', style: const TextStyle(fontWeight: FontWeight.w800)),
                      Expanded(child: _math('${opt['content_md'] ?? ''}')),
                    ],
                  ),
                ),
              );
            })
          else
            TextField(
              controller: blank,
              enabled: !submitted,
              decoration: const InputDecoration(hintText: '写下这一题的结果'),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!submitted) FilledButton(onPressed: _submit, child: const Text('提交')),
              if (submitted) OutlinedButton(onPressed: () => _explain(full: false), child: const Text('看提示')),
              if (submitted) OutlinedButton(onPressed: () => _explain(full: true), child: const Text('查看详解')),
              if (submitted)
                FilledButton(
                  onPressed: _next,
                  child: Text(currentNo >= total ? '完成本轮' : '下一题'),
                ),
              OutlinedButton(onPressed: _finish, child: const Text('结束本轮')),
            ],
          ),
          if (explain.isNotEmpty) ...[
            const SizedBox(height: 8),
            _math(explain, minHeight: 48),
          ],
        ],
      ),
    );
  }

  Widget _doneCard() {
    final summary = (session?['summary'] as Map?)?.cast<String, dynamic>() ?? {};
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('本轮结束', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text('本轮做了 ${summary['answered'] ?? 0} 题，对了 ${summary['correct_count'] ?? 0} 题。'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(onPressed: _start, child: const Text('再练一轮')),
              OutlinedButton(onPressed: _backToPick, child: const Text('换知识点')),
            ],
          ),
        ],
      ),
    );
  }
}
