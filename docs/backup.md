# Doggy 운영 백업과 재삭제

`doggy-backup.timer`는 매일 03:20경 PostgreSQL 덤프와 `/var/doggy/images` 압축본을 만듭니다. 덤프·압축 검사, 생성 시각(`backup.json`), SHA-256 검증과 외부 업로드까지 성공해야 `latest`를 갱신합니다. 실패는 기존 Discord 경보로 알립니다.

## 자동 만료

- 내부 날짜별 사본: 생성 후 **72시간**부터 매시간 `doggy-prune-backups.timer`가 삭제합니다. 백업 생성이 실패해도 별도로 실행합니다. 백업·복원과 같은 잠금을 사용하며, 심볼릭 링크와 Caddy/Java 설정 스냅샷 디렉터리는 삭제하지 않습니다.
- 외부 사본: Object Storage 콘솔 `Lifecycle Management`의 `doggy` 버킷, 접두어 `doggy/`, 생성 후 **30일 만료 삭제 ON**. 실제 삭제는 제공자의 비동기 정책 실행 일정에 따릅니다. 30일이 넘은 백업은 남아 있어도 복원 도구가 거부합니다.
- 재삭제 기록: 접두어 `doggy-erasure/`는 **37일 만료 삭제 ON**. 백업보다 7일 길게 유지합니다. DB 내 확정 전송 기록도 37일 후 정리합니다. 미확정 DB 기록은 자동 삭제하지 않고 오류 해결 후 처리합니다. 재삭제 전송 기록 테이블의 데이터는 DB 백업에서 제외하여 백업 보관 때문에 37일 보유가 다시 늘어나지 않게 합니다.
- `doggy-erasure-metadata/coverage.json`은 최초 보호 시작 시각만 보관하며 계정 정보를 담지 않습니다. 갱신하거나 삭제하지 않습니다.

기존 연결은 `scripts/connect-doggy-object-storage.sh`를 사용합니다. API 키는 root `0600`의 `/etc/doggy-backup-object-storage.env`에서 관리합니다. 버킷은 비공개이며 키를 Git·채팅·로그에 남기지 않습니다. 이 버킷의 수명 주기는 S3 API 응답이 아닌 **네이버 Object Storage 콘솔**에서 확인합니다.

## 탈퇴 기록

탈퇴 DB 변경 전에 외부 저장소에 재삭제 의도를 기록합니다. 외부 기록에 실패하면 탈퇴를 완료하지 않습니다. DB 커밋 뒤 확정 표식을 남기고, 전송 실패 시 DB의 내구성 있는 대기 기록으로 재시도합니다. 롤백은 취소 표식을 남깁니다. 의도만 남거나 확정·취소가 충돌하면 복원을 차단하며 운영자가 원본 DB의 결과를 확인해야 합니다. 추측으로 취소 처리하지 않습니다.

재삭제 기록은 익명 통계가 아닙니다. 최소 계정 ID·원래 생성 시각·요청 시각·가족 인계 ID·사진 파일명만 담고 이메일·비밀번호·주소·GPS는 담지 않습니다. 계정 생성 시각까지 대조하여 ID가 재사용된 다른 사람을 삭제하지 않습니다. 가족 인계 대상이 없거나 다른 계정이면 복원을 중단합니다.

앱은 `/run/doggy-erasure/journal.sock`으로 고정된 기록 동작만 요청합니다. `doggy-erasure-journal.socket`이 요청 때만 별도 `doggy-erasure` 사용자 프로세스를 실행합니다. 앱 사용자에게 Object Storage 키나 버킷 전체 읽기·삭제 권한을 전달하지 않습니다. 평소 상주 프로세스를 추가하지 않습니다.

## 설치·최초 활성화

운영 배포 전에 아래 파일을 서버의 root 전용 임시 디렉터리에 전송하고, 같은 디렉터리에서 `bash install-doggy-backup-safety.sh`를 실행합니다. 설치 위치는 다음과 같습니다.

- `doggy-erasure-journal.py`, `doggy-prune-backups.py`, `doggy-restore.py`, `doggy-upload-backup.py`: `/usr/local/sbin/`에 `.py` 확장자 없이 `0755`.
- `doggy-backup.sh`: `/usr/local/sbin/doggy-backup`, `0755`.
- 저장소의 socket/service/timer 파일: `/etc/systemd/system/`, `0644`.
- `doggy-restore-guard.conf`: `/etc/systemd/system/doggy.service.d/30-restore-guard.conf`.

로그인할 수 없는 시스템 사용자 `doggy-erasure`를 만들고, 자격 파일을 root 환경에 읽어 `/usr/local/sbin/doggy-erasure-journal --initialize`를 한 번 실행합니다. 이 명령은 기존 보호 시작 시각을 덮어쓰지 않습니다. `systemctl daemon-reload` 후 journal socket과 prune timer를 enable/start합니다. 새 앱 배포 이후 첫 백업을 생성하고 아래 격리 복원 검증을 수행합니다. **보호 시작 이전 백업은 삭제 이력을 완전하게 재현할 수 없어 자동 복원하지 않습니다.**

## 복원 검증과 운영 전환

파일 세트 `postgres.dump`, `images.tar.gz`, `backup.json`, `SHA256SUMS`를 다운로드하고 root 전용 폴더에 둡니다. manifest는 상대 파일명만 허용합니다.

```sh
sudo /usr/local/sbin/doggy-restore /var/backups/doggy/날짜시간
```

