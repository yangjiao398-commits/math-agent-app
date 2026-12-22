import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/theme.dart';
import '../../core/api/api_client.dart';
import '../../core/auth/session.dart';
import '../../ui/widgets.dart';
import '../daily/daily_page.dart';
import '../question/katex_html.dart';
import '../question/katex_webview.dart';
import 'share_pdf.dart';

class PaperReaderPage extends StatefulWidget {
  const PaperReaderPage({super.key, required this.paperId, required this.title});

  final String paperId;
  final String title;

  @override
  State<PaperReaderPage> createState() => _PaperReaderPageState();
}

class _PaperReaderPageState extends State<PaperReaderPage> {
  bool loading = true;
  bool sharing = false;
  bool showSolutions = false;
  String? error;
  List<dynamic> questions = [];
  String? cssUrl;
  String? headerHtml;
  List<dynamic>? sections;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final session = context.read<SessionController>();
      cssUrl = session.remoteConfig?['katex']?['css_url'] as String?;
      final data = await context.read<ApiClient>().get(
            '/api/app/papers/${widget.paperId}/preview',
          );
      questions = data['questions'] as List? ?? [];
      headerHtml = data['headerHtml'] as String?;
      sections = data['sections'] as List?;
      cssUrl = (data['katex']?['css_url'] as String?) ?? cssUrl;
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String _pdfFilename() {
    final cleaned = widget.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    return '${cleaned.isEmpty ? '试卷' : cleaned}.pdf';
  }

  Future<void> _sharePdf(BuildContext buttonContext) async {
    if (sharing) return;
    setState(() => sharing = true);
    final api = context.read<ApiClient>();
    try {
      final bytes = await api.getBytes(
            '/api/app/papers/${widget.paperId}/pdf',
          );
      if (!mounted || !buttonContext.mounted) return;
      final box = buttonContext.findRenderObject() as RenderBox?;
      final origin = box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size;
      await sharePdfBytes(
        bytes: bytes,
        filename: _pdfFilename(),
        origin: origin,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('分享失败：$e')),
      );
    } finally {
      if (mounted) setState(() => sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: loading
          ? const Center(child: CircularProgressIndicator())
              : error != null
                  ? EmptyHint(icon: Icons.error_outline, text: error!)
              : Column(
                  children: [
                    Material(
                      color: AppTheme.surface,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Builder(
                                  builder: (buttonContext) {
                                    return FilledButton.icon(
                                      onPressed: sharing
                                          ? null
                                          : () => _sharePdf(buttonContext),
                                      icon: sharing
                                          ? const SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : const Icon(Icons.ios_share_rounded),
                                      label: Text(sharing ? '正在生成 PDF…' : '分享到微信'),
                                    );
                                  },
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => setState(
                                    () => showSolutions = !showSolutions,
                                  ),
                                  icon: Icon(
                                    showSolutions
                                        ? Icons.visibility_off_outlined
                                        : Icons.fact_check_outlined,
                                  ),
                                  label: Text(showSolutions ? '收起答案及分析' : '答案及分析'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              '整卷答案适合复习。想弄懂某一题时，点下面的题号，先自己做，再逐步对照详解。',
                              style: TextStyle(fontSize: 12, color: AppTheme.muted, height: 1.4),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: questions.whereType<Map>().map((raw) {
                                final item = raw.cast<String, dynamic>();
                                final questionId = '${item['question_id'] ?? item['id'] ?? ''}';
                                final index = item['index'] ?? '';
                                return OutlinedButton(
                                  onPressed: questionId.isEmpty
                                      ? null
                                      : () => Navigator.of(context).push(MaterialPageRoute(
                                            builder: (_) => DailyPage(
                                              questionIds: [questionId],
                                              title: '看懂第 $index 题',
                                            ),
                                          )),
                                  child: Text('看懂第 $index 题'),
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: KatexWebView(
                        html: paperQuestionsHtml(
                          questions,
                          headerHtml: headerHtml,
                          sections: sections,
                          includeSolutions: showSolutions,
                        ),
                        cssUrl: cssUrl,
                        expand: true,
                      ),
                    ),
                  ],
                ),
    );
  }
}
