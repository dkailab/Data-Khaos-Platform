# PaaS + BIChat 组合日志快照

- 时间：2026-12-07 09:56:13
- 固定用例：2026年11月18日订单成交额（按地区）
- requestId：0b2ce07e-3bfa-4e49-a2dd-8ed55ab4be51
- 链路：Web -> gateway(8099) -> chat -> gateway -> mart(登记) / query(已发布分区)

## dk-gateway（最近 3m，截取关键行）

```
2026-12-07T09:55:15.292+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-3] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/data/v1/order-region-gmv
2026-12-07T09:55:15.365+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-1] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/visual/item/it_pr2_02/drill
2026-12-07T09:55:15.370+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-3] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/data/v1/order-region-gmv
2026-12-07T09:55:15.474+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-2] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/auth/login
2026-12-07T09:55:15.589+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-3] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/visual/item/it_pr2_02/execute
2026-12-07T09:55:15.594+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-3] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/data/v1/order-region-gmv
2026-12-07T09:55:15.642+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-4] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/visual/item/it_pr2_02/drill
2026-12-07T09:55:15.647+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-3] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/data/v1/order-region-gmv
2026-12-07T09:55:15.693+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-5] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/visual/item/it_pr2_02/drill/export
2026-12-07T09:55:15.699+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-3] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/data/v1/order-region-gmv
2026-12-07T09:55:33.864+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-6] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/auth/login
2026-12-07T09:55:33.978+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-7] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/chat/queries
2026-12-07T09:55:34.002+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-8] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/chat/queries
2026-12-07T09:55:34.025+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-9] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/chat/query
2026-12-07T09:55:34.029+08:00 DEBUG 1 --- [data-khaos-gateway] [tor-http-nio-10] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/data/v1/order-region-gmv
2026-12-07T09:55:34.153+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-1] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/chat/queries
2026-12-07T09:56:13.583+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-2] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/auth/login
2026-12-07T09:56:13.701+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-3] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/chat/query
2026-12-07T09:56:13.706+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-4] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/mart/chat/queries
2026-12-07T09:56:13.715+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-4] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/data/v1/order-region-gmv
```

## dk-query（最近 3m，截取关键行）

```
# 无请求级日志，附最近 5 行原始日志
2026-12-07T09:54:38.464+08:00  WARN 1 --- [data-khaos-query] [nio-8087-exec-4] c.d.c.exception.GlobalExceptionHandler   : 业务异常: code=404, msg=资产发布不可见
2026-12-07T09:55:15.324+08:00  WARN 1 --- [data-khaos-query] [nio-8087-exec-6] c.d.c.exception.GlobalExceptionHandler   : 业务异常: code=404, msg=该业务日没有可查询的质量通过发布
2026-12-07T09:55:15.607+08:00  WARN 1 --- [data-khaos-query] [nio-8087-exec-7] c.d.c.exception.GlobalExceptionHandler   : 业务异常: code=404, msg=资产发布不可见
2026-12-07T09:55:15.660+08:00  WARN 1 --- [data-khaos-query] [nio-8087-exec-8] c.d.c.exception.GlobalExceptionHandler   : 业务异常: code=404, msg=资产发布不可见
2026-12-07T09:55:15.712+08:00  WARN 1 --- [data-khaos-query] [nio-8087-exec-9] c.d.c.exception.GlobalExceptionHandler   : 业务异常: code=404, msg=资产发布不可见
```

## dk-mart（最近 3m，截取关键行）

```
# 无请求级日志，附最近 5 行原始日志
2026-12-07T09:49:42.715+08:00  INFO 1 --- [data-khaos-mart] [nio-8086-exec-8] o.s.web.servlet.DispatcherServlet        : Initializing Servlet 'dispatcherServlet'
2026-12-07T09:49:42.727+08:00  INFO 1 --- [data-khaos-mart] [nio-8086-exec-8] o.s.web.servlet.DispatcherServlet        : Completed initialization in 12 ms
2026-12-07T09:49:42.906+08:00  INFO 1 --- [data-khaos-mart] [nio-8086-exec-8] com.zaxxer.hikari.HikariDataSource       : HikariPool-1 - Starting...
2026-12-07T09:49:43.039+08:00  INFO 1 --- [data-khaos-mart] [nio-8086-exec-8] com.zaxxer.hikari.pool.HikariPool        : HikariPool-1 - Added connection com.mysql.cj.jdbc.ConnectionImpl@8645891
2026-12-07T09:49:43.040+08:00  INFO 1 --- [data-khaos-mart] [nio-8086-exec-8] com.zaxxer.hikari.HikariDataSource       : HikariPool-1 - Start completed.
```

## dk-chat（最近 3m，截取关键行）

```
2026-12-07T09:53:19.937+08:00  WARN 1 --- [data-khaos-chat] [nio-8090-exec-5] com.datakhaos.chat.service.ChatService   : [chat] 取数失败: metric=region_gmv, bizDate=2026-11-18, status=NO_PERMISSION
2026-12-07T09:53:47.092+08:00  INFO 1 --- [data-khaos-chat] [           main] com.datakhaos.chat.ChatApplication       : Started ChatApplication in 2.578 seconds (process running for 2.89)
 Data Khaos - BIChat 只读问数已启动 :8090
2026-12-07T09:54:02.571+08:00  WARN 1 --- [data-khaos-chat] [io-8090-exec-10] com.datakhaos.chat.service.ChatService   : [chat] 取数失败: metric=region_gmv, bizDate=2026-11-20, status=NO_DATA
2026-12-07T09:54:02.796+08:00  WARN 1 --- [data-khaos-chat] [nio-8090-exec-1] com.datakhaos.chat.service.ChatService   : [chat] 取数失败: metric=region_gmv, bizDate=2026-11-18, status=NO_PERMISSION
2026-12-07T09:54:38.471+08:00  WARN 1 --- [data-khaos-chat] [nio-8090-exec-3] com.datakhaos.chat.service.ChatService   : [chat] 取数失败: metric=region_gmv, bizDate=2026-11-18, status=NO_PERMISSION
```

