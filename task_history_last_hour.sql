SELECT
    name,
    state,
    scheduled_time,
    completed_time,
    error_message
FROM TABLE(THAITASTE_SHOP.INFORMATION_SCHEMA.TASK_HISTORY(
    SCHEDULED_TIME_RANGE_START => DATEADD('HOUR', -1, CURRENT_TIMESTAMP())
))
WHERE name LIKE 'TASK_%'
ORDER BY scheduled_time DESC;
