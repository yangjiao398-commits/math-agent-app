import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/theme.dart';
import '../../core/api/api_client.dart';
import '../../ui/widgets.dart';
import '../practice/practice_page.dart';

class StudentWeeklyPage extends StatefulWidget {
  const StudentWeeklyPage({super.key});

  @override
  State<StudentWeeklyPage> createState() => _StudentWeeklyPageState();
}

class _StudentWeeklyPageState extends State<StudentWeeklyPage> {
  bool loading = true;
  String? error;
  Map<String, dynamic>? report;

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
      report = await context.read<ApiClient>().get('/api/app/student-weekly');
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  int _int(dynamic value) => value is num ? value.toInt() : int.tryParse('$value') ?? 0;

  @override
  Widget build(BuildContext context) {
    final improved = (report?['improved'] as List? ?? []).whereType<Map>().map((item) => item.cast<String, dynamic>()).toList();
    final nextCode = '${report?['next_code'] ?? ''}';
    final nextLabel = '${report?['next_label'] ?? ''}';
    return Scaffold(
      appBar: AppBar(title: const Text('我的一周')),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              children: [
                const Text(
                  '只看自己这周做成了什么，以及下周先补哪一块。',
                  style: TextStyle(color: AppTheme.muted, height: 1.5),
                ),
                const SizedBox(height: 8),
                Text(
                  error ?? '${report?['from'] ?? ''} 至 ${report?['to'] ?? ''}。${((report?['summary'] as List?) ?? []).join('；')}',
                  style: TextStyle(color: error == null ? AppTheme.muted : AppTheme.danger),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _stat('独立做对', '${_int(report?['independent_count'])}'),
                    _stat('较稳知识点', '${improved.length}'),
                    _stat('拿掉的错题', '${_int(report?['cleared_count'])}'),
                  ],
                ),
                const SizedBox(height: 12),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('已经较稳的知识点', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      if (improved.isEmpty)
                        const Text('这周还没有新的较稳知识点。', style: TextStyle(color: AppTheme.muted))
                      else
                        ...improved.map((item) => Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Text('${item['label'] ?? item['code']} · 较稳'),
                            )),
                    ],
                  ),
                ),
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('下周先补', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Text(nextLabel.isEmpty ? '下周继续按今日学习推进即可。' : '下周先补 $nextLabel。'),
                      if (nextCode.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => PracticePage(initialCode: nextCode, autoStart: true)),
                          ),
                          child: Text('去补 $nextLabel'),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _stat(String label, String value) {
    return SizedBox(
      width: 108,
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: AppTheme.muted, fontSize: 12)),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20)),
          ],
        ),
      ),
    );
  }
}
