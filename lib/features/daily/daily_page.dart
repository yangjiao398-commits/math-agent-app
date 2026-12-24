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

class DailyPage extends StatefulWidget {
  const DailyPage({
    super.key,
    this.initialCount,
    this.questionIds = const [],
    this.reviewItemId = '',
    this.knowledgeCode = '',
    this.todayTaskId = '',
    this.title = '每日一题',
  });

  final int? initialCount;
  final List<String> questionIds;
  final String reviewItemId;
  final String knowledgeCode;
  final String todayTaskId;
  final String title;

  @override
  State<DailyPage> createState() => _DailyPageState();
}

class _DailyPageState extends State<DailyPage> {
  static const _storeKey = 'daily-practice-session';

  bool loading = true;
  String? error;
  String status = '正在准备…';
  Map<String, dynamic>? daily;
  bool variantReady = false;
  String hint = '';
  List<String> hints = [];
  bool hintDone = false;
  String picked = '';
  String variantPicked = '';
  int chosenCount = 5;
  final blank = TextEditingController();
  final variantBlank = TextEditingController();
  final countCtrl = TextEditingController(text: '5');
  Map<String, dynamic>? variant;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    blank.dispose();
    variantBlank.dispose();
    countCtrl.dispose();
    super.dispose();
  }

  bool get needCount => daily == null || daily?['need_count'] == true || (daily?['question'] == null && daily?['ended'] != true);
  bool get ended => daily?['ended'] == true;
  Map<String, dynamic> get question => (daily?['question'] as Map?)?.cast<String, dynamic>() ?? {};
  List<dynamic> get options => question['options'] as List? ?? [];
  String? get cssUrl => daily?['katex'] is Map ? (daily!['katex'] as Map)['css_url'] as String? : null;
  Map<String, dynamic> get progress => (daily?['progress'] as Map?)?.cast<String, dynamic>() ?? {};
  Map<String, dynamic> get coach => (daily?['coach'] as Map?)?.cast<String, dynamic>() ?? {};
  String get phase => '${coach['phase'] ?? 'answering'}';
  bool get mastered => coach['mastered'] == true;
  bool get variantChecked => variant?['checked'] == true;
  bool get canNext => mastered || variantChecked;
  String get sessionId => '${daily?['session_id'] ?? ''}';

  Widget _math(String source, {double minHeight = 36}) {
    if (source.trim().isEmpty) return const SizedBox.shrink();
    return KatexWebView(markdown: source, cssUrl: cssUrl, minHeight: minHeight);
  }

  String _answerOf(List<dynamic> opts, String choice, TextEditingController field) {
    if (opts.isNotEmpty) return choice;
    return field.text;
  }

  Future<void> _saveSession(String id) async {
    final prefs = await SharedPreferences.getInstance();
    if (id.isEmpty) {
      await prefs.remove(_storeKey);
    } else {
      await prefs.setString(_storeKey, id);
    }
  }

  void _resetQuestionUi() {
    variantReady = false;
    hint = '';
    hints = [];
    hintDone = false;
    picked = '';
    variantPicked = '';
    blank.clear();
    variantBlank.clear();
    variant = null;
  }

  void _applyDaily(Map<String, dynamic> data) {
    daily = data;
    _resetQuestionUi();
    if (data['variant'] is Map) {
      variant = (data['variant'] as Map).cast<String, dynamic>();
      variantReady = variant?['supported'] == true;
    }
    final reason = data['reason'] == 'recent_miss' ? '按最近错过的知识点选出。' : '按今天的日期从已标注知识点的题目里选出。';
    final help = (data['help'] as Map?)?.cast<String, dynamic>() ?? {};
    if (data['ended'] == true) {
      status = '本轮完成。';
      if (widget.todayTaskId.isNotEmpty) {
        context.read<ApiClient>().post('/api/app/today/done', {'task_id': widget.todayTaskId}).catchError((_) => <String, dynamic>{});
      }
    } else if (variantChecked && ((data['coach'] as Map?)?['message'] ?? '').toString().isNotEmpty) {
      status = '${(data['coach'] as Map)['message']}';
    } else if ((help['reason'] ?? '').toString().isNotEmpty) {
      status = '${help['reason']}';
    } else if (data['need_count'] == true || data['question'] == null) {
      status = '${data['message'] ?? '先选择这次要做几道题。'}';
    } else {
      status = '${(data['coach'] as Map?)?['message'] ?? data['message'] ?? '${data['day'] ?? ''} · $reason'}';
    }
  }

  Future<void> _load() async {
    final api = context.read<ApiClient>();
    try {
      if (widget.questionIds.isNotEmpty || widget.initialCount != null || widget.knowledgeCode.isNotEmpty) {
        if (widget.initialCount != null) {
          chosenCount = widget.initialCount!;
          countCtrl.text = '${widget.initialCount}';
        }
        await _start();
        return;
      }
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_storeKey) ?? '';
      final path = saved.isEmpty ? '/api/app/daily' : '/api/app/daily?session_id=${Uri.encodeQueryComponent(saved)}';
      final data = await api.get(path);
      if (data['ok'] != true) {
        error = '${data['message'] ?? '今日题目没有准备好'}';
      } else {
        if (saved.isNotEmpty && data['need_count'] == true) await _saveSession('');
        if ('${data['session_id'] ?? ''}'.isNotEmpty) await _saveSession('${data['session_id']}');
        _applyDaily(data);
      }
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _takeCoach(Map data) {
    final next = Map<String, dynamic>.from(daily ?? {});
    if (data['coach'] is Map) next['coach'] = data['coach'];
    if (data['progress'] is Map) next['progress'] = data['progress'];
    if (data['variant'] is Map) {
      variant = (data['variant'] as Map).cast<String, dynamic>();
      variantReady = variant?['supported'] == true;
      next['variant'] = data['variant'];
    }
    daily = next;
    status = '${(data['coach'] as Map?)?['message'] ?? status}';
  }

  Future<void> _start({bool resume = false}) async {
    setState(() {
      loading = true;
      error = null;
      status = '正在准备题目…';
    });
    try {
      final api = context.read<ApiClient>();
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_storeKey) ?? '';
      final count = int.tryParse(countCtrl.text.trim()) ?? chosenCount;
      final data = await api.post('/api/app/daily/start', {
        'count': widget.questionIds.isNotEmpty ? widget.questionIds.length : count,
        'session_id': resume ? saved : '',
        'question_ids': widget.questionIds,
        'review_item_id': widget.reviewItemId,
        'knowledge_code': widget.knowledgeCode,
      });
      if ('${data['session_id'] ?? ''}'.isNotEmpty) await _saveSession('${data['session_id']}');
      setState(() => _applyDaily(data));
    } catch (e) {
      setState(() => error = e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _hint() async {
    try {
      final data = await context.read<ApiClient>().get(
        '/api/app/daily/hint?session_id=${Uri.encodeQueryComponent(sessionId)}&question_id=${Uri.encodeQueryComponent('${question['id']}')}',
      );
      final shown = (data['hints'] as List? ?? [data['hint'] ?? '']).map((item) => '$item').where((item) => item.trim().isNotEmpty).toList();
      setState(() {
        hints = shown;
        hint = shown.isEmpty ? '' : shown.last;
        hintDone = data['done'] == true;
      });
    } catch (e) {
      setState(() => status = e.toString());
    }
  }

  Future<void> _check() async {
    try {
      final data = await context.read<ApiClient>().post('/api/app/daily/check', {
        'session_id': sessionId,
        'question_id': question['id'],
        'answer': _answerOf(options, picked, blank),
      });
      setState(() => _takeCoach(data));
    } catch (e) {
      setState(() => status = e.toString());
    }
  }

  Future<void> _variant() async {
    setState(() => status = '正在换数字…');
    try {
      final data = await context.read<ApiClient>().post('/api/app/daily/variant', {
        'session_id': sessionId,
        'question_id': question['id'],
      });
      if (data['supported'] != true) {
        setState(() {
          _takeCoach(data);
          status = '${data['message'] ?? '这道题暂时换不出新数字'}。原题已经做完。';
        });
        return;
      }
      setState(() {
        variant = data;
        variantReady = true;
        final next = Map<String, dynamic>.from(daily ?? {});
        final current = Map<String, dynamic>.from((next['coach'] as Map?) ?? {});
        current['phase'] = 'variant';
        next['coach'] = current;
        daily = next;
        status = '已换好数字。方法不变，只换数字。';
      });
    } catch (e) {
      setState(() => status = e.toString());
    }
  }

  Future<void> _checkVariant() async {
    final opts = variant?['options'] as List? ?? [];
    try {
      final data = await context.read<ApiClient>().post('/api/app/daily/variant-check', {
        'session_id': sessionId,
        'question_id': question['id'],
        'answer': _answerOf(opts, variantPicked, variantBlank),
      });
      setState(() => _takeCoach(data));
    } catch (e) {
      setState(() => status = e.toString());
    }
  }

  Future<void> _next() async {
    try {
      final data = await context.read<ApiClient>().post('/api/app/daily/next', {
        'session_id': sessionId,
      });
      setState(() => _applyDaily(data));
    } catch (e) {
      setState(() => status = e.toString());
    }
  }

  Future<void> _again() async {
    await _saveSession('');
    setState(() {
      daily = {
        'ok': true,
        'need_count': true,
        'message': '再选一次题目数量。',
      };
      status = '再选一次题目数量。';
      _resetQuestionUi();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                const Text('先选择这次要做几道题。每道题先自己交答案。错了就把详解按步骤列出来，方便对照自己的思路；做对了直接做变式。提交变式后会给出正确答案和详解，然后可以进入下一题。', style: TextStyle(color: AppTheme.muted, height: 1.5)),
                const SizedBox(height: 8),
                Text(error ?? status, style: TextStyle(color: error == null ? AppTheme.muted : AppTheme.danger)),
                if (needCount && !ended) ...[
                  const SizedBox(height: 12),
                  _countCard(),
                ],
                if (!needCount && !ended && daily != null) ...[
                  if (phase == 'answering') ...[
                    const SizedBox(height: 12),
                    KnowledgeWarmupCard(
                      help: (daily?['help'] as Map?)?.cast<String, dynamic>() ?? {},
                      cssUrl: cssUrl,
                    ),
                  ],
                  const SizedBox(height: 12),
                  _doCard(),
                  if (phase == 'stepping') _stepCard(),
                  if ((phase == 'variant' && !mastered) || variantChecked) _variantCard(),
                  if (canNext) _nextCard(),
                ],
                if (ended)
                  AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('这一轮 ${progress['total'] ?? daily?['summary']?['total'] ?? ''} 道题做完了。可以停，也可以再选数量继续练。', style: const TextStyle(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 12),
                        FilledButton(onPressed: _again, child: const Text('再选数量')),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _countCard() {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('选择题目数量', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [3, 5, 10].map((count) {
              final on = chosenCount == count;
              return ChoiceChip(
                label: Text('$count 道'),
                selected: on,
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
            decoration: const InputDecoration(hintText: '自己填 1 到 20 道'),
            onChanged: (value) {
              final parsed = int.tryParse(value);
              if (parsed != null) chosenCount = parsed;
            },
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => _start(), child: const Text('开始')),
        ],
      ),
    );
  }

  Widget _doCard() {
    final html = '${question['stem_html'] ?? ''}';
    final currentNo = progress['current_no'] ?? 1;
    final total = progress['total'] ?? 1;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('第 $currentNo / $total 题 · 先自己做', style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (html.isNotEmpty)
              KatexWebView(html: html, cssUrl: cssUrl)
            else
              _math('${question['stem_md'] ?? ''}', minHeight: 72),
            if (options.isEmpty) ...[
              const SizedBox(height: 8),
              TextField(
                controller: blank,
                enabled: phase == 'answering',
                decoration: const InputDecoration(hintText: '写下这一题的结果'),
              ),
            ] else
              ...options.map((raw) {
                final opt = (raw as Map).cast<String, dynamic>();
                final label = '${opt['label'] ?? ''}';
                final on = picked == label;
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Material(
                    color: on ? AppTheme.accentSoft : const Color(0xFFF8FBFA),
                    borderRadius: BorderRadius.circular(12),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: phase == 'answering' ? () => setState(() => picked = label) : null,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('$label. ', style: const TextStyle(fontWeight: FontWeight.w800)),
                            Expanded(child: IgnorePointer(child: _math('${opt['content_md'] ?? ''}'))),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            const SizedBox(height: 8),
            Row(
              children: [
                if (phase == 'answering')
                  Expanded(
                    child: OutlinedButton(
                      onPressed: hintDone ? null : _hint,
                      child: Text(hintDone ? '提示已看完' : (hints.isEmpty ? '看提示' : '再看下一步提示')),
                    ),
                  ),
                if (phase == 'answering') ...[
                  const SizedBox(width: 8),
                  Expanded(child: FilledButton(onPressed: _check, child: const Text('提交'))),
                ],
              ],
            ),
            ...hints.map((item) => Padding(padding: const EdgeInsets.only(top: 8), child: _math(item, minHeight: 36))),
          ],
        ),
      ),
    );
  }

  Widget _stepCard() {
    final steps = coach['steps'] as List? ?? [];
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('按步骤对照详解', style: TextStyle(fontWeight: FontWeight.w800)),
            ...steps.asMap().entries.map((entry) {
              final step = (entry.value as Map).cast<String, dynamic>();
              final href = '${step['scene_href'] ?? ''}';
              return Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${entry.key + 1} / ${steps.length} · ${step['action'] ?? '这一步'}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    _math('${step['reveal'] ?? ''}', minHeight: 36),
                    if (href.isNotEmpty && !kIsWeb) ...[
                      const SizedBox(height: 8),
                      SizedBox(height: 240, child: _SceneFrame(url: '${AppEnv.apiBase}$href')),
                    ],
                  ],
                ),
              );
            }),
            const SizedBox(height: 12),
            FilledButton(onPressed: _variant, child: const Text('对照完了，做变式')),
          ],
        ),
      ),
    );
  }

  Widget _variantCard() {
    final opts = variant?['options'] as List? ?? [];
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('换数字再做', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            const Text('方法不变，只换数字。提交后会给出正确答案和详解。', style: TextStyle(color: AppTheme.muted)),
            if (variantReady) ...[
              const SizedBox(height: 8),
              _math('${variant?['stem_md'] ?? ''}', minHeight: 72),
              if (opts.isEmpty)
                TextField(
                  controller: variantBlank,
                  enabled: !variantChecked,
                  decoration: const InputDecoration(hintText: '写下变式的结果'),
                )
              else
                ...opts.map((raw) {
                  final opt = (raw as Map).cast<String, dynamic>();
                  final label = '${opt['label'] ?? ''}';
                  final on = variantPicked == label;
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Material(
                      color: on ? AppTheme.accentSoft : const Color(0xFFF8FBFA),
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: variantChecked ? null : () => setState(() => variantPicked = label),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('$label. ', style: const TextStyle(fontWeight: FontWeight.w800)),
                              Expanded(child: IgnorePointer(child: _math('${opt['content_md'] ?? ''}'))),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
            ],
            const SizedBox(height: 8),
            if (!variantReady)
              FilledButton(onPressed: _variant, child: const Text('换数字再做'))
            else if (!variantChecked)
              FilledButton(onPressed: mastered ? null : _checkVariant, child: const Text('提交变式')),
            if (variantChecked) ...[
              const SizedBox(height: 12),
              const Text('变式答案', style: TextStyle(fontWeight: FontWeight.w800)),
              _math('${variant?['answer'] ?? '本题暂无答案。'}', minHeight: 36),
              const SizedBox(height: 8),
              const Text('分析', style: TextStyle(fontWeight: FontWeight.w800)),
              _math('${variant?['analysis_md'] ?? '本题暂无分析。'}', minHeight: 36),
              const SizedBox(height: 8),
              const Text('详解', style: TextStyle(fontWeight: FontWeight.w800)),
              _math('${variant?['solution_md'] ?? '本题暂无详解。'}', minHeight: 36),
            ],
          ],
        ),
      ),
    );
  }

  Widget _nextCard() {
    final last = (progress['current_no'] ?? 0) >= (progress['total'] ?? 0);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              mastered
                  ? (last ? '这一题会了。本轮题目都做完了。' : '这一题会了。可以进入下一题。')
                  : (last ? '看完答案和详解后，可以完成本轮。' : '看完答案和详解后，可以进入下一题。'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            FilledButton(onPressed: _next, child: Text(last ? '完成本轮' : '下一题')),
          ],
        ),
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
