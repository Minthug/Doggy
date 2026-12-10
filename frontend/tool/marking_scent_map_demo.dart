// Local demonstration only: run with BASE_URL and dummy TEST_EMAIL/TEST_PASSWORD.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:doggy/core/api/api_config.dart';
import 'package:doggy/core/naver_map_init.dart';
import 'package:doggy/features/walk/data/models/walk_model.dart';
import 'package:doggy/features/walk/presentation/widgets/marking_dog_chart.dart';
import 'package:doggy/features/walk/presentation/widgets/marking_scent_notice.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initNaverMap();
  runApp(const MaterialApp(home: ScentMapDemo()));
}

class ScentMapDemo extends StatefulWidget {
  const ScentMapDemo({super.key});
  @override
  State<ScentMapDemo> createState() => _ScentMapDemoState();
}

class _ScentMapDemoState extends State<ScentMapDemo> {
  static const labels = ['1 · 선명함', '2 · 조금 옅음', '3 · 많이 옅음'];
  late final Future<List<MarkingSpotDetail>> _spots = _load();
  int _selected = 0;
  NaverMapController? _map;

  Future<List<MarkingSpotDetail>> _load() async {
    final dio = Dio(BaseOptions(baseUrl: validatedApiBaseUrl()));
    final login = await dio.post(
      '/api/auth/login',
      data: {
        'email': const String.fromEnvironment('TEST_EMAIL'),
        'password': const String.fromEnvironment('TEST_PASSWORD'),
      },
    );
    dio.options.headers['Authorization'] =
        'Bearer ${login.data['accessToken']}';
    final ids = const String.fromEnvironment('SPOT_IDS').split(',');
    return Future.wait(
      ids.map((id) async {
        final response = await dio.get('/api/walks/marking-spots/$id');
        return MarkingSpotDetail.fromJson(
          response.data as Map<String, dynamic>,
        );
      }),
    );
  }

  Future<void> _draw(List<MarkingSpotDetail> spots) async {
    for (var i = 0; i < spots.length; i++) {
      final spot = spots[i];
      final index = i;
      final marker = NMarker(
        id: 'scent-${spot.id}',
        position: NLatLng(spot.lat, spot.lng),
        icon: const NOverlayImage.fromAssetImage(
          'assets/markers/marking_spot_paw.png',
        ),
        size: const Size(52, 60),
        anchor: const NPoint(0.5, 1),
        alpha: markingScentOpacity(
          lastVisitedAt: spot.lastVisitedAt,
          lastRainAt: spot.lastRainAt,
        ),
        caption: NOverlayCaption(text: labels[i]),
        isForceShowIcon: true,
        isHideCollidedMarkers: false,
      );
      marker.setOnTapListener((_) => setState(() => _selected = index));
      await _map!.addOverlay(marker);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('마킹 스팟 · 3단계 로컬 테스트')),
    body: FutureBuilder<List<MarkingSpotDetail>>(
      future: _spots,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(child: Text('로컬 서버의 더미 스팟을 불러오지 못했어요'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final spots = snapshot.data!;
        final selected = spots[_selected];
        return Column(
          children: [
            Expanded(
              child: NaverMap(
                options: NaverMapViewOptions(
                  initialCameraPosition: NCameraPosition(
                    target: NLatLng(spots[1].lat, spots[1].lng),
                    zoom: 15.8,
                  ),
                  locationButtonEnable: false,
                  compassEnable: false,
                ),
                onMapReady: (controller) {
                  _map = controller;
                  _draw(spots);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    children: [
                      for (var i = 0; i < spots.length; i++)
                        ChoiceChip(
                          label: Text(labels[i]),
                          selected: _selected == i,
                          onSelected: (_) => setState(() => _selected = i),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '5마리가 마킹한 스팟',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 2),
                  MarkingDogChart(
                    dogCount: selected.visits.length,
                    lastVisitedAt: selected.lastVisitedAt,
                    lastRainAt: selected.lastRainAt,
                  ),
                  MarkingScentNotice(
                    lastVisitedAt: selected.lastVisitedAt,
                    lastRainAt: selected.lastRainAt,
                  ),
                  if (_selected == 0) const Text('최근 마킹 · 이후 강수 관측 없음'),
                  const SizedBox(height: 8),
                  const Text(
                    '더미 강수·마킹 기록입니다. 실제 날씨나 냄새 농도가 아닙니다.',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}
