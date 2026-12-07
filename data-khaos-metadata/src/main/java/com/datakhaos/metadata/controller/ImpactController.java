package com.datakhaos.metadata.controller;

import com.datakhaos.common.model.R;
import com.datakhaos.metadata.dto.ImpactDto;
import com.datakhaos.metadata.service.ImpactService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@Tag(name = "影响分析")
@RestController
@RequestMapping("/api/meta")
@RequiredArgsConstructor
public class ImpactController {

    private final ImpactService impact;

    @Operation(summary = "由资产表回查下游影响（表/指标/问数/看板）")
    @GetMapping("/impact/{assetId}")
    public R<ImpactDto> impact(@PathVariable String assetId) {
        return R.ok(impact.impact(assetId));
    }
}
