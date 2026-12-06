import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/utils/formatters.dart';

const _avatarPalette = [
  Color(0xFF1F6FEB),
  Color(0xFF0E9F6E),
  Color(0xFFD97706),
  Color(0xFF7C3AED),
  Color(0xFFDB2777),
  Color(0xFF0891B2),
];

/// Initials avatar with a stable colour per name.
class ChatAvatar extends StatelessWidget {
  const ChatAvatar({super.key, required this.name, this.radius = 24});

  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final initials = parts.isEmpty
        ? '?'
        : parts.take(2).map((p) => p[0].toUpperCase()).join();
    final color =
        _avatarPalette[name.codeUnits.fold(0, (a, b) => a + b) %
            _avatarPalette.length];
    return CircleAvatar(
      radius: radius,
      backgroundColor: color.withValues(alpha: 0.14),
      child: Text(
        initials,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: radius * 0.72,
        ),
      ),
    );
  }
}

bool sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// "Today", "Yesterday", a weekday within the last week, else a date.
String chatDayLabel(DateTime t, [DateTime? now]) {
  final local = t.toLocal();
  final today = (now ?? DateTime.now()).toLocal();
  if (sameDay(local, today)) return 'Today';
  if (sameDay(local, today.subtract(const Duration(days: 1)))) {
    return 'Yesterday';
  }
  final days = DateTime(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime(local.year, local.month, local.day)).inDays;
  if (days > 0 && days < 7) {
    const names = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    return names[local.weekday - 1];
  }
  return Formatters.date(local);
}

String clockTime(DateTime t) {
  final l = t.toLocal();
  return '${l.hour.toString().padLeft(2, '0')}:'
      '${l.minute.toString().padLeft(2, '0')}';
}

/// Three bouncing dots, shown while the other person types.
class TypingDots extends StatefulWidget {
  const TypingDots({super.key, Color? color}) : _color = color;

  final Color? _color;
  Color get color => _color ?? AppColors.textSecondary;

  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++)
            Builder(
              builder: (context) {
                final phase = (_c.value - i * 0.18) % 1.0;
                final lift = phase < 0.4
                    ? Curves.easeInOut.transform(
                        phase < 0.2 ? phase / 0.2 : (0.4 - phase) / 0.2,
                      )
                    : 0.0;
                return Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  transform: Matrix4.translationValues(0, -4 * lift, 0),
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: widget.color.withValues(alpha: 0.45 + 0.55 * lift),
                    shape: BoxShape.circle,
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

const _languageNames = {
  'en': 'English',
  'fr': 'French',
  'pt': 'Portuguese',
  'es': 'Spanish',
  'ar': 'Arabic',
  'sw': 'Swahili',
  'ha': 'Hausa',
  'yo': 'Yoruba',
  'ig': 'Igbo',
  'am': 'Amharic',
  'zh': 'Chinese',
  'hi': 'Hindi',
  'tr': 'Turkish',
  'de': 'German',
  'it': 'Italian',
  'ru': 'Russian',
};

/// The language to translate into for a device language code.
String preferredLanguage(String languageCode) =>
    _languageNames[languageCode.toLowerCase()] ?? 'English';

const _englishWords = {
  'the',
  'and',
  'is',
  'are',
  'you',
  'we',
  'to',
  'of',
  'for',
  'a',
  'in',
  'your',
  'our',
  'can',
  'please',
  'what',
  'how',
  'i',
  'it',
  'this',
  'that',
  'with',
  'do',
  'have',
  'will',
  'thanks',
  'thank',
  'hello',
  'hi',
  'ok',
  'yes',
  'no',
  'price',
  'send',
  'need',
  'my',
  'on',
  'at',
  'be',
};

/// A cheap guess that [text] isn't English, used to offer "Translate".
/// Non-Latin scripts always qualify; Latin text qualifies when a few words
/// contain none of the most common English words.
bool looksForeign(String text) {
  if (RegExp(r'[^\u0000-\u024F\s\p{P}\p{S}\d]', unicode: true).hasMatch(text)) {
    return true;
  }
  final words = text
      .toLowerCase()
      .split(RegExp(r"[^a-zà-öø-ÿ']+"))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.length < 3) return false;
  return !words.any(_englishWords.contains);
}
