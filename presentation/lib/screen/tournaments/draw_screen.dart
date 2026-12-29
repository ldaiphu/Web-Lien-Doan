import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/utils/exports.dart' show siteOrigin;
import 'package:presentation/utils/web_frame.dart';
import 'package:ui_kit/ui_kit.dart';

/// Address of the draw screen (second screen, `/boc-tham/man-hinh`).
String drawScreenUrl() => '${siteOrigin()}/boc-tham/man-hinh';

/// Opens the draw screen in its own window, to drag onto the projector.
void openDrawScreen() => openWindow(drawScreenUrl(), 'karate-draw-screen');

/// The draw screen asks the window that opened it what to show.
const kDrawHello = 'hello';

/// What the draw screen shows: one bracket's first round, drawn line by line.
class DrawShow {
  final String id;
  final String event;
  final String category;
  final int? mat;

  /// First-round lines top to bottom: the entrant's label ("Tên (Đơn vị)"), null for a bye.
  final List<String?> lines;

  const DrawShow({required this.id, required this.event, required this.category, this.mat, required this.lines});

  factory DrawShow.of(TournamentBracket b, {required String event, required String category, int? mat}) => DrawShow(
        id: '${b.id}-${b.drawNo}-${DateTime.now().millisecondsSinceEpoch}',
        event: event,
        category: category,
        mat: mat,
        lines: [for (final p in b.positions) p == null ? null : bracketLabel(b.entrants[p])],
      );

  factory DrawShow.fromJson(Map<String, dynamic> j) => DrawShow(
        id: j['id'] as String? ?? '',
        event: j['event'] as String? ?? '',
        category: j['category'] as String? ?? '',
        mat: (j['mat'] as num?)?.toInt(),
        lines: [for (final l in (j['lines'] as List? ?? const [])) l as String?],
      );

  Map<String, dynamic> toJson() => {'id': id, 'event': event, 'category': category, 'mat': mat, 'lines': lines};

  int get entrants => lines.where((l) => l != null).length;
}

/// Sends [show] to the draw screen; it plays the draw from the start.
void showDrawOnScreen(DrawShow show) => broadcastDraw(jsonEncode(show.toJson()));

/// The draw screen: the entrants shuffle, then go one by one to their line on a black screen,
/// AKA red above AO blue on each pair, ready for the projector.
class DrawScreen extends StatefulWidget {
  /// Milliseconds between two names (tests pass a short one).
  final int? stepMs;

  /// A draw to play at once (tests; the window otherwise waits for one).
  final DrawShow? initial;

  const DrawScreen({super.key, this.stepMs, this.initial});

  @override
  State<DrawScreen> createState() => _DrawScreenState();
}

class _DrawScreenState extends State<DrawScreen> {
  DrawShow? _show;
  late final void Function() _stop;
  Timer? _timer;

  /// Lines in the order they are revealed, and how many are shown.
  List<int> _order = const [];
  int _shown = 0;

  /// Shuffling before the first name lands.
  bool _shuffling = false;
  List<String> _pool = const [];
  final _rng = Random();

  /// Lottery-drum sounds, on unless switched off on this computer.
  bool _sound = readLocal(_soundKey) != 'off';
  static const _soundKey = 'karatelamdong.drawSound';

  void _play2(String kind) {
    if (_sound) drawSound(kind);
  }

  void _toggleSound() {
    setState(() => _sound = !_sound);
    keepLocal(_soundKey, _sound ? null : 'off');
    if (_sound) drawSound('ding');
  }

  @override
  void initState() {
    super.initState();
    _stop = listenDraw((m) {
      if (m == kDrawHello) return;
      try {
        _play(DrawShow.fromJson(jsonDecode(m) as Map<String, dynamic>));
      } catch (_) {}
    });
    broadcastDraw(kDrawHello);
    final first = widget.initial;
    if (first != null) WidgetsBinding.instance.addPostFrameCallback((_) => _play(first));
  }

  @override
  void dispose() {
    _stop();
    _timer?.cancel();
    super.dispose();
  }

  int get _step => widget.stepMs ?? (_show == null ? 800 : (16000 / max(1, _show!.entrants)).clamp(450, 1300).round());

  void _play(DrawShow show) {
    _timer?.cancel();
    final lines = [for (var i = 0; i < show.lines.length; i++) if (show.lines[i] != null) i]..shuffle(_rng);
    setState(() {
      _show = show;
      _order = lines;
      _shown = 0;
      _shuffling = true;
      _pool = [for (final l in show.lines) ?l]..shuffle(_rng);
    });
    var ticks = 0;
    // about two seconds of names shuffling, then one name a step
    _timer = Timer.periodic(const Duration(milliseconds: 160), (t) {
      if (!mounted) return t.cancel();
      ticks++;
      if (ticks < 12) {
        setState(() => _pool = [..._pool]..shuffle(_rng));
        _play2('tick');
        return;
      }
      t.cancel();
      setState(() => _shuffling = false);
      _timer = Timer.periodic(Duration(milliseconds: _step), (t2) {
        if (!mounted) return t2.cancel();
        if (_shown >= _order.length) return t2.cancel();
        setState(() => _shown++);
        _play2(_shown == _order.length ? 'done' : 'ding');
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _show;
    return Scaffold(
      backgroundColor: UIColor.ink,
      floatingActionButton: FloatingActionButton.small(
        key: const ValueKey('draw-sound'),
        tooltip: _sound ? 'Tắt âm thanh' : 'Bật âm thanh',
        backgroundColor: UIColor.sidebar,
        foregroundColor: _sound ? UIColor.boardGold : UIColor.onDarkMuted,
        onPressed: _toggleSound,
        child: Icon(_sound ? Icons.volume_up_rounded : Icons.volume_off_rounded),
      ),
      body: SafeArea(
        child: s == null
            ? Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.account_tree_outlined, size: 64, color: UIColor.onDarkMuted),
                  const SizedBox(height: 16),
                  Text('Màn hình bốc thăm', style: AppTextStyle.h1.copyWith(color: UIColor.white)),
                  const SizedBox(height: 8),
                  Text('Kéo cửa sổ này sang máy chiếu. Bấm "Chiếu lên màn hình 2" trong "Bốc thăm & sơ đồ" để bắt đầu.\n'
                      'Âm thanh: nút loa ở góc dưới bên phải (trình duyệt cần một lần bấm vào trang này trước khi phát tiếng).',
                      textAlign: TextAlign.center, style: AppTextStyle.body.copyWith(color: UIColor.onDarkMuted)),
                ]),
              )
            : LayoutBuilder(builder: (context, box) => _stage(s, box)),
      ),
    );
  }

