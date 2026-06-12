# HAOS Prune

Home Assistant OS app repository for scheduled Docker cleanup through the
Supervisor repair API.

## Installation

1. Open Home Assistant.
2. Go to **Settings** -> **Add-ons** -> **Add-on Store**.
3. Open the repository menu and add:

   ```text
   https://github.com/Jeycob/HAOSPrune
   ```

4. Install **HAOS Prune**.
5. Review the options and start the app.

## What it does

HAOS Prune periodically calls the Supervisor repair endpoint. On HAOS this is
the supported path for cleaning stale Supervisor/Docker resources without
mounting the Docker socket into the app.
