# 근접 알림 전달 시간 확인

같은 `encounter_id`로 서버 감지, FCM 전송 시작·종료, 기기 수신, Android 로컬 알림 등록 결과를 연결한다. 운영 API는 로그인한 수신자만 서버에 존재하는 알림의 확인 기록을 제출할 수 있다. 위치·알림 본문·FCM 토큰은 측정 테이블에 저장하지 않는다.

## 기록의 의미

- `push_status=accepted`: Firebase가 전송 요청을 접수했다. 기기 수신·표시 성공을 의미하지 않는다.
- `received`: 해당 Android 처리 경로가 알림을 받았다.
- `posted`: 권한 및 ping 채널 차단을 확인한 뒤 Android 알림 등록 API가 성공했다. 잠금 화면 표시, heads-up 노출, 소리 재생, 사용자의 열람을 보장하지 않는다.
- `blocked`: 앱 알림 권한 또는 ping 채널이 꺼져 있다. 표시 중복 방지 claim을 해제하므로 만료 전 권한 복구 시 다시 시도할 수 있다.
- `failed`: 초기화 또는 알림 등록에 실패했다. 기존 중복 방지 claim 해제·재시도 동작을 유지한다.
- `duplicate`, `expired`: 이미 처리했거나 만료되어 표시를 생략했다.
- 기기 확인 기록이 없으면 **미확인**이다. 구버전 앱, iOS, 통신 단절, 만료된 로그인, 프로세스 종료도 원인일 수 있으므로 곧바로 전송 실패로 집계하지 않는다.

`processing_ms`는 기기의 단조 증가 Stopwatch로 측정한다. 기기 수신·종료 시각과 서버 감지 시각의 차이는 기기 시계 오차를 포함한다. `acknowledged_at - detected_at`는 같은 서버 시계 기준의 확인까지 걸린 시간이며 네트워크와 오프라인 재전송 대기까지 포함한다. 확인 응답이 실시간으로 도착했을 때만 표시까지의 시간에 가까운 상한값으로 해석할 수 있다.

## 저장·재전송

기기는 수신과 최종 결과를 SQLite outbox에 기록한다. 성공한 기록만 삭제하고 앱 초기화, 이후 위치 응답, 푸시 처리에서 다시 전송한다. 백그라운드 요청은 로그인 갱신이나 로그인 화면 전환을 일으키지 않는다. 현재 로그인한 계정의 기록만 전송한다. 응답 유실·isolate 동시 전송에도 서버는 `(encounter_id, source, outcome)`별 최초 시각을 보존한다. 알림 표시 전에 측정 HTTP 요청을 기다리지 않는다.

기기 outbox는 전송 시 7일 지난 기록을 지우고 한 번에 최대 10건, 약 6초 작업 예산(진행 중 요청의 timeout은 별도)으로 처리한다. 서버 기록은 매일 04:15 서버 시각에 30일 지난 건을 삭제하며 계정·산책 삭제 시 함께 삭제한다. SQLite v1→v2 업그레이드에서도 기존 중복 표시 방지 기록을 보존한다.

## 운영 조회

서버 내부 DB에서 조회한다. 공개 조회 API는 제공하지 않는다.

```sql
SELECT d.encounter_id, d.session_id, d.detected_at, d.push_status,
       round(extract(epoch FROM (d.push_started_at-d.detected_at))*1000) AS queue_ms,
       round(extract(epoch FROM (d.push_finished_at-d.push_started_at))*1000) AS fcm_request_ms,
       r.source, r.outcome, r.received_at, r.finished_at, r.processing_ms,
       round(extract(epoch FROM (r.acknowledged_at-d.detected_at))*1000) AS server_ack_ms
FROM walk_ping_deliveries d
LEFT JOIN walk_ping_receipts r USING (encounter_id)
WHERE d.detected_at >= CURRENT_TIMESTAMP - interval '1 day'
ORDER BY d.detected_at DESC, r.source, r.outcome;
```

## 검증

전용 PostgreSQL 테스트에서 계정 접근 통제, 서버에 없는 ID 거부, 재전송의 최초 값 보존, FCM 접수와 수신 기록의 분리, 계정 삭제 시 정리를 검증한다. 기기 SQLite 테스트에서 통신 실패 후 재시작·재전송, 다른 계정 격리, v1 업그레이드와 기존 중복 방지를 검증한다.

### 운영 서버 + Android 에뮬레이터 실측 (2026-12-17)

서버·앱 코드 `74fd62a`, 운영 migration V45 성공, [배포 CI](https://github.com/Minthug/Doggy/actions/runs/50005566256) 통과. Android 15/API 35 Google Play 에뮬레이터의 기존 Google 테스트 계정과 별도의 테스트 상대 계정으로 확인했다. 위치는 일반 사용자와 겹치지 않는 태평양 좌표에서 시뮬레이션했다.

| 상태 | 최초 등록 경로 | 서버 대기 | FCM 요청 | 기기 내부 처리 | 감지→등록 기기 시각 비교* |
| --- | --- | ---: | ---: | ---: | ---: |
| 앱을 연 상태 | location-response | 92ms | 2,204ms | 70ms | 약 1.29초 |
| 백그라운드 | background-push | 69ms | 154ms | 152ms | 약 0.65초 |

\* 서버와 기기 시계 오차를 포함한 두 차례의 관측값이며, 일반적인 지연 시간이나 보장값이 아니다. 첫 경우 FCM은 약 6.7초에 뒤늦게 도착했지만 위치 응답이 먼저 등록해 중복을 생략했다. 두 번째 경우 푸시가 먼저 등록하고 위치 응답은 중복으로 생략했다. 백그라운드 등록 확인은 서버 감지 후 660ms에 서버에 도착했다. 앞선 foreground 등록 확인은 outbox 전송 대기로 6.59초에 도착했으므로 확인 응답 시간을 실제 등록 시간으로 오해하면 안 된다.

두 상태 모두 100m·70m에서는 만남/알림 0, 20m 접근 시 테스트 강아지 2마리 만남/알림 1회, 같은 위치 반복 시 추가 알림 0을 확인했다. 이 수치는 서버 감지 이후의 전달 시간이며 GPS 샘플링 간격과 경계 진입 확인에 걸리는 시간은 포함하지 않는다. 실제 휴대폰의 제조사별 절전 동작 검증은 별도로 필요하다.
