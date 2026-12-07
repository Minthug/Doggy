package com.doggy.backend.domain.user.service;

import com.doggy.backend.domain.user.dto.*;
import com.doggy.backend.domain.user.entity.PushSetting;
import com.doggy.backend.domain.user.entity.User;
import com.doggy.backend.domain.user.entity.UserAuth;
import com.doggy.backend.domain.user.entity.UserAuth.AuthType;
import com.doggy.backend.domain.user.repository.PushSettingRepository;
import com.doggy.backend.domain.user.repository.UserAuthRepository;
import com.doggy.backend.domain.user.repository.UserRepository;
import com.doggy.backend.global.exception.BusinessException;
import com.doggy.backend.global.image.ImageStorageService;
import com.doggy.backend.global.security.jwt.RefreshTokenService;
import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.List;

@Service
@RequiredArgsConstructor
@Slf4j
@Transactional(readOnly = true)
public class UserService {

    private static final List<AuthType> SOCIAL_AUTH_TYPES =
            List.of(AuthType.KAKAO, AuthType.GOOGLE, AuthType.NAVER, AuthType.APPLE);

    private final UserRepository userRepository;
    private final UserAuthRepository userAuthRepository;
    private final PushSettingRepository pushSettingRepository;
    private final PasswordEncoder passwordEncoder;
    private final RefreshTokenService refreshTokenService;
    private final ImageStorageService imageStorageService;
    private final LegalConsentService legalConsentService;

    @Transactional
    public TokenResponse signUp(SignUpRequest request, String deviceId) {
        legalConsentService.validate(request.consent());
        if (!request.consent().additionalInfoAccepted()
                && ((request.phone() != null && !request.phone().isBlank()) || request.birthDate() != null)) {
            throw BusinessException.badRequest("전화번호와 생년월일을 등록하려면 선택 개인정보 수집·이용에 동의해주세요");
        }
        long started = System.nanoTime();
        if (userAuthRepository.existsByAuthTypeAndEmail(AuthType.LOCAL, request.email())) {
            throw BusinessException.badRequest("이미 사용 중인 이메일입니다");
        }
        long checked = System.nanoTime();

        User user = userRepository.save(
                User.builder()
                        .nickname(request.nickname())
                        .phone(request.phone())
                        .address(request.address())
                        .birthDate(request.birthDate())
                        .build()
        );
        long userSaved = System.nanoTime();

        String passwordHash = passwordEncoder.encode(request.password());
        long passwordEncoded = System.nanoTime();

        userAuthRepository.save(
                UserAuth.builder()
                        .user(user)
                        .authType(AuthType.LOCAL)
                        .email(request.email())
                        .passwordHash(passwordHash)
                        .build()
        );
        long authSaved = System.nanoTime();

        legalConsentService.accept(user.getId(), request.consent());

        TokenResponse tokens = refreshTokenService.issueTokens(user, deviceId);
        long tokensIssued = System.nanoTime();
        log.info("signup_stage_timing lookupMs={} userSaveMs={} passwordHashMs={} authSaveMs={} tokenMs={} serviceMs={}",
                (checked - started) / 1_000_000,
                (userSaved - checked) / 1_000_000,
                (passwordEncoded - userSaved) / 1_000_000,
                (authSaved - passwordEncoded) / 1_000_000,
                (tokensIssued - authSaved) / 1_000_000,
                (tokensIssued - started) / 1_000_000);
        return tokens;
    }

    @Transactional
    public TokenResponse login(LoginRequest request, String deviceId) {
        UserAuth userAuth = userAuthRepository
                .findByAuthTypeAndEmail(AuthType.LOCAL, request.email())
                .orElseThrow(() -> BusinessException.unauthorized("이메일 또는 비밀번호가 올바르지 않습니다"));

        if (!passwordEncoder.matches(request.password(), userAuth.getPasswordHash())) {
            throw BusinessException.unauthorized("이메일 또는 비밀번호가 올바르지 않습니다");
        }

        return refreshTokenService.issueTokens(userAuth.getUser(), deviceId);
    }

    @Transactional(noRollbackFor = BusinessException.class)
    public TokenResponse refresh(String refreshToken, String deviceId) {
        return refreshTokenService.rotate(refreshToken, deviceId);
    }

    @Transactional
    public void logout(String refreshToken) {
        refreshTokenService.revoke(refreshToken);
    }

