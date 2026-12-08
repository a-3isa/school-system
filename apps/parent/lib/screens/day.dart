import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../every.dart';
import '../strings.dart';
import '../theme.dart';
import '../widgets.dart';
import 'excuse.dart';
import 'home.dart';

/// The selected child's day at a glance: when they came in, where they are
/// now, and each lesson with its attendance.
class DayTab extends StatefulWidget {
  const DayTab({super.key, required this.api, required this.data});
  final Api api;
  final HomeData data;

  @override
  State<DayTab> createState() => _DayTabState();
}

class _DayTabState extends State<DayTab> {
  /// The selected child is shared with the other tabs, so it lives in [HomeData].
  String? get _childId => widget.data.childId;
  /// The child the day on screen belongs to.
  String? _dayFor;
  Map<String, dynamic>? _day;
  String? _error;
  DateTime? _loadedAt;
  late final Every _every;

  @override
  void initState() {
    super.initState();
    _every = Every(const Duration(seconds: 30), _load, active: () => widget.data.tab == 'day');
    widget.data.addListener(_childrenChanged);
    _childrenChanged();
  }

  @override
  void dispose() {
    widget.data.removeListener(_childrenChanged);
    _every.cancel();
    super.dispose();
  }

  /// The child changed (picked here or in another tab, or the list just loaded): show their day.
  /// Or the tab came back into view.
  void _childrenChanged() {
    if (mounted) _every.check();
    final id = _childId;
    if (id == null || id == _dayFor) return;
    _dayFor = id;
    _day = null;
    if (mounted) setState(() {});
    _load();
  }

  Future<void> _load() async {
    final id = _childId;
    if (id == null) return widget.data.load();
    try {
      final day = await widget.api.childToday(id, todayCairo());
      if (!mounted || id != _childId) return;
      setState(() {
        _day = day;
        _error = null;
        _loadedAt = DateTime.now();
      });
    } catch (e) {
      if (mounted) setState(() => _error = S.of(context).apiError(e));
    }
  }

  void _pick(String id) => widget.data.selectChild(id);

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = context.c;
    final data = widget.data;
    final kids = data.children;

    if (!data.loaded) return const Center(child: CircularProgressIndicator());

