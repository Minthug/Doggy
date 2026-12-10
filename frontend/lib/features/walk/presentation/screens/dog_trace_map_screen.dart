import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../home/domain/providers/home_provider.dart';
import '../../../home/presentation/widgets/app_intro_gate.dart';
import '../../../../core/providers/household_change_provider.dart';
import '../../data/models/walk_model.dart';
import '../../data/repositories/walk_repository.dart';
import '../../domain/providers/walk_provider.dart';
import '../models/route_segments.dart';
import '../widgets/marking_scent_notice.dart';
import '../widgets/marking_spot_detail_sheet.dart';
import '../widgets/trace_affiliation.dart';
import '../widgets/walk_route_overlays.dart';

class DogTraceMapScreen extends ConsumerStatefulWidget {
  final bool active;
  final Widget Function(
    List<MarkingSpotMapItem>,
    ValueChanged<MarkingSpotMapItem>,
  )?
  mapBuilder;
  const DogTraceMapScreen({super.key, this.mapBuilder, this.active = true});

  @override
  ConsumerState<DogTraceMapScreen> createState() => _DogTraceMapScreenState();
}

class _DogTraceMapScreenState extends ConsumerState<DogTraceMapScreen> {
  NaverMapController? _controller;
  List<MarkingSpotMapItem> _spots = [];
  Timer? _loadTimer;
  int _loadRequest = 0;
  int _drawRequest = 0;
  bool _todayOnly = true;
  bool _loading = true;
  String? _error;
  bool _detailOpen = false;
  bool _focusPending = true;
  MarkingSpotMapScope _scope = MarkingSpotMapScope.family;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scheduleLoad();
    });
  }

  @override
  void didUpdateWidget(covariant DogTraceMapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active != oldWidget.active) {
      _loadTimer?.cancel();
      _loadRequest++;
      _drawRequest++;
    }
    if (widget.active && !oldWidget.active) {
      _focusPending = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !widget.active) return;
        ref.invalidate(walkHistoryProvider);
        _scheduleLoad();
      });
    }
  }

  @override
  void dispose() {
    _loadTimer?.cancel();
    _loadRequest++;
    _drawRequest++;
    _controller = null;
    super.dispose();
  }

  void _scheduleLoad() {
    if (!widget.active) return;
    _loadTimer?.cancel();
    _loadRequest++;
    _loadTimer = Timer(const Duration(milliseconds: 400), _loadSpots);
  }

  Future<void> _loadSpots() async {
    if (!mounted || !widget.active) return;
    final request = ++_loadRequest;
    setState(() {
      _loading = true;
      _error = null;
    });
    List<MarkingSpotMapItem> spots = [];
    String? error;
    try {
      final change = ref.read(householdChangeProvider);
      if (change != null) await change;
      if (!mounted || request != _loadRequest) return;
      final profile = ref.read(userProfileProvider).valueOrNull;
      final bounds = _controller != null
          ? await _controller!.getContentBounds()
          : profile?.hasNeighborhood == true
          ? NLatLngBounds(
              southWest: NLatLng(
                profile!.homeLat! - .015,
                profile.homeLng! - .015,
              ),
              northEast: NLatLng(
                profile.homeLat! + .015,
                profile.homeLng! + .015,
              ),
            )
          : null;
      if (!mounted || request != _loadRequest) return;
      if (bounds != null) {
        if (bounds.northEast.latitude - bounds.southWest.latitude > .5 ||
            bounds.northEast.longitude - bounds.southWest.longitude > .5) {
          error = '지도를 확대하면 마킹 스팟을 볼 수 있어요';
        } else {
          spots = await ref
              .read(walkRepositoryProvider)
              .getMapMarkingSpots(
                south: bounds.southWest.latitude,
                west: bounds.southWest.longitude,
                north: bounds.northEast.latitude,
                east: bounds.northEast.longitude,
                days: _todayOnly ? 1 : 3,
                scope: _scope,
              );
          spots = spots.where(_scope.includes).toList();
        }
      } else {
        error = '주소를 등록하면 내 동네 마킹 스팟을 볼 수 있어요';
      }
    } catch (_) {
      error = '마킹 스팟을 불러오지 못했어요';
    }
    if (!mounted || request != _loadRequest) return;
    setState(() {
      _spots = spots;
      _loading = false;
      _error = error;
    });
    _drawMap();
  }

  Future<void> _openSpot(MarkingSpotMapItem spot) async {
    if (_detailOpen || !mounted) return;
    _detailOpen = true;
    try {
      await showMarkingSpotDetail(
        context,
        spotId: spot.id,
        title: spot.familyDogCount > 0 && spot.otherDogCount > 0
            ? '함께 마킹한 장소'
            : spot.familyDogCount > 0
            ? '우리 강아지가 마킹한 장소'
            : '다른 강아지가 마킹한 장소',
        lastVisitedAt: spot.lastVisitedAt,
        color: spot.familyDogCount > 0 ? familyTraceColor : otherMarkingColor,
      );
    } finally {
      _detailOpen = false;
    }
  }

  void _filter(bool todayOnly) {
    if (_todayOnly == todayOnly) return;
    setState(() {
      _todayOnly = todayOnly;
      _focusPending = _scope == MarkingSpotMapScope.family;
      _spots = [];
      _loading = true;
    });
    _drawMap();
    _scheduleLoad();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(userProfileProvider);
    ref.listen(userProfileProvider, (_, next) {
      if (!next.isLoading) _scheduleLoad();
    });
    ref.listen(familyMapWalkDetailsProvider(_todayOnly ? 1 : 3), (_, next) {
      if (!next.isLoading) {
        _drawMap();
      }
    });
    final routes = ref.watch(familyMapWalkDetailsProvider(_todayOnly ? 1 : 3));
    final stats = ref.watch(todayWalkStatsProvider);
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child:
                widget.mapBuilder?.call(_spots, _openSpot) ??
                NaverMap(
                  options: const NaverMapViewOptions(
                    initialCameraPosition: NCameraPosition(
                      target: NLatLng(37.21850, 126.94530),
                      zoom: 16,
                    ),
                    liteModeEnable: true,
                    activeLayerGroups: [],
                    buildingHeight: 0,
                    lightness: .18,
                    symbolScale: .55,
                    consumeSymbolTapEvents: false,
                    scaleBarEnable: false,
                    locationButtonEnable: false,
                    compassEnable: false,
                    rotationGesturesEnable: false,
                    tiltGesturesEnable: false,
                  ),
                  onMapReady: (controller) {
                    _controller = controller;
                    _drawMap();
                  },
                  onCameraIdle: _scheduleLoad,
                ),
          ),
          Positioned(
            top: top + 12,
            right: 16,
            child: IconButton.filledTonal(
              tooltip: '앱 사용 안내',
              icon: const Icon(Icons.info_outline),
              onPressed: () => showDialog<bool>(
                context: context,
                builder: (_) => const AppIntroDialog(),
              ),
            ),
          ),
          Positioned(
            top: top + 68,
            left: 16,
            right: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: _decoration(22),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _filterChip('오늘', true),
                      _filterChip('최근 3일', false),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: _decoration(22),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final scope in MarkingSpotMapScope.values)
                        _scopeChip(scope),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 11,
                  ),
                  decoration: _decoration(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_scope != MarkingSpotMapScope.others) ...[
                        const _MapLegend(
                          label: '우리 가족 산책 경로 · 초록 선',
                          route: true,
                        ),
                        const SizedBox(height: 7),
                      ],
                      const Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.pets,
                                color: familyTraceColor,
                                size: 16,
                              ),
                              Text(' 우리 강아지  ', style: TextStyle(fontSize: 11)),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.pets,
                                color: otherMarkingColor,
                                size: 16,
                              ),
                              Text(' 다른 강아지  ', style: TextStyle(fontSize: 11)),
                            ],
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.pets,
                                color: familyTraceColor,
                                size: 12,
                              ),
                              Icon(
                                Icons.pets,
                                color: otherMarkingColor,
                                size: 12,
                              ),
                              Text(' 함께', style: TextStyle(fontSize: 11)),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: _MarkingSummaryCard(
              count: _spots.length,
              scope: _scope,
              loading: _loading,
              error:
                  _error ??
                  (_scope != MarkingSpotMapScope.others && routes.hasError
                      ? '산책 경로를 불러오지 못했어요'
                      : null),
              todayOnly: _todayOnly,
              distance: stats.valueOrNull?.distanceText ?? '0m',
              duration: stats.valueOrNull?.durationText ?? '0분',
              onRetry: () {
                ref.invalidate(
                  familyMapWalkDetailsProvider(_todayOnly ? 1 : 3),
                );
                _scheduleLoad();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, bool today) => InkWell(
    borderRadius: BorderRadius.circular(18),
    onTap: () => _filter(today),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        color: _todayOnly == today
            ? const Color(0xFF4CAF50)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: _todayOnly == today ? Colors.white : Colors.black54,
          fontSize: 13,
          fontWeight: FontWeight.bold,
        ),
      ),
    ),
  );

  Widget _scopeChip(MarkingSpotMapScope scope) => InkWell(
    borderRadius: BorderRadius.circular(18),
    onTap: () {
      if (_scope == scope) return;
      setState(() {
        _scope = scope;
        _spots = [];
        _loading = true;
        _focusPending = false;
      });
      _drawMap();
      _scheduleLoad();
    },
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: _scope == scope ? familyTraceColor : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(
        scope.label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: _scope == scope ? Colors.white : Colors.black54,
        ),
      ),
    ),
  );

  Future<void> _drawMap() async {
    final controller = _controller;
    if (controller == null || !widget.active) return;
    final request = ++_drawRequest;
    bool current() =>
        mounted && request == _drawRequest && controller == _controller;
    try {
      await controller.clearOverlays();
      if (!current()) return;
      final details = ref.read(
        familyMapWalkDetailsProvider(_todayOnly ? 1 : 3),
      );
      final segments =
          _scope == MarkingSpotMapScope.others ||
              details.isLoading ||
              details.hasError
          ? <List<NLatLng>>[]
          : [
              for (final detail in details.valueOrNull ?? <WalkDetail>[])
                ...parseRouteSegments(detail.routeGeoJson),
            ];
      for (final (index, segment) in segments.indexed) {
        if (!current()) return;
        await controller.addOverlay(
          NPolylineOverlay(
            id: 'my-route-outline-$index',
            coords: segment,
            color: const Color(0xFFF5F8F3).withValues(alpha: .9),
            width: 9,
            lineCap: NLineCap.round,
            lineJoin: NLineJoin.round,
          ),
        );
        if (!current()) return;
        await controller.addOverlay(
          NPolylineOverlay(
            id: 'my-route-$index',
            coords: segment,
            color: familyTraceColor,
            width: 6,
            lineCap: NLineCap.round,
            lineJoin: NLineJoin.round,
          ),
        );
      }
      for (final spot in _spots) {
        if (!current()) return;
        final shared = spot.familyDogCount > 0 && spot.otherDogCount > 0;
        final marker = NMarker(
          id: 'marking-spot-${spot.id}',
          position: NLatLng(spot.lat, spot.lng),
          icon: const NOverlayImage.fromAssetImage(
            'assets/markers/route/spot-family.png',
          ),
          iconTintColor: spot.familyDogCount > 0
              ? Colors.transparent
              : otherMarkingColor,
          size: Size.square(shared ? 32 : 42),
          anchor: NPoint(shared ? .85 : .5, .5),
          alpha: markingScentOpacity(
            lastVisitedAt: spot.lastVisitedAt,
            lastRainAt: spot.lastRainAt,
          ),
          isForceShowIcon: true,
          isHideCollidedMarkers: false,
        )..setOnTapListener((_) => _openSpot(spot));
        await controller.addOverlay(marker);
        if (shared && current()) {
          final other = NMarker(
            id: 'marking-spot-other-${spot.id}',
            position: NLatLng(spot.lat, spot.lng),
            icon: const NOverlayImage.fromAssetImage(
              'assets/markers/route/spot-family.png',
            ),
            iconTintColor: otherMarkingColor,
            size: const Size(32, 32),
            anchor: const NPoint(.15, .5),
            alpha: marker.alpha,
            isForceShowIcon: true,
            isHideCollidedMarkers: false,
          )..setOnTapListener((_) => _openSpot(spot));
          await controller.addOverlay(other);
        }
      }
      if (!mounted) return;
      if (!current() ||
          !_focusPending ||
          details.isLoading ||
          details.hasError) {
        return;
      }
      final points = segments.expand((segment) => segment).toList();
      if (points.isEmpty && _loading) return;
      if (points.isEmpty) {
        points.addAll(_spots.map((spot) => NLatLng(spot.lat, spot.lng)));
      }
      if (points.isNotEmpty) {
        await showWalkRouteOverview(
          controller,
          points,
          padding: EdgeInsets.fromLTRB(
            36,
            MediaQuery.paddingOf(context).top + 250,
            36,
            230,
          ),
        );
      } else {
        final home = ref.read(userProfileProvider).valueOrNull;
        if (home?.hasNeighborhood != true) return;
        await controller.updateCamera(
          NCameraUpdate.scrollAndZoomTo(
            target: NLatLng(home!.homeLat!, home.homeLng!),
            zoom: 14.5,
          ),
        );
      }
      if (current()) _focusPending = false;
    } catch (error) {
      if (mounted) debugPrint('마킹 지도 표시 실패: $error');
    }
  }
}

