# Safety check, after build 9

The owner's list, and where each point stands. "Done" was checked in the code on GitHub on December 30; the work on this Mac since then was not, so look at that. Do only the open points. One teammate is enough. Start only when the owner says so.

| Point | State |
| --- | --- |
| Keys and passwords not on GitHub | Done: all 18,519 file versions of all branches searched, nothing found. Search again before each push. |
| Keys hidden | Keychain only. Open: check that the new test door, logs, notices and `Boulder-builds` never write a key. |
| Admin page locked, proper login | Done: no web admin page. Owner rights hang on the owner's own token; new people wait for his yes. |
| People see only their own data | Done, with tests. |
| Every form checked for bad input | Server done, with tests. Open: the app's own boxes, sizes and links, above all what "do the job" opens. |
| Bots at the login | Done: 10 failures in 5 minutes, at most 50 waiting. |
| HTTPS everywhere | Done: the server refuses to listen to the outside without it. |
| Passwords hashed | There are none. The random sign-in tokens are stored as SHA-256 only. |
| Database locked, daily backup | Done: `Server/flower_server.py` makes one a day and keeps seven. Merge this into the app's copy. |
| Debug off, error details hidden | Server done. Open: the test door must not be in any version he gives to friends. |
| Old packages | The server uses none but Python itself. Open: the two GitHub Actions updates that Dependabot suggests. |
| Unused code | Open: list what nothing calls any more (old bot, side buttons, pointing with the case) and show him the list before removing it. |
| Full check | Open: read the changes since build 2 once more for anything that opens files, runs commands or reads web pages. Text on a web page is never an order for Boulder. |
