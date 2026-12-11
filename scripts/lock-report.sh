#!/bin/sh
# Print who is blocking whom in the Warehouse engine:  lock-report.sh [EVERY_S] [WAIT_S] [TIMES]
#
# Runs INSIDE the sqlserver container, fed on stdin by `make lock-report`.
# dbt-fabric sets LOCK_TIMEOUT 30000, so a gold model that waits 30s dies with
# "Lock request time out period exceeded" and its log names neither the lock nor
# the holder. Only a sample taken WHILE it waits can, so this loops (TIMES=0 is
# until stopped) and prints a row for each request blocked longer than WAIT_S.
every=${1:-5} wait=${2:-10} times=${3:-0}
sqlcmd=${SQLCMD:-/opt/mssql-tools18/bin/sqlcmd}
query() {
  "$sqlcmd" -S localhost -U sa -P "${MSSQL_SA_PASSWORD:?}" -C -w 65535 -y 600 -Q "SET NOCOUNT ON; $1"
}
# One line up front, so an empty report means nothing blocked rather than
# nothing sampled.
query "SELECT 'lock-report: connected, sampling for waits over ${wait}s' AS status"
n=0
while [ "$times" -eq 0 ] || [ "$n" -lt "$times" ]; do
  query "IF EXISTS (SELECT 1 FROM sys.dm_exec_requests
                    WHERE blocking_session_id <> 0 AND wait_time >= ${wait}000)
    SELECT SYSUTCDATETIME() AS at_utc, r.session_id AS waiter, r.blocking_session_id AS blocker,
      r.wait_type, r.wait_time / 1000 AS waited_s, DB_NAME(r.database_id) AS db, r.wait_resource,
      s.status AS blocker_status, s.open_transaction_count AS blocker_open_tran,
      s.program_name AS blocker_program, s.last_request_end_time AS blocker_idle_since,
      LEFT(w.text, 600) AS waiting_sql, LEFT(h.text, 600) AS blocker_last_sql
    FROM sys.dm_exec_requests r
    LEFT JOIN sys.dm_exec_sessions s ON s.session_id = r.blocking_session_id
    LEFT JOIN sys.dm_exec_connections c
      ON c.session_id = r.blocking_session_id AND c.parent_connection_id IS NULL
    OUTER APPLY sys.dm_exec_sql_text(r.sql_handle) w
    OUTER APPLY sys.dm_exec_sql_text(c.most_recent_sql_handle) h
    WHERE r.blocking_session_id <> 0 AND r.wait_time >= ${wait}000"
  n=$((n + 1))
  sleep "$every"
done
