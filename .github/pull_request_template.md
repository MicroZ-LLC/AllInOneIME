## What and why



## For CI (AGENTS.md rules 20 and 22)

Bug fix: yes or no
Reproduction test: none
Follow-up of: #N or none
Needs manual verification: yes/no (on-screen-only behaviour)
Why the last fix didn't hold:

With yes, name the tests that fail on the base and pass here (`Suite/test`, comma-separated): repro-check runs them on
the base's code, then on this PR's. Rule 20 says when a bug fix says no (a defensive change for a bug that couldn't be
reproduced, a fix of a script or a workflow, a PR to the Mac app that only pins a Core fix); with no, the reproduction
line is free text (a script's own test, the Core PR). Follow-up of names the merged PR whose problem this PR fixes
again (`#N`, or `OWNER/REPO#N` for a PR of the other repository). The why is needed from the second follow-up in a
chain; at the third, the work waits for the owner's label `owner-design-ok`.
Needs manual verification is for behaviour that only shows in real apps on screen (Teams, Lark, WeChat, Slack, focus,
drafts, AX timing): with yes, add the label `needs-manual-verification`; the check doesn't read this line, and
no follow-up merges until the owner adds `manually-verified` to this PR. After editing these lines, re-run the job
"Quality gate: follow-up-check" (GitHub then runs the jobs that wait for it again, mac-test, repro-check and the gate among them: make test-mac runs again too).
