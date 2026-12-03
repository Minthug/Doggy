import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import '../../data/models/walk_model.dart';
import '../models/route_segments.dart';
import '../widgets/walk_route_overlays.dart';
import '../widgets/walk_route_replay_button.dart';

Future<bool> showMarkingFeedbackSheet(
  BuildContext context, {
  required List<MarkingSpotCandidate> candidates,
  required String? routeGeoJson,
  required Future<void> Function(Map<String, bool>) onSubmit,
  Widget? mapOverride,
}) async {
  if (candidates.isEmpty) return false;
  final ordered = List<MarkingSpotCandidate>.of(candidates)
    ..sort((a, b) {
      final first = DateTime.tryParse(a.detectedAt ?? '');
      final second = DateTime.tryParse(b.detectedAt ?? '');
      if (first == null) return second == null ? 0 : 1;
      if (second == null) return -1;
      return first.compareTo(second);
    });
  final answers = <String, bool>{};
  final mapKey = GlobalKey<_MarkingCandidatesMapState>();
  var submitting = false;
  var activeIndex = 0;

  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFFF5F8F1),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheetState) {
        final candidate = ordered[activeIndex];
        void select(int index) {
          if (submitting) return;
          setSheetState(() => activeIndex = index);
          mapKey.currentState?.focus(index);
        }

        Future<void> submit() async {
          setSheetState(() => submitting = true);
          try {
            await onSubmit(Map.of(answers));
            if (ctx.mounted) Navigator.pop(ctx, true);
          } catch (_) {
            if (ctx.mounted) {
              setSheetState(() => submitting = false);
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(content: Text('저장하지 못했어요. 다시 시도해주세요')),
              );
            }
          }
        }

        return SizedBox(
          height: MediaQuery.sizeOf(ctx).height * 0.94,
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.route, color: walkRouteAccent),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          '산책의 흔적',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '닫기',
                        onPressed: submitting ? null : () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      mapOverride ??
                          _MarkingCandidatesMap(
                            key: mapKey,
                            candidates: ordered,
                            routeGeoJson: routeGeoJson,
                            onSelected: select,
                          ),
                      Positioned(
                        top: 12,
                        right: 12,
                        child: FilledButton.tonalIcon(
                          onPressed: submitting
                              ? null
                              : () => mapKey.currentState?.showAll(),
                          icon: const Icon(Icons.fit_screen, size: 18),
                          label: const Text('전체 경로'),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: walkRouteAccent,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(ctx).height * 0.32,
                  ),
                  child: SingleChildScrollView(
                    key: ValueKey(activeIndex),
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (final (index, item) in ordered.indexed)
                              ChoiceChip(
                                label: Text('${index + 1}번'),
                                avatar: answers.containsKey(item.candidateKey)
                                    ? Icon(
                                        answers[item.candidateKey] == true
                                            ? Icons.check
                                            : Icons.close,
                                        size: 16,
                                      )
                                    : null,
                                showCheckmark: false,
                                selected: activeIndex == index,
                                onSelected: submitting
                                    ? null
                                    : (_) => select(index),
                              ),
                            Text(
                              '${answers.length}/${ordered.length}곳 확인',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          '마킹한 곳이 있나요?',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${candidate.timeText} 무렵 · ${candidate.dwellText} 머문 곳',
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            for (final (marked, label) in [
                              (true, '했어요'),
                              (false, '아니에요'),
                            ]) ...[
                              Expanded(
                                child: ChoiceChip(
                                  label: SizedBox(
                                    width: double.infinity,
                                    child: Text(
                                      label,
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  showCheckmark: false,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                    horizontal: 12,
                                  ),
                                  selected:
                                      answers[candidate.candidateKey] == marked,
                                  onSelected: submitting
                                      ? null
                                      : (_) => setSheetState(
                                          () =>
                                              answers[candidate.candidateKey] =
                                                  marked,
                                        ),
                                ),
                              ),
                              if (marked) const SizedBox(width: 12),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: Row(
                    children: [
                      IconButton.outlined(
                        tooltip: '이전 장소',
                        onPressed: submitting || activeIndex == 0
                            ? null
                            : () => select(activeIndex - 1),
                        icon: const Icon(Icons.arrow_back),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed:
                              submitting ||
                                  (activeIndex == ordered.length - 1
                                      ? answers.length != ordered.length
                                      : !answers.containsKey(
                                          candidate.candidateKey,
                                        ))
                              ? null
                              : activeIndex == ordered.length - 1
                              ? submit
                              : () => select(activeIndex + 1),
                          style: FilledButton.styleFrom(
                            backgroundColor: walkRouteAccent,
                          ),
                          child: Text(
                            submitting
                                ? '저장 중…'
                                : activeIndex == ordered.length - 1
                                ? '확인 저장'
                                : '다음 장소',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: submitting ? null : () => Navigator.pop(ctx),
                  child: const Text('이번에는 건너뛰기'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  if (saved == true && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('마킹 확인을 저장했어요')));
  }
  return saved ?? false;
}

class _MarkingCandidatesMap extends StatefulWidget {
  final List<MarkingSpotCandidate> candidates;
  final String? routeGeoJson;
  final ValueChanged<int> onSelected;

  const _MarkingCandidatesMap({
    super.key,
    required this.candidates,
    required this.routeGeoJson,
    required this.onSelected,
  });

  @override
  State<_MarkingCandidatesMap> createState() => _MarkingCandidatesMapState();
}

class _MarkingCandidatesMapState extends State<_MarkingCandidatesMap> {
  NaverMapController? _controller;
  final _markers = <NMarker>[];
  final _positions = <NLatLng>[];
  final _paths = <NPathOverlay>[];
  final _walker = createWalkReplayWalker();
  final _footprints = createWalkReplayFootprints();
  final _replayKey = GlobalKey<WalkRouteReplayButtonState>();
  int _selectedIndex = 0;
  int? _pendingFocus;
  bool _ready = false;

  @override
  void dispose() {
    _controller = null;
    super.dispose();
  }

  Future<void> focus(int index) async {
    _replayKey.currentState?.stop();
    _selectedIndex = index;
    _pendingFocus = index;
    if (!_ready || !mounted) return;
    for (final (i, marker) in _markers.indexed) {
      marker.setIcon(_icon(i, i == index));
    }
    try {
      final candidate = widget.candidates[index];
      await _controller?.updateCamera(
        NCameraUpdate.scrollAndZoomTo(
          target: NLatLng(candidate.lat, candidate.lng),
          zoom: 17,
        ),
      );
    } catch (_) {
      // 시트를 닫는 중에는 카메라 이동을 중단한다.
    }
  }

  Future<void> showAll() async {
    _replayKey.currentState?.stop();
    _pendingFocus = null;
    if (!_ready || !mounted || _positions.isEmpty) return;
    try {
      await showWalkRouteOverview(_controller!, _positions);
    } catch (_) {
      // 시트를 닫는 중에는 카메라 이동을 중단한다.
    }
  }

  NOverlayImage _icon(int index, bool selected) => NOverlayImage.fromAssetImage(
    'assets/markers/route/candidate-${index + 1}${selected ? '-active' : ''}.png',
  );

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      NaverMap(
        options: NaverMapViewOptions(
          initialCameraPosition: NCameraPosition(
            target: NLatLng(
              widget.candidates.first.lat,
              widget.candidates.first.lng,
            ),
            zoom: 16,
          ),
          locationButtonEnable: false,
          rotationGesturesEnable: false,
          tiltGesturesEnable: false,
        ),
        onMapReady: (controller) async {
          _controller = controller;
          try {
            _positions.addAll(
              await addWalkRouteOverlays(
                context: context,
                controller: controller,
                segments: parseRouteSegments(widget.routeGeoJson),
                idPrefix: 'candidate',
                paths: _paths,
                walker: _walker,
                footprints: _footprints,
              ),
            );
            for (final (index, candidate) in widget.candidates.indexed) {
              if (!mounted) return;
              final position = NLatLng(candidate.lat, candidate.lng);
              _positions.add(position);
              final marker = NMarker(
                id: 'candidate-${candidate.candidateKey}',
                position: position,
                icon: _icon(index, index == _selectedIndex),
                size: const Size(32, 32),
                anchor: const NPoint(0.5, 0.5),
                isForceShowIcon: true,
                isHideCollidedMarkers: false,
              )..setOnTapListener((_) => widget.onSelected(index));
              _markers.add(marker);
              await controller.addOverlay(marker);
            }
            if (!mounted) return;
            _ready = true;
            setState(() {});
            final pending = _pendingFocus;
            if (pending == null) {
              await showAll();
            } else {
              await focus(pending);
            }
          } catch (error) {
            debugPrint('마킹 후보 지도 표시 실패: $error');
          }
        },
      ),
      Positioned(
        top: 12,
        left: 12,
        child: WalkRouteReplayButton(
          key: _replayKey,
          paths: _ready ? _paths : const [],
          walker: _walker,
          footprints: _footprints,
          spots: _markers,
          onPrepare: () => showWalkRouteOverview(_controller!, _positions),
        ),
      ),
    ],
  );
}