BoxDecoration _decoration(double radius) => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(radius),
  boxShadow: [
    BoxShadow(
      color: Colors.black.withValues(alpha: .12),
      blurRadius: 12,
      offset: const Offset(0, 3),
    ),
  ],
);

class _MapLegend extends StatelessWidget {
  final String label;
  final bool route;
  const _MapLegend({required this.label, this.route = false});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        width: 28,
        height: 20,
        child: Center(
          child: route
              ? Container(
                  width: 28,
                  height: 5,
                  decoration: BoxDecoration(
                    color: familyTraceColor,
                    borderRadius: BorderRadius.circular(3),
                  ),
                )
              : const Icon(Icons.pets, color: familyTraceColor, size: 20),
        ),
      ),
      const SizedBox(width: 9),
      Flexible(
        child: Text(
          label,
          style: const TextStyle(fontSize: 12, color: Colors.black87),
        ),
      ),
    ],
  );
}

class _MarkingSummaryCard extends StatelessWidget {
  final int count;
  final MarkingSpotMapScope scope;
  final bool loading;
  final bool todayOnly;
  final String? error;
  final String distance;
  final String duration;
  final VoidCallback onRetry;
  const _MarkingSummaryCard({
    required this.count,
    required this.scope,
    required this.loading,
    required this.todayOnly,
    required this.error,
    required this.distance,
    required this.duration,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: _decoration(20),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.pets, color: familyTraceColor, size: 28),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                loading
                    ? '우리 강아지의 마킹 스팟을 불러오고 있어요'
                    : error ??
                          (count == 0
                              ? '이 지도에 ${scope.label} 마킹 스팟이 없어요'
                              : '${scope.label} 마킹 스팟 $count곳'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        if (error != null)
          TextButton(onPressed: onRetry, child: const Text('다시 불러오기')),
        if (!loading && error == null) ...[
          const SizedBox(height: 8),
          Text(
            count == 0
                ? '지도를 이동하거나 조회 조건을 바꿔보세요.'
                : '${todayOnly ? '오늘' : '최근 3일'} 현재 지도 안의 장소를 최대 100곳 보여요.\n발바닥을 누르면 이곳에 남은 강아지의 흔적을 볼 수 있어요.',
            style: TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFFF0F7ED),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.directions_walk,
                color: familyTraceColor,
                size: 22,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('오늘의 산책', style: TextStyle(fontSize: 12)),
              ),
              Text(
                '$distance · $duration',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
