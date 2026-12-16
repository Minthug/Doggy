package com.doggy.backend.domain.walk.controller;

import com.doggy.backend.domain.walk.dto.MonthlyMedalProgressResponse;
import com.doggy.backend.domain.walk.dto.MonthlyWalkMedalResponse;
import com.doggy.backend.domain.walk.service.MonthlyWalkMedalService;
import com.doggy.backend.domain.walk.service.WalkMilestoneService;
import com.doggy.backend.domain.walk.dto.WalkMilestoneResponse;
import com.doggy.backend.global.security.UserPrincipal;
import lombok.RequiredArgsConstructor;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import java.util.List;

@RestController
@RequestMapping("/api/walks/medals")
@RequiredArgsConstructor
public class MonthlyWalkMedalController {
    private final MonthlyWalkMedalService medals;
    private final WalkMilestoneService milestones;

    @PostMapping("/milestones/check")
    public List<WalkMilestoneResponse> milestones(@AuthenticationPrincipal UserPrincipal user) {
        return milestones.check(user.getId());
    }

    @GetMapping
    public List<MonthlyWalkMedalResponse> list(@AuthenticationPrincipal UserPrincipal user) {
        return medals.list(user.getId());
    }

    @PostMapping("/check")
    public MonthlyMedalProgressResponse check(@AuthenticationPrincipal UserPrincipal user) {
        return medals.check(user.getId());
    }
}
