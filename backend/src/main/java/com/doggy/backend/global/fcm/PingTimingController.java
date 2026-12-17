package com.doggy.backend.global.fcm;

import com.doggy.backend.global.security.UserPrincipal;
import jakarta.validation.Valid;
import lombok.RequiredArgsConstructor;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;
import java.util.UUID;

@RestController
@RequiredArgsConstructor
@RequestMapping("/api/walks/ping-deliveries")
public class PingTimingController {
    private final PingTimingService timing;

    @PostMapping("/{encounterId}/receipts")
    public ResponseEntity<Void> acknowledge(@AuthenticationPrincipal UserPrincipal principal,
            @PathVariable UUID encounterId, @Valid @RequestBody PingTimingService.Receipt receipt) {
        timing.acknowledge(principal.getId(), encounterId.toString(), receipt);
        return ResponseEntity.noContent().build();
    }
}
