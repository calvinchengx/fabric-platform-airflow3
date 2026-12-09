#!/bin/sh
# Print the last 80 lines of one task instance's own log:  task-log.sh DAG RUN TASK
#
# Runs INSIDE the Airflow container, fed on stdin by `make verify`. Airflow 3
# has no `airflow tasks logs`, so this reads the file the task wrote:
# <base_log_folder>/dag_id=DAG/run_id=RUN/task_id=TASK/attempt=N.log, taking
# the highest attempt, which is the one that decided the run's verdict.
dag=$1 run=$2 task=$3
base=${AIRFLOW__LOGGING__BASE_LOG_FOLDER:-${AIRFLOW_HOME:-/opt/airflow}/logs}
dir="$base/dag_id=$dag/run_id=$run/task_id=$task"
# attempt=10 sorts before attempt=2 as text, so order by the number.
last=$(ls "$dir" 2>/dev/null | sed -n 's/^attempt=\([0-9][0-9]*\)\.log$/\1/p' | sort -n | tail -1)
if [ -z "$last" ]; then
  echo "no task log under $dir"
  exit 1
fi
tail -80 "$dir/attempt=$last.log"
