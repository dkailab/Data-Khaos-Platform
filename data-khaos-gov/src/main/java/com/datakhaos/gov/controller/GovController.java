package com.datakhaos.gov.controller;

import com.datakhaos.common.model.R;
import com.datakhaos.gov.dto.GovViews.AccessSourceView;
import com.datakhaos.gov.dto.GovViews.ResolveResult;
import com.datakhaos.gov.dto.GovViews.ZoneMetricView;
import com.datakhaos.gov.service.CrossDomainService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.util.List;

@Tag(name = "跨域治理")
@RestController
@RequestMapping("/api/gov")
@RequiredArgsConstructor
public class GovController {

    private final CrossDomainService gov;

    @Operation(summary = "可用分区")
    @GetMapping("/zones")
    public R<List<String>> zones() {
        return R.ok(gov.zones());
    }

    @Operation(summary = "分区指标注册（includeDraft=true 含未发布口径）")
    @GetMapping("/zones/{zone}/metrics")
    public R<List<ZoneMetricView>> metrics(@PathVariable String zone,
                                           @RequestParam(defaultValue = "false") boolean includeDraft) {
        return R.ok(gov.metrics(zone, includeDraft));
    }

    @Operation(summary = "口径解析（默认取已发布；projectId 回查共享授权来源）")
    @GetMapping("/metrics/resolve")
    public R<ResolveResult> resolve(@RequestParam String code,
                                    @RequestParam(required = false) String zone,
                                    @RequestParam(required = false) String projectId) {
        return R.ok(gov.resolve(code, zone, projectId));
    }

    @Operation(summary = "共享授权来源（可回查 app_apply 申请单）")
    @GetMapping("/access/sources")
    public R<List<AccessSourceView>> accessSources(@RequestParam(required = false) String metricCode) {
        return R.ok(gov.accessSources(metricCode));
    }
}
