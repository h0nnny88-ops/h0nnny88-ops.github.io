import 'package:material_ui/material_ui.dart';

import '../dates.dart';
import 'common.dart';

const _palette = [
  0xFF3F6FB5, 0xFF7A5BB0, 0xFF3B8F5A, 0xFFC27A2C, 0xFFB5483F, 0xFF2F8C94, 0xFF9B4F7E, 0xFF5F6B76,
];

Future<void> addCategoryDialog(BuildContext context) async {
  final store = readStore(context);
  final name = await showDialog<String>(
      context: context, builder: (_) => const _CategoryDialog());
  if (name != null && name.trim().isNotEmpty) {
    await store.addCategory(name.trim(), _palette[store.categories.length % _palette.length]);
  }
}

class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog();
  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  final _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('카테고리 추가'),
        content: TextField(
            controller: _c,
            autofocus: true,
            decoration: const InputDecoration(labelText: '이름')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('취소')),
          FilledButton(
              onPressed: () => Navigator.pop(context, _c.text), child: const Text('추가')),
        ],
      );
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> with WidgetsBindingObserver {
  bool? _dnd, _notify;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // 시스템 설정에서 돌아오면 권한 상태를 다시 읽는다.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final d = readStore(context).device;
    final dnd = await d.hasDndAccess(), notify = await d.hasNotificationAccess();
    if (mounted) {
      setState(() {
        _dnd = dnd;
        _notify = notify;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = watchStore(context);
    final s = store.settings;
    return Scaffold(
      appBar: AppBar(title: const Text('설정')),
      body: ListView(children: [
        const SectionTitle('권한'),
        ListTile(
          title: const Text('알림'),
          subtitle: Text(_notify == true ? '허용됨' : '꺼져 있으면 알람과 알림이 울리지 않습니다'),
          trailing: _notify == true
              ? const Icon(Icons.check)
              : TextButton(
                  onPressed: store.device.requestNotificationAccess, child: const Text('허용')),
        ),
        ListTile(
          title: const Text('방해금지 모드 제어'),
          subtitle: Text(_dnd == true ? '허용됨' : '허용해야 타이머 중 방해금지가 켜집니다'),
          trailing: _dnd == true
              ? const Icon(Icons.check)
              : TextButton(onPressed: store.device.openDndSettings, child: const Text('허용')),
        ),
        const SectionTitle('타이머 · 알림'),
        SwitchListTile(
          title: const Text('타이머 중 방해금지'),
          subtitle: const Text('다음에 시작하는 타이머부터 적용됩니다'),
          value: s.useDnd,
          onChanged: (v) {
            s.useDnd = v;
            store.saveSettings();
          },
        ),
        SwitchListTile(
          title: const Text('하루 마감 알림'),
          subtitle: const Text('남은 할 일이 있으면 알려 줍니다'),
          value: s.eveningReminder,
          onChanged: (v) {
            s.eveningReminder = v;
            store.saveSettings();
          },
        ),
        if (s.eveningReminder)
          ListTile(
            title: const Text('마감 알림 시각'),
            trailing: Text(hm(s.eveningMinute)),
            onTap: () async {
              final t = await showTimePicker(
                  context: context,
                  initialTime:
                      TimeOfDay(hour: s.eveningMinute ~/ 60, minute: s.eveningMinute % 60));
              if (t == null) return;
              s.eveningMinute = t.hour * 60 + t.minute;
              await store.saveSettings();
            },
          ),
        SectionTitle('카테고리',
            trailing: TextButton(
                onPressed: () => addCategoryDialog(context), child: const Text('추가'))),
        for (final c in store.categories)
          ListTile(
            leading: CategoryDot(c),
            title: Text(c.name),
            trailing: IconButton(
              tooltip: '카테고리 삭제',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (await confirm(context, '"${c.name}" 카테고리를 삭제할까요?',
                    '이 카테고리의 할 일은 지워지지 않고 미분류로 표시됩니다.', '삭제')) {
                  await store.deleteCategory(c);
                }
              },
            ),
          ),
      ]),
    );
  }
}
