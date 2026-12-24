import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/theme.dart';
import '../../core/api/api_client.dart';
import '../../ui/widgets.dart';
import '../daily/daily_page.dart';

class WrongBookPage extends StatefulWidget {
  const WrongBookPage({super.key});

  @override
  State<WrongBookPage> createState() => _WrongBookPageState();
}

class _WrongBookPageState extends State<WrongBookPage> {
  bool loading = true;
  String? error;
  Map<String, dynamic>? book;
  String selectedCode = '';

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
      book = await context.read<ApiClient>().get('/api/app/wrong-book');
      final codes = _points.map((point) => '${point['code'] ?? ''}').toSet();
      if (selectedCode.isNotEmpty && !codes.contains(selectedCode)) selectedCode = '';
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _review(Map<String, dynamic> item) async {
    final questionId = '${item['question_id'] ?? ''}';
    if (questionId.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DailyPage(
          questionIds: [questionId],
          reviewItemId: '${item['id'] ?? ''}',
          title: '重做错题',
        ),
      ),
    );
    if (mounted) await _load();
  }

  List<Map<String, dynamic>> get _pending {
    return (book?['pending'] as List? ?? []).whereType<Map>().map((item) => item.cast<String, dynamic>()).toList();
  }

  List<Map<String, dynamic>> get _points {
    final raw = book?['knowledge_points'] as List? ?? [];
    return raw.whereType<Map>().map((item) => item.cast<String, dynamic>()).toList();
  }

  List<Map<String, dynamic>> get _shown {
    if (selectedCode.isEmpty) return _pending;
    return _pending.where((item) => '${item['knowledge_code'] ?? ''}' == selectedCode).toList();
  }

  String get _statusText {
    if (error != null) return error!;
    final pending = _pending;
    if (pending.isEmpty) return '现在没有待巩固的错题。';
    if (selectedCode.isEmpty) return '待巩固 ${pending.length} 道。';
    var label = selectedCode;
    for (final point in _points) {
      if ('${point['code'] ?? ''}' == selectedCode) {
        label = '${point['label'] ?? selectedCode}';
        break;
      }
    }
    return '$label 待巩固 ${_shown.length} 道。';
  }

  @override
  Widget build(BuildContext context) {
    final pending = _pending;
    final shown = _shown;
    final points = _points;
    return Scaffold(
      appBar: AppBar(title: const Text('错题本')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                const Text(
                  '先重做原题。做对后再做一道同方法变式。这是把错题拿回来：独立做对 1/2 后再对一次，就拿掉。',
                  style: TextStyle(color: AppTheme.muted, height: 1.5),
                ),
                const SizedBox(height: 8),
                Text(_statusText, style: TextStyle(color: error == null ? AppTheme.muted : AppTheme.danger)),
                if (points.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ChoiceChip(
                        label: Text('全部知识点（${pending.length}）'),
                        selected: selectedCode.isEmpty,
                        onSelected: (_) => setState(() => selectedCode = ''),
                      ),
                      ...points.map((point) {
                        final code = '${point['code'] ?? ''}';
                        final label = '${point['label'] ?? code}';
                        return ChoiceChip(
                          label: Text('$label（${point['count'] ?? 0}）'),
                          selected: selectedCode == code,
                          onSelected: (_) => setState(() => selectedCode = code),
                        );
                      }),
                    ],
                  ),
                  if (selectedCode.isNotEmpty && shown.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    FilledButton(onPressed: () => _review(shown.first), child: const Text('复习这个知识点')),
                  ],
                ],
                const SizedBox(height: 12),
                if (pending.isNotEmpty && shown.isEmpty)
                  const Text('这个知识点现在没有待巩固的错题。', style: TextStyle(color: AppTheme.muted)),
                ...shown.map((item) {
                  return AppCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${item['knowledge_label'] ?? item['knowledge_code'] ?? '未标注知识点'}',
                          style: const TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '来源 ${item['source'] ?? ''} · 当时作答 ${('${item['student_answer'] ?? ''}'.isEmpty) ? '（空）' : item['student_answer']} · 卡在第 ${item['stuck_step'] ?? 1} 步',
                          style: const TextStyle(height: 1.45),
                        ),
                        const SizedBox(height: 4),
                        Text('这道题已经独立做对 ${item['independent_streak'] ?? 0}/2，再对一次就拿掉。', style: const TextStyle(color: AppTheme.muted)),
                        const SizedBox(height: 12),
                        FilledButton(onPressed: () => _review(item), child: const Text('重做这道题')),
                      ],
                    ),
                  );
                }),
              ],
            ),
    );
  }
}