    return RefreshIndicator(
      color: c.primary,
      onRefresh: () async {
        await data.load();
        await _load();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
        children: [
          Row(children: [
            Crest(name: data.schoolName(Directionality.of(context) == TextDirection.rtl), image: data.crest),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.greeting(nowCairoHour(), data.me['name'] as String?), style: Brand.display(context, size: 17, height: 1.2)),
                const SizedBox(height: 1),
                Text(s.dayLine(todayCairo()), style: TextStyle(fontSize: 12, color: c.ink2)),
              ]),
            ),
            if (_loadedAt != null) _Updated(at: _loadedAt!),
          ]),
          const SizedBox(height: 14),
          for (final e in data.emergencies) ...[
            Notice(
              title: '${s.urgent}: ${s.written(e['title'] as String)}',
              text: e['body'] == null ? null : s.written(e['body'] as String),
              fg: c.aFg,
              bg: c.aBg,
              actions: [FilledButton(onPressed: () => data.acknowledge(e['id'] as String), child: Text(s.haveRead))],
            ),
            const SizedBox(height: 14),
          ],
          if (data.error != null && kids.isEmpty) ErrorBox(s.offline),
          if (kids.isEmpty && data.error == null) Padding(padding: const EdgeInsets.only(top: 24), child: Text(s.noChildren, style: TextStyle(color: c.ink2, fontSize: 15, height: 1.5))),
          if (kids.length > 1) ...[ChildSwitch(kids: kids, selected: _childId, onPick: _pick), const SizedBox(height: 14)],
          if (kids.length == 1) ...[
            Text('${kids.first['firstName']}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            if (kids.first['class']?['name'] != null) Text(ltr(kids.first['class']['name'] as String), style: TextStyle(fontSize: 13, color: c.ink2)),
            const SizedBox(height: 14),
          ],
          if (_error != null) ...[ErrorBox(_error!), const SizedBox(height: 14)],
          if (_day == null && kids.isNotEmpty && _error == null) const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
          if (_day != null) ..._dayView(context, _day!),
        ],
      ),
    );
  }

  /// Today's absence: the question when the child didn't come, what became of it, and the excuse's state.
  List<Widget> _absenceBlock(BuildContext context, Map<String, dynamic> day) {
    final s = S.of(context);
    final c = context.c;
    final id = _childId;
    final child = widget.data.child(id);
    if (id == null || child == null) return const [];
    final name = child['firstName'] as String;
    final gender = child['gender'] as String?;
    final check = day['check'] as Map<String, dynamic>?;
    final excuse = day['excuse'] as Map<String, dynamic>?;
    final answer = check?['answer'] as String?;
    final today = todayCairo();

    Future<void> writeExcuse() async {
      await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => ExcuseScreen(api: widget.api, child: child, date: today)));
      await _load();
    }

    Future<void> reply(bool knows) async {
      try {
        await widget.api.answerAbsence(id, today, knows);
        if (knows) {
          await _load();
          if (context.mounted) await writeExcuse();
        } else {
          await _load();
        }
      } catch (e) {
        if (mounted) setState(() => _error = S.of(context).apiError(e));
      }
    }

    Widget? notice;
    if (excuse != null) {
      final status = excuse['status'] as String;
      final why = (excuse['decisionNote'] as String?)?.trim();
      notice = switch (status) {
        'APPROVED' => Notice(title: s.excuseAccepted, fg: c.pFg, bg: c.pBg),
        'REJECTED' => Notice(title: s.excuseRejected(why == null || why.isEmpty ? null : why), fg: c.aFg, bg: c.aBg, actions: [FilledButton(onPressed: writeExcuse, child: Text(s.sendNewExcuse))]),
        _ => Notice(title: s.excusePending(name), fg: c.eFg, bg: c.eBg),
      };
    } else if (check != null) {
      notice = switch (answer) {
        null => Notice(
            title: s.didntCome(name, gender),
            text: '${s.doYouKnow} ${s.asked15}',
            fg: c.lFg,
            bg: c.lBg,
            actions: [FilledButton(onPressed: () => reply(true), child: Text(s.yesIKnow)), OutlinedButton(onPressed: () => reply(false), child: Text(s.noIDont))],
          ),
        'KNOWS' => Notice(title: s.pleaseExcuse, fg: c.lFg, bg: c.lBg, actions: [FilledButton(onPressed: writeExcuse, child: Text(s.sendExcuse))]),
        _ => Notice(title: s.schoolWillCall, fg: c.aFg, bg: c.aBg),
      };
    }
    return [if (notice != null) ...[notice, const SizedBox(height: 14)]];
  }

  /// Where the excuses sent for this child are, as a row that looks like a link, after the day itself.
  List<Widget> _excusesEntry(BuildContext context) {
    final child = widget.data.child(_childId);
    if (child == null) return const [];
    return [
      const SizedBox(height: 18),
      Panel(
        padding: EdgeInsets.zero,
        child: Material(
          type: MaterialType.transparency,
          child: ListTile(
            leading: Icon(Icons.edit_note_outlined, color: context.c.primary),
            title: Text(S.of(context).excusesTitle, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            trailing: Icon(Icons.chevron_right, color: context.c.ink3),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ExcusesScreen(api: widget.api, child: child))),
          ),
        ),
      ),
    ];
  }

  List<Widget> _dayView(BuildContext context, Map<String, dynamic> day) {
    final s = S.of(context);
    final c = context.c;
    final arrived = day['arrivedAt'] as String?;
    final left = day['leftAt'] as String?;
    final place = day['place'] as Map<String, dynamic>?;
    final lessons = (day['lessons'] as List).cast<Map<String, dynamic>>();
    final now = nowCairo();
    Map<String, dynamic>? current;
    for (final l in lessons) {
      if ((l['startTime'] as String).compareTo(now) <= 0 && now.compareTo(l['endTime'] as String) < 0) current = l;
    }
    final currentSubject = current?['subject'] as String?;
    final inCurrent = place != null && currentSubject != null && current?['room'] == place['name'];

    // Arrival and "where now" come from the gate and room readers: a school without smart bands has neither.
    final gates = widget.data.me['straps'] == true || arrived != null;
    return [
      ..._absenceBlock(context, day),
      if (gates) Semantics(
        container: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(arrived != null ? s.arrived(widget.data.child(_childId)?['gender'] as String?) : s.notArrived, style: TextStyle(fontSize: 13, color: c.ink2)),
          const SizedBox(height: 4),
          Text(arrived != null ? timeCairo(arrived) : '—',
              style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w600, height: 1.05, letterSpacing: -.3, fontFeatures: [FontFeature.tabularFigures()])),
          if (arrived != null) ...[const SizedBox(height: 4), Text(s.throughGate, style: TextStyle(fontSize: 14, color: c.ink2))],
          if (left != null) ...[const SizedBox(height: 6), Text(s.leftAt(timeCairo(left), widget.data.child(_childId)?['gender'] as String?), style: TextStyle(fontSize: 14, color: c.lFg, fontWeight: FontWeight.w600))],
        ]),
      ),
      if (place != null) ...[
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: c.pBg, borderRadius: BorderRadius.circular(10)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(inCurrent ? s.nowInLesson(currentSubject, place['name'] as String) : s.nowIn(place['name'] as String),
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: c.pFg)),
            const SizedBox(height: 3),
            Text(s.heardAt(timeCairo(place['heardAt'] as String)), style: TextStyle(fontSize: 13, height: 1.45, color: c.pFg)),
          ]),
        ),
      ],
      const SizedBox(height: 18),
      Text(s.lessons, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.ink2)),
      const SizedBox(height: 8),
      if (lessons.isEmpty) Text(s.noLessons, style: TextStyle(color: c.ink2)),
      for (final l in lessons) _LessonRow(lesson: l, now: now, current: identical(l, current), inRoom: inCurrent && identical(l, current)),
      ..._excusesEntry(context),
    ];
  }
}

