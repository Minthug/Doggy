# 소셜 로그인 연결

카카오·네이버·Google 개발자 콘솔의 콜백과 서버의 콜백 설정은 같은 HTTPS 주소를 사용한다. 공개 API 포트 대신 Caddy가 받는 HTTPS 주소를 등록한다.

| 제공자 | 콜백 경로 |
| --- | --- |
| 카카오 | `/login/oauth2/code/kakao` |
| 네이버 | `/login/oauth2/code/naver` |
| Google | `/login/oauth2/code/google` |

운영 환경 `/app/.env`에는 다음 값이 있다. `<HTTPS_ORIGIN>`은 실제 공개 HTTPS 주소로 바꾼다.

```dotenv
SERVER_BASE_URL=<HTTPS_ORIGIN>
SPRING_SECURITY_OAUTH2_CLIENT_REGISTRATION_KAKAO_REDIRECT_URI=<HTTPS_ORIGIN>/login/oauth2/code/kakao
SPRING_SECURITY_OAUTH2_CLIENT_REGISTRATION_NAVER_REDIRECT_URI=<HTTPS_ORIGIN>/login/oauth2/code/naver
SPRING_SECURITY_OAUTH2_CLIENT_REGISTRATION_GOOGLE_REDIRECT_URI=<HTTPS_ORIGIN>/login/oauth2/code/google
IMAGE_PUBLICBASEURL=<HTTPS_ORIGIN>
```

`SPRING_SECURITY_..._REDIRECT_URI` 환경변수는 `SERVER_BASE_URL`을 이용한 설정을 덮어쓴다. 주소 변경 시 세 값도 함께 수정하고 서비스를 재시작한다. `IMAGE_PUBLICBASEURL`은 `ImageStorageProperties.publicBaseUrl`에 직접 바인딩한다.

네이버의 서비스 URL도 같은 HTTPS 원점을 사용한다. 로컬 콜백은 별도로 유지할 수 있다. 앱은 로그인 시작 시 검증값을 보관하고, 브라우저 인증 후 `doggy://auth/callback`으로 돌아온 코드와 검증값을 서버에서 교환한다.

주소 변경 전 백업을 실행한다. 기존 DB의 자체 호스팅 사진 URL은 이전 원점의 `/images/` 접두사와 정확히 일치하는 항목만 새 원점으로 변경한다. 외부 프로필 사진 URL은 변경하지 않는다.

검증 시 `/oauth2/authorization/{provider}?app_challenge=...`의 리다이렉트에 포함된 `redirect_uri`를 확인한다. 설정 저장이나 로그인 화면 표시만으로 로그인 완료를 판단하지 않는다. 실제 인증 후 앱 복귀, 코드 교환, 사용자 정보 조회까지 확인해야 한다. 로그인 코드·토큰·클라이언트 시크릿은 출력하지 않는다.

## 2026-12-09 운영 확인

공개 원점 `https://223.130.158.221.nip.io`로 세 제공자의 콜백 설정을 저장하고 서버의 직접 지정 콜백 환경변수도 변경했다. 기존 자체 호스팅 사진 URL 1건도 같은 원점으로 변경했다.

| 제공자 | 실제 인증 후 앱 복귀 URI | 코드 교환 | 사용자 조회 | 테스트 세션 종료 |
| --- | --- | --- | --- | --- |
| 카카오 | 도달 | 200 | 200 | 204 |
| 네이버 | 도달 | 200 | 200 | 204 |
| Google | 도달 | 200 | 200 | 204 |

로그인된 데스크톱 Chrome으로 검증했다. 계정 탈퇴나 제공자 연결 해제는 실행하지 않았다. Android/iOS 앱 화면에서의 복귀 및 저장은 이 검증에 포함하지 않는다. 네이버 앱은 개발 상태이므로 일반 사용자 공개를 위한 검수는 별도다.
