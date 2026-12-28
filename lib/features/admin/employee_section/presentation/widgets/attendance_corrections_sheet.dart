import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../../../../../core/databases/api/dio_consumer.dart';
import '../../../../../core/helpers/json_safe_parser.dart';
import '../../../../../platform/tenant_scope.dart';
import '../../data/models/employee_attendance_history_model.dart';

Future<void> showAttendanceCorrections(
  BuildContext context, {
  String? employeeId,
  EmployeeAttendanceDay? day,
}) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CorrectionSheet(employeeId: employeeId, day: day),
    );

class _CorrectionSheet extends StatefulWidget {
  const _CorrectionSheet({this.employeeId, this.day});

  final String? employeeId;
  final EmployeeAttendanceDay? day;

  @override
  State<_CorrectionSheet> createState() => _CorrectionSheetState();
}

class _CorrectionSheetState extends State<_CorrectionSheet> {
  final _api = Get.find<DioConsumer>();
  final _lease = PlatformRuntime.lease;
  final _reason = TextEditingController();
  List<Map<String, dynamic>> _rows = [];
  late DateTime _date;
  TimeOfDay? _checkIn;
  TimeOfDay? _checkOut;
  bool _nextDay = false;
  bool _busy = false;
  bool _showForm = false;
  String? _error;

  bool get _reviewing => widget.employeeId != null;
  bool get _active =>
      mounted && (!PlatformRuntime.installed || PlatformRuntime.valid(_lease));

  @override
  void initState() {
    super.initState();
    final day = widget.day;
    _date = DateTime.tryParse(day?.date ?? '') ?? DateTime.now();
    final checkIn = day?.firstCheckIn?.toLocal();
    final checkOut = (day?.actualCheckOut ?? day?.lastCheckOut)?.toLocal();
    if (checkIn != null) _checkIn = TimeOfDay.fromDateTime(checkIn);
    if (checkOut != null) {
      _checkOut = TimeOfDay.fromDateTime(checkOut);
      _nextDay = DateFormat('yyyy-MM-dd').format(checkOut) != day?.date;
    }
    _showForm = day != null;
    _perform(_load);
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (!_active || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (_active) setState(() => _error = error.toString());
    } finally {
      if (_active) setState(() => _busy = false);
    }
  }

  Future<void> _load() async {
    final response = await _api.get(
      _reviewing
          ? 'admin/attendance-corrections'
          : 'employee/attendance-corrections',
      queryParameters: _reviewing ? {'employee_id': widget.employeeId} : null,
    );
    final payload = asMap(response.data);
    if (payload['status'] != 'success') {
      throw StateError(
          asString(payload['message'], 'correctionUnavailable'.tr));
    }
    if (_active) {
      setState(() => _rows = mapList(payload['corrections'], (row) => row));
    }
  }

