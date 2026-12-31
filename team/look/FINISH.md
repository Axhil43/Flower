# The last list

From the owner, December 30, 8:22 PM: "Give me the finalized prompt so we can finish this project." He tested build 10 by hand: the Command key and the trackpad bar work, most of the rest is good. Save it as `build-10-good`; no more automatic test of build 10 is needed. This page wins over all older pages. What it doesn't name stays exactly as it is.

    git show origin/flower-polish:team/look/finish.png > /tmp/boulder-finish.png

## How to work, because nobody will answer

- He pastes one text and leaves. Decide small things yourselves and write them down. Ask nothing, except for his Mac password, and go on with the next part while you wait for it.
- Order: A for all three, then B, then C. The lead makes a build after each letter: 11, 12, 13. Each build is saved first. Worse than the one before: the one before comes back.
- A build is offered only when its parts were tried in the running app with the test door, using sentences as he says them. While he is at the Mac, don't take the screen from him: test when there was no mouse or key for 5 minutes, and stop when he comes back. If quiet isn't noticed within 30 minutes although nothing moves, the check is broken: use another way.
- Save usage: small steps, no helpers, no long reports, only the tests that belong to the change, the full set once for each build. If the limit stops you, leave a line on the board saying where you are; after "continue" go on from there.
- A safety check that blocks a command is respected. Don't rephrase the command to get past it. Leave that part out and write it on the list.
- Keys never go into files, logs, the board or GitHub. Nobody pushes.
- At the end: ONE list for him, in simple words. What works, what doesn't, what only he can try. Then stop.

## A. The brain, so that Boulder is worth using

"It takes so long. It doesn't think. No one can use this to study or plan their day."

### 3, brain: models
1. MEASURE FIRST: for 20 of his kind of questions, the time to the first word and to the end, for each good model. Write down where the time goes: choosing, waiting, a slow model, a too long instruction, no streaming. Then fix the biggest one first.
2. FAST: the first word within 1 second for ordinary questions, 2 for hard ones. Words appear as they are made. The connection is kept open. Boulder's own instruction is short; the list of its features goes along only when he asks about Boulder. If the first model says nothing for 2.5 seconds, a second one is asked at the same time, and the first to answer wins.
3. SMART: Automatic uses only the strongest free ones: Gemini Flash, GPT OSS 120B, Qwen 27B, and the best of OpenRouter. Tiny and old models never. For hard questions the strongest one thinks longer. When one has used up its free questions, the next takes over without a word of error.
4. ALL MODELS ARE THERE. He sees "40 free models" and thinks they aren't added. They are, so show it: the list says "Ready", with a green tick, and they are all in the model menu of every chat. The 17 old boxes disappear into their companies: he sees keys (4) and models (40), never "17 AIs".
5. PAID MODELS, his choice: a switch "Show paid models too". All 344 come into the list with a price in cents for a typical question. Automatic never takes one. The first time, one line says that they need credit on OpenRouter, with a button to that page. No credit: a plain sentence instead of an error. Boulder itself never buys anything.
6. NVIDIA: its card stands at the top of "More free companies", with three steps in simple words.

### 1, the lead: studying and planning
1. "HELP ME STUDY": he names a topic or drops a file. Boulder asks one thing (test, homework or curious), explains in small steps, draws on the whiteboard, asks him questions one at a time, and comes back to what he got wrong. Flashcards and a practice test at the end, saved in the project.
2. "PLAN MY DAY": reads his Calendar and Reminders after macOS has asked him, asks what must be done today, and makes a plan with times and breaks. One button puts it into the Calendar, after he has seen it.
3. It remembers, on this Mac only, what he studies, his tests and their dates, and shows it on a page where he can delete each thing.
4. TEST with ten sentences, among them "help me study glycolysis I have a test friday", "plan my day I have homework and practice at 6", "explain logarithms like I'm new", "quiz me on what we did yesterday". Read the answers as a strict teacher would: right, short, at his level, one step at a time. Repair the instructions until eight of ten are really good.

### 2, control: Boulder Code (`finish.png`, 2)
1. No file to choose or add. He says "make me a snake game with levels". Boulder makes a folder in `~/Boulder Projects`, writes the files, runs them, reads the mistakes, repairs them, and shows the result in a preview. Steps appear as short lines, files at the side, and every step can be undone.
2. He goes on by talking: "make it faster", "add a high score". An existing folder can be opened, but never must be.
3. The strongest free models for code, chosen by a small test of five tasks. Long files are changed in pieces, not written anew.
4. SAFE: it writes only inside the project's folder, and the programs it runs can write only there too. It asks before it installs something, reaches the internet, or deletes. It never uses his keys inside the code it writes.
5. A button "Go on in Claude Code" opens his own Claude Code in a normal window, in that folder, with his sentence ready to send. Boulder doesn't use his Claude sign-in and doesn't run Claude in the background. Claude Pro has no API key; the page says so in one line.
6. Test: snake game, a page for a school club, a calculator, "why doesn't this work" with a broken file, and a change to an old project.

