# PaaS + BIChat 组合日志快照

- 时间：2026-12-04 17:38:26
- 固定用例：2026年11月18日订单成交额（按地区）
- requestId：ead1ad08-8eaf-41b7-886c-7afc953a9617
- 链路：Web -> gateway(8099) -> chat -> gateway -> mart(登记) / query(已发布分区)

## dk-gateway（最近 3m，截取关键行）

```
2026-12-04T17:36:43.669+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-2] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/data/v1/order-region-gmv
2026-12-04T17:36:48.698+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-4] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/chat/queries
2026-12-04T17:37:18.337+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-5] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/auth/login
2026-12-04T17:37:18.452+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-6] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/chat/queries
2026-12-04T17:37:18.460+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-7] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/mart/chat/queries
2026-12-04T17:37:18.490+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-8] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/chat/queries
2026-12-04T17:37:18.512+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-9] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/chat/query
2026-12-04T17:37:18.517+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-7] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/data/v1/order-region-gmv
2026-12-04T17:37:18.618+08:00 DEBUG 1 --- [data-khaos-gateway] [tor-http-nio-10] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/chat/queries
2026-12-04T17:37:48.423+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-1] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/auth/login
2026-12-04T17:37:48.537+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-2] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/chat/query
2026-12-04T17:37:48.543+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-3] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/mart/chat/queries
2026-12-04T17:37:48.553+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-3] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/data/v1/order-region-gmv
2026-12-04T17:38:08.464+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-4] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/auth/login
2026-12-04T17:38:08.581+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-5] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/chat/query
2026-12-04T17:38:08.589+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-6] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/data/v1/order-region-gmv
2026-12-04T17:38:25.885+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-7] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/auth/login
2026-12-04T17:38:26.018+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-8] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: POST /api/chat/query
2026-12-04T17:38:26.028+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-9] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/mart/chat/queries
2026-12-04T17:38:26.046+08:00 DEBUG 1 --- [data-khaos-gateway] [ctor-http-nio-9] c.d.gateway.filter.AuthGlobalFilter      : 网关请求: GET /api/data/v1/order-region-gmv
```

## dk-query（最近 3m，截取关键行）

```
# 无请求级日志，附最近 5 行原始日志
2026-12-04T16:43:16.576+08:00  WARN 1 --- [data-khaos-query] [nio-8087-exec-7] c.d.c.exception.GlobalExceptionHandler   : 业务异常: code=404, msg=资产发布不可见
2026-12-04T16:43:17.392+08:00  WARN 1 --- [data-khaos-query] [io-8087-exec-10] c.d.c.exception.GlobalExceptionHandler   : 业务异常: code=404, msg=该业务日没有可查询的质量通过发布
2026-12-04T16:43:17.576+08:00  WARN 1 --- [data-khaos-query] [nio-8087-exec-3] c.d.c.exception.GlobalExceptionHandler   : 业务异常: code=404, msg=资产发布不可见
2026-12-04T17:19:41.034+08:00  WARN 1 --- [data-khaos-query] [nio-8087-exec-3] c.d.c.exception.GlobalExceptionHandler   : 业务异常: code=404, msg=资产发布不可见
2026-12-04T17:21:44.820+08:00  WARN 1 --- [data-khaos-query] [nio-8087-exec-5] c.d.c.exception.GlobalExceptionHandler   : 业务异常: code=404, msg=资产发布不可见
```

## dk-mart（最近 3m，截取关键行）

```
# 无请求级日志，附最近 5 行原始日志
2026-12-04T16:27:59.762+08:00  INFO 1 --- [data-khaos-mart] [nio-8086-exec-5] o.s.web.servlet.DispatcherServlet        : Initializing Servlet 'dispatcherServlet'
2026-12-04T16:27:59.765+08:00  INFO 1 --- [data-khaos-mart] [nio-8086-exec-5] o.s.web.servlet.DispatcherServlet        : Completed initialization in 2 ms
2026-12-04T16:27:59.869+08:00  INFO 1 --- [data-khaos-mart] [nio-8086-exec-5] com.zaxxer.hikari.HikariDataSource       : HikariPool-1 - Starting...
2026-12-04T16:28:00.029+08:00  INFO 1 --- [data-khaos-mart] [nio-8086-exec-5] com.zaxxer.hikari.pool.HikariPool        : HikariPool-1 - Added connection com.mysql.cj.jdbc.ConnectionImpl@6715fda0
2026-12-04T16:28:00.030+08:00  INFO 1 --- [data-khaos-mart] [nio-8086-exec-5] com.zaxxer.hikari.HikariDataSource       : HikariPool-1 - Start completed.
```

## dk-chat（最近 3m，截取关键行）

```
# 无请求级日志，附最近 5 行原始日志
	at org.apache.tomcat.util.threads.ThreadPoolExecutor.runWorker(ThreadPoolExecutor.java:1191) ~[tomcat-embed-core-10.1.16.jar!/:na]
	at org.apache.tomcat.util.threads.ThreadPoolExecutor$Worker.run(ThreadPoolExecutor.java:659) ~[tomcat-embed-core-10.1.16.jar!/:na]
	at org.apache.tomcat.util.threads.TaskThread$WrappingRunnable.run(TaskThread.java:61) ~[tomcat-embed-core-10.1.16.jar!/:na]
	at java.base/java.lang.Thread.run(Unknown Source) ~[na:na]

```