  String _time(TimeOfDay value) =>
      '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  Future<void> _submit() async {
    final checkIn = _checkIn;
    final checkOut = _checkOut;
    final reason = _reason.text.trim();
    if (checkIn == null || checkOut == null || reason.isEmpty) {
      setState(() => _error = 'correctionRequired'.tr);
      return;
    }
    await _perform(() async {
      await _api.post('employee/attendance-corrections', data: {
        'work_date': DateFormat('yyyy-MM-dd').format(_date),
        'check_in': _time(checkIn),
        'check_out': _time(checkOut),
        'next_day': _nextDay,
        'reason': reason,
      });
      if (!_active) return;
      _reason.clear();
      setState(() => _showForm = false);
      await _load();
    });
  }

  Future<void> _review(int id, bool approve) async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _ReviewNote(approve: approve),
    );
    if (note == null || !_active) return;
    await _perform(() async {
      final response =
          await _api.post('admin/attendance-corrections/$id/review', data: {
        'decision': approve ? 'approved' : 'rejected',
        'review_note': note,
      });
      if (!mounted || !_active) return;
      if (asBool(asMap(response.data)['payroll_issued'])) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('correctionIssuedNotice'.tr)),
        );
      }
      await _load();
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final first = DateTime(now.year - 1, now.month, now.day);
    final selected = await showDatePicker(
      context: context,
      firstDate: _date.isBefore(first) ? _date : first,
      lastDate: now,
      initialDate: _date.isAfter(now) ? now : _date,
    );
    if (selected != null && _active && selected != _date) {
      setState(() {
        _date = selected;
        _checkIn = null;
        _checkOut = null;
        _nextDay = false;
      });
    }
  }

  Future<void> _pickTime(bool arrival) async {
    final value = await showTimePicker(
      context: context,
      initialTime: (arrival ? _checkIn : _checkOut) ??
          TimeOfDay(hour: arrival ? 9 : 17, minute: 0),
    );
    if (value == null || !_active) return;
    setState(() {
      if (arrival) {
        _checkIn = value;
      } else {
        _checkOut = value;
      }
    });
  }

  Widget _requestForm() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            leading: const Icon(Icons.calendar_today_outlined),
            title: Text(DateFormat('yyyy-MM-dd').format(_date)),
            onTap: _busy ? null : _pickDate,
          ),
          ListTile(
            title: Text('correctionCheckIn'.tr),
            trailing: Text(_checkIn?.format(context) ?? '—'),
            onTap: _busy ? null : () => _pickTime(true),
          ),
          ListTile(
            title: Text('correctionCheckOut'.tr),
            trailing: Text(_checkOut?.format(context) ?? '—'),
            onTap: _busy ? null : () => _pickTime(false),
          ),
          CheckboxListTile(
            title: Text('correctionNextDay'.tr),
            value: _nextDay,
            onChanged: _busy
                ? null
                : (value) => setState(() => _nextDay = value ?? false),
          ),
          TextField(
            controller: _reason,
            enabled: !_busy,
            maxLength: 1000,
            maxLines: 2,
            decoration: InputDecoration(labelText: 'correctionReason'.tr),
          ),
          FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text('correctionSend'.tr)),
        ],
      );

  Widget _requestRow(Map<String, dynamic> row) {
    final status = row['status'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${row['work_date']} · ${'correctionStatus_$status'.tr}'),
            Text('${row['check_in_at']} → ${row['check_out_at']}',
                textDirection: TextDirection.ltr),
            Text(asString(row['reason'])),
            if (asNullableString(row['review_note']) case final note?)
              Text(note),
            if (asBool(row['payroll_issued']))
              Text('correctionIssuedNotice'.tr),
            if (_reviewing && status == 'pending')
              Wrap(spacing: 8, children: [
                FilledButton(
                  onPressed:
                      _busy ? null : () => _review(asInt(row['id']), true),
                  child: Text('correctionApprove'.tr),
                ),
                OutlinedButton(
                  onPressed:
                      _busy ? null : () => _review(asInt(row['id']), false),
                  child: Text('correctionReject'.tr),
                ),
              ]),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .75,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(children: [
                  Expanded(
                      child: Text('attendanceCorrections'.tr,
                          style: Theme.of(context).textTheme.titleLarge)),
                  IconButton(
                      onPressed: _busy ? null : () => _perform(_load),
                      icon: const Icon(Icons.refresh)),
                ]),
                if (_busy) const LinearProgressIndicator(),
                if (_error case final error?)
                  Text(error,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                if (!_reviewing)
                  if (_showForm)
                    _requestForm()
                  else
                    OutlinedButton.icon(
                      onPressed:
                          _busy ? null : () => setState(() => _showForm = true),
                      icon: const Icon(Icons.add),
                      label: Text('correctionNew'.tr),
                    ),
                if (_rows.isEmpty && !_busy && _error == null)
                  Text('correctionNone'.tr),
                for (final row in _rows) _requestRow(row),
              ],
            ),
          ),
        ),
      );
}

class _ReviewNote extends StatefulWidget {
  const _ReviewNote({required this.approve});

  final bool approve;

  @override
  State<_ReviewNote> createState() => _ReviewNoteState();
}

class _ReviewNoteState extends State<_ReviewNote> {
  final _form = GlobalKey<FormState>();
  String _note = '';

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(
            (widget.approve ? 'correctionApprove' : 'correctionReject').tr),
        content: Form(
          key: _form,
          child: TextFormField(
            maxLength: 1000,
            decoration: InputDecoration(labelText: 'correctionReviewNote'.tr),
            onChanged: (value) => _note = value.trim(),
            validator: (_) => !widget.approve && _note.isEmpty
                ? 'correctionRequired'.tr
                : null,
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('cancel'.tr)),
          FilledButton(
            onPressed: () {
              if (_form.currentState!.validate()) Navigator.pop(context, _note);
            },
            child: Text(
                (widget.approve ? 'correctionApprove' : 'correctionReject').tr),
          ),
        ],
      );
}
