-- BI 独立库初始化（仅在数据卷为空时由 MySQL 入口执行一次）
-- 账号与授权由 scripts/bi-db-account.sh 维护，避免密码写死在镜像/脚本里。
CREATE DATABASE IF NOT EXISTS data_khaos_bi
  DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci;
