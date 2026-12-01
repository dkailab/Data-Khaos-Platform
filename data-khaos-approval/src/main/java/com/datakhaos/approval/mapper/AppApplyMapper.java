package com.datakhaos.approval.mapper;

import com.baomidou.mybatisplus.core.mapper.BaseMapper;
import com.datakhaos.approval.entity.AppApply;
import org.apache.ibatis.annotations.Mapper;
import org.apache.ibatis.annotations.Select;

@Mapper
public interface AppApplyMapper extends BaseMapper<AppApply> {
    @Select("SELECT project_id FROM warehouse_api_version WHERE id = #{id}")
    String warehouseProject(String id);

    @Select("SELECT revision FROM warehouse_api_version WHERE id = #{id} AND status = 'DRAFT'")
    Integer warehouseDraftRevision(String id);
}