    public UserProfileResponse getProfile(Long userId) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> BusinessException.notFound("유저를 찾을 수 없습니다"));
        return UserProfileResponse.from(user);
    }

    @Transactional
    public UserProfileResponse updateProfile(Long userId, UpdateProfileRequest request) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> BusinessException.notFound("유저를 찾을 수 없습니다"));
        if (!user.getNickname().equals(request.nickname()) && user.isNicknameChanged()) {
            throw BusinessException.badRequest("닉네임은 1회만 변경할 수 있습니다");
        }
        String oldImage = user.getProfileImage();
        if (!java.util.Objects.equals(oldImage, request.profileImage())) {
            imageStorageService.validateOwner(request.profileImage(), userId);
        }
        user.updateProfile(request.nickname(), request.profileImage());
        if (oldImage != null && !oldImage.equals(request.profileImage())) {
            imageStorageService.delete(oldImage, userId);
        }
        return UserProfileResponse.from(user);
    }

    @Transactional
    public UserProfileResponse updateNeighborhood(Long userId, UpdateNeighborhoodRequest request) {
        if (!Double.isFinite(request.lat()) || !Double.isFinite(request.lng())) {
            throw BusinessException.badRequest("올바른 집 위치를 선택해주세요");
        }
        User user = userRepository.findById(userId)
                .orElseThrow(() -> BusinessException.notFound("유저를 찾을 수 없습니다"));
        user.updateNeighborhood(request.address().trim(), request.lat(), request.lng());
        return UserProfileResponse.from(user);
    }

    /* Firebase Cloud Messaging */
    @Transactional
    public void updateFcmToken(Long userId, String fcmToken) {
        if (fcmToken == null || fcmToken.isBlank() || fcmToken.length() > 500) {
            throw BusinessException.badRequest("유효하지 않은 알림 토큰입니다");
        }
        User user = userRepository.findById(userId)
                .orElseThrow(() -> BusinessException.notFound("유저를 찾을 수 없습니다"));
        userRepository.clearFcmTokenFromOtherUsers(fcmToken, userId);
        user.updateFcmToken(fcmToken);
    }

    @Transactional
    public void clearFcmToken(Long userId, String fcmToken) {
        if (fcmToken == null || fcmToken.isBlank() || fcmToken.length() > 500) {
            throw BusinessException.badRequest("유효하지 않은 알림 토큰입니다");
        }
        userRepository.clearFcmTokenIfOwned(userId, fcmToken);
    }

    @Transactional
    public PushSettingResponse getPushSetting(Long userId) {
        PushSetting setting = pushSettingRepository.findByUserId(userId)
                .orElseGet(() -> createDefaultPushSetting(userId));
        return PushSettingResponse.from(setting);
    }

    @Transactional
    public PushSettingResponse updatePushSetting(Long userId, UpdatePushSettingRequest request) {
        PushSetting setting = pushSettingRepository.findByUserId(userId)
                .orElseGet(() -> createDefaultPushSetting(userId));
        setting.update(request.walkReminderEnabled(), request.reminderIntervalHours(),
                request.weatherAlertEnabled(), request.weatherAlertHour(), request.weatherAlertMinute(),
                request.birthdayAlertEnabled(), request.healthCheckupAlertEnabled());
        return PushSettingResponse.from(setting);
    }

    private PushSetting createDefaultPushSetting(Long userId) {
        User user = userRepository.findById(userId)
                .orElseThrow(() -> BusinessException.notFound("유저를 찾을 수 없습니다"));
        return pushSettingRepository.save(PushSetting.builder().user(user).build());
    }

    public LinkedSocialResponse getLinkedSocial(Long userId) {
        return userAuthRepository.findByUser_IdAndAuthTypeIn(userId, SOCIAL_AUTH_TYPES)
                .map(LinkedSocialResponse::from)
                .orElseThrow(() -> BusinessException.notFound("연결된 소셜 계정이 없습니다"));
    }

    @Transactional
    public void unlinkSocialAccount(Long userId) {
        UserAuth socialAuth = userAuthRepository.findByUser_IdAndAuthTypeIn(userId, SOCIAL_AUTH_TYPES)
                .orElseThrow(() -> BusinessException.notFound("연결된 소셜 계정이 없습니다"));
        userAuthRepository.delete(socialAuth);
    }

}
