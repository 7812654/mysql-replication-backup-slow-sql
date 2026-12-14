# MySQL 主从复制 + 备份恢复 + 慢SQL优化 实践报告

## 1. 环境信息

| 项目 | 值 |
|---|---|
| 操作系统 | CentOS 7 |
| MySQL 版本 | 8.0.46 |
| 主库 | mysql-master / 192.168.136.130 / 8GB 内存 |
| 从库 | mysql-slave / 192.168.136.131 / 8GB 内存 |
| 复制模式 | GTID + ROW |

## 2. 主从复制

### 2.1 关键配置

主库 `innodb_buffer_pool_size = 4G`，`server-id = 1`，开启 binlog 和 GTID。从库 `server-id = 2`，`read_only = ON`。完整配置见 `configs/`。

### 2.2 复制验证

从库 `SHOW REPLICA STATUS\G` 关键字段：

```text
Replica_IO_Running: Yes
Replica_SQL_Running: Yes
Last_IO_Errno: 0
```

主库写入 3 行测试数据后，从库 `SELECT * FROM repl_test.t1;` 返回 3 行，同步正常。

### 2.3 踩坑记录

- **1130 错误**：主库 `repl` 用户 Host 写成了旧示例 IP `192.168.1.130`，从库真实 IP `192.168.136.131` 无法匹配。删除旧用户、用从库真实 IP 重建后解决。
- **2061 错误**：MySQL 8.0 默认 `caching_sha2_password` 在非 SSL 复制连接下要求安全连接。将 `repl` 用户改为 `mysql_native_password` 后解决。

## 3. 备份与恢复

### 3.1 备份脚本

`scripts/backup_mysql.sh` 使用 `mysqldump --single-transaction --quick --set-gtid-purged=OFF`，gzip 压缩，文件非空 + gzip 完整性双校验，保留 7 天。crontab 每天 2 点执行。

### 3.2 误删与恢复

主库误删 `t1` 中 `id=3` 的行，行数从 3 变为 2。从备份恢复到从库临时库 `repl_test_restore` 后，行数恢复为 3，与误删前一致。

### 3.3 踩坑记录：GTID 3546

`mysqldump` 默认写入 `SET @@GLOBAL.GTID_PURGED`，在 GTID 复制环境恢复时与从库 `GTID_EXECUTED` 重叠报 3546。首次通过 `sed '/GTID_PURGED/d'` 过滤后恢复成功。随后在脚本中加入 `--set-gtid-purged=OFF`，重新备份后直接恢复不再报错。

## 4. 慢SQL优化

测试表 100 万行，三条 SQL 优化前后对比如下：

| SQL | 优化前 | 优化后 | 核心收益 |
|---|---|---|---|
| 索引列套函数 | type=ALL, rows=996040, 0.25s | type=range, rows=674, 0.00s | 扫描行数降约 1477 倍，filesort 消失 |
| 等值+排序 | type=ref, key=idx_user_id, filesort | type=ref, key=idx_user_created, Backward index scan | filesort 消失 |
| SELECT * 回表 | type=range, rows=18362, 0.04s | type=range, key=idx_user_amount_cover, Using index, 0.01s | 覆盖索引避免回表，耗时降 4 倍 |

三条 SQL 验证了三个原则：索引列不套函数、等值列在前排序列在后、覆盖索引避免回表。

## 5. 总结

本项目在 8GB 内存的两台 CentOS 虚拟机上完成了 GTID 主从复制、mysqldump 定时备份与误删恢复、百万级表慢SQL优化。踩坑集中在 MySQL 8.0 的复制用户 Host 精确匹配和 `caching_sha2_password` 认证插件，以及 GTID 环境下的备份恢复冲突。所有脚本和原始输出已归档到仓库对应目录。
