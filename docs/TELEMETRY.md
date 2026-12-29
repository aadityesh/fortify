# Anonymous usage reports

Fortify can share anonymous usage reports so we can see which features
people use and what to improve. **It's off unless you turn it on.** Fortify
asks once, at the top of the app list. You can change your answer any time
in **Settings → Privacy → Share anonymous usage**.

## What's never sent

- Which apps you lock, or the name of any app
- Your name, your PIN, or anything about your PIN (not even its length)
- The message on your lock card, or your shortcut keys
- Your Mac's name, serial number, hardware ID, Apple ID or email
- Anything you type, see or open in other apps

The server doesn't store your IP address, your country or any other detail
of the request. It only uses the IP address briefly, in memory, to limit
how many reports one address can send.

## What's sent

While sharing is on, Fortify counts how often a few things happen, on your
Mac. **At most once a day** it sends those counts with a snapshot of its
settings, then starts counting from zero. It sends one extra report when you
first turn sharing on.

A report looks like this (the values are examples):

```json
{
  "schema": 1,
  "kind": "daily",
  "installID": "0f8fad5b-d9cb-469f-a165-70867728950e",
  "appVersion": "1.0.1",
  "build": "3",
  "os": "15.2",
  "arch": "arm64",
  "settings": {
    "lockedApps": 3,
    "locked.social": 2,
    "locked.browsers": 1,
    "touchID": "ready",
    "useTouchID": true,
    "relockWhenLeaving": true,
    "awayLockMinutes": 5,
    "lockShortcut": "default",
    "lockAllShortcut": "off",
    "cardShowsApp": true,
    "cardHasMessage": false,
    "hasName": true,
    "theme": "system",
    "layout": "grid",
    "groupByCategory": true,
    "menuBarIcon": true,
    "startAtLogin": true,
    "accessibility": true
  },
  "counters": {
    "lockCardShown": 14,
    "unlockCardTouchID": 11,
    "unlockCardPIN": 2,
    "wrongPIN": 1
  }
}
```

### About the report

| Field | What it is |
| --- | --- |
| `installID` | A random ID made when you turn sharing on, so reports from one Mac can be counted once. It isn't based on your Mac or on you. Turning sharing off deletes it; turning it on again makes a new one. |
| `appVersion`, `build` | Which version of Fortify you have. |
| `os` | macOS version, major and minor only (for example `15.2`). |
| `arch` | `arm64` (Apple silicon) or `x86_64` (Intel). |
| `kind` | `opt_in` (the report sent when you turn sharing on) or `daily`. |

### Settings

| Setting | What it is |
| --- | --- |
| `lockedApps` | How many apps are locked. |
| `locked.<category>` | How many locked apps are in each category (for example `social`, `browsers`, `webApps`). Categories only, never apps. `locked.notInstalled` counts locked apps that aren't installed any more. |
| `touchID` | Whether this Mac can use Touch ID: `ready`, `notEnrolled`, `unavailableNow` or `unsupported`. |
| `useTouchID` | Touch ID is turned on in Settings. |
| `relockWhenLeaving` | "Lock when I leave an app" is on. |
| `awayLockMinutes` | "Lock when I'm away" time in minutes; 0 is never. |
| `lockShortcut`, `lockAllShortcut` | `default`, `custom` or `off`. Never the keys. |
| `cardShowsApp` | The lock card shows the app's name and icon. |
| `cardHasMessage` | A lock card message is set (true or false only, never the text). |
| `hasName` | A name is set (true or false only, never the name). |
| `theme`, `layout`, `groupByCategory`, `menuBarIcon`, `startAtLogin` | How the app looks and starts. |
| `accessibility` | Accessibility permission is allowed. |

### Counters

How many times each of these happened since the last report:

| Counter | What happened |
| --- | --- |
| `lockCardShown` | The lock card came up for a locked app. |
| `unlockCardTouchID`, `unlockCardPIN` | A locked app was unlocked with Touch ID or the PIN. |
| `unlockMainTouchID`, `unlockMainPIN` | Fortify's own window was unlocked with Touch ID or the PIN. |
| `touchIDFailed` | Touch ID didn't recognize a finger (cancelling doesn't count). |
| `wrongPIN` | A wrong PIN was typed. |
| `pinReset`, `pinChanged` | The PIN was reset with the Mac password, or changed in Settings. |
| `lockShortcut`, `lockAllShortcut` | The Lock app or Lock All shortcut was used. |
| `lockAllMenu`, `lockAppMenu` | Lock All, or locking one app, from the menu bar. |
| `appLocked`, `appUnlocked` | An app was added to or removed from the locked apps. |
| `lockAllInList`, `unlockAllInList` | The app list's bulk lock or unlock was used. |

## Where it goes

Reports go to a small Cloudflare Worker whose code is in this repository, in
[`telemetry/`](../telemetry). It checks that each report has exactly the
shape above, rejects anything else, and stores it in a Cloudflare D1
database. Reports older than 400 days are deleted automatically.

The app code is in
[`Telemetry.swift`](../Sources/AppLock/Services/Telemetry.swift) and
[`TelemetryReport.swift`](../Sources/AppLock/Services/TelemetryReport.swift).
To see a report before anything is sent, build Fortify in Debug: it writes
the report to the log instead (subsystem `com.aadi.applock`, category
`telemetry`).
