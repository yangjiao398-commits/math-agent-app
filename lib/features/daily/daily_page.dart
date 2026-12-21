import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../config/env.dart';
import '../../config/theme.dart';
import '../../core/api/api_client.dart';
import '../../ui/widgets.dart';
import '../question/katex_html.dart';
import '../question/katex_webview.dart';

class DailyPage extends StatefulWidget {
  const DailyPage({super.key});

  @override
  State<DailyPage> createState() => _DailyPageState();
}

class _DailyPageState extends State<DailyPage> {
  bool loading = true;
  String? error;
  String status = '正在准备今天的题目…';
  Map<String, dynamic>? daily;
  bool watched = false;
  bool solved = false;
  bool formulaDone = false;
  bool variantReady = false;
  bool finished = false;
  int hintLevel = 0;
  String hint = '';
  String picked = '';
  String variantPicked = '';
  final blank = TextEditingController();
  final variantBlank = TextEditingController();
  Map<String, dynamic>? variant;
  bool showNext = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    blank.dispose();
    variantBlank.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<ApiClient>().get('/api/app/daily');
      if (data['ok'] != true) {
        error = '${data['message'] ?? '今日题目没有准备好'}';
      } else {
        daily = data;
        final reason = data['reason'] == 'recent_miss' ? '按最近错过的知识点选出。' : '按今天的日期从已标注知识点的题目里选出。';
        status = '${data['day'] ?? ''} · $reason';
      }
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Map<String, dynamic> get question => (daily?['question'] as Map?)?.cast<String, dynamic>() ?? {};
  List<dynamic> get options => question['options'] as List? ?? [];
  String? get cssUrl => daily?['katex'] is Map ? (daily!['katex'] as Map)['css_url'] as String? : null;

  Widget _math(String source, {double minHeight = 36}) {
    if (source.trim().isEmpty) return const SizedBox.shrink();
    return KatexWebView(html: markdownHtml(source), cssUrl: cssUrl, minHeight: minHeight);
  }

  Widget _formulaMath(String source) {
    final text = source.trim();
    if (text.isEmpty) return const SizedBox.shrink();
    final wrapped = text.contains(r'$') ? text : '\$$text\$';
    return _math(wrapped, minHeight: 48);
  }

  String _answerOf(List<dynamic> opts, String choice, TextEditingController field) {
    if (opts.isNotEmpty) return choice;
    return field.text;
  }

  Future<void> _hint() async {
    hintLevel = hintLevel >= 3 ? 3 : hintLevel + 1;
    try {
      final data = await context.read<ApiClient>().get(
        '/api/app/daily/hint?level=$hintLevel&question_id=${question['id']}',
      );
      setState(() => hint = '${data['hint'] ?? ''}');
    } catch (e) {
      setState(() => status = e.toString());
    }
  }

  Future<void> _check() async {
    try {
      final data = await context.read<ApiClient>().post('/api/app/daily/check', {
        'question_id': question['id'],
        'answer': _answerOf(options, picked, blank),
      });
      setState(() {
        if (data['correct'] == true) {
          solved = true;
          status = '这一步对了。';
        } else {
          status = '还不对。可以再要一句提示，或再试一次。';
        }
      });
    } catch (e) {
      setState(() => status = e.toString());
    }
  }

  Future<void> _variant() async {
    setState(() => status = '正在换数字…');
    try {
      final data = await context.read<ApiClient>().post('/api/app/daily/variant', {
        'question_id': question['id'],
      });
      if (data['supported'] != true) {
        setState(() {
          status = '${data['message'] ?? '这道题暂时换不出新数字'}。原题已经做完，可以结束。';
          finished = true;
        });
        return;
      }
      setState(() {
        variant = data;
        variantReady = true;
        status = '已换好数字。方法不变，只换数字。';
      });
    } catch (e) {
      setState(() {
        status = '${e.toString()}。原题已经做完，可以结束。';
        finished = true;
      });
    }
  }

