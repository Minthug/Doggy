package com.doggy.backend.domain.user.service;

import com.doggy.backend.domain.user.dto.LegalConsentRequest;
import com.doggy.backend.domain.user.repository.UserConsentRepository;
import com.doggy.backend.global.exception.BusinessException;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class LegalConsentService {
    // 운영자와 문의처가 확정되면 본문을 검토하고 새 버전으로 발행한다.
    public static final String VERSION = "2026-12-08-draft.2";
    private final UserConsentRepository repository;

    public record Document(String key, String title, boolean required, String content) {}
    public record Documents(String version, boolean draft, List<Document> documents) {}
    public record Status(boolean requiredConsentsAccepted) {}

    public Documents documents() {
        return new Documents(VERSION, true, List.of(
                new Document("TERMS", "이용약관", true, """
                        [검토용 초안]
                        이 문서는 로컬 기능 검토용입니다. 운영자 정보와 문의처 및 운영정책 확정 후 정식 약관으로 발행해야 합니다.

                        1. 서비스
                        Doggy는 보호자가 반려견을 등록하고 가족과 산책 기록을 공유하며, 마킹 스팟과 커뮤니티를 이용할 수 있는 서비스입니다.

                        2. 회원의 이용
                        본인의 계정으로 이용하고 타인의 계정이나 개인정보를 도용하지 않습니다. 가족으로 연결하면 해당 가구에 속한 반려견과 산책 기록을 함께 확인할 수 있습니다.

                        3. 산책과 위치 정보
                        GPS 오차로 거리와 경로가 실제와 다를 수 있습니다. 마킹 스팟은 보호자가 확인한 방문 기록이며, 냄새의 잔존 여부를 보장하지 않습니다. 공개 경로 및 커뮤니티 게시 여부는 별도의 공유 동작으로 선택합니다.

                        4. 안전한 이용
                        다른 이용자의 권리를 침해하는 게시물, 불법 콘텐츠, 서비스에 장애를 일으키는 행위를 금지합니다. 산책 중 주변 환경과 반려견 상태를 직접 확인해 주세요.

                        5. 운영정책
                        회원 탈퇴는 프로필의 '회원 탈퇴'에서 진행합니다. 이메일 가입자는 현재 비밀번호를 확인하고, 확인 문구와 최종 확인을 거쳐 개인정보와 본인 산책·사진을 삭제합니다. 게시글 본문은 작성자를 '탈퇴한 사용자'로 표시하여 보존하고 첨부 사진·연락처·위치 정보는 삭제합니다. 본문에 직접 적은 개인정보나 남기고 싶지 않은 글은 탈퇴 전에 삭제해주세요. 다른 구성원이 있는 가족 관리자는 먼저 관리 권한을 위임해야 합니다. 공유 반려견은 남은 관리자에게 인계하고 다른 가족의 기록은 유지합니다.
                        서비스 변경·중단, 이용 제한, 계약 해지, 분쟁 처리 및 문의 절차는 운영자 확인 후 정식 본문에 반영할 예정입니다.
                        """),
                new Document("PRIVACY", "개인정보 수집·이용 동의", true, """
                        [검토용 초안]
                        운영자와 개인정보 문의처, 보유·파기 기준, 수탁자 및 국외 이전 내역을 확인하기 전에는 정식 처리방침으로 사용할 수 없습니다.

                        1. 수집 항목과 목적
                        자체 가입: 이메일, 비밀번호 검증용 해시 값, 닉네임 — 계정 생성과 로그인에 이용합니다.
                        소셜 가입: 제공자가 전달하는 계정 식별자, 이메일, 닉네임 — 계정 생성과 로그인에 이용합니다.
                        동의한 문서의 종류·버전과 동의 시각 — 동의 여부 확인에 이용합니다.
                        집주소와 변환한 위치 — 내 동네 설정과 주변 정보 제공에 이용합니다.

                        2. 기능 사용 시 처리하는 정보
                        반려견 정보와 사진, 가족 연결 정보, 산책 위치·시간·경로, 마킹 확인 답변, 커뮤니티 작성 내용, 알림을 위한 기기 토큰 등을 해당 기능 이용 시 처리합니다. GPS는 기기 권한을 허용한 기능에서 사용합니다.

                        3. 공유 범위
                        가족에 연결한 반려견과 산책 기록은 같은 가구의 보호자에게 공유됩니다. 마킹 스팟 상세에는 방문한 반려견의 정보가 표시됩니다. 산책 경로를 공개하면 일부 위치를 가공한 공개 경로가 다른 이용자에게 표시됩니다.

                        4. 보유·파기 정책안
                        회원 탈퇴에 따른 서비스 내부 개인정보·사진 삭제와 GPS 원본의 7일 경과 정리는 구현되어 있습니다. 백업 자동 만료와 복원 시 재삭제 절차를 적용합니다. 별도 선택 동의 철회 절차는 추가 구현과 검증이 필요하며, 본 문서는 아직 정식 처리방침이 아닌 검토용 초안입니다.

                        계정 정보: 서비스 이용 중 보관하고, 탈퇴 시 이메일·비밀번호 해시·연락처·생년월일·집주소·개인 프로필 사진과 계정에 연결된 동의 기록을 삭제합니다.
                        인증·알림 정보: 탈퇴 시 서비스 내 인증 정보·로그인 토큰·기기 알림 토큰 연결을 삭제합니다. 카카오·네이버·구글 가입은 탈퇴 시 제공자와 Doggy의 연결 해제를 확인한 뒤 서비스 정보를 삭제합니다. 이를 위한 제공자 토큰은 서버에서 암호화하여 보관하며 연결 해제 확인 시 토큰을 제거합니다. 연결 해제 결과만 서비스 탈퇴가 완료될 때까지 보관합니다. 토큰이 없거나 만료되어 연결 해제를 확인할 수 없으면 같은 소셜 계정으로 다시 로그인해야 할 수 있습니다. 소셜 제공자 자체의 계정이나 사진은 삭제하지 않습니다. 제공자 토큰과 암호화 키는 정기 백업에서 제외합니다.
                        산책 GPS: 산책 시작 시각을 기준으로 7일이 지난 완료 기록의 원본 GPS를 정기적으로 정리합니다. 보관한 산책은 원본 좌표가 없는 흔적길로 유지하며, 탈퇴하면 본인이 작성한 산책과 개인 보관 기록도 삭제합니다.
                        가족 공유 정보: 다른 구성원이 있는 가족 관리자는 먼저 권한을 위임해야 합니다. 공유 반려견은 남은 가족 관리자에게 인계하며, 다른 가족이 작성한 산책 기록은 보존합니다. 탈퇴자가 올린 반려견 사진은 제거합니다. 다른 사람도 사용하는 소유자 미상 구형 공유 이미지 파일은 마지막 참조가 제거되기 전에는 삭제하지 않습니다.
                        마킹 기록·통계: 탈퇴 계정·삭제되는 반려견·본인 산책과 연결된 방문·답변 원본을 삭제하고, 남은 방문 기록을 기준으로 스팟 집계를 갱신합니다. 방문 기록 건수와 '마킹했어요/아니에요' 답변 건수만 서비스 전체의 누적 통계로 보관합니다. 이 통계에는 계정·반려견·가족·산책·스팟 식별자, 좌표, 지역, 시각을 보관하지 않으며 장소별 인기 점수에 사용하지 않습니다. 방문이 남지 않은 스팟의 위치도 제거합니다.
                        커뮤니티: 게시글과 계정의 연결을 끊어 작성자를 '탈퇴한 사용자'로 표시하고, 제목·본문과 게시글 간 연결은 보존합니다. 첨부 사진·연락처·별도 위치 및 목격 시각 필드는 삭제하고 실종·목격·입양 글은 종료 처리합니다. 본문에 직접 적은 개인정보는 자동으로 판별·삭제하지 않으므로 탈퇴 전에 글을 삭제할 수 있습니다. 다른 이용자의 글과 사진은 보존합니다.
                        백업: 복구 목적으로만 사용합니다. 서버 내부 사본은 생성 후 72시간이 지나면 매시간 정리하고, 외부 백업은 생성 후 30일 만료 정책을 적용합니다. 외부 저장소의 실제 삭제 시점은 제공자의 정책 실행 일정에 따릅니다. 복원 시 탈퇴 계정·사진 삭제와 GPS 보관 기한을 다시 적용하고 검증한 뒤 서비스를 재개합니다. 재삭제에 필요한 계정 식별자·생성 시각, 가족 인계 식별자 및 삭제할 사진 파일명은 서비스 정보와 분리하여 보관하고 생성 후 37일 만료 정책을 적용합니다. 이 기록에는 이메일·비밀번호·주소·GPS를 보관하지 않습니다. 처리 결과를 확정하지 못한 재삭제 기록은 오류 해결 전까지 보관하며 복원을 차단합니다.
                        로그·법정 보존 기록: 보존 근거·항목·기간을 확인한 기록만 필요한 범위에서 분리 보관하고, 기간이 끝나면 파기합니다. 동의 기록이나 접속 로그를 근거 없이 무기한 보관하지 않습니다.

                        파기 방법: 운영 DB에서 계정과 연관된 개인 기록을 삭제하고 기기의 해당 계정 캐시와 임시 산책 기록을 정리합니다. DB 삭제가 확정된 뒤 원본 사진 파일 삭제를 즉시 시도하며 실패한 파일은 접근을 차단하고 재시도합니다. 기존 백업 사본과 외부 소셜 서비스의 정보는 이 기능으로 즉시 삭제되지 않습니다. 백업은 위 만료 정책에 따라 정리하며 복원 전에 재삭제를 검증합니다.

                        5. 동의 거부
                        필수 개인정보 수집·이용 동의를 거부할 수 있습니다. 거부하면 신규 계정 가입을 진행할 수 없습니다. 전화번호와 생년월일은 선택 정보이며 입력하지 않아도 가입할 수 있습니다.
                        """),
                new Document("ADDITIONAL_INFO", "선택 개인정보 수집·이용 동의", false, """
                        [검토용 초안]
                        수집 항목: 회원가입에서 직접 입력한 전화번호와 생년월일.
                        이용 목적: 프로필 정보 관리.
                        보유·파기 정책안: 서비스 이용 중 프로필 관리에 이용하고 탈퇴 시 서비스 내부 정보에서 삭제합니다. 별도의 선택 동의 철회 기능은 아직 구현 전입니다. 문의 절차 등 남은 운영 정보를 확인한 뒤 정식 정책으로 발행해야 합니다.
                        동의를 거부해도 가입할 수 있습니다. 동의하지 않으면 전화번호와 생년월일을 전송하지 않습니다.
                        """)));
    }

    public Status status(Long userId) {
        return new Status(repository.hasRequiredConsents(userId, VERSION));
    }

    public void validate(LegalConsentRequest request) {
        if (request == null || !VERSION.equals(request.version())
                || !Boolean.TRUE.equals(request.termsAccepted())
                || !Boolean.TRUE.equals(request.privacyAccepted())) {
            throw BusinessException.badRequest("최신 이용약관과 개인정보 수집·이용에 동의해주세요");
        }
    }

    @Transactional
    public Status accept(Long userId, LegalConsentRequest request) {
        validate(request);
        repository.record(userId, "TERMS", VERSION);
        repository.record(userId, "PRIVACY", VERSION);
        if (request.additionalInfoAccepted()) repository.record(userId, "ADDITIONAL_INFO", VERSION);
        return new Status(true);
    }
}
