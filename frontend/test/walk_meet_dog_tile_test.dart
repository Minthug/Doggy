import 'dart:convert';
import 'package:doggy/features/walk/data/models/walk_model.dart';
import 'package:doggy/features/walk/presentation/widgets/dog_face_icon.dart';
import 'package:doggy/features/walk/presentation/widgets/walk_meet_dog_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('여러 강아지를 각자의 이름과 사진으로 표시하고 즐겨찾기를 유지한다', (tester) async {
    var favorites = 0;
    final dogs = [
      WalkMeetDog(id: 1, name: '보리', breed: '푸들', warnings: ['BITING']),
      WalkMeetDog(
        id: 2,
        name: '구름',
        warnings: [],
        profileImage:
            'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              for (final dog in dogs)
                WalkMeetDogTile(
                  dog: dog,
                  trailing: IconButton(
                    onPressed: () => favorites++,
                    icon: const Icon(Icons.star_border),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('보리'), findsOneWidget);
    expect(find.text('구름'), findsOneWidget);
    expect(find.text('푸들'), findsOneWidget);
    expect(find.text('⚠️ 물림 주의'), findsOneWidget);
    expect(find.byType(DogFaceIcon), findsOneWidget);
    final photo = tester
        .widgetList<Image>(find.byType(Image))
        .singleWhere((image) => image.image is MemoryImage);
    expect(
      (photo.image as MemoryImage).bytes,
      base64Decode(dogs[1].profileImage!.split(',').last),
    );
    await tester.tap(find.byIcon(Icons.star_border).first);
    expect(favorites, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('이름과 사진이 없으면 강아지용 기본 표시를 사용한다', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: WalkMeetDogTile(
          dog: WalkMeetDog(
            id: 2,
            name: '',
            profileImage: 'data:image/png;base64,???',
            warnings: [],
          ),
        ),
      ),
    );
    expect(find.text('이름 없는 강아지'), findsOneWidget);
    expect(find.byType(DogFaceIcon), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
