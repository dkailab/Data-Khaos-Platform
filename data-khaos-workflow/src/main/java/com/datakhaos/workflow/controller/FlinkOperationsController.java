package com.datakhaos.workflow.controller;

import com.datakhaos.common.model.R;
import com.datakhaos.workflow.flink.FlinkOperationsView;
import com.datakhaos.workflow.service.FlinkOperationsService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.tags.Tag;
import lombok.RequiredArgsConstructor;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/workflow/flink/projects/{projectId}/operations")
@RequiredArgsConstructor
@Tag(name = "Flink 项目运维")
public class FlinkOperationsController {
    private final FlinkOperationsService operations;

    @GetMapping
    @Operation(summary = "读取项目的 Flink 运行与告警概览")
    public R<FlinkOperationsView> overview(@PathVariable String projectId) {
        return R.ok(operations.overview(projectId));
    }
}
