-- ============================================
-- 慢SQL 1 优化
-- 复合索引：(status, created_at)，等值列在前、范围/排序列在后
-- 加索引后耗时：0.00 sec
-- EXPLAIN：type=range, key=idx_status_created, rows=674,
--   Extra=Using index condition; Backward index scan
-- ============================================
ALTER TABLE orders ADD INDEX idx_status_created (status, created_at);

-- ============================================
-- 慢SQL 2 优化
-- 复合索引：(user_id, created_at)，等值列在前、排序列在后
-- 加索引后耗时：0.00 sec
-- EXPLAIN：type=ref, key=idx_user_created, rows=93,
--   Extra=Backward index scan（Using filesort 消失）
-- ============================================
ALTER TABLE orders ADD INDEX idx_user_created (user_id, created_at);

-- ============================================
-- 慢SQL 3 优化
-- 覆盖索引：(user_id, amount, status)，避免回表
-- 加索引后耗时：0.01 sec
-- EXPLAIN：type=range, key=idx_user_amount_cover, rows=18626,
--   Extra=Using where; Using index; Using filesort
-- ============================================
ALTER TABLE orders ADD INDEX idx_user_amount_cover (user_id, amount, status);
