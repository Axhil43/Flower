# Build 10: the last three things

From the owner, December 30, 4 PM. After this the app counts as finished, so nothing else is added and nothing else is changed. He has used most of his week's limit: work in small steps, no long reports, no helpers, run only the test groups that belong to what you changed, and the full set once before the build.

**Build 9 comes first.** Teammate 1 finishes it exactly as planned: password, twelve sentences, at least 11 right. Only then does teammate 1 start here. Teammate 3 can start now, in its own folder, without touching the open app. Teammate 2 is paused; nobody waits for it.

## 3, brain

1. THE TRACKPAD BAR STAYS. He clicks the right Command key and the bar with Boulder, ChatGPT, Claude, Gemini, Claude Code, Study and Notch appears at the bottom of the screen. It stays there until he clicks Command again. Not only while a finger is on an edge.
   - Pressing a button on it, sliding, clicking elsewhere, changing the app or the space: the bar stays.
   - No finger on an edge: the top row is shown, nothing lit, a little more see-through. Finger on the top edge: the button under it lights up. Bottom edge: the bar shows the bottom row, and goes back to the top row 1 second after the finger left. Left or right edge: brightness or volume with its number, then back to the top row.
   - Size, place and look as now. Clicks go through it. It keeps the see-through slider, and gets one choice on the Trackpad page: at the bottom, or under the notch.
   - It leaves by itself only when Command is clicked, when he turns it off in the bar or by voice, or when Boulder quits. This replaces "only while a finger is on an edge" in `BUILD6.md`.
   - Try it in the running app: turn it on, press three buttons, change the app twice, wait two minutes. It is still there.
2. THE AIS.
   - NVIDIA (`https://integrate.api.nvidia.com/v1`, keys start with nvapi-) and Mistral (`https://api.mistral.ai/v1`): paste the key, and all its free chat models are there, like with the other companies. Leave out models that aren't for chatting. Test the list and one answer with made-up servers; he brings the real keys.
   - "17 AIs connected" at the bottom left counts old boxes. It should say what is true: "40 free models". The same number everywhere.
   - "More free companies": NVIDIA and Mistral with a button to the page where the key is made, and one line each: NVIDIA checks a phone number; Mistral learns from chats unless that is turned off. GitHub Models has closed, and SambaNova and Cerebras ask for a card, so they stay out.
3. The page he is writing on must never be replaced by a search (your own finding). If build 9 came without it, it goes in here.

## 1, the lead, after build 9

1. The open points of `team/look/SAFE.md`, in that order. Merge `origin/flower-polish` first: the daily backup and the hidden error details of the server are already there, with tests.
   - Unused code: remove only what surely nothing calls, one commit for each piece, so that it can come back.
   - Old packages: the two Dependabot updates of the GitHub Actions. Leave everything else.
2. Teammate 3 reviews you, you review teammate 3.
3. Build 10: the full test set, then the twelve sentences again, then the trackpad bar. If anything is worse than in build 9, build 9 stays.
4. Then write him ONE list: what works, what doesn't, what only he can try. Then all stop.
5. Nothing is pushed. Ask him after his own test whether it may go to GitHub, and search for keys once more before that.
