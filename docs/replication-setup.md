# 主从复制配置记录

## 环境

| 角色 | 主机名 | IP | MySQL 版本 |
|---|---|---|---|
| 主库 | mysql-master | 192.168.136.130 | 8.0.46 |
| 从库 | mysql-slave | 192.168.136.131 | 8.0.46 |

## 关键配置

主库 my.cnf 见 `configs/master-my.cnf.snippet`，从库见 `configs/slave-my.cnf.snippet`。

## 复制用户

```sql
CREATE USER 'repl'@'192.168.136.131' IDENTIFIED BY 'Repl@2024!';
GRANT REPLICATION SLAVE ON *.* TO 'repl'@'192.168.136.131';
FLUSH PRIVILEGES;
```

MySQL 8.0 默认 `caching_sha2_password` 在非 SSL 复制连接下报 2061，将复制用户改为 `mysql_native_password`：

```sql
ALTER USER 'repl'@'192.168.136.131' IDENTIFIED WITH mysql_native_password BY 'Repl@2024!';
FLUSH PRIVILEGES;
```

## 从库启动复制

```sql
CHANGE REPLICATION SOURCE TO
  SOURCE_HOST='192.168.136.130',
  SOURCE_USER='repl',
  SOURCE_PASSWORD='Repl@2024!',
  SOURCE_AUTO_POSITION=1;
START REPLICA;
```

## 验证输出

```text
mysql> SHOW REPLICA STATUS\G
             Replica_IO_State: Waiting for source to send event
                  Source_Host: 192.168.136.130
                  Source_User: repl
           Replica_IO_Running: Yes
          Replica_SQL_Running: Yes
                Last_IO_Errno: 0
                Last_IO_Error:
```

## 写入同步验证

主库执行：

```sql
CREATE DATABASE IF NOT EXISTS repl_test;
USE repl_test;
CREATE TABLE IF NOT EXISTS t1 (id INT PRIMARY KEY, msg VARCHAR(50));
INSERT INTO t1 VALUES (1, 'hello from master');
INSERT INTO t1 VALUES (2, 'second row');
INSERT INTO t1 VALUES (3, 'third row');
```

从库查询：

```sql
SELECT * FROM repl_test.t1;
```

返回 3 行，主从同步正常。

## 踩坑记录

1. **1130 错误**：`Host '192.168.136.131' is not allowed to connect`。主库上 `repl` 用户的 Host 写成了旧示例 IP `192.168.1.130`，MySQL 按 `(user, host)` 精确匹配，从库真实 IP `192.168.136.131` 匹配不到。删除旧用户、用从库真实 IP 重建后解决。
2. **2061 错误**：`Authentication plugin 'caching_sha2_password' reported error: Authentication requires secure connection`。MySQL 8.0 默认认证插件在非 SSL 连接下要求 RSA 公钥交换。将 `repl` 用户改为 `mysql_native_password` 后解决。
