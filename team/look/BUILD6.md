# Build 6: what the owner found, and what he wants next

He tested at 2 AM. Good, and to be left alone: the camera, the bot's looks, the trackpad idea, the encrypted messages, the bar. Where this page and older ones differ, this page wins. Hand over what is finished for build 5 first; if build 5 isn't open yet, it goes into build 6.

    git show origin/flower-polish:team/look/build6.png > /tmp/boulder-build6.png

- **A is broken today and comes first, for everybody.** When all of A is in: build 6.
- **B is new.** When it is in: build 7. The lead makes and opens both by himself, and saves the app before each. Nobody pushes before the owner says so.
- "Compiles" is not "works". Everything the camera, trackpad or microphone does is tried in the running app. What only the owner can try is listed for him in one short list, with what should happen.

## 1, the lead

A:
1. LET GO OF THE BOT. After moving it, it sticks to his pointer, and it comes along when he goes up to the notch. Find out why. The bot moves only while the mouse button is held on it, or while fingers walk. Letting go drops it, always. It never follows the pointer by itself; that part of the walking mode goes.
2. BOT MENU. A right click on the bot, and buttons on the Controls page: Let go, Hide bot, Show bot, Make small. "Boulder, let go" and "Boulder, hide" too. Hidden stays hidden after a restart. Escape also lets go and ends walking.
3. KEYS PAGE. "Keys" in the notch's grid and on the Controls page: one list of every key, voice command, hand sign and trackpad edge with what it does, each with a switch. Read from the real settings, never typed by hand.
4. Bubbles never cover the round buttons beside the notch. The posture bubble did.

B:
1. START PAGE (`build6.png`, 2): bot with a soft green glow, one line, one box, three small suggestions. Boulder's own words and drawing.
2. INTO THE NOTCH (5). After sending a job, the page shrinks into the notch in about a third of a second. The notch shows the steps, the running one below the finished one, and a stop button. At the end one short result. Reduce Motion: it only fades.
3. WHILE HE TALKS: his words in the notch in SF Rounded, semibold, white. No green text.
4. CONTROLS PAGE, richer and clean: volume with output choice, brightness, Wi-Fi, Bluetooth, battery of Mac and AirPods, dark mode, keep awake, study and night mode, timer, screenshot, recording, lock, trackpad, hand, posture, voice, bot. Large targets, two sizes of tile, no scrolling for the first twelve. Boulder AI is top left.

## 2, control

A:
1. WALKING FOLLOWS THE FINGERS (6). Index and middle finger step, and the bot walks where these two fingers POINT in the mirrored camera picture: down, up, left, right and between. Direction is from the wrist to the middle of the two fingertips, smoothed over a quarter of a second. Not where the hand is in the picture. No steps, no walking. Open palm or fist: stop at once and leave walking mode after two seconds. If no hand is seen for a second, it stops.
2. BLUE DOTS ARE MISSING on his hand, and fingers aren't found well. Find out why before tuning: light, camera size, mirrored points, dots drawn on the wrong layer, two users of one camera. All 21 points show as blue dots on the hand, in the right place, whenever a hand is seen. Show "More light, please" or "Hand further back" when that is the reason.
3. TEACH MY HAND. One minute, with the picture of each sign: open palm, fist, pinch, point, walk. It saves only numbers of the joints, on this Mac, and sets the limits to his hand. Give him the before and after: 20 tries of each sign, how many right.
4. POSTURE (3 and 4): the wheel becomes a meter: number, word, bar with four zones, a small figure that leans as he leans, minutes straight today. Minimize button: a small pill with the number.

B:
1. SNAP AND CLAP, by sound, also with Hand Control off. Apple's SoundAnalysis (`SNClassifySoundRequest`, version 1) knows finger snapping and clapping, on this Mac. It shares the microphone with the wake word, and has one switch, "Snap and clap", off until he turns it on.
   - Snap: like closing the lid. No program can move the lid, so: screen off and locked. The Mac stays awake, because the team is working on it; "also sleep" is a choice in Settings.
   - Two claps within 1.5 seconds: to the lock screen, where he signs in.
   - The notch counts "Closing... 2" for two seconds first; any key or movement cancels. Sounds that come from the Mac itself don't count. Test with 20 snaps, 20 double claps, and 30 minutes of music and talking; tell him the numbers.
2. BOULDER SCROLL is the name of Boulder's own small pointer: a second pointer in green, with a few words beside it. It goes to the place, clicks, types and scrolls there; his own pointer stays free when the app allows it. The chip "Boulder Scroll" in the box turns it on or off.
3. SEVERAL JOBS IN ONE MESSAGE: "Go to Monkeytype and then search Amazon for a desk lamp" is a list of steps, done in order; what doesn't depend on each other may run side by side in its own tab. One failed step doesn't stop the rest, and Boulder says which one failed. Test 20 such messages.
   It goes everywhere he can go himself. It doesn't get around sign-ins, passwords or "are you human" checks; there it stops, shows him the place, and goes on afterwards. Buying, deleting, and changing passwords or accounts are asked first, as before.
4. LIPS. `team/data/lips` has the word list. Use a ready model that is already trained (see `team/jobs/3.md`, LIPS) and train on top of it with his own recordings: "Teach my lips", 20 commands, 10 times each, only mouth pictures, only on this Mac. The download starts with his button and shows its size. Then 20 commands and 10 sentences that weren't used for teaching, and the real score. Below 8 of 10 it shows three guesses instead of acting.

## 3, brain

A:
1. TRACKPAD, EASIER TO HIT. After the Command click it works, but goes away, and taps often don't count.
   - It stays on until the next Command click. Find out what ends it early; Selkie, if it runs too, uses the same key and edges, so say so on the screen.
   - Edges are 16 percent wide at the top and bottom, 13 at the sides. A touch may last as long as it likes.
   - SLIDE AND LET GO: touching the top or bottom edge lights the button under the finger; sliding along the edge moves the light, one haptic tick for each; letting go presses it. Sliding into the middle cancels. A quick tap works as well.
2. THE STRIP (1) replaces the picture in the corner. It sits at the bottom middle of the screen, just above the Dock, 420 by 54 points (smaller than in the drawing), and only while a finger is on an edge. For volume and brightness it is a bar with a number. See-through, with a slider for how much; clicks go through. Nothing shows in the corners any more.
3. WHAT IS ON IT. Top: Boulder, ChatGPT, Claude, Gemini, Claude Code (opens cmux, or Terminal), Study mode, Notch. Bottom: back, play, next, Auto typer, Posture, Hide bot, Messages. Left brightness, right volume. Each place can be changed on the Trackpad page, night mode and all other actions included.
4. AUTO TYPER: the minimize button from `BUILD5.md`, as the pill in the drawing (4).

B:
1. ALL FREE MODELS WITH ONE BUTTON, on the Connect AIs page. For every key he already has (OpenRouter, Groq, Gemini, Cohere, NVIDIA), read that company's own model list, keep the chat models that cost nothing with this key, and add them all at once with name, maker and speed. He never types a model's name or the same key twice. Show how many were found; don't promise a number. Models that cost money are listed apart and are never added by themselves. Search, favorites, and "Automatic" that takes the fastest one that works. Refresh once a day; what is gone disappears quietly. Keys stay in the keychain and go only to their own company.
2. The strip and the auto typer's AI list use the same favorites.
