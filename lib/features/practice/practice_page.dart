import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../config/env.dart';
import '../../config/theme.dart';
import '../../core/api/api_client.dart';
import '../../ui/widgets.dart';
import '../question/katex_webview.dart';

class PracticePage extends StatefulWidget {
  const PracticePage({super.key, this.initialCode = '', this.autoStart = false, this.todayTaskId = ''});

  final String initialCode;
  final bool autoStart;
  final String todayTaskId;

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
  List<String> hints = [];
  bool hintDone = false;
  bool busy = false;
  String variantPicked = '';
  final blank = TextEditingController();
  final variantBlank = TextEditingController();
  final filterCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    blank.dispose();
    variantBlank.dispose();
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
  Map<String, dynamic> get coach => (session?['coach'] as Map?)?.cast<String, dynamic>() ?? {};
  String get phase => '${coach['phase'] ?? 'answering'}';
  bool get mastered => coach['mastered'] == true;
  Map<String, dynamic> get variant => (session?['variant'] as Map?)?.cast<String, dynamic>() ?? {};
  bool get variantChecked => variant['checked'] == true;
  bool get canNext => mastered || variantChecked;

  String _statusOf(Map<String, dynamic> data) {
    final nextCoach = (data['coach'] as Map?)?.cast<String, dynamic>() ?? {};
    final nextVariant = (data['variant'] as Map?)?.cast<String, dynamic>() ?? {};
    final nextHelp = (data['help'] as Map?)?.cast<String, dynamic>() ?? {};
    if ('${nextCoach['message'] ?? ''}'.isNotEmpty && '${nextCoach['phase'] ?? 'answering'}' != 'answering') {
      return '${nextCoach['message']}';
    }
    if (nextVariant['checked'] == true && '${nextCoach['message'] ?? ''}'.isNotEmpty) {
      return '${nextCoach['message']}';
    }
    final titles = ((nextHelp['formulas'] as List?) ?? [])
        .whereType<Map>()
        .map((item) => '${item['title'] ?? ''}')
        .where((title) => title.isNotEmpty)
        .join('、');
    if (data['formula_first'] == true || '${nextHelp['reason'] ?? ''}'.isNotEmpty || titles.isNotEmpty) {
      final reason = '${nextHelp['reason'] ?? data['message'] ?? '先确认这个知识点的公式，再做题。'}';
      return titles.isEmpty ? reason : '$reason 公式：$titles';
    }
    return '${nextCoach['message'] ?? data['message'] ?? '先自己做这一题。'}';
  }

  Widget _math(String source, {double minHeight = 36}) {
    if (source.trim().isEmpty) return const SizedBox.shrink();
    return KatexWebView(markdown: source, minHeight: minHeight);
  }

