import 'package:material_ui/material_ui.dart';

import '../dates.dart';
import 'category_editor.dart';
import 'category_icon.dart';
import 'common.dart';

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
      body: ListView(
        children: [
          const SectionTitle('권한'),
          ListTile(
            title: const Text('알림'),
            subtitle: Text(_notify == true ? '허용됨' : '꺼져 있으면 알람과 알림이 울리지 않습니다'),
            trailing: _notify == true
                ? const Icon(Icons.check)
                : TextButton(
                    onPressed: store.device.requestNotificationAccess,
                    child: const Text('허용'),
                  ),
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
                  initialTime: TimeOfDay(hour: s.eveningMinute ~/ 60, minute: s.eveningMinute % 60),
                );
                if (t == null) return;
                s.eveningMinute = t.hour * 60 + t.minute;
                await store.saveSettings();
              },
            ),
          SectionTitle(
            '카테고리',
            trailing: TextButton(
              onPressed: () => openCategoryEditor(context),
              child: const Text('추가'),
            ),
          ),
          for (final c in store.categories)
            ListTile(
              leading: CategoryIcon(c, size: 28),
              title: Text(c.name),
              onTap: () => openCategoryEditor(context, c),
              trailing: IconButton(
                tooltip: '카테고리 삭제',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (await confirm(
                    context,
                    '"${c.name}" 카테고리를 삭제할까요?',
                    '이 카테고리의 할 일은 지워지지 않고 미분류로 표시됩니다.',
                    '삭제',
                  )) {
                    await store.deleteCategory(c);
                  }
                },
              ),
            ),
        ],
      ),
    );
  }
}