기본 동작은 **격리 검증만** 수행합니다. 체크섬·30일 보관 기간·보호 시작 시각을 확인하고 외부 의도/확정/취소 기록을 모두 대조합니다. 임시 DB에 현재 마이그레이션을 적용하여 초기 Hibernate DB의 삭제 제약도 교정하고, 사진 폴더와 함께 복원하여 탈퇴 계정과 사진, 7일이 지난 완료 산책의 원본 GPS를 다시 삭제합니다. 게시글 본문과 남은 가족의 기록은 기존 탈퇴 규칙대로 보존합니다. 사진 삭제 대기와 만료 GPS가 남으면 성공하지 않습니다. 복원한 리프레시 토큰은 폐기합니다. 운영 전환 때 JWT 서명키도 교체하여 과거 액세스 토큰을 무효화하므로 모든 사용자가 다시 로그인해야 합니다. 완료하면 임시 데이터는 제거합니다. 운영 DB와 사진을 덮어쓰지 않습니다.

실제 재해 복구에서만 운영 중단을 승인한 뒤 다음 명령을 사용합니다.

```sh
sudo /usr/local/sbin/doggy-restore /복구할/백업디렉터리 --apply
```

전환 전에 현재 백업을 새로 만들고 서비스 재시작 방지 표식을 만든 뒤 앱을 중단합니다. 중단 후 외부 기록을 다시 읽어 격리 복원을 수행하고, 검증한 DB·사진만 전환합니다. 앱 건강 상태가 확인되면 이전 DB·사진을 제거합니다. 실패하면 `/var/lib/doggy-restore/restore-in-progress`가 서비스를 차단합니다. 단계별로 이전/임시 DB와 이미지 위치를 확인하고 복구해야 하며, **원인 확인 없이 이 표식을 지우거나 과거 원본 DB로 재시작하면 안 됩니다.** DB 교체 도중 실패 시 원본 DB는 `doggy_before_restore_*`로 남아 있을 수 있습니다. 이 명령은 원격 DB가 아닌 현재 서버의 PostgreSQL 설치를 대상으로 합니다.

검증용 JVM은 localhost의 임시 포트에만 뜨고 예약 작업·외부 알림·데이터 배치를 실행하지 않습니다. 로그와 임시 파일은 서비스 사용자 전용 디렉터리에 둡니다. 서비스 DB를 덮어쓰는 운영 전환은 자동 정기 테스트에서 실행하지 않습니다.

## 점검

```sh
systemctl list-timers doggy-backup.timer doggy-prune-backups.timer
systemctl is-active doggy-erasure-journal.socket
sudo /usr/local/sbin/doggy-prune-backups # 삭제 예정 목록만 확인
python3 -m unittest discover -s scripts -p test_backup_safety.py # Python 3.11 이상
```

월별로 외부 저장소에서 **다시 내려받은** 백업으로 격리 복원을 수행합니다. 만료 정책 ON과 오래된 객체 잔존 여부도 확인합니다. 만료 기간이 실제로 지난 시점의 클라우드 삭제와 장애 상황의 실제 운영 전환은 별도 운영 점검 대상입니다.

2026-12-08 검증: 더미 계정과 사진이 들어 있는 백업을 외부 저장소에서 다시 다운로드한 뒤 계정을 탈퇴시켰습니다. 구형 Hibernate 외래키가 포함된 해당 사본을 임시 DB·사진 폴더에 복원하여 V39 보정, 탈퇴 계정·사진 재삭제, 임시 데이터 정리까지 확인했습니다. 운영 DB를 교체하는 `--apply`는 실행하지 않았습니다. 외부 저장소의 30일·37일 만료는 콘솔 ON 상태를 확인했으며 실제 기한 경과 후 삭제 결과는 추후 점검 대상입니다.

## 소셜 로그인 연결 해제 정보

카카오·네이버·구글 로그인 완료 시 연결 해제에 필요한 제공자 토큰을 AES-256-GCM으로 암호화해 `oauth_provider_tokens`에 보관합니다. 키는 이미지 디렉터리의 형제 디렉터리 `private/oauth-token.key`에 `0600`으로 생성합니다. 기본 운영 경로는 `/var/doggy/private/oauth-token.key`입니다. 첫 배포 전 `install -d -o doggy -g doggy -m 0700 /var/doggy/private`로 디렉터리를 준비합니다. 키를 이미지 폴더 안에 두거나 Git에 추가하지 않습니다.

제공자 연결 해제를 확인한 뒤 내부 탈퇴를 진행합니다. 연결 해제 성공 후 내부 처리에 실패하면 성공 표식을 별도 트랜잭션에 남겨 같은 요청을 불필요하게 반복하지 않습니다. 토큰은 연결 해제 확인 즉시 제거하며 성공 표식도 계정 삭제 시 함께 삭제합니다. 토큰이 없거나 사용할 수 없으면 `409`와 재로그인 안내를 반환합니다. 제공자 장애·설정 오류는 `503`으로 안내하고 내부 계정을 유지합니다. 과거 가입자는 같은 소셜 계정으로 다시 로그인해야 할 수 있습니다. 현재 로그인에 노출하지 않는 Apple 연동은 이 구현 범위에 포함되지 않습니다.

제공자 토큰 테이블 데이터와 암호화 키는 정기 백업에서 제외합니다. 복원 시에는 내부 삭제 내역만 재적용하며 소셜 제공자에 다시 연결 해제를 보내지 않습니다. 복원 후 소셜 연결 해제가 필요한 사용자는 새로 로그인해 토큰을 확보합니다. 실제 제공자 계정 자체의 정보·사진은 삭제하지 않습니다.

제공자 명세: [카카오 연결 끊기](https://developers.kakao.com/docs/ko/kakaologin/rest-api#unlink), [네이버 토큰 폐기](https://developers.naver.com/docs/login/devguide/devguide.md), [구글 토큰 폐기](https://developers.google.com/identity/protocols/oauth2/web-server#tokenrevoke).
