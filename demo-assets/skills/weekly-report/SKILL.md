---
name: weekly-report
description: Summarize the last 7 days of git commits in the current repository into a short weekly status report.
license: Apache-2.0
---

# Weekly report

Use this skill when the user asks for a weekly status report of the current repository.

1. Run `git log --since="7 days ago" --pretty=format:"%h %an %s"` in the current repository.
2. Group the commits by author and by theme.
3. Write a short Markdown report with three sections: Highlights, Details, Next steps.

Only read the git history. Do not modify, create or delete any files.
