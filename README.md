# 🐶 Doggy

함께 걷고, 동네의 흔적을 발견하는 반려견 산책 앱입니다.
GPS 산책 기록, 보호자가 확인하는 마킹 스팟, 가족 간 반려견 공유를 하나의 흐름으로 연결합니다.

## 주요 기능

| 기능 | 제공 내용 |
| --- | --- |
| 산책 기록 | 여러 반려견과 산책 시작·일시정지·완료, 경로·거리·시간 확인 |
| 기록 복구 | 산책 중 GPS 기록을 Drift DB에 저장하고 복구 |
| 마킹 확인 | 완료된 산책에서 최대 3곳의 후보를 지도에서 확인하고, 지금 또는 나중에 답변 |
| 동네 흔적 | 등록한 집 위치 주변 2km의 인기 스팟, 서로 다른 반려견 수, 가족 흔적 구분 |
| 가족 공유 | 가입 승인 후 반려견·산책 기록 공유, 관리자 위임·가족 구성원 관리 |
| 홈·프로필 | 날씨·산책 지수, 반려견과 집주소 관리, 알림 설정 |
| 커뮤니티 | 실종·목격·분양/입양 게시글, 사료·용품 리뷰와 사진 공유 |

## 앱 구성

| 탭 | 할 수 있는 일 |
| --- | --- |
| 홈 | 날씨·산책 지수, 반려견 정보와 오늘의 산책 현황 확인 |
| 지도 | 산책 기록과 흔적 지도 전환, 동네 인기 스팟과 가족 흔적 확인 |
| 커뮤니티 | 유형별 게시글 탐색, 사진·위치·후기 등록 |
| 프로필 | 반려견·집주소·가족 관리, 월간 산책 통계와 알림 설정 |

강아지 얼굴은 푸들·허스키·골든리트리버·진돗개·닥스훈트·말티푸·비숑·포메라니안의 픽셀 아이콘으로 표시합니다.

## 시스템 구조

![Flutter 앱, Spring Boot API, PostgreSQL 및 외부 서비스의 연결 구조](docs/diagrams/architecture.svg)

[구조도 원본 HTML](docs/diagrams/architecture.html)

앱은 Riverpod으로 상태를 관리하고 Dio로 API를 호출합니다. 산책 중 기록은 기기에 먼저 보관하며, 서버는 도메인 로직을 처리하고 JPA·QueryDSL로 PostgreSQL/PostGIS를 조회합니다. 날씨·대기질, 소셜 로그인과 푸시 알림은 외부 서비스와 연동합니다.

## 산책에서 마킹 스팟까지

![산책 기록, 후보 선별, 보호자 확인, 흔적 표시의 순서](docs/diagrams/walk-marking.svg)

[산책 흐름 원본 HTML](docs/diagrams/walk-marking.html)

- GPS 기록에서 머문 구간과 이동 상태를 검토하고, 주변 환경·보호자 답변 통계를 반영해 후보를 최대 3곳 선별합니다. 후보가 없을 수도 있습니다.
- 보호자는 후보 위치를 지도에서 확인하고 답변합니다. 산책 직후 답하지 않아도 기록에서 이어서 확인할 수 있습니다.
- 마킹이 맞다는 답변은 흔적에 반영하고, 아니라는 답변도 후보 검증 통계로 보관합니다.
- 인기 스팟의 수치는 서로 다른 반려견 수입니다. 같은 반려견이 반복 방문해도 마릿수가 계속 늘어나지는 않습니다.
- 시간과 강수 이력에 따라 흔적을 옅게 표시합니다. 실제 냄새의 잔존 여부를 측정하는 기능은 아닙니다.

## 가족과 함께 관리하기

![초대, 가입 신청, 관리자 확인을 거쳐 가족이 함께 반려견을 관리하는 흐름](docs/diagrams/household-sharing.svg)

[가족 공유 흐름 원본 HTML](docs/diagrams/household-sharing.html)

초대 코드로 가족 가입을 신청하고 관리자가 승인하면 반려견과 산책 기록을 함께 확인할 수 있습니다. 가족 구성원을 관리하거나 다른 구성원에게 관리자 역할을 넘길 수 있습니다.

## 기술 스택

| 영역 | 기술 |
| --- | --- |
| 앱 | Flutter · Dart 3.11 · Riverpod 2.6 |
| 통신·지도·위치 | Dio · Retrofit · 네이버 지도 SDK · Geolocator |
| 기기 저장소 | Drift/SQLite 산책 기록 · SharedPreferences 캐시 |
| API | Java 21 · Spring Boot 3.5 |
| 데이터 | PostgreSQL 16 · PostGIS · JPA/Hibernate Spatial · QueryDSL 5.1 |
| DB 변경 관리 | Flyway |
| 외부 연동 | Kakao/Google/Naver 로그인 · Firebase FCM · 기상청·대기질 API |
| 예약 작업 | Spring `@Scheduled` |
| 배포·운영 | GitHub Actions · Linux · systemd |

## 코드 구조

```text
backend/
  src/main/java/com/doggy/backend/
    domain/              user · dog · walk · household · place · community
    global/              날씨 · 알림 · 공통 설정
  src/main/resources/
    db/migration/        Flyway SQL
    application.properties.example
  src/test/              단위·로컬 DB 통합 테스트
frontend/
  lib/core/              API · 로컬 캐시 · 공통 기능
  lib/features/          화면 · 상태 관리 · Repository · 산책 로컬 DB
  test/                  Flutter 테스트
scripts/                 개발·운영 보조 도구 · 데이터 가져오기
docs/                    운영 가이드와 다이어그램
```

## 개발 환경

백엔드는 Java 21, 앱은 `frontend/pubspec.yaml`의 Dart SDK 조건을 만족하는 Flutter가 필요합니다. 개발 DB는 `docker-compose.yml`의 PostgreSQL/PostGIS 구성을 사용합니다.

실행 설정 항목은 [application.properties.example](backend/src/main/resources/application.properties.example)을 참고합니다. 지도와 알림을 사용하려면 해당 서비스의 플랫폼 설정도 필요합니다.

## 배포와 참고 문서

백엔드는 GitHub Actions로 테스트·빌드·배포를 자동화합니다. 모바일 앱은 Flutter로 빌드합니다.

| 문서 | 내용 |
| --- | --- |
| [배포 워크플로](.github/workflows/deploy-backend.yml) | 백엔드 테스트·빌드·배포 |
| [이미지 저장소](docs/image-storage.md) | 이미지 업로드·저장 설정 |
| [앱 버전 호환](docs/app-version-compatibility.md) | 지원 버전과 업데이트 안내 |
| [다이어그램](docs/diagrams/README.md) | 그림 원본과 수정·내보내기 방법 |

다이어그램은 [cathrynlavery/diagram-design](https://github.com/cathrynlavery/diagram-design)의 가이드를 적용했습니다. `docs/diagrams/*.html`을 원본으로 관리하고 GitHub README에는 SVG를 표시합니다.
