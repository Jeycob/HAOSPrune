# HAOS Prune

HAOS Prune runs inside Home Assistant OS and periodically asks Supervisor to
repair the local setup. That Supervisor operation includes cleanup of stale
Docker resources and avoids granting this app direct Docker socket access.

## Options

| Option | Default | Description |
| --- | ---: | --- |
| `interval_hours` | `24` | How often to trigger cleanup. Minimum is 1 hour. |
| `run_on_start` | `false` | Run cleanup immediately when the app starts. |
| `skip_when_jobs_running` | `true` | Skip the current cleanup when Supervisor has other active jobs. |
| `repair_timeout_seconds` | `3600` | Maximum time to wait for the Supervisor repair request. |

## Notes

- The app needs Supervisor API access with the `manager` role.
- If a cleanup fails, the app logs the error and retries at the next interval.
- For immediate cleanup, set `run_on_start` to `true` and restart the app.
