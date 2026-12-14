主库执行：
sql
CREATE DATABASE IF NOT EXISTS repl_test;USE repl_test;CREATE TABLE IF NOT EXISTS t1 (id INT PRIMARY KEY, msg VARCHAR(50));INSERT INTO t1 VALUES (1, 'hello from master');INSERT INTO t1 VALUES (2, 'second row');INSERT INTO t1 VALUES (3, 'third row');
从库查询：
sql
SELECT * FROM repl_test.t1;
结果返回 3 行，主从同步正常。
