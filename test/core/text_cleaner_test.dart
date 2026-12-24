import 'package:delfan_linux/core/api/text_cleaner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('cleanHtmlText', () {
    test('converts br/block tags to newlines and strips HTML tags', () {
      const raw =
          'نام اصلی : Avengers : Doomsday<br>سال : 2026<br/>'
          '<b>ژانر</b> : اکشن<br />'
          '<p>خلاصه داستان</p><div>پایان</div>';
      expect(
        cleanHtmlText(raw),
        'نام اصلی : Avengers : Doomsday\n'
        'سال : 2026\n'
        'ژانر : اکشن\n'
        'خلاصه داستان\n'
        'پایان',
      );
    });

    test('decodes entities safely without double-expanding escaped tags', () {
      const raw =
          'A&nbsp;&amp;&nbsp;B &quot;quote&quot; &#39;hi&#39; &apos;ok&apos; '
          'علمی&zwnj;تخیلی &#1608; &#x641; '
          '&amp;lt;br&amp;gt; &lt;b&gt;';
      expect(
        cleanHtmlText(raw),
        'A & B "quote" \'hi\' \'ok\' '
        'علمی\u200cتخیلی و ف '
        '&lt;br&gt; <b>',
      );
    });

    test('collapses excessive blank lines and trims each line', () {
      expect(
        cleanHtmlText('  خط اول  \r\n<br><br><br>  خط دوم  \r\n\r\n\r\nخط سوم'),
        'خط اول\n\nخط دوم\n\nخط سوم',
      );
      expect(cleanHtmlText(''), '');
    });

    test('leaves invalid surrogate numeric entities untouched', () {
      expect(cleanHtmlText('bad &#55296; &#xDFFF; &#0;'), 'bad &#55296; &#xDFFF; &#0;');
    });

    test('preserves literal comparisons and handles opening block tags & attributed br', () {
      expect(
        cleanHtmlText('Score < 10 and > 5 and <3'),
        'Score < 10 and > 5 and <3',
      );
      expect(
        cleanHtmlText('First<p class="x">Second</p><div>Third</div>'),
        'First\nSecond\nThird',
      );
      expect(
        cleanHtmlText('Intro<ul><li>One</li><li>Two</li></ul><!-- note -->'),
        'Intro\nOne\nTwo',
      );
      expect(cleanHtmlText('A<br class="break">B'), 'A\nB');
    });
  });
}