  Future<void> _load() async {
    final api = context.read<ApiClient>();
    try {
      final data = await api.get('/api/app/practice/knowledge-points');
      points = data['knowledge_points'] as List? ?? [];
      final prefs = await SharedPreferences.getInstance();
      final savedId = prefs.getString(_storeKey) ?? '';
      if (savedId.isNotEmpty && !widget.autoStart) {
        try {
          final resumed = await api.get('/api/app/practice/session/$savedId');
          if (resumed['ok'] == true && resumed['ended'] != true) {
            session = resumed;
            status = '已回到上次做到的题目。';
          }
        } catch (_) {}
      }
      if (session == null) status = '请选择一个知识点，然后开始本轮。';
      if (widget.initialCode.isNotEmpty) selected = widget.initialCode;
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
    if (widget.autoStart && selected.isNotEmpty && session == null && mounted) {
      await _start();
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
        hints = [];
        hintDone = false;
        blank.clear();
        status = data['ended'] == true
            ? '本轮结束。'
            : _statusOf(data);
        if (data['ended'] == true && widget.todayTaskId.isNotEmpty) {
          context.read<ApiClient>().post('/api/app/today/done', {'task_id': widget.todayTaskId}).catchError((_) => <String, dynamic>{});
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e.toString());
    }
  }

  Future<void> _submit() async {
    final id = '${session?['session_id'] ?? ''}';
    if (id.isEmpty || busy) return;
    final answer = options.isNotEmpty ? picked : blank.text;
    setState(() {
      busy = true;
      error = null;
      status = '正在提交…';
    });
    try {
      final data = await context.read<ApiClient>().post(
        '/api/app/practice/session/$id/submit',
        {'answer': answer},
      );
      if (!mounted) return;
      setState(() {
        session = data;
        explain = '';
        status = _statusOf(data);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _hint() async {
    final id = '${session?['session_id'] ?? ''}';
    if (id.isEmpty) return;
    try {
      final data = await context.read<ApiClient>().get('/api/app/practice/session/$id/explain');
      if (!mounted) return;
      final shown = (data['hints'] as List? ?? [data['hint'] ?? '']).map((item) => '$item').where((item) => item.trim().isNotEmpty).toList();
      setState(() {
        hints = shown;
        explain = shown.isEmpty ? '' : shown.last;
        hintDone = data['done'] == true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e.toString());
    }
  }

  Future<void> _apply(Map<String, dynamic> data) async {
    await _remember(data);
    if (!mounted) return;
    setState(() {
      session = data;
      status = _statusOf(data);
    });
  }

  Future<void> _variant() async {
    final id = '${session?['session_id'] ?? ''}';
    if (id.isEmpty || busy) return;
    setState(() {
      busy = true;
      status = '正在准备变式…';
    });
    try {
      final data = await context.read<ApiClient>().post('/api/app/practice/session/$id/variant');
      await _apply(data);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _checkVariant() async {
    final id = '${session?['session_id'] ?? ''}';
    if (id.isEmpty || busy) return;
    final opts = variant['options'] as List? ?? [];
    setState(() => busy = true);
    try {
      final data = await context.read<ApiClient>().post('/api/app/practice/session/$id/variant-check', {
        'answer': opts.isNotEmpty ? variantPicked : variantBlank.text,
      });
      await _apply(data);
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _next() async {
    final id = '${session?['session_id'] ?? ''}';
    if (id.isEmpty || busy) return;
    setState(() {
      busy = true;
      error = null;
      status = '正在读取下一题…';
    });
    try {
      final data = await context.read<ApiClient>().post('/api/app/practice/session/$id/next');
      await _remember(data);
      if (!mounted) return;
      setState(() {
        session = data;
        picked = '';
        explain = '';
        hints = [];
        hintDone = false;
        blank.clear();
        status = data['ended'] == true
            ? '本轮结束。可以再练一轮，或换一个知识点。'
            : _statusOf(data);
        variantPicked = '';
        variantBlank.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => busy = false);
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
      hints = [];
      hintDone = false;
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
                  '先选一个知识点。同一知识点先出基础题，独立做对后再出试卷难度的题。连续做错时会退回更基础的一题，并打开公式或课件。',
                  style: TextStyle(color: AppTheme.muted, height: 1.5),
                ),
                const SizedBox(height: 8),
                Text(error ?? status, style: TextStyle(color: error == null ? AppTheme.muted : AppTheme.danger)),
                const SizedBox(height: 12),
                if (session == null) _pickCard(),
                if (session != null && !ended && phase == 'answering') ...[
                  KnowledgeWarmupCard(help: (session?['help'] as Map?)?.cast<String, dynamic>() ?? {}),
                  const SizedBox(height: 12),
                ],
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
            '第 $currentNo / $total 题 · 已对 ${progress['correct_count'] ?? 0} 题${'${session?['difficulty'] ?? ''}'.isEmpty ? '' : ' · ${session!['difficulty']}'}',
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
              if (phase == 'answering') FilledButton(onPressed: busy ? null : _submit, child: Text(busy ? '提交中…' : '提交')),
              if (phase == 'answering')
                OutlinedButton(
                  onPressed: busy || hintDone ? null : _hint,
                  child: Text(hintDone ? '提示已看完' : (hints.isEmpty ? '看提示' : '再看下一步提示')),
                ),
              if ((phase == 'variant' || phase == 'stepping') && variant.isEmpty)
                FilledButton(onPressed: busy ? null : _variant, child: Text(phase == 'stepping' ? '对照完了，做变式' : '做变式')),
              if (canNext)
                FilledButton(
                  onPressed: busy ? null : _next,
                  child: Text(busy ? '读取中…' : (currentNo >= total ? '完成本轮' : '下一题')),
                ),
              OutlinedButton(onPressed: _finish, child: const Text('结束本轮')),
            ],
          ),
          ...hints.map((item) => Padding(padding: const EdgeInsets.only(top: 8), child: _math(item, minHeight: 36))),
          if (phase == 'stepping') ...[
            const SizedBox(height: 12),
            const Text('按步骤对照详解', style: TextStyle(fontWeight: FontWeight.w800)),
            ...(coach['steps'] as List? ?? []).asMap().entries.map((entry) {
              final step = (entry.value as Map).cast<String, dynamic>();
              final href = '${step['scene_href'] ?? ''}';
              final total = (coach['steps'] as List? ?? []).length;
              return Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${entry.key + 1} / $total · ${step['action'] ?? '这一步'}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    _math('${step['reveal'] ?? ''}', minHeight: 36),
                    if (href.isNotEmpty && !kIsWeb) ...[
                      const SizedBox(height: 8),
                      SizedBox(height: 240, child: _SceneFrame(url: '${AppEnv.apiBase}$href')),
                    ],
                  ],
                ),
              );
            }),
          ],
          if ((phase == 'variant' || variantChecked) && variant.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('变式', style: TextStyle(fontWeight: FontWeight.w800)),
            _math('${variant['stem_md'] ?? ''}', minHeight: 48),
            if ((variant['options'] as List? ?? []).isEmpty)
              TextField(
                controller: variantBlank,
                enabled: !variantChecked,
                decoration: const InputDecoration(hintText: '写下变式的结果'),
              )
            else
              ...(variant['options'] as List).map((raw) {
                final opt = (raw as Map).cast<String, dynamic>();
                final label = '${opt['label'] ?? ''}';
                final on = variantPicked == label;
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      alignment: Alignment.centerLeft,
                      backgroundColor: on ? const Color(0xFFE7F5EF) : null,
                    ),
                    onPressed: variantChecked ? null : () => setState(() => variantPicked = label),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('$label.  ', style: const TextStyle(fontWeight: FontWeight.w800)),
                        Expanded(child: _math('${opt['content_md'] ?? ''}')),
                      ],
                    ),
                  ),
                );
              }),
            if (!variantChecked) ...[
              const SizedBox(height: 8),
              FilledButton(onPressed: busy ? null : _checkVariant, child: const Text('提交变式')),
            ],
            if (variantChecked) ...[
              const SizedBox(height: 12),
              const Text('变式答案', style: TextStyle(fontWeight: FontWeight.w800)),
              _math('${variant['answer'] ?? '本题暂无答案。'}', minHeight: 36),
              const SizedBox(height: 8),
              const Text('分析', style: TextStyle(fontWeight: FontWeight.w800)),
              _math('${variant['analysis_md'] ?? '本题暂无分析。'}', minHeight: 36),
              const SizedBox(height: 8),
              const Text('详解', style: TextStyle(fontWeight: FontWeight.w800)),
              _math('${variant['solution_md'] ?? '本题暂无详解。'}', minHeight: 36),
            ],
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

class _SceneFrame extends StatefulWidget {
  const _SceneFrame({required this.url});
  final String url;

  @override
  State<_SceneFrame> createState() => _SceneFrameState();
}

class _SceneFrameState extends State<_SceneFrame> {
  late final WebViewController _controller;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadRequest(Uri.parse(widget.url));
  }

  @override
  Widget build(BuildContext context) {
    return WebViewWidget(controller: _controller);
  }
}
