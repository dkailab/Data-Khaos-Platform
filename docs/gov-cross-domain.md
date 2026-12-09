# 跨域治理（GOV-02）

同一指标在核心/密级/开发测试区分别管理名称、口径与默认权限；项目按共享池授权接入，结果可回查申请来源。服务：`data-khaos-gov`（容器 `dk-gov`，端口 `${GOV_PORT:-8094}`，网关 `/api/gov/**`）。

## 数据模型（迁移 052）

| 表 | 作用 |
| --- | --- |
| `gov_zone_metric` | 分区指标注册（zone_code + metric_code 唯一）；`status=DRAFT` 为未发布口径 |
| `gov_shared_access` | 项目共享授权，`apply_id` 关联 `app_apply` 供回查 |

种子覆盖：CORE `region_gmv`（地区粒度）/`city_gmv`（城市粒度）、SECRET `region_gmv`（APPROVAL_REQUIRED）、DEV `region_gmv`（DRAFT）；pg_001 通过 WAREHOUSE_API 申请接入 region_gmv，pg_002 通过 MART 申请接入 city_gmv。

## 接口

| 接口 | 说明 |
| --- | --- |
| `GET /api/gov/zones` | CORE/SECRET/DEV |
| `GET /api/gov/zones/{zone}/metrics?includeDraft=` | 分区口径；默认隐藏未发布 |
| `GET /api/gov/metrics/resolve?code=&zone=&projectId=` | 生效口径解析；带 projectId 时必须有有效共享授权，否则明确拒绝并给申请指引 |
| `GET /api/gov/access/sources?metricCode=` | 授权行 + 原申请单（apply_type/target_name/reason） |

## 验收

```bash
bash scripts/gov-up.sh            # 构建并启动（已在运行可直接跑下一行）
ADMIN_PASS=admin123 bash scripts/verify-cross-domain.sh
```

实测 **12/12 PASS**：三区分开、命名冲突受控、未发布口径被拦截、粒度独立、密级需审批、两个项目一授权一无授权、共享池回查申请来源。

## 边界

- 共享授权的创建/撤销走 `app_apply` 审批流（本次只读验证，写入路径由审批模块承担）。
- 口径定义以文本契约表达；表达式级自动解析（如血缘推导粒度）留待后续。
