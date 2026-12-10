import 'dart:convert';
import 'package:flutter/material.dart';
import '../../data/models/walk_model.dart';
import 'dog_face_icon.dart';

class WalkMeetDogTile extends StatelessWidget {
  final WalkMeetDog dog;
  final Widget? trailing;
  const WalkMeetDogTile({super.key, required this.dog, this.trailing});

  ImageProvider? _photo() {
    final image = dog.profileImage;
    if (image == null || image.isEmpty) return null;
    if (!image.startsWith('data:image')) return NetworkImage(image);
    try {
      return MemoryImage(base64Decode(image.split(',').last));
    } on FormatException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo();
    final fallback = DogFaceIcon(variant: dog.id, size: 40);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          ClipOval(
            child: photo == null
                ? fallback
                : Image(
                    image: photo,
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => fallback,
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dog.name.trim().isEmpty ? '이름 없는 강아지' : dog.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                if (dog.breed?.isNotEmpty == true)
                  Text(
                    dog.breed!,
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                if (dog.warnings.isNotEmpty)
                  Wrap(
                    spacing: 4,
                    children: dog.warnings
                        .map(
                          (warning) => Text(
                            '⚠️ ${_warningLabel(warning)}',
                            style: const TextStyle(
                              color: Color(0xFFE65100),
                              fontSize: 11,
                            ),
                          ),
                        )
                        .toList(),
                  ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  String _warningLabel(String warning) => switch (warning) {
    'AGGRESSIVE' => '사나움',
    'BITING' => '물림 주의',
    'JUMPING' => '달려듦',
    'ESCAPING' => '도주 주의',
    'BARKING' => '짖음 주의',
    _ => warning,
  };
}
