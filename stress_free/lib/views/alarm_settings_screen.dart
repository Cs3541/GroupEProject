import 'package:flutter/material.dart';
import '../presenters/alarm_presenter.dart';
import '../presenters/sleep_session_presenter.dart';

class AlarmSettingsScreen extends StatefulWidget {
  const AlarmSettingsScreen({
    super.key, 
    required AlarmPresenter alarmPresenter, 
    required SleepSessionPresenter sleepPresenter})
    : _alarmPresenter = alarmPresenter,
      _sleepPresenter = sleepPresenter;

  final AlarmPresenter _alarmPresenter;
  final SleepSessionPresenter _sleepPresenter;

  @override
  State<AlarmSettingsScreen> createState() => _AlarmSettingsScreenState();
}

class _AlarmSettingsScreenState extends State<AlarmSettingsScreen> {
  // Stores user inputs until Save succeeds.
  late bool _alarmOn;
  late TimeOfDay _alarmTime;
  late String _alarmSound;
  late bool _notificationsOn;
  late bool _mathStop;
  late String _alarmName;
  String? _nameError;

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _alarmOn = widget._alarmPresenter.alarmOn;
    _alarmTime = widget._alarmPresenter.alarmTime;
    _alarmSound = widget._alarmPresenter.alarmSound;
    _notificationsOn = widget._alarmPresenter.notificationsOn;
    _mathStop = widget._alarmPresenter.mathStop;
    _alarmName = widget._alarmPresenter.alarmName;
  }

  Future<void> _save() async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _nameError = null;
    });
    final success = await widget._alarmPresenter.updateAlarm(
      _alarmOn,
      _alarmTime,
      _alarmSound,
      _notificationsOn,
      _mathStop,
      _alarmName,
    );
    if (!mounted) return;
    if (success) {
      Navigator.pop(context);
    } else {
      setState((){
        _nameError = widget._alarmPresenter.error ??
        'Unable to save alarm.';
        _isSaving = false;
      });
    }
  }

  Future<void> clearSessions() async {
  final confirm = await showDialog<bool>(
    context: context,
    builder: (context) {
      return AlertDialog(
        title: const Text('Clear Sleep Sessions?'),
        content: const Text(
          'Are you sure you want to delete all saved sleep sessions? '
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear Sessions'),
          ),
        ],
      );
    },
  );

  if (confirm == true) {
    await widget._sleepPresenter.clearSleepSessions();
  }
}

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Alarm Settings')),
      body: Column(
        children: [
          Row(
            // Alarm On or Off
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Alarm On or Off:'),
              Switch(
                value: _alarmOn,
                onChanged: (value) => setState(() => _alarmOn = value),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Alarm Time:'),
              ElevatedButton(
                onPressed: () async {
                  final picked = await showTimePicker(
                    context: context,
                    initialTime: _alarmTime,
                  );
                  if (!mounted || picked == null) return;
                  setState(() => _alarmTime = picked);
                },
                child: Text(_alarmTime.format(context)),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Alarm Sound:'),
              DropdownButton<String>(
                value: _alarmSound,
                hint: const Text('Select a sound'),
                items: widget._alarmPresenter.alarmSounds.entries.map((entry) {
                  return DropdownMenuItem(value: entry.value, child: Text(entry.key));
                }).toList(),
                onChanged: (value) {
                  if (value != null) {  
                    setState(() {
                      _alarmSound = value;
                    });
                  }
                } 
              )
            ]
  
          ),
          Row(
            // Bedtime Notifications
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Bedtime Notifications:'),
              Switch(
                value: _notificationsOn,
                onChanged: (value) => setState(() => _notificationsOn = value),
              )
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Complete Math Problem to Stop:'),
              Switch(
                value: _mathStop,
                onChanged: (value) => setState(() => _mathStop = value),
              )
            ],
          ),

          Row(
            // Alarm Name
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Alarm Name:'),
              Expanded(
                child: TextFormField(
                  initialValue: _alarmName,
                  decoration: InputDecoration(
                    hintText: 'Alarm name',
                    errorText: _nameError,
                  ),
                  onChanged: (value) => _alarmName = value,
                  onFieldSubmitted: (_) => _save(),
                ),
              ),
            ],
          ),
          ElevatedButton(
             style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white
            ),
            onPressed: clearSessions,
            child: const Text('Clear Sleep Sessions')
          ),
          ElevatedButton(
            onPressed:_isSaving ? null: _save, 
            child: const Text('Save')
          )
        ],
      ),
    );
  }
}
