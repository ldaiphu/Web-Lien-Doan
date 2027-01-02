import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/screen/tournaments/set_sheet.dart';
import 'package:presentation/utils/exports.dart' show siteOrigin;
import 'package:presentation/utils/web_frame.dart';
import 'package:ui_kit/ui_kit.dart';

/// Address of the draw screen (second screen, `/boc-tham/man-hinh`).
String drawScreenUrl() => '${siteOrigin()}/boc-tham/man-hinh';

/// Where a unit sees a tournament's brackets on the site: the QR code on the draw screen and on
/// the sheets printed per unit open it.
String bracketsLink(String tournamentId) => '${siteOrigin()}/giai-dau?giai=$tournamentId&so-do=1';

/// Opens the draw screen in its own window, to drag onto the projector.
void openDrawScreen() => openWindow(drawScreenUrl(), 'karate-draw-screen');

/// The draw screen asks the window that opened it what to show.
const kDrawHello = 'hello';

/// The last list sent to the draw screen, kept in this browser so a draw screen opened later
/// shows it too.
const _playlistKey = 'karatelamdong.drawPlaylist';

/// What the draw screen shows: one bracket's first round, drawn line by line.
class DrawShow {
  final String id;
  final String event;
  final String category;
  final int? mat;
  final String? tournamentId;

  /// First-round lines top to bottom: the entrant's label ("Tên (Đơn vị)"), null for a bye.
  final List<String?> lines;

  const DrawShow({required this.id, required this.event, required this.category, this.mat, this.tournamentId, required this.lines});

  factory DrawShow.of(TournamentBracket b, {required String event, required String category, int? mat}) => DrawShow(
        id: '${b.id}-${b.drawNo}-${DateTime.now().millisecondsSinceEpoch}',
        event: event,
        category: category,
        mat: mat,
        tournamentId: b.tournamentId,
        lines: [for (final p in b.positions) p == null ? null : bracketLabel(b.entrants[p])],
      );

  factory DrawShow.fromJson(Map<String, dynamic> j) => DrawShow(
        id: j['id'] as String? ?? '',
        event: j['event'] as String? ?? '',
        category: j['category'] as String? ?? '',
        mat: (j['mat'] as num?)?.toInt(),
        tournamentId: j['tournament'] as String?,
        lines: [for (final l in (j['lines'] as List? ?? const [])) l as String?],
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'event': event, 'category': category, 'mat': mat, 'tournament': ?tournamentId, 'lines': lines};

  int get entrants => lines.where((l) => l != null).length;
}

/// Sends [show] to the draw screen; it plays the draw from the start.
void showDrawOnScreen(DrawShow show) => broadcastDraw(jsonEncode(show.toJson()));

/// Sends every draw in [shows] to the draw screen: it plays them one after the other, then keeps
/// showing the brackets in turn.
void showDrawsOnScreen(List<DrawShow> shows) {
  final text = jsonEncode({'list': [for (final s in shows) s.toJson()]});
  keepLocal(_playlistKey, text);
  broadcastDraw(text);
}

/// The right edge, above the middle: the first round's names reach the bottom left corner and the QR
/// code takes the bottom right one, so the buttons would cover them there.
class _SideButtons extends FloatingActionButtonLocation {
  const _SideButtons();

  @override
  Offset getOffset(ScaffoldPrelayoutGeometry g) =>
      Offset(g.scaffoldSize.width - g.floatingActionButtonSize.width - 16, g.scaffoldSize.height * 0.2);
}

/// The draw screen: names shuffle, then go one by one to their line on a bracket drawn like SET's
/// sheets, ready for the projector. A list plays each draw in turn, then shows the brackets one
/// after another until something new comes.
class DrawScreen extends StatefulWidget {
  /// Milliseconds between two names (tests pass a short one).
  final int? stepMs;

  /// Seconds each finished bracket stays on screen (tests pass a short one).
  final int holdSeconds;

  /// A draw to play at once (tests; the window otherwise waits for one).
  final DrawShow? initial;

  /// A list to play at once (tests).
  final List<DrawShow>? initialList;

  const DrawScreen({super.key, this.stepMs, this.holdSeconds = 8, this.initial, this.initialList});

  @override
  State<DrawScreen> createState() => _DrawScreenState();
}

class _DrawScreenState extends State<DrawScreen> {
  DrawShow? _show;
  late final void Function() _stop;
  Timer? _timer;

