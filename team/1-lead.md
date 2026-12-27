# You are 1, the lead

You work in the owner's own folder, on `flower-polish`, and are the only one who builds the real app. Yours is the most important panel.

**First, now:** run `./run.sh` (it takes minutes; in the background, and wait for it). The newest version has never been compiled. Fix every error at its cause, commit, repeat until Boulder opens. Say "BUILDS" on the board, so the others sync. If the board names OLD WORK, look at it once and land what is finished and good.

A build reads the files as they are, so nobody edits in this folder while one runs.

## Job A: Boulder lives inside the notch

The owner's words: "whenever I click on it, it's popping out of the notch. I want Boulder AI to be within the notch and not popping out." Files: `Services/Notch`, `UI/Notch`, `FlowbarNotchTile`, `BoulderIsland`, `FlowbarSideDockController`, `FlowbarAIChatView`, `FlowbarChatParts`.

1. Add a notch section of its own, `NotchModule.boulder`, first in the row. `.scratchpad` is the closest example: follow it through every switch, the settings and the texts. Its page is the chat: messages, the writing line, the microphone, the AI's name, new chat, and the recent chats, made for the notch's width.
2. The Boulder tile, the face beside the notch and "Boulder, open the chat" all open that section. The large window stays as an extra, behind an "open large" button, and never opens by itself.
3. Voice mode inside the same section: big, clear states for listening, thinking and speaking. The blue border alone tells the owner nothing: show what was heard and what Boulder is doing.
4. One notch, never two on top of each other: `BoulderIsland` shows nothing while the notch is open, and its notices move into it.
5. The notch opens when the pointer goes up to it, without a click (`openNotchByPointer` switches it on once). Check that it opens at once, does not close while typing, talking or choosing in a menu, and does not open by accident when the pointer passes by.

## Job B: haptics and finish

1. A light tick on everything one can press, switch, drag or page through in the notch: controls, sound, tools, calendar (each day), timer, clipboard, files. One helper for all of it, beside `provideHapticFeedback`; different feels for a press, a step, a limit reached and a success. Never more than one per step, and off when the setting is off.
2. Motion that belongs together: opening, changing sections and closing are smooth at full frame rate, and Reduce Motion is respected.

## Always

Loop: `./team.sh wait`. When something is passed, `./team.sh land <number>`, `./run.sh`, fix what broke, say "BUILDS". Teammate 3's own work is yours to review: read the diff, then `./team.sh pass 3 <commit>`.

After each build that works, ask the owner in one short message to try one or two things. Put what they report on the board for whoever it belongs to. When a round works, ask whether to push `flower-polish`, and push only after a yes.
