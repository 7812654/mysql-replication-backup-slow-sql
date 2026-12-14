# 主从复制配置记录## 环境| 角色 | 主机名 | IP | MySQL 版本 ||---|---|---|---|| 主库 | mysql-master | 192.168.136.130 | 8.0.46 || 从库 | mysql-slave | 192.168.136.131 | 8.0.46 |## 关键配置主库 my.cnf 见 `configs/master-my.cnf.snippet`，从库见 `configs/slave-my.cnf.snippet`。## 复制用户```sqlCREATE USER 'repl'@'192.168.136.131' IDENTIFIED BY 'Repl@2024!';GRANT REPLICATION SLAVE ON *.* TO 'repl'@'192.168.136.131';FLUSH PRIVILEGES;
由于 MySQL 8.0 默认 caching_sha2_password 在非 SSL 复制连接下报错 2061，将复制用户改为 mysql_native_password：
sql
ALTER USER 'repl'@'192.168.136.131' IDENTIFIED WITH mysql_native_password BY 'Repl@2024!';FLUSH PRIVILEGES;