  /// The list being played, the draw of it on screen, and whether the draws are over (the
  /// brackets then only show in turn, complete).
  List<DrawShow> _list = const [];
  int _at = 0;
  bool _looping = false;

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
        _take(jsonDecode(m) as Map<String, dynamic>, play: true);
      } catch (_) {}
    });
    broadcastDraw(kDrawHello);
    final first = widget.initial;
    final list = widget.initialList;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (list != null) {
        _start(list, play: true);
      } else if (first != null) {
        _start([first], play: true);
      } else {
        // the list sent before this window opened: show its brackets in turn
        final kept = readLocal(_playlistKey);
        if (kept != null) {
          try {
            _take(jsonDecode(kept) as Map<String, dynamic>, play: false);
          } catch (_) {}
        }
      }
    });
  }

  @override
  void dispose() {
    _stop();
    _timer?.cancel();
    super.dispose();
  }

  void _take(Map<String, dynamic> j, {required bool play}) {
    final list = j['list'];
    if (list is List) {
      _start([for (final s in list) DrawShow.fromJson(s as Map<String, dynamic>)], play: play);
    } else {
      _start([DrawShow.fromJson(j)], play: play);
    }
  }

  void _start(List<DrawShow> list, {required bool play}) {
    if (list.isEmpty) return;
    _list = list;
    _looping = !play;
    _go(0);
  }

  /// Puts draw [i] of the list on screen: played name by name, or complete once the draws are over.
  void _go(int i) {
    _timer?.cancel();
    final show = _list[i % _list.length];
    _at = i % _list.length;
    final lines = [for (var k = 0; k < show.lines.length; k++) if (show.lines[k] != null) k]..shuffle(_rng);
    if (_looping) {
      setState(() {
        _show = show;
        _order = lines;
        _shown = lines.length;
        _shuffling = false;
      });
      _timer = Timer(Duration(seconds: widget.holdSeconds + 2), () => _next());
      return;
    }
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
        if (_shown >= _order.length) {
          t2.cancel();
          // a single draw stays; a list goes on after a pause
          if (_list.length > 1) _timer = Timer(Duration(seconds: widget.holdSeconds), _next);
          return;
        }
        setState(() => _shown++);
        _play2(_shown == _order.length ? 'done' : 'ding');
      });
    });
  }

  void _next() {
    if (!mounted || _list.isEmpty) return;
    if (_at + 1 >= _list.length) {
      // every draw played: the brackets go on showing in turn
      if (_list.length == 1) return;
      _looping = true;
    }
    _go(_at + 1);
  }

  int get _step {
    if (widget.stepMs != null) return widget.stepMs!;
    final n = max(1, _show?.entrants ?? 1);
    // a list keeps each draw short; one draw takes its time
    return _list.length > 1 ? (9000 / n).clamp(250, 900).round() : (16000 / n).clamp(450, 1300).round();
  }

  @override
  Widget build(BuildContext context) {
    final s = _show;
    return Scaffold(
      backgroundColor: s == null ? UIColor.ink : UIColor.white,
      floatingActionButtonLocation: const _SideButtons(),
      floatingActionButton: Column(mainAxisSize: MainAxisSize.min, children: [
        if (_list.length > 1) ...[
          FloatingActionButton.small(
            key: const ValueKey('draw-next'),
            heroTag: 'draw-next',
            tooltip: 'Sang nội dung tiếp theo',
            backgroundColor: UIColor.sidebar,
            foregroundColor: UIColor.white,
            onPressed: _next,
            child: const Icon(Icons.skip_next_rounded),
          ),
          const SizedBox(height: 8),
        ],
        FloatingActionButton.small(
          key: const ValueKey('draw-sound'),
          heroTag: 'draw-sound',
          tooltip: _sound ? 'Tắt âm thanh' : 'Bật âm thanh',
          backgroundColor: UIColor.sidebar,
          foregroundColor: _sound ? UIColor.boardGold : UIColor.onDarkMuted,
          onPressed: _toggleSound,
          child: Icon(_sound ? Icons.volume_up_rounded : Icons.volume_off_rounded),
        ),
      ]),
      body: SafeArea(
        child: s == null
            ? Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.account_tree_outlined, size: 64, color: UIColor.onDarkMuted),
                  const SizedBox(height: 16),
                  Text('Màn hình bốc thăm', style: AppTextStyle.h1.copyWith(color: UIColor.white)),
                  const SizedBox(height: 8),
                  Text('Kéo cửa sổ này sang máy chiếu. Trong "Bốc thăm & sơ đồ" bấm "Chiếu tất cả lên màn hình 2" '
                      '(hoặc "Chiếu lên màn hình 2" ở một nội dung) để bắt đầu.\n'
                      'Âm thanh: nút loa ở mép phải (trình duyệt cần một lần bấm vào trang này trước khi phát tiếng).',
                      textAlign: TextAlign.center, style: AppTextStyle.body.copyWith(color: UIColor.onDarkMuted)),
                ]),
              )
            : LayoutBuilder(builder: (context, box) => _stage(s, box)),
      ),
    );
  }

  Widget _stage(DrawShow s, BoxConstraints box) {
    final revealed = _order.take(_shown).toSet();
    final last = !_looping && _shown > 0 && _shown < _order.length + 1 ? _order[_shown - 1] : null;
    final done = !_shuffling && _shown >= _order.length;
    final waiting = [for (final (i, l) in s.lines.indexed) if (l != null && !revealed.contains(i)) l];
    final scale = (box.maxHeight / 1000).clamp(0.55, 1.6);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // the names still in the draw
      AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        height: done ? 0 : 84 * scale,
        color: UIColor.ink,
        padding: EdgeInsets.symmetric(horizontal: 18 * scale, vertical: 10 * scale),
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
      if (done && !_looping)
        Container(
          key: const ValueKey('draw-screen-done'),
          color: UIColor.ink,
          padding: EdgeInsets.symmetric(vertical: 6 * scale),
          child: Text('Đã bốc thăm xong · ${s.entrants} VĐV',
              textAlign: TextAlign.center, style: AppTextStyle.h2.copyWith(color: UIColor.boardGold, fontSize: 20 * scale)),
        ),
      Expanded(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 500),
          child: SetSheet(
            key: ValueKey('sheet:${s.id}'),
            event: s.event,
            category: '${_looping ? 'SƠ ĐỒ' : 'BỐC THĂM'} · ${s.category}',
            mat: s.mat,
            lines: s.lines,
            revealed: revealed,
            hot: last,
            qrLink: s.tournamentId == null ? null : bracketsLink(s.tournamentId!),
            progress: _list.length > 1 ? 'Nội dung ${_at + 1}/${_list.length}' : null,
          ),
        ),
      ),
    ]);
  }
}
