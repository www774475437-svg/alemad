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
