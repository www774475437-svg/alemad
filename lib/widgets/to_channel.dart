import 'package:flutter/material.dart' hide Icon;

import '../data/hijri.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../services/cloud.dart';
import '../services/telegram_out.dart';

/// «انشر في القناة»: on from the start, everywhere an answer is published,
/// so that nothing stays in the app alone without the sheikh meaning it.
class ChannelSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const ChannelSwitch({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => !TelegramOut.allowed
      ? const SizedBox.shrink()
      : SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('انشر في القناة'),
          subtitle: Text(value ? 'يصل إلى قناة الشيخ في تيليجرام خلال دقائق' : 'مطفأ: يُنشر في التطبيق فقط ولا يصل إلى القناة'),
          value: value,
          onChanged: onChanged,
        );
}

/// «إضافة التاريخ تحت الرسالة»: written large under what he writes, with the very line
/// that will stand under the message; the sheikh may write that line in his own words.
/// [value] is true (the day by itself), false (no date), or his own text.
class DateSwitch extends StatelessWidget {
  final Object value;
  final ValueChanged<Object> onChanged;

  /// The day it goes out, when it is set for later.
  final DateTime? at;
  const DateSwitch({super.key, required this.value, required this.onChanged, this.at});

  Future<void> _write(BuildContext context, String auto) async {
    final c = TextEditingController(text: value is String ? value as String : auto);
    final t = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('التاريخ تحت الرسالة'),
        content: TextField(controller: c, autofocus: true, minLines: 1, maxLines: 3, maxLength: 120, decoration: const InputDecoration(border: OutlineInputBorder())),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('حفظ')),
          TextButton(onPressed: () => Navigator.pop(ctx, auto), child: const Text('تاريخ اليوم تلقائيًا')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
        ],
      ),
    );
    if (t == null) return;
    onChanged(t.isEmpty || t == auto ? true : t);
  }

  @override
  Widget build(BuildContext context) {
    if (!TelegramOut.allowed) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final on = value != false;
    final day = at ?? DateTime.now();
    final auto = Hijri.long(day.toIso8601String());
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Material(
      color: scheme.primary.withValues(alpha: on ? 0.10 : 0.04),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('إضافة التاريخ تحت الرسالة', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, height: 1.4)),
          value: on,
          onChanged: (v) => onChanged(v),
        ),
        if (on)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _write(context, auto),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Expanded(child: Text(value is String ? value as String : auto, style: const TextStyle(fontSize: 16, height: 1.6))),
                const SizedBox(width: 10),
                Text('تعديل', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: scheme.primary)),
              ]),
            ),
          )
        else
          const Text('تصل الرسالة إلى القناة بلا تاريخ', style: TextStyle(fontSize: 14.5, color: Colors.grey)),
      ]),
      ),
      ),
    );
  }
}

/// The published answer to this very question, if there is one.
Fatwa? publishedTwin(String question, {Iterable<Fatwa>? among}) {
  String plain(String t) => normalizeArabic(t).replaceAll(RegExp(r'[^\u0621-\u064Aa-z0-9]+'), '');
  final q = plain(question);
  if (q.length < 8) return null;
  Fatwa? found;
  for (final f in among ?? Repository.instance.fatwas) {
    if (among == null && !Cloud.instance.isRemote(f.id)) continue;
    if (plain(f.question) == q && (found == null || f.date.compareTo(found.date) >= 0)) found = f;
  }
  return found;
}

enum TwinChoice { update, again }

/// The question was answered and published before: change that answer, or publish another one?
Future<TwinChoice?> askTwin(BuildContext context, Fatwa f) => showDialog<TwinChoice>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('هذا السؤال منشور من قبل'),
        content: Text('نُشر جوابه في التطبيق${Hijri.parse(f.date) == null ? '' : ' يوم ${Hijri.parse(f.date)}'}.\n\n'
            'الأفضل تحديث الجواب المنشور، حتى لا يتكرر في التطبيق ولا في القناة.'),
        actionsOverflowButtonSpacing: 4,
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx, TwinChoice.update), child: const Text('حدّث الجواب المنشور')),
          TextButton(onPressed: () => Navigator.pop(ctx, TwinChoice.again), child: const Text('انشره جوابًا آخر')),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
        ],
      ),
    );

/// Published in the app alone (the switch was off, or the request did not go): said
/// plainly, with a button that sends it to the channel. True when it was sent.
Future<bool> offerChannel(BuildContext context, {required Future<String?> Function() send, bool failed = false}) async {
  var bad = failed;
  while (context.mounted) {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(bad ? 'لم يصل إلى القناة' : 'نُشر في التطبيق فقط'),
        content: Text(bad
            ? 'الجواب محفوظ ومنشور في التطبيق، لكن طلب النشر في القناة لم يُرسل. تأكد من الإنترنت ثم أعد المحاولة.'
            : 'خيار «انشر في القناة» كان مطفأ، فلن يصل الجواب إلى تيليجرام. هل تريد نشره في القناة أيضًا؟'),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(bad ? 'أعد المحاولة' : 'انشره في القناة الآن')),
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('التطبيق يكفي')),
        ],
      ),
    );
    if (yes != true) return false;
    if (await send() == null) return true;
    bad = true;
  }
  return false;
}
