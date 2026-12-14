-- ============================================
-- 慢SQL 1：索引列套函数
-- 优化前耗时：0.25 sec
-- EXPLAIN：type=ALL, key=NULL, rows=996040, Extra=Using where; Using filesort
-- ============================================
SELECT * FROM orders
WHERE DATE(created_at) = DATE_SUB(CURDATE(), INTERVAL 30 DAY)
  AND status = 'paid'
ORDER BY created_at DESC
LIMIT 20;

-- 改写后（未加索引）耗时：0.26 sec
-- EXPLAIN：type=ALL, key=NULL, rows=996040, filtered=1.11, Extra=Using where; Using filesort
SELECT * FROM orders
WHERE created_at >= DATE_SUB(CURDATE(), INTERVAL 30 DAY)
  AND created_at <  DATE_SUB(CURDATE(), INTERVAL 29 DAY)
  AND status = 'paid'
ORDER BY created_at DESC
LIMIT 20;

-- ============================================
-- 慢SQL 2：等值 + 排序
-- 优化前耗时：0.00 sec
-- EXPLAIN：type=ref, key=idx_user_id, rows=93, Extra=Using filesort
-- ============================================
SELECT id, user_id, amount FROM orders
WHERE user_id = 5000
ORDER BY created_at DESC LIMIT 20;

-- ============================================
-- 慢SQL 3：SELECT * 回表
-- 优化前耗时：0.04 sec
-- EXPLAIN：type=range, key=idx_user_id, rows=18362,
--   Extra=Using index condition; Using filesort
-- 改写后（未加覆盖索引）耗时：0.03 sec
-- EXPLAIN：type=range, key=idx_user_id, rows=18362,
--   Extra=Using index condition; Using filesort
-- ============================================
SELECT * FROM orders
WHERE user_id BETWEEN 100 AND 200
ORDER BY amount DESC;

SELECT id, user_id, amount FROM orders
WHERE user_id BETWEEN 100 AND 200
ORDER BY amount DESC;
