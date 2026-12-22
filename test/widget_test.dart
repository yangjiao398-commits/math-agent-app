import 'package:flutter_test/flutter_test.dart';
import 'package:math_agent_app/core/cdn/image_url.dart';
import 'package:math_agent_app/features/question/katex_html.dart';

void main() {
  testWidgets('CDN helper keeps KaTeX markup', (tester) async {
    const html = '<span class="katex">a</span>';
    expect(
      rewriteHtmlImages(html, apiBase: 'http://x', cdnBase: ''),
      html,
    );
  });

  test('markdown html keeps formulas for KaTeX and escapes tags', () {
    final html = markdownHtml(r'函数$f(x)=\frac{1}{x}$ <b>');
    expect(html.contains(r'$f(x)=\frac{1}{x}$'), isTrue);
    expect(html.contains('&lt;b&gt;'), isTrue);
    expect(html.contains('<b>'), isFalse);
  });

  test('markdown html turns escaped variant line breaks into br tags', () {
    final html = markdownHtml(r'第一步。\n\n所以选 B。$\neq 0$');
    expect(html.contains('第一步。<br/><br/>所以选 B。'), isTrue);
    expect(html.contains(r'$\neq 0$'), isTrue);
  });

  test('markdown html restores stored inequality entities for KaTeX', () {
    final fromEntity = markdownHtml(r'不等式$\frac { f\left ( { x } \right ) } { x } &lt; 0$');
    final fromChar = markdownHtml(r'不等式$\frac { f\left ( { x } \right ) } { x } < 0$');
    expect(fromEntity, fromChar);
    expect(fromEntity.contains('&amp;lt;'), isFalse);
    expect(fromEntity.contains(r'&lt; 0$'), isTrue);
  });

  test('markdown html turns question images into img tags', () {
    final html = markdownHtml('![配图](https://example.com/q.png)');
    expect(html.contains('<img'), isTrue);
    expect(html.contains('https://example.com/q.png'), isTrue);
  });

  test('katex document renders practice stems through shared stem renderer', () {
    final doc = katexDocument(
      html: '',
      markdownSource: r'则$M\left ( { 2 } \right )=$\_\_\_\_\_',
      cssUrl: 'http://127.0.0.1:3010/vendor/katex/katex.min.css',
    );
    expect(doc.contains('/static/stem-render.js'), isTrue);
    expect(doc.contains('StemRender.renderStemHtml'), isTrue);
    expect(doc.contains(r'\\_\\_\\_\\_\\_'), isTrue);
    expect(doc.contains("output: 'html'"), isTrue);
  });

  test('paper html concatenates stems so the reader can scroll one document', () {
    final html = paperQuestionsHtml([
      {'index': 1, 'stemHtml': '<p>第一题</p>', 'answerHtml': 'A'},
      {'index': 2, 'stemHtml': '<p>第二题</p>', 'analysisHtml': '解析'},
    ]);
    expect(html.contains('第 1 题'), isTrue);
    expect(html.contains('第 2 题'), isTrue);
    expect(html.contains('第一题'), isTrue);
    expect(html.contains('第二题'), isTrue);
    expect(html.contains('【答案】'), isFalse);
    expect(html.contains('【分析】'), isFalse);
    expect(html.contains('【详解】'), isFalse);
  });

  test('paper html can show answers, analysis, and detailed solutions', () {
    final html = paperQuestionsHtml(
      [
        {
          'index': 4,
          'stemHtml': '<p>题干</p>',
          'answerHtml': r'<span class="katex">-\frac{\sqrt{3}}{2}</span>',
          'analysisHtml': '<p>终边落在第三象限。</p>',
          'detailHtml': '<p>先求正弦值。</p>',
        },
        {'index': 5, 'stemHtml': '<p>另一题</p>'},
      ],
      includeSolutions: true,
    );
    expect(html.contains('【答案】'), isTrue);
    expect(html.contains('【分析】'), isTrue);
    expect(html.contains('【详解】'), isTrue);
    expect(html.contains(r'-\frac{\sqrt{3}}{2}'), isTrue);
    expect(html.contains('本题暂无答案或分析。'), isTrue);
    expect(html.indexOf('题干') < html.indexOf('【答案】'), isTrue);
  });

  test('paper html shows exam masthead above question stems', () {
    final html = paperQuestionsHtml(
      [
        {'index': 1, 'stemHtml': '<p>已知集合</p>'},
      ],
      headerHtml:
          '<p>深圳实验学校高中部2023-2024学年度第一学期第二阶段考试</p><p>高一数学</p><p>时间：120分钟 满分：150分</p>',
    );
    expect(html.contains('paper-masthead'), isTrue);
    expect(html.contains('深圳实验学校高中部'), isTrue);
    expect(html.contains('时间：120分钟'), isTrue);
    expect(
      html.indexOf('深圳实验学校高中部') < html.indexOf('已知集合'),
      isTrue,
    );
  });

  test('paper html groups stems under type section banners', () {
    final html = paperQuestionsHtml(
      [
        {'index': 1, 'stemHtml': '<p>单选题干</p>', 'type_code': 'single_choice'},
        {'index': 2, 'stemHtml': '<p>多选题干</p>', 'type_code': 'multi_choice'},
      ],
      sections: [
        {
          'title': '一、单项选择题：本题共1小题，每小题5分，共5分.',
          'titleHtml': '<p>一、单项选择题：本题共1小题，每小题5分，共5分.</p>',
          'questionIndexes': [1],
        },
        {
          'title': '二、多项选择题：本题共1小题，每小题5分，共5分.',
          'titleHtml': '<p>二、多项选择题：本题共1小题，每小题5分，共5分.</p>',
          'questionIndexes': [2],
        },
      ],
    );
    expect(html.contains('paper-section'), isTrue);
    expect(html.contains('一、单项选择题'), isTrue);
    expect(html.contains('二、多项选择题'), isTrue);
    expect(html.indexOf('一、单项选择题') < html.indexOf('单选题干'), isTrue);
    expect(html.indexOf('单选题干') < html.indexOf('二、多项选择题'), isTrue);
    expect(html.indexOf('二、多项选择题') < html.indexOf('多选题干'), isTrue);
  });
}
