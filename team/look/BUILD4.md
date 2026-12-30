# Build 4: trackpad controls, messages in the bar, pointing with the case

From the owner: build 3 is green and good. Keep everything that is in it, exactly as it is. Only add what this page says. Where this page and `LOOK.md` differ, this page wins. The rules "For all three" in `LOOK.md` still count.

Pictures, to open with your Read tool:

    git show origin/flower-polish:team/look/build4.png > /tmp/boulder-build4.png
    git show origin/flower-polish:team/look/trackpad.png > /tmp/boulder-trackpad.png

Build 3 is saved in `Boulder-builds/build-3`. The lead makes and opens build 4 by himself when 1 and 3 are ready. Pointing with the case may come later, in build 5; it never holds up the rest. If something is worse than in build 3, build 3 comes back. Nobody pushes before the owner says so.

## 1, the lead: three buttons in the bar

1. The bar under the notch gets three more round buttons at its right end, after the walking one, with a thin line between: Trackpad, AirPods, Messages (`build4.png`, 4). The six that are there keep their place, size and order. If the bar gets wider than the notch, that's fine.
2. TRACKPAD turns the trackpad controls on and off, green while on. Teammate 3 has the call for it.
3. AIRPODS opens and closes the posture bubble with the score from 0 to 100, also when the button at the side was hidden.
4. MESSAGES opens the private messages Boulder already has, with Touch ID as today. A small green dot shows unread ones; no names or words of a message are ever shown in the bar or the notch.
5. ENCRYPTED stays encrypted. Use the messages that are there (`FlowerVault.swift`, `FlowbarDCServerStore.swift`), no second way to send. Run `Server/test_flower_server.py`, and send one test message on a throwaway server on this Mac: the server's file must not contain its words. Tell the owner the result. If no server is set up, the button opens the page that explains how to start one, in simple words.

## 2, control: check build 3, then the case

1. Read the board and fix what the reviews of build 3 still ask for.
2. MOVING THE BOT. By mouse or trackpad: hold the bot and drag it, any time, no button needed first. With the walking button on: two walking fingers, open palm to stop, or a finger on the trackpad. All of this is in `LOOK.md`; make sure that it really works in the open app.
3. POSTURE. It starts by itself when the AirPods are in the ears: 0 to 24 bad, 25 to 49 a little good, 50 to 74 moderate, 75 to 100 really good. If it was never calibrated, the bubble asks for it once: "Sit up straight and press Calibrate".
4. POINTING WITH THE CASE, as in `LOOK.md`. You found that it slides off when the case moves fast. Ideas: find the case anew in every third picture instead of only following it; look for it near the hand first; when unsure, stop the pointer instead of guessing. If it isn't good after an honest try, tell the owner what it can do, and leave it out.

## 3, brain: the trackpad controls

`LOOK.md` has the edges, the haptics and the safety against accidental touches. New:

1. ONE CLICK ON, ONE CLICK OFF. A short click of the right Command key turns it on; another one turns it off. Nothing has to be held. A click is: pressed and let go within 0.35 seconds, with no other key, mouse button or scroll in between. So Command-C with the right key stays Command-C, and the left Command key never counts. The key can be changed on the Trackpad page: right Command, right Option, fn. One haptic tap for on, two for off. It works in every app.
2. NEVER IN THE WAY (`build4.png`, 1 and 2). While on, the picture sits in the bottom right corner above the Dock, only 150 by 104 points and see-through. During a slide it grows to 236 by 160, shows the number, and is small again after half a second. Clicks go through it. When the pointer comes within 80 points, it moves to the other bottom corner. It never covers the notch, the menu bar or the auto typer. On the Trackpad page: always, only while touching, or never. When it is off, nothing is on the screen. This replaces the 410 by 280 picture at the bottom middle, and holding the key.
3. ALL FEATURES. Top edge, from the left: Boulder, Notch, Controls, Walk bot, Auto typer, AirPods, Messages. Left: brightness. Right: volume. Bottom: back, play or pause, next. On the Trackpad page every place can get any other Boulder action: voice, hand control, whiteboard, screenshot, keep awake, dim, timer, each AI.
4. THE BUTTONS "Stop trackpad controls" and "Start trackpad controls" at the side of the screen stay in the plan, in the stack with the AirPods button.
5. SELKIE. The owner wants you to look at https://github.com/Yvsleyen00941/Selkie (MIT licence). Clone it into a temporary folder. Good to read: `Pad/HoldKey.swift` (left and right keys apart), `Pad/PadMachine.swift` (which touch belongs to an edge), `Pad/PointerGuard.swift` (pointer stands still), `Hud/HudPanel.swift` (a window that lets clicks through). It needs macOS 26; Boulder must run on macOS 14. If you use any of its code, keep its copyright notice and add it to NOTICE.md. Not its name, icon, sea and sun, or texts.
6. Commit what you have before you go on. Then finish the tests you were running, and hand over.