  Future<void> _checkVariant() async {
    final opts = variant?['options'] as List? ?? [];
    try {
      final data = await context.read<ApiClient>().post('/api/app/daily/variant-check', {
        'question_id': question['id'],
        'answer': _answerOf(opts, variantPicked, variantBlank),
      });
      setState(() {
        if (data['correct'] == true) {
          finished = true;
          showNext = false;
          status = '变式也对了。';
        } else {
          showNext = true;
          status = '变式还不对。先看下一步，方法没变，再试一次。';
        }
      });
    } catch (e) {
      setState(() => status = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('每日一题')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                const Text('今天只做这一道。先看一步，再做一个小动作。大约 8 到 12 分钟。', style: TextStyle(color: AppTheme.muted, height: 1.5)),
                const SizedBox(height: 8),
                Text(error ?? status, style: TextStyle(color: error == null ? AppTheme.muted : AppTheme.danger)),
                if (daily != null) ...[
                  const SizedBox(height: 12),
                  _watchCard(daily!['watch'] as Map? ?? {}, next: false),
                  if (watched) _doCard(),
                  if (solved) _formulaCard(),
                  if (formulaDone) _variantCard(),
                  if (showNext) _watchCard((daily!['watch'] as Map?)?['next'] as Map? ?? {}, next: true),
                  if (finished)
                    const AppCard(
                      child: Text('这几分钟做完了。可以停。', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                ],
              ],
            ),
    );
  }

  Widget _watchCard(Map raw, {required bool next}) {
    final watch = raw.cast<String, dynamic>();
    final href = '${watch['href'] ?? ''}';
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(next ? '再看一步' : '1 · 看一步', style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('${watch['title'] ?? '先读题'}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 6),
          _math('${watch['caption'] ?? ''}', minHeight: 28),
          if (href.isNotEmpty && !kIsWeb) ...[
            const SizedBox(height: 8),
            SizedBox(height: 280, child: _SceneFrame(url: '${AppEnv.apiBase}$href')),
          ],
          if (!next) ...[
            const SizedBox(height: 12),
            FilledButton(
              onPressed: watched
                  ? null
                  : () => setState(() {
                        watched = true;
                      }),
              child: const Text('看完了，开始做'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _doCard() {
    final html = '${question['stem_html'] ?? ''}';
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('2 · 做一个动作', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            if (html.isNotEmpty)
              KatexWebView(html: html, cssUrl: cssUrl)
            else
              _math('${question['stem_md'] ?? ''}', minHeight: 72),
            if (options.isEmpty) ...[
              const SizedBox(height: 8),
              TextField(controller: blank, decoration: const InputDecoration(hintText: '写下这一步的结果')),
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
                      onTap: () => setState(() => picked = label),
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
                Expanded(
                  child: OutlinedButton(
                    onPressed: hintLevel >= 3 ? null : _hint,
                    child: Text(hintLevel >= 3 ? '已经是完整详解' : (hintLevel == 0 ? '给我一句提示' : '再给下一步')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: FilledButton(onPressed: solved ? null : _check, child: const Text('提交'))),
              ],
            ),
            if (hint.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: _math(hint, minHeight: 48)),
          ],
        ),
      ),
    );
  }

  Widget _formulaCard() {
    final formula = (daily?['formula'] as Map?)?.cast<String, dynamic>() ?? {};
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('3 · 公式跟着用', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text('${formula['when'] ?? ''}'),
            if ('${formula['formula'] ?? ''}'.isNotEmpty) _formulaMath('${formula['formula']}'),
            if ('${formula['example'] ?? ''}'.isNotEmpty) _math('这一步可以这样想：${formula['example']}'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: formulaDone ? null : () => setState(() => formulaDone = true),
              child: const Text('我想好了，刚才用的是这条'),
            ),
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
            const Text('4 · 换数字再做', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            const Text('方法不变，只换数字。做对就可以结束。', style: TextStyle(color: AppTheme.muted)),
            if (variantReady) ...[
              const SizedBox(height: 8),
              _math('${variant?['stem_md'] ?? ''}', minHeight: 72),
              if (opts.isEmpty)
                TextField(controller: variantBlank, decoration: const InputDecoration(hintText: '写下这一步的结果'))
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
                        onTap: () => setState(() => variantPicked = label),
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
            else
              FilledButton(onPressed: finished ? null : _checkVariant, child: const Text('提交变式')),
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