  Widget _stage(DrawShow s, BoxConstraints box) {
    final revealed = _order.take(_shown).toSet();
    final last = _shown > 0 ? _order[_shown - 1] : null;
    final done = !_shuffling && _shown >= _order.length;
    final waiting = [for (final (i, l) in s.lines.indexed) if (l != null && !revealed.contains(i)) l];
    final pairs = s.lines.length ~/ 2;
    final cols = pairs > 8 ? 2 : 1;
    final scale = (box.maxHeight / 1000).clamp(0.55, 1.6);
    return Padding(
      padding: EdgeInsets.all(24 * scale),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.event, style: AppTextStyle.eyebrow.copyWith(color: UIColor.onDarkMuted, fontSize: 16 * scale)),
              Text('BỐC THĂM · ${s.category}', style: AppTextStyle.banner.copyWith(color: UIColor.white, fontSize: 34 * scale)),
            ]),
          ),
          if (s.mat != null) Text('THẢM ${s.mat}', style: AppTextStyle.banner.copyWith(color: UIColor.boardGold, fontSize: 30 * scale)),
        ]),
        SizedBox(height: 14 * scale),
        // the names still in the draw
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          height: done ? 0 : 92 * scale,
          child: SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final n in _shuffling ? _pool : waiting)
                AnimatedContainer(
                  key: ValueKey('pool:$n'),
                  duration: const Duration(milliseconds: 150),
                  padding: EdgeInsets.symmetric(horizontal: 12 * scale, vertical: 6 * scale),
                  decoration: BoxDecoration(color: UIColor.sidebar, borderRadius: BorderRadius.circular(20), border: Border.all(color: UIColor.boardGold)),
                  child: Text(n, style: AppTextStyle.bodyStrong.copyWith(color: UIColor.white, fontSize: 14 * scale)),
                ),
            ]),
          ),
        ),
        if (done)
          Padding(
            key: const ValueKey('draw-screen-done'),
            padding: EdgeInsets.only(bottom: 8 * scale),
            child: Text('Đã bốc thăm xong · ${s.entrants} VĐV', style: AppTextStyle.h2.copyWith(color: UIColor.boardGold, fontSize: 22 * scale)),
          ),
        SizedBox(height: 8 * scale),
        Expanded(
          child: LayoutBuilder(builder: (context, area) {
            final rows = (pairs / cols).ceil();
            final h = area.maxHeight / max(1, rows);
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var c = 0; c < cols; c++) ...[
                if (c > 0) SizedBox(width: 24 * scale),
                Expanded(
                  child: Column(children: [
                    for (var r = 0; r < rows; r++)
                      if (c * rows + r < pairs) SizedBox(height: h, child: _pair(s, c * rows + r, revealed, last, scale, h)),
                  ]),
                ),
              ],
            ]);
          }),
        ),
      ]),
    );
  }

  Widget _pair(DrawShow s, int j, Set<int> revealed, int? last, double scale, double h) {
    Widget line(int i, bool aka) {
      final name = s.lines[i];
      final shown = name != null && revealed.contains(i);
      final bye = name == null;
      final hot = i == last;
      final color = aka ? UIColor.scoreAka : UIColor.scoreAo;
      return Expanded(
        child: AnimatedContainer(
          key: ValueKey('draw-line:$i'),
          duration: const Duration(milliseconds: 350),
          margin: EdgeInsets.symmetric(vertical: 1.5 * scale),
          padding: EdgeInsets.symmetric(horizontal: 10 * scale),
          decoration: BoxDecoration(
            color: shown ? color.withValues(alpha: hot ? 0.55 : 0.28) : UIColor.sidebar,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: hot ? UIColor.boardGold : color.withValues(alpha: 0.7), width: hot ? 2 : 1),
          ),
          alignment: Alignment.centerLeft,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(position: Tween(begin: const Offset(0, -0.6), end: Offset.zero).animate(a), child: child),
            ),
            child: Text(
              shown ? name : (bye ? (revealed.length == _order.length ? 'đi thẳng' : '') : ''),
              key: ValueKey('$i-$shown'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.bodyStrong.copyWith(
                color: bye ? UIColor.onDarkMuted : UIColor.white,
                fontSize: (h * 0.2).clamp(10, 26),
                fontStyle: bye ? FontStyle.italic : FontStyle.normal,
              ),
            ),
          ),
        ),
      );
    }

    return Row(children: [
      SizedBox(
        width: 34 * scale,
        child: Text('${j + 1}', textAlign: TextAlign.center, style: AppTextStyle.bodyStrong.copyWith(color: UIColor.onDarkMuted, fontSize: 14 * scale)),
      ),
      Expanded(child: Column(children: [line(2 * j, true), line(2 * j + 1, false)])),
    ]);
  }
}
