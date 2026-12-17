# TeamClock

A small macOS menu bar app that shows the current time for you and your coworkers.

- Each person gets a 24-hour line: solid for working hours (9am–6pm weekdays), dashes for mornings and evenings, dots for night.
- Click or drag along any line to see that time for everyone; release to snap back to now.
- Toggle between a view centered on now and a full-day (midnight to midnight) view.
- Add coworkers by searching for any city; the time zone is looked up automatically.

## Build

Requires macOS 14+ and the Xcode Command Line Tools (full Xcode not needed).

```sh
./build.sh
open TeamClock.app
```

Drag `TeamClock.app` into `/Applications` and add it under System Settings → General → Login Items to start it automatically.
