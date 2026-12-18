<img src="Flush%20Policy%20Logs%20Icon.png" alt="Flush Policy Logs" width="128">

# Jamf Flush Policy Logs
![platform][platform-Jamf-shield] ![language][language-zshell-shield] ![api][api-Jamf Classic-shield] ![api][api-Jamf Pro-shield] ![ui][ui-swiftDialog-shield]

**macOS** script for use in **Jamf** that flushes a chosen policy's logs so Mac computers run that policy again at their next check-in.

---

## Overview

| Script | Jamf Pro Login | Policy Picker | Interval Picker | Flushes Logs | Logging |
|--------|----------------|---------------|-----------------|--------------|---------|
| [Jamf Flush Policy Logs.zsh](Jamf%20Flush%20Policy%20Logs.zsh) | ✅ | ✅ | ✅ | ✅ | ✅ |

---

## Table of Contents

- [What It Does](#what-it-does)
- [Where It Looks](#where-it-looks)
- [How It Works](#how-it-works)
- [Usage](#usage)
- [Notes for Developers](#notes-for-developers)

---

## What It Does

- Prompts for Jamf Pro credentials with swiftDialog
- Lists every enabled policy alphabetically in a dropdown
- Lets the user pick which logs to flush in plain English (All logs, Logs older than 1 day, etc.)
- Flushes the selected policy's logs through the Classic API
- Shows the result in a dialog and logs each step

---

## Where It Looks

**Jamf Pro API endpoints:**
```
POST   /api/v1/auth/token
POST   /api/v1/auth/invalidate-token
GET    /JSSResource/policies/createdBy/jss
GET    /JSSResource/policies/id/{id}/subset/General
DELETE /JSSResource/logflush/policy/id/{id}/interval/{interval}
```

**System-level paths:**
- `/usr/local/bin/dialog`
- `/Library/Application Support/JAMF/Jamf.app/Contents/Resources/AppIcon.icns`
- `/var/tmp/ORGFlushPolicyLogs.XXXXX` (temp folder, removed after use)

**Log file:**
```
~/Library/Logs/ORG/Flush Policy Logs <date>.log
```

---

## How It Works

1. **Preflight**
   - Confirms a user is logged in, the Jamf Pro URL is set, swiftDialog is installed, and the default interval is valid

2. **Authenticate**
   - Prompts for Jamf Pro credentials and gets a bearer token
   - The token is invalidated on any exit

3. **Load Policies**
   - Pulls all console-created policies, then checks each one 20 at a time
   - Keeps the enabled policies and sorts them by name

4. **Select Policy**
   - Shows a dropdown of enabled policies and a dropdown of intervals
   - Defaults to the policy ID in Parameter 5 (or ID 1) and the interval in Parameter 6

5. **Flush**
   - Sends the log flush for the selected policy and interval
   - Shows a success or failure dialog with the result

---

## Usage

Intended to be deployed as a Jamf policy:

- Must be run as root
- Self Service (Software Center) for Jamf admins only
- Requires a logged-in user, swiftDialog, and macOS 15 or later (for `jq`)
- The Jamf Pro account used to log in needs **Read** on Policies and **Delete** on Log Flush

**Parameters:**

| Parameter | Variable | Description | Default |
|-----------|----------|-------------|---------|
| 4 | `jamf_url` | Jamf Pro URL | *(none, required)* |
| 5 | `policy_id` | Policy selected by default in the dropdown | `1` |
| 6 | `flush_interval` | Interval selected by default (`Zero+Days`, `One+Day`, `One+Week`, `One+Month`, `Three+Months`, `Six+Months`, `One+Year`) | `Zero+Days` |

---

## Notes for Developers

- `createdBy/jss` skips the auto-generated Jamf Remote policies
- The Classic API policy list doesn't include enabled status, so each policy is checked separately; `xargs -P 20` runs 20 at a time
- swiftDialog splits dropdown values on commas, so commas in policy names show as ` -`; the selection maps back by index, so the right policy is still flushed
- swiftDialog dropdown indexes start at 0 and zsh arrays start at 1
- The log flush returns `201` on success, so both `200` and `201` count as success
- Jamf processes log flushes in the background, so the policy's Logs page may take a few minutes to update
- A Mac computer that ran a policy while offline uploads the log later with its original run time, so old dates can show up after a flush

[platform-Jamf-shield]: https://img.shields.io/badge/platform-Jamf-blue
[language-zshell-shield]: https://img.shields.io/badge/language-zshell-green
[api-Jamf Classic-shield]: https://img.shields.io/badge/api-Jamf_Classic-purple
[api-Jamf Pro-shield]: https://img.shields.io/badge/api-Jamf_Pro-purple
[ui-swiftDialog-shield]: https://img.shields.io/badge/ui-swiftDialog-yellow