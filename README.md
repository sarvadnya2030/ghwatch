# ghwatch
Watches AI repos for new, likely-free issues. Read-only on the watched repos.

- Actions runs hourly and comments new hits on the "New issues" issue.
- Locally: `./ghwatch [list [filter] | run | add owner/repo | check owner/repo#N]`
- The workflow commits `seen.txt` and `NEW_ISSUES.md`; `git pull` before editing `repos.txt`.
