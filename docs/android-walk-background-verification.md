# Android 산책 백그라운드 검증

검증일: 2026-12-17 (Asia/Seoul).

## 환경과 범위

- Android 15 / API 35 Google Play 에뮬레이터 한 대.
- 실제 운영 서버와 Firebase를 사용하고, 기존 테스트 계정 두 개로 근접 상황을 재현했다.
- 위치는 실제 사용자와 겹치지 않는 고정 모의 좌표를 사용했다.
- 각 조건에서 화면을 끈 상태를 약 2분 유지했다. 상대를 약 100m 밖에 85초 둔 뒤 약 20m로 접근시키고 같은 위치를 반복 전송했다.
- 앱에 배터리 최적화 예외를 추가하지 않았다.
- 이 결과는 에뮬레이터 검증이며, 실제 휴대폰의 GPS 수신 품질·제조사 절전 정책·장시간 배터리 소모를 검증한 결과는 아니다.

## 결과

| 조건 | 화면 꺼짐 시간 | 위치 요청 성공 | 접근 전 기기 알림 | 접근 후 기기 알림 | 반복 후 누적 알림 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 일반 화면 꺼짐 | 118.6초 | 10회 | 0회 | 1회 | 1회 |
| 배터리 절전 켬 | 119.4초 | 10회 | 0회 | 1회 | 1회 |
| Wi-Fi→모바일 전환, 20초 단절 후 복구 | 120.1초 | 9회 | 0회 | 1회 | 1회 |
| 강제 Doze (`IDLE`) | 119.0초 | 11회 | 0회 | 1회 | 1회 |

각 조건에서 위치용 foreground service가 유지됐고, 접근 후 실제 만남 기록에는 상대 강아지 2마리가 포함됐다. 네트워크가 복구된 뒤에는 수동 재시도 없이 위치 전송이 재개됐다. 강제 Doze는 시작·접근·반복·종료 시 `IDLE` 상태를 확인했다.

검증 후 테스트 산책을 종료하고 화면·절전 모드·Wi-Fi·모바일 데이터 설정을 검증 전 상태로 복구했다.

## 확인 과정에서 수정한 문제

산책 화면이 `tracking` 상태이거나 저장된 경로가 한 점이라도 있으면 “산책 경로를 기록하고 있어요”를 표시했다. 따라서 경로 기록 후 GPS 오류가 발생하면 끊김 안내와 재시도 버튼이 가려졌다.

실제 추적 상태가 `tracking`일 때만 정상 안내를 표시하도록 수정했다. 기존 경로가 있는 상태에서 위치 서비스 꺼짐·오류·시간 초과가 발생해도 안내와 재시도를 유지하는 회귀 테스트를 추가했다.

산책 화면 테스트 7개와 정적 분석, Android APK 빌드가 통과했다. 수정 APK를 설치한 뒤 실제 앱에서 GPS를 끄고 시스템 안내 창을 닫았을 때 오류 안내와 재시도 버튼이 보이는 것, GPS를 켜고 재시도하면 정상 기록 상태로 복구되는 것도 확인했다.

## 재현 조건

산책은 앱이 화면에 보일 때 시작한다. 화면을 끄기 전에 정확한 위치 권한과 위치용 foreground service 실행을 확인한다.

```sh
adb shell input keyevent 223
adb shell cmd power set-mode 1
adb shell dumpsys deviceidle force-idle
```

위 명령은 조건별로 따로 적용한다. 네트워크 검증은 Wi-Fi를 끄고 모바일 데이터를 유지한 뒤, 모바일 데이터도 20초 끊었다가 복구했다.

```sh
adb shell dumpsys deviceidle unforce
adb shell cmd power set-mode 0
adb shell svc wifi enable
adb shell svc data enable
adb shell input keyevent 224
```

복구 값은 검증 전 설정에 맞춘다. 운영체제 동작의 기준은 [Android Doze 문서](https://developer.android.com/training/monitoring-device-state/doze-standby)와 [위치 권한 문서](https://developer.android.com/develop/sensors-and-location/location/permissions)다.
