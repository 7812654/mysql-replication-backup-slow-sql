# 慢SQL优化分析

测试表：`slowtest.orders`，100 万行数据。

## 总对比表

| SQL | 优化前 type | 优化后 type | 优化前 key | 优化后 key | 优化前 rows | 优化后 rows | 优化前 Extra | 优化后 Extra | 优化前耗时 | 优化后耗时 |
|---|---|---|---|---|---|---|---|---|---|---|
| SQL1 索引列套函数 | ALL | range | NULL | idx_status_created | 996040 | 674 | Using where; Using filesort | Using index condition; Backward index scan | 0.25s | 0.00s |
| SQL2 等值+排序 | ref | ref | idx_user_id | idx_user_created | 93 | 93 | Using filesort | Backward index scan | 0.00s | 0.00s |
| SQL3 SELECT * 回表 | range | range | idx_user_id | idx_user_amount_cover | 18362 | 18626 | Using index condition; Using filesort | Using where; Using index; Using filesort | 0.04s | 0.01s |

## 慢SQL 1：索引列套函数

**优化前 EXPLAIN**：

```text
| type | possible_keys | key  | rows   | filtered | Extra                       |
| ALL  | NULL          | NULL | 996040 | 10.00    | Using where; Using filesort |
```

**改写后（未加索引）EXPLAIN**：

```text
| type | possible_keys | key  | rows   | filtered | Extra                       |
| ALL  | NULL          | NULL | 996040 | 1.11     | Using where; Using filesort |
```

**加索引后 EXPLAIN**：

```text
| type  | possible_keys      | key                | rows | filtered | Extra                                      |
| range | idx_status_created | idx_status_created | 674  | 100.00   | Using index condition; Backward index scan |
```

**结论**：`DATE(created_at)` 导致索引列套函数，即使 `created_at` 有索引也用不上。改写为范围条件 + 复合索引 `(status, created_at)` 后，`type` 从 `ALL` 降到 `range`，`rows` 从约 100 万降到 674，扫描行数降低约 1477 倍，`Using filesort` 消失。

## 慢SQL 2：等值 + 排序

**优化前 EXPLAIN**：

```text
| type | possible_keys | key         | rows | Extra          |
| ref  | idx_user_id   | idx_user_id | 93   | Using filesort |
```

**加索引后 EXPLAIN**：

```text
| type | possible_keys                | key              | rows | Extra               |
| ref  | idx_user_id,idx_user_created | idx_user_created | 93   | Backward index scan |
```

**结论**：`user_id` 等值条件 + `created_at` 排序列，复合索引 `(user_id, created_at)` 让排序在索引内完成，`Using filesort` 消失。耗时优化前后均为 `0.00 sec`，因为命中行数少（93 行），优化收益在并发升高或单用户数据量增大时才会明显体现。

## 慢SQL 3：SELECT * 回表

**优化前 EXPLAIN**：

```text
| type  | possible_keys | key         | rows  | Extra                                 |
| range | idx_user_id   | idx_user_id | 18362 | Using index condition; Using filesort |
```

**改写后（未加覆盖索引）EXPLAIN**：

```text
| type  | possible_keys | key         | rows  | Extra                                 |
| range | idx_user_id   | idx_user_id | 18362 | Using index condition; Using filesort |
```

**加覆盖索引后 EXPLAIN**：

```text
| type  | possible_keys                                      | key                   | rows  | Extra                                    |
| range | idx_user_id,idx_user_created,idx_user_amount_cover | idx_user_amount_cover | 18626 | Using where; Using index; Using filesort |
```

**结论**：覆盖索引 `(user_id, amount, status)` 包含查询需要的列，`Extra` 出现 `Using index`，查询完全在索引内完成，不回表。耗时从 `0.04 sec` 降到 `0.01 sec`。`Using filesort` 仍存在，因为 `user_id` 是范围条件，跨多个 `user_id` 合并排序是范围 + 排序的固有限制。
