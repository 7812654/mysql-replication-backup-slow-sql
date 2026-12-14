踩坑记录
1.1130 错误：Host '192.168.136.131' is not allowed to connect。原因是主库上 repl 用户的 Host 写成了旧示例 IP 192.168.1.130。MySQL 按 (user, host) 精确匹配，从库实际 IP 192.168.136.131 匹配不到，报 1130。删除旧用户、用从库真实 IP 重建后解决。
2.2061 错误：Authentication plugin 'caching_sha2_password' reported error: Authentication requires secure connection。MySQL 8.0 默认认证插件在非 SSL 连接下要求 RSA 公钥交换。将 repl 用户改为 mysql_native_password 后解决。
text
### 文件 8：`docs/backup-restore.md````markdown# 备份与恢复记录## 备份策略- 工具：`mysqldump`，参数 `--single-transaction --quick --set-gtid-purged=OFF --routines --triggers --events`- 压缩：`gzip`- 校验：文件非空检查 + `gzip -t` 压缩完整性检查- 保留：`find ... -mtime +7 -delete`，保留 7 天- 定时：`crontab -e` 添加 `0 2 * * * /opt/mysql-backup/scripts/backup_mysql.sh`## 手动执行日志```text[2026-12-15 02:20:01] OK: /opt/mysql-backup/dumps/repl_test_2026-12-15_022001.sql.gz (1.2K)
误删模拟
主库 MySQL 终端：
sql
USE repl_test;SELECT COUNT(*) FROM t1;        -- 误删前：3DELETE FROM t1 WHERE id = 3;SELECT COUNT(*) FROM t1;        -- 误删后：2
首次恢复踩坑：GTID_PURGED 冲突 3546
mysqldump 在 GTID 模式下默认写入 SET @@GLOBAL.GTID_PURGED=...，从库 GTID_EXECUTED 中已有复制事务的 GTID，两者重叠触发：
text
ERROR 3546 (HY000) at line 24: @@GLOBAL.GTID_PURGED cannot be changed: the added gtid set must not overlap with @@GLOBAL.GTID_EXECUTED
临时解决：过滤掉 GTID_PURGED 行后恢复：
bash
zcat /tmp/repl_test_*.sql.gz | sed '/GTID_PURGED/d' | gzip > /tmp/repl_test_nogtid.sql.gzgunzip < /tmp/repl_test_nogtid.sql.gz | mysql -uroot -p repl_test_restore
规范做法：在 backup_mysql.sh 的 mysqldump 命令中加入 --set-gtid-purged=OFF，重新备份后直接恢复，不再触发 3546。
规范恢复流程（修改脚本后）
从库终端：
bash
gunzip < /tmp/repl_test_具体文件名.sql.gz | mysql -uroot -p repl_test_restore
恢复后校验：
sql
SELECT COUNT(*) FROM repl_test_restore.t1;
结果：3 行，与误删前一致。
text
### 文件 9：`docs/slow-sql-analysis.md````markdown# 慢SQL优化分析测试表：`slowtest.orders`，100 万行数据。## 总对比表| SQL | 优化前 type | 优化后 type | 优化前 key | 优化后 key | 优化前 rows | 优化后 rows | 优化前 Extra | 优化后 Extra | 优化前耗时 | 优化后耗时 ||---|---|---|---|---|---|---|---|---|---|---|| SQL1 索引列套函数 | ALL | range | NULL | idx_status_created | 996040 | 674 | Using where; Using filesort | Using index condition; Backward index scan | 0.25s | 0.00s || SQL2 等值+排序 | ref | ref | idx_user_id | idx_user_created | 93 | 93 | Using filesort | Backward index scan | 0.00s | 0.00s || SQL3 SELECT * 回表 | range | range | idx_user_id | idx_user_amount_cover | 18362 | 18626 | Using index condition; Using filesort | Using where; Using index; Using filesort | 0.04s | 0.01s |## 慢SQL 1：索引列套函数**优化前 EXPLAIN**：```text| type | possible_keys | key  | rows   | filtered | Extra                       || ALL  | NULL          | NULL | 996040 | 10.00    | Using where; Using filesort |
改写后（未加索引）EXPLAIN：
text
| type | possible_keys | key  | rows   | filtered | Extra                       || ALL  | NULL          | NULL | 996040 | 1.11     | Using where; Using filesort |
加索引后 EXPLAIN：
text
| type  | possible_keys      | key                | rows | filtered | Extra                                      || range | idx_status_created | idx_status_created | 674  | 100.00   | Using index condition; Backward index scan |
结论：DATE(created_at) 导致索引列套函数，即使 created_at 有索引也用不上。改写为范围条件 + 复合索引 (status, created_at) 后，type 从 ALL 降到 range，rows 从约 100 万降到 674，扫描行数降低约 1477 倍，Using filesort 消失。
慢SQL 2：等值 + 排序
优化前 EXPLAIN：
text
| type | possible_keys | key         | rows | Extra          || ref  | idx_user_id   | idx_user_id | 93   | Using filesort |
加索引后 EXPLAIN：
text
| type | possible_keys                | key              | rows | Extra               || ref  | idx_user_id,idx_user_created | idx_user_created | 93   | Backward index scan |
结论：user_id 等值条件 + created_at 排序列，复合索引 (user_id, created_at) 让排序在索引内完成，Using filesort 消失。耗时优化前后均为 0.00 sec，因为命中行数少（93 行），优化收益在并发升高或单用户数据量增大时才会明显体现。
慢SQL 3：SELECT * 回表
优化前 EXPLAIN：
text
| type  | possible_keys | key         | rows  | Extra                                 || range | idx_user_id   | idx_user_id | 18362 | Using index condition; Using filesort |
改写后（未加覆盖索引）EXPLAIN：
text
| type  | possible_keys | key         | rows  | Extra                                 || range | idx_user_id   | idx_user_id | 18362 | Using index condition; Using filesort |
加覆盖索引后 EXPLAIN：
text
| type  | possible_keys                                      | key                   | rows  | Extra                                    || range | idx_user_id,idx_user_created,idx_user_amount_cover | idx_user_amount_cover | 18626 | Using where; Using index; Using filesort |
结论：覆盖索引 (user_id, amount, status) 包含查询需要的列，Extra 出现 Using index，查询完全在索引内完成，不回表。耗时从 0.04 sec 降到 0.01 sec。Using filesort 仍存在，因为 user_id 是范围条件，跨多个 user_id 合并排序是范围 + 排序的固有限制。
text
### 文件 10：`README.md````markdown# mysql-replication-backup-slow-sqlMySQL 主从复制、备份恢复与慢SQL优化实践项目。## 环境- CentOS 7- MySQL 8.0.46- 主库：`mysql-master`，IP `192.168.136.130`，8GB 内存- 从库：`mysql-slave`，IP `192.168.136.131`，8GB 内存## 目录结构```textconfigs/          主从 my.cnf 关键配置片段scripts/          backup_mysql.sh 备份脚本、generate_test_data.sql 造数脚本sql/              slow_queries.sql 优化前 SQL、optimize.sql 索引 DDL 与优化后 SQLdocs/             复制配置、备份恢复、慢SQL分析详细记录mysql-ops-report.md  实践总报告
快速复现
1.两台 CentOS 虚拟机各 8GB 内存，安装 MySQL 8.0。
2.按 configs/ 配置主从 my.cnf，按 docs/replication-setup.md 建立 GTID 主从复制。
3.主库执行 scripts/backup_mysql.sh 备份，crontab 每天 2 点执行。
4.从库导入 scripts/generate_test_data.sql 造 100 万行数据。
5.按 sql/slow_queries.sql → sql/optimize.sql 执行并对比 EXPLAIN。
6.详细输出见 docs/ 和 mysql-ops-report.md。
text
### 文件 11：`mysql-ops-report.md`（总报告）```markdown# MySQL 主从复制 + 备份恢复 + 慢SQL优化 实践报告## 1. 环境信息| 项目 | 值 ||---|---|| 操作系统 | CentOS 7 || MySQL 版本 | 8.0.46 || 主库 | mysql-master / 192.168.136.130 / 8GB 内存 || 从库 | mysql-slave / 192.168.136.131 / 8GB 内存 || 复制模式 | GTID + ROW |## 2. 主从复制### 2.1 关键配置主库 `innodb_buffer_pool_size = 4G`，`server-id = 1`，开启 binlog 和 GTID。从库 `server-id = 2`，`read_only = ON`。完整配置见 `configs/`。### 2.2 复制验证从库 `SHOW REPLICA STATUS\G` 关键字段：```textReplica_IO_Running: YesReplica_SQL_Running: YesLast_IO_Errno: 0
主库写入 3 行测试数据后，从库 SELECT * FROM repl_test.t1; 返回 3 行，同步正常。
2.3 踩坑记录
1130 错误：主库 repl 用户 Host 写成了旧示例 IP 192.168.1.130，从库真实 IP 192.168.136.131 无法匹配。删除旧用户、用从库真实 IP 重建后解决。
2061 错误：MySQL 8.0 默认 caching_sha2_password 在非 SSL 复制连接下要求安全连接。将 repl 用户改为 mysql_native_password 后解决。
3. 备份与恢复
3.1 备份脚本
scripts/backup_mysql.sh 使用 mysqldump --single-transaction --quick --set-gtid-purged=OFF，gzip 压缩，文件非空 + gzip 完整性双校验，保留 7 天。crontab 每天 2 点执行。
3.2 误删与恢复
主库误删 t1 中 id=3 的行，行数从 3 变为 2。从备份恢复到从库临时库 repl_test_restore 后，行数恢复为 3，与误删前一致。
3.3 踩坑记录：GTID 3546
mysqldump 默认写入 SET @@GLOBAL.GTID_PURGED，在 GTID 复制环境恢复时与从库 GTID_EXECUTED 重叠报 3546。首次通过 sed '/GTID_PURGED/d' 过滤后恢复成功。随后在脚本中加入 --set-gtid-purged=OFF，重新备份后直接恢复不再报错。
4. 慢SQL优化
测试表 100 万行，三条 SQL 优化前后对比如下：
SQL	优化前	优化后	核心收益
索引列套函数	type=ALL, rows=996040, 0.25s	type=range, rows=674, 0.00s	扫描行数降约 1477 倍，filesort 消失
等值+排序	type=ref, key=idx_user_id, filesort	type=ref, key=idx_user_created, Backward index scan	filesort 消失
SELECT * 回表	type=range, rows=18362, 0.04s	type=range, key=idx_user_amount_cover, Using index, 0.01s	覆盖索引避免回表，耗时降 4 倍
三条 SQL 验证了三个原则：索引列不套函数、等值列在前排序列在后、覆盖索引避免回表。
5. 总结
本项目在 8GB 内存的两台 CentOS 虚拟机上完成了 GTID 主从复制、mysqldump 定时备份与误删恢复、百万级表慢SQL优化。踩坑集中在 MySQL 8.0 的复制用户 Host 精确匹配和 caching_sha2_password 认证插件，以及 GTID 环境下的备份恢复冲突。所有脚本和原始输出已归档到仓库对应目录。
