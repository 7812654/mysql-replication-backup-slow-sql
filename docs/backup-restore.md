# 备份与恢复记录

## 备份策略

- 工具：`mysqldump`，参数 `--single-transaction --quick --set-gtid-purged=OFF --routines --triggers --events`
- 压缩：`gzip`
- 校验：文件非空检查 + `gzip -t` 压缩完整性检查
- 保留：`find ... -mtime +7 -delete`，保留 7 天
- 定时：`crontab -e` 添加 `0 2 * * * /opt/mysql-backup/scripts/backup_mysql.sh`

## 手动执行日志

```text
[2026-12-15 02:20:01] OK: /opt/mysql-backup/dumps/repl_test_2026-12-15_022001.sql.gz (1.2K)
```

## 误删模拟

主库 MySQL 终端：

```sql
USE repl_test;
SELECT COUNT(*) FROM t1;        -- 误删前：3
DELETE FROM t1 WHERE id = 3;
SELECT COUNT(*) FROM t1;        -- 误删后：2
```

## 首次恢复踩坑：GTID_PURGED 冲突 3546

`mysqldump` 在 GTID 模式下默认写入 `SET @@GLOBAL.GTID_PURGED=...`，从库 `GTID_EXECUTED` 中已有复制事务的 GTID，两者重叠触发：

```text
ERROR 3546 (HY000) at line 24: @@GLOBAL.GTID_PURGED cannot be changed: the added gtid set must not overlap with @@GLOBAL.GTID_EXECUTED
```

**临时解决**：过滤掉 GTID_PURGED 行后恢复：

```bash
zcat /tmp/repl_test_*.sql.gz | sed '/GTID_PURGED/d' | gzip > /tmp/repl_test_nogtid.sql.gz
gunzip < /tmp/repl_test_nogtid.sql.gz | mysql -uroot -p repl_test_restore
```

**规范做法**：在 `backup_mysql.sh` 的 `mysqldump` 命令中加入 `--set-gtid-purged=OFF`，重新备份后直接恢复，不再触发 3546。

## 规范恢复流程（修改脚本后）

从库终端：

```bash
gunzip < /tmp/repl_test_具体文件名.sql.gz | mysql -uroot -p repl_test_restore
```

恢复后校验：

```sql
SELECT COUNT(*) FROM repl_test_restore.t1;
```

结果：**3 行**，与误删前一致。
