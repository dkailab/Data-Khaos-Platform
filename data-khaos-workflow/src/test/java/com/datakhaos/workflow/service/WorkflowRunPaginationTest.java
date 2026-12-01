package com.datakhaos.workflow.service;

import com.baomidou.mybatisplus.annotation.DbType;
import com.baomidou.mybatisplus.core.MybatisConfiguration;
import com.baomidou.mybatisplus.core.MybatisSqlSessionFactoryBuilder;
import com.baomidou.mybatisplus.extension.plugins.MybatisPlusInterceptor;
import com.baomidou.mybatisplus.extension.plugins.inner.PaginationInnerInterceptor;
import com.baomidou.mybatisplus.extension.plugins.pagination.Page;
import com.datakhaos.workflow.entity.WorkflowRun;
import com.datakhaos.workflow.mapper.WorkflowRunMapper;
import org.apache.ibatis.mapping.Environment;
import org.h2.jdbcx.JdbcDataSource;
import org.junit.jupiter.api.Test;
import org.mybatis.spring.SqlSessionTemplate;
import org.mybatis.spring.transaction.SpringManagedTransactionFactory;
import org.springframework.jdbc.core.JdbcTemplate;

import java.util.List;
import java.util.UUID;

import static org.junit.jupiter.api.Assertions.assertEquals;

class WorkflowRunPaginationTest {
    @Test
    void appliesCurrentAndHistoricalProjectScopeBeforePagination() {
        var database = new JdbcDataSource();
        database.setURL("jdbc:h2:mem:" + UUID.randomUUID() + ";MODE=MySQL;DB_CLOSE_DELAY=-1");
        var jdbc = new JdbcTemplate(database);
        jdbc.execute("""
                CREATE TABLE workflow_def (id VARCHAR(32) PRIMARY KEY, project_id VARCHAR(32), deleted INT)
                """);
        jdbc.execute("""
                CREATE TABLE workflow_run (id VARCHAR(32) PRIMARY KEY, wf_id VARCHAR(32),
                    project_group_id VARCHAR(32), biz_date VARCHAR(10), create_time DATETIME)
                """);
        jdbc.update("""
                INSERT INTO workflow_def VALUES
                ('orders', 'retail', 0), ('ads', 'marketing', 0), ('deleted', 'retail', 1), ('legacy', NULL, 0)
                """);
        jdbc.update("""
                INSERT INTO workflow_run VALUES
                ('retail-history', 'orders', NULL, '2026-11-28', '2026-11-28 11:00:00'),
                ('retail-current', 'orders', 'retail', '2026-11-29', '2026-11-29 11:00:00'),
                ('retail-moved', 'orders', 'marketing', '2026-11-29', '2026-11-29 12:00:00'),
                ('marketing', 'ads', 'marketing', '2026-11-29', '2026-11-29 13:00:00'),
                ('legacy', 'legacy', NULL, NULL, '2026-11-28 10:00:00'),
                ('deleted', 'deleted', 'retail', '2026-11-29', '2026-11-29 14:00:00')
                """);
        var configuration = new MybatisConfiguration();
        configuration.setMapUnderscoreToCamelCase(true);
        configuration.setEnvironment(new Environment("iam", new SpringManagedTransactionFactory(), database));
        var pagination = new MybatisPlusInterceptor();
        pagination.addInnerInterceptor(new PaginationInnerInterceptor(DbType.MYSQL));
        configuration.addInterceptor(pagination);
        configuration.addMapper(WorkflowRunMapper.class);
        var mapper = new SqlSessionTemplate(new MybatisSqlSessionFactoryBuilder().build(configuration))
                .getMapper(WorkflowRunMapper.class);

        var first = mapper.selectVisiblePage(new Page<>(1, 1, false), List.of("retail"), false, null, null);
        assertEquals(List.of("retail-current"), first.stream().map(WorkflowRun::getId).toList());
        var second = mapper.selectVisiblePage(new Page<>(2, 1, false), List.of("retail"), false, null, null);
        assertEquals(List.of("retail-history"), second.stream().map(WorkflowRun::getId).toList());
        var both = mapper.selectVisiblePage(new Page<>(1, 10, false), List.of("retail", "marketing"), true,
                "orders", "2026-11-29");
        assertEquals(List.of("retail-moved", "retail-current"), both.stream().map(WorkflowRun::getId).toList());
        var legacy = mapper.selectVisiblePage(new Page<>(1, 10, false), List.of(), true, null, null);
        assertEquals(List.of("legacy"), legacy.stream().map(WorkflowRun::getId).toList());
    }
}
