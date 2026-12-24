import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/theme.dart';
import '../../core/auth/session.dart';
import '../../ui/widgets.dart';
import '../daily/daily_page.dart';
import '../formulas/formula_drill_page.dart';
import '../formulas/formula_library_page.dart';
import '../learn/student_weekly_page.dart';
import '../learn/today_page.dart';
import '../learn/weekly_page.dart';
import '../learn/wrong_book_page.dart';
import '../papers/papers_page.dart';
import '../paywall/paywall_page.dart';
import '../practice/practice_page.dart';
import '../profile/profile_page.dart';
import '../scan/sheet_scan_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  @override
  Widget build(BuildContext context) {
    final session = context.watch<SessionController>();
    final member = session.user?['membership'] as Map<String, dynamic>? ?? {};
    final entitled = session.entitled;
    final expiry = formatExpiry(member['expires_at']);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            Row(
              children: [
                const AppLogoMark(),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('数理助理', style: Theme.of(context).textTheme.titleLarge),
                      const Text('高考数学题库 · 公式预览 · 答卷评分', style: TextStyle(color: AppTheme.muted)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: entitled
                      ? const [Color(0xFF146C54), Color(0xFF0F7B5A)]
                      : const [Color(0xFF1A3260), Color(0xFF1F5FBF)],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    entitled ? '会员有效' : '待开通',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                ),
                  const SizedBox(height: 12),
                  Text(
                    entitled ? '题库与训练已全部解锁' : '题库、扫描和训练可以直接使用',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    entitled
                        ? (expiry.isEmpty ? '当前套餐：${member['plan'] ?? '会员'}' : '有效期至 $expiry')
                        : '套餐购买在「开通会员」里单独进行。',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.86), height: 1.45),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const Text('3 分钟就能开始', style: TextStyle(color: AppTheme.muted, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            const _FeatureTile(
              icon: Icons.timer_outlined,
              color: AppTheme.success,
              soft: AppTheme.successSoft,
              title: '默写 3 条公式',
              subtitle: '先完成一件很短的事，再进入今天的学习',
              page: FormulaDailyPage(initialType: 'dictation', initialCount: 3, autoStart: true),
            ),
            const _FeatureTile(
              icon: Icons.bolt_outlined,
              color: AppTheme.accent,
              soft: AppTheme.accentSoft,
              title: '只做 1 道题',
              subtitle: '先做完这一道，热身后再继续',
              page: DailyPage(initialCount: 1),
            ),
            const SizedBox(height: 10),
            const Text('功能', style: TextStyle(color: AppTheme.muted, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            const _FeatureTile(
              icon: Icons.flag_outlined,
              color: AppTheme.accent,
              soft: AppTheme.accentSoft,
              title: '今日学习',
              subtitle: '前两件按顺序完成，第三件可以自己选，并完成今天的小目标',
              page: TodayPage(),
            ),
            const _FeatureTile(
              icon: Icons.today_outlined,
              color: AppTheme.accent,
              soft: AppTheme.accentSoft,
              title: '每日一题',
              subtitle: '自己选题目数量，先交答案再对照详解',
              page: DailyPage(),
            ),
            const _FeatureTile(
              icon: Icons.menu_book_outlined,
              color: Color(0xFFB45309),
              soft: Color(0xFFFFF4E5),
              title: '错题本',
              subtitle: '把错题拿回来：独立做对 1/2 后再对一次就拿掉',
              page: WrongBookPage(),
            ),
            const _FeatureTile(
              icon: Icons.auto_graph_outlined,
              color: Color(0xFF5B4BDB),
              soft: Color(0xFFEEEBFF),
              title: '我的一周',
              subtitle: '看自己这周独立做对、较稳的知识点和拿掉的错题',
              page: StudentWeeklyPage(),
            ),
            const _FeatureTile(
              icon: Icons.insights_outlined,
              color: Color(0xFF5B4BDB),
              soft: Color(0xFFEEEBFF),
              title: '家长周报',
              subtitle: '只看公式不稳、看详解才会、错题已通过这三件事',
              page: WeeklyPage(),
            ),
            const _FeatureTile(
              icon: Icons.functions,
              color: AppTheme.success,
              soft: AppTheme.successSoft,
              title: '每日背公式',
              subtitle: '按学期和知识点选择，可做选择题或纸面默写',
              page: FormulaDailyPage(),
            ),
            const _FeatureTile(
              icon: Icons.table_chart_outlined,
              color: AppTheme.success,
              soft: AppTheme.successSoft,
              title: '公式库',
              subtitle: '按学期和知识范畴查看高中数学公式',
              page: FormulaLibraryPage(),
            ),
            const _FeatureTile(
              icon: Icons.account_tree_outlined,
              color: Color(0xFF5B4BDB),
              soft: Color(0xFFEEEBFF),
              title: '知识点对应公式',
              subtitle: '选定知识点后背公式，也可默写并记录薄弱点',
              page: FormulaMatchPage(),
            ),
            const _FeatureTile(
              icon: Icons.menu_book_rounded,
              color: AppTheme.accent,
              soft: AppTheme.accentSoft,
              title: '已入库试卷',
              subtitle: '按省份与全国卷筛选，公式与网页预览一致',
              page: PapersPage(),
            ),
            const _FeatureTile(
              icon: Icons.document_scanner_outlined,
              color: Color(0xFF0F7B5A),
              soft: AppTheme.successSoft,
              title: '答卷扫描',
              subtitle: '拍照识别答题卡，对照标准答案自动评分',
              page: SheetScanPage(),
            ),
            const _FeatureTile(
              icon: Icons.hub_outlined,
              color: Color(0xFF5B4BDB),
              soft: Color(0xFFEEEBFF),
              title: '知识点专项训练',
              subtitle: '选定一个知识点，一次做一道并轮完本轮题目',
              page: PracticePage(),
            ),
            const _FeatureTile(
              icon: Icons.workspace_premium_outlined,
              color: AppTheme.gold,
              soft: AppTheme.goldSoft,
              title: '开通会员',
              subtitle: '微信支付 / 支付宝，时长从到期日顺延',
              page: PaywallPage(),
            ),
            const _FeatureTile(
              icon: Icons.person_outline_rounded,
              color: AppTheme.ink,
              soft: Color(0xFFEEF1F4),
              title: '我的',
              subtitle: '账号、会员状态与推送通道',
              page: ProfilePage(),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({
    required this.icon,
    required this.color,
    required this.soft,
    required this.title,
    required this.subtitle,
    required this.page,
  });

  final IconData icon;
  final Color color;
  final Color soft;
  final String title;
  final String subtitle;
  final Widget page;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page)),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: soft, borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 4),
                Text(subtitle, style: const TextStyle(color: AppTheme.muted, height: 1.4)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppTheme.muted),
        ],
      ),
    );
  }
}
