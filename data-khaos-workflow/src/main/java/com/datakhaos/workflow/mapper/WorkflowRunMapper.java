package com.datakhaos.workflow.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.baomidou.mybatisplus.extension.plugins.pagination.Page;
import com.datakhaos.workflow.entity.WorkflowRun;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Param;
import org.apache.ibatis.annotations.Select;

import java.util.List;

@Mapper
public interface WorkflowRunMapper extends BaseMapper<WorkflowRun> {
    @Select("""
            <script>
            SELECT r.* FROM workflow_run r
            JOIN workflow_def d ON d.id = r.wf_id AND d.deleted = 0
            WHERE (
              <if test="!projects.isEmpty()">
                d.project_id IN
                <foreach collection="projects" item="id" open="(" separator="," close=")">#{id}</foreach>
                OR
              </if>
              <choose>
                <when test="includeLegacy">d.project_id IS NULL OR TRIM(d.project_id) = ''</when>
                <otherwise>1 = 0</otherwise>
              </choose>
            )
            AND (
              r.project_group_id IS NULL OR TRIM(r.project_group_id) = ''
              <if test="!projects.isEmpty()">
                OR r.project_group_id IN
                <foreach collection="projects" item="id" open="(" separator="," close=")">#{id}</foreach>
              </if>
            )
            <if test="wfId != null">AND r.wf_id = #{wfId}</if>
            <if test="bizDate != null">AND r.biz_date = #{bizDate}</if>
            ORDER BY r.create_time DESC, r.id DESC
            </script>
            """)
    List<WorkflowRun> selectVisiblePage(Page<WorkflowRun> page, @Param("projects") List<String> projects,
                                        @Param("includeLegacy") boolean includeLegacy, @Param("wfId") String wfId,
                                        @Param("bizDate") String bizDate);
}