## B. Hands, lips, posture, haptics

### 2, control: the hand
1. "It's always lagging behind my hand." Measure from camera picture to moved pointer, in the running app, before and after. Aim: under 50 thousandths of a second, and tell him the real number.
2. Only the newest picture counts; older ones are thrown away. Look for the hand only around its last place, in a smaller picture, and in the whole picture only when it was lost. No other work on the camera's queue.
3. Smooth little when the hand is fast and more when it is slow. Reckon ahead by exactly the measured delay, and less when the hand slows down, so that it doesn't shoot past. Move the pointer as often as the screen refreshes, not as often as the camera delivers.
4. The hand's middle leads, the fingers click, so that a pinch doesn't pull the pointer away.

### 2, control: lips without lessons
"You have to teach it in the back end. I don't care how much time it takes." The 200 lessons go away as a duty.
1. Use the ready model that was trained on many speakers (`BoulderLipSetup`, 1.0 GB and 0.5 GB of tools). He agrees to this download. It comes from the official place only, its check sum is compared, and it stays on this Mac, out of GitHub and out of any copy for friends.
2. The step that prepares it was blocked by the safety check once. Run it openly: one small command after the other, each doing one thing, with a plain description of what it does. If one is blocked again, stop there, tell him in two sentences what it is and why it was blocked, and leave lips as they are.
3. MATCH TO COMMANDS: what the model reads is compared with Boulder's commands in all the ways people say them, and the closest one wins. That way it works from the start, without teaching. The orange marks and "Teach" are gone; "Make it better with my own lips" is a small extra.
4. No asking for buttons while he speaks. Sure: do it, and show what was read. Not sure: three guesses that vanish after 4 seconds. Not at all: "Again, please".
5. Letters: P, B and M look exactly alike on the lips, and so do others. So single letters can't be read by anybody. Spelling works with words ("A as in apple").
6. Measure with 20 commands from public videos of at least five people, and say the honest number on the page. Under 14 of 20, it stays switched off, marked "Not good enough yet".

### 1, the lead: posture
1. REMINDERS while the AirPods are in: if the score stays under 50 for 2 minutes, the notch says "Sit upright" with one light tap. At most every 10 minutes; he can choose 5, 10, 20 or 30. No reminder in calls, full screen videos or when posture is paused.
2. Every hour one line: how long he sat straight. A small picture of the day on the Posture page.

### 1, the lead: haptics
1. Every button, switch, tile and slider in the notch, the bar, the side buttons, the trackpad bar and the app: one clear tap when pressed, a light one when a slider passes 10 percent, a double one for "done". One place in the code does it for all.
2. macOS gives haptics only while a finger lies on the trackpad. Say so in Settings, next to a switch and "light, normal, strong".

## C. The look

### 3, brain (`finish.png`, 1)
1. "What is all this extra stuff?" SHORT SIDEBAR: New chat, Search, Projects, Library, Code, Plugins, More. Under More: Agents, Hand control, Posture, Voices, Apps, Teach, Messages, Tools, Map, Trackpad, Keys, Auto typer, each with one line saying what it is for. He can pin any of them to the sidebar. Then Pinned and Recents.
2. LETTERS: titles in Apple's New York (`.serif`), everything else in SF, a little larger, with more air between the lines. Calm black, fewer frames, green only for what is on or to be pressed. That is close to what he likes in Claude's sidebar, with Apple's own letters. No letters, logos or drawings from others.
3. PROJECTS: cards with name, what it is about, how many chats and files. Inside: chats, files, instructions that count for every chat in it, and what Boulder has learned there. New project, search, pin, rename, archive. Dragging a chat into a project works.
4. PLUGINS for his other apps, each with a switch, what it can do, and "Try it": Calendar, Reminders, Notes, Mail, Messages, Music, Spotify, Finder, Chrome, Shortcuts. On when he turns it on and macOS has asked him. Sending something is always his word.
5. VOICES: kinds at the left (British, American, African English, formal, calm, lively), the voices with play buttons at the right, the chosen one marked.
6. Go through every page once: nothing cut off, nothing covering something else, no empty page without a word about what to do there, no error with technical words.

## Who checks

3 reviews 2, 1 reviews 3, 2 reviews 1. Five minutes for small things. The lead alone builds. The open points of `SAFE.md` that are left are finished with build 13.
