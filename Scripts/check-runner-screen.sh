#!/bin/sh
# Stops the Mac tests before they start when secure input is on at this Mac.
#
# The Mac tests type through the input method's real controller, which hands every key on to the app while secure input
# is on (a password field has the keys). When the runner's screen locks, loginwindow holds secure input for as long as
# the lock lasts, and about 300 tests of typing, drafts and key taps fail one by one with nothing that says why
# (2026-12-16: the Mac mini's display turned off for the first time in 55 hours, the screen locked, and every run after
# it failed). This says why, in a second.
pid=$(ioreg -l -w 0 | LC_ALL=C sed -n 's/.*"kCGSSessionSecureInputPID"=\([0-9][0-9]*\).*/\1/p' | head -1)
[ -n "$pid" ] || exit 0
name=$(ps -p "$pid" -o comm= 2>/dev/null | sed 's|.*/||')
echo "::error::Secure input is on at this Mac (held by ${name:-a process that has ended}, pid $pid): its screen is locked, or a password field has the keys. The Mac tests cannot type. Unlock this Mac, then run this job again."
exit 1
