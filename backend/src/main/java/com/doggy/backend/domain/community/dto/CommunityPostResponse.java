package com.doggy.backend.domain.community.dto;

import com.doggy.backend.domain.community.entity.CommunityPost;
import com.doggy.backend.domain.community.entity.CommunityPost.PostStatus;
import com.doggy.backend.domain.community.entity.CommunityPost.PostType;

import java.time.LocalDateTime;
import java.util.List;

public record CommunityPostResponse(
        Long id,
        Long userId,
        String nickname,
        String profileImage,
        PostType type,
        String title,
        String content,
        String dogName,
        String breed,
        String lastSeenArea,
        LocalDateTime lastSeenAt,
        Double lat,
        Double lng,
        String contactInfo,
        String productName,
        Integer ratingPercent,
        String reviewSummary,
        String pros,
        String cons,
        List<String> imageUrls,
        PostStatus status,
        Long relatedPostId,
        LocalDateTime createdAt
) {
    public static CommunityPostResponse from(CommunityPost post) {
        return new CommunityPostResponse(
                post.getId(),
                post.getUser() == null ? null : post.getUser().getId(),
                post.getUser() == null ? "탈퇴한 사용자" : post.getUser().getNickname(),
                post.getUser() == null ? null : post.getUser().getProfileImage(),
                post.getType(),
                post.getTitle(),
                post.getContent(),
                post.getDogName(),
                post.getBreed(),
                post.getLastSeenArea(),
                post.getLastSeenAt(),
                post.getLat(),
                post.getLng(),
                post.getContactInfo(),
                post.getProductName(),
                post.getRatingPercent(),
                post.getReviewSummary(),
                post.getPros(),
                post.getCons(),
                List.copyOf(post.getImageUrls()),
                post.getStatus(),
                post.getRelatedPostId(),
                post.getCreatedAt()
        );
    }
}