class _LessonRow extends StatelessWidget {
  const _LessonRow({required this.lesson, required this.now, required this.current, required this.inRoom});
  final Map<String, dynamic> lesson;
  final String now;
  final bool current;
  final bool inRoom;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = context.c;
    final status = lesson['status'] as String?;
    final later = status == null && (lesson['startTime'] as String).compareTo(now) > 0;
    final Widget pill;
    if (status != null) {
      final st = c.status(status);
      pill = StatusPill(label: s.status(status), fg: st.fg, bg: st.bg, glyph: st.glyph);
    } else if (current) {
      pill = inRoom
          ? StatusPill(label: s.inLesson, fg: c.pFg, bg: c.pBg, glyph: '✓')
          : StatusPill(label: s.now, fg: c.primary, bg: c.unread, glyph: '•');
    } else if (later) {
      pill = StatusPill(label: s.later, fg: c.ink3, bg: Colors.transparent, glyph: '·', dashed: true);
    } else {
      pill = StatusPill(label: s.notMarked, fg: c.ink3, bg: Colors.transparent, glyph: '·', dashed: true);
    }
    final subject = lesson['subject'] as String? ?? s.period(lesson['period'] as int);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
      child: Row(children: [
        SizedBox(
          width: 44,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.p(lesson['period'] as int), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            Text(lesson['startTime'] as String, style: TextStyle(fontSize: 11, color: c.ink3, fontFeatures: const [FontFeature.tabularFigures()])),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(subject, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: later ? c.ink2 : c.ink)),
            if (lesson['room'] != null) Text(lesson['room'] as String, style: TextStyle(fontSize: 12, color: c.ink2)),
          ]),
        ),
        const SizedBox(width: 12),
        pill,
      ]),
    );
  }
}

/// "Updated just now", quietly, without moving anything.
class _Updated extends StatefulWidget {
  const _Updated({required this.at});
  final DateTime at;

  @override
  State<_Updated> createState() => _UpdatedState();
}

class _UpdatedState extends State<_Updated> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final c = context.c;
    final min = DateTime.now().difference(widget.at).inMinutes;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 6, height: 6, decoration: BoxDecoration(color: c.pFg, shape: BoxShape.circle)),
      const SizedBox(width: 6),
      Text(min < 1 ? s.justNow : s.minutesAgo(min), style: TextStyle(fontSize: 12, color: c.ink3)),
    ]);
  }
}
