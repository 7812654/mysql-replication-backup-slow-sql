# mysql-replication-backup-slow-sql

MySQL 主从复制、备份恢复与慢SQL优化实践项目。

## 环境

- CentOS 7
- MySQL 8.0.46
- 主库：`mysql-master`，IP `192.168.136.130`，8GB 内存
- 从库：`mysql-slave`，IP `192.168.136.131`，8GB 内存

## 目录结构

```text
configs/          主从 my.cnf 关键配置片段
scripts/          backup_mysql.sh 备份脚本、generate_test_data.sql 造数脚本
sql/              slow_queries.sql 优化前 SQL、optimize.sql 索引 DDL 与优化后 SQL
docs/             复制配置、备份恢复、慢SQL分析详细记录
mysql-ops-report.md  实践总报告
```

## 快速复现

1. 两台 CentOS 虚拟机各 8GB 内存，安装 MySQL 8.0。
2. 按 `configs/` 配置主从 my.cnf，按 `docs/replication-setup.md` 建立 GTID 主从复制。
3. 主库执行 `scripts/backup_mysql.sh` 备份，crontab 每天 2 点执行。
4. 从库导入 `scripts/generate_test_data.sql` 造 100 万行数据。
5. 按 `sql/slow_queries.sql` → `sql/optimize.sql` 执行并对比 EXPLAIN。
6. 详细输出见 `docs/` 和 `mysql-ops-report.md`。
