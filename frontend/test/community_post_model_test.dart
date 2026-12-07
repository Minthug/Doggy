import 'package:flutter_test/flutter_test.dart';
import 'package:doggy/features/community/data/models/community_post_model.dart';

void main() {
  Map<String, dynamic> postJson({Object? imageUrls}) => {
    'id': 1,
    'userId': 2,
    'nickname': '테스터',
    'type': 'LOST',
    'title': '게시글 제목',
    'content': '게시글 내용',
    if (imageUrls != null) 'imageUrls': imageUrls,
    'status': 'OPEN',
    'createdAt': '2026-10-27T12:00:00',
  };

  test('커뮤니티 게시글의 첨부 사진 순서를 유지한다', () {
    final post = CommunityPost.fromJson(
      postJson(imageUrls: ['/images/first.jpg', '/images/second.jpg']),
    );

    expect(post.imageUrls, ['/images/first.jpg', '/images/second.jpg']);
  });

  test('기존 게시글 응답에 사진 필드가 없어도 빈 목록으로 처리한다', () {
    final post = CommunityPost.fromJson(postJson());

    expect(post.imageUrls, isEmpty);
  });

  test('탈퇴한 사용자의 게시글은 계정 ID 없이 읽을 수 있다', () {
    final json = postJson()
      ..['userId'] = null
      ..['nickname'] = '탈퇴한 사용자'
      ..['status'] = 'RESOLVED';
    final post = CommunityPost.fromJson(json);
    expect(post.userId, isNull);
    expect(post.nickname, '탈퇴한 사용자');
    expect(post.content, '게시글 내용');
    expect(post.status, PostStatus.RESOLVED);
    expect(post.imageUrls, isEmpty);
  });
}
