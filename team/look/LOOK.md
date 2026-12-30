# Build 3: green, the auto typer bubble, the AirPods button, walking the bot

From the owner, about build 2: "Everything looks so top notch. Do not change any feature. Just add the features and change the color scheme."

This page replaces the older one. The older layout ideas are gone: the notch, the bar under it, the side buttons, the wheel, the tiles and all pages keep their place, size, icons, words and order.

Pictures, to open with your Read tool:

    git show origin/flower-polish:team/look/windows.png > /tmp/boulder-windows.png
    git show origin/flower-polish:team/ready/bot.png > /tmp/boulder-bot.png

## For all three

- Before anyone starts, the lead saves build 2: a git tag `build-2-good`, and a copy of the app. If build 3 is worse in anything, build 2 comes back.
- Touch only what your part names. No clean-ups, no renames, no moved buttons on the side.
- Build 3 is made only when the owner types "build 3". Don't push before he says so.
- Before handing over: the build 2 features still work. Open every notch page, the chat, voice, "stop", hand control, whiteboard and posture once.

## 1, the lead: yellow becomes green

1. Every yellow or gold that is Boulder's own becomes green 0.20 0.84 0.45 (#34D673). Text and icons on green are black. A dark green tint, #10331F, takes the place of the dark gold tint.
2. Change it in one place, `FlowerStyle.accent` in `FlowbarTheme.swift`, and make the rest read it. Then search for golds written out by hand: `BoulderBlockBot.swift` (eyes, seam, the warm light behind it, which becomes a soft green), `FlowerBotFace.swift`, the ring and outline of the bar, the tiles that are on, the AI wheel, the voice bars, the charging line, usage bars, sliders, START.
3. Not yellow of ours, so it stays: the red calendar and music note, the orange timer, warnings, other apps' icons, and macOS's own menu bar.
4. Prove it: screenshots of each page before and after, side by side. Only the color differs.
5. One new round button at the right end of the bar under the notch, for walking the bot: a walking figure, same size and style as the others. The five buttons that are there stay in their place and order; the bar only gets longer. Teammate 2 builds what it does; agree on the name of the call on the board.
6. Review what 2 and 3 hand over, then make the build when he says so.

## 2, control: AirPods button, posture, pointing with the case (`windows.png`, 4 to 6)

1. BUTTON. When the AirPods connect to the Mac, a round green button slides in at the right edge of the screen. It is a small window of its own, so it stays when the notch or Boulder is closed, and in full screen. It can be dragged and remembers its place. A right click hides it until the next time. It never takes the keyboard away from the app in front.
2. POSTURE, AirPods in the ears. A click opens the bubble next to the button: gauge, "Good" in green or "Sit upright" in orange, Calibrate, Point with case, pause. Another click closes it. While it is closed, bad posture only turns the button orange. The Posture and Head control pages stay as they are.
3. POINTING, case in the hand. The case sends no movement to the Mac, so the camera follows it instead, with the camera and pointer code that Hand Control already has:
   - "Point with case" opens the camera window with a frame in the middle. The owner holds the case there and presses once. From then on Boulder follows the case (Vision's `VNTrackObjectRequest`, helped by the hand points around it) and moves the pointer by how the case moves, like a trackpad.
   - Holding still for 0.8 seconds clicks, with a small green ring that fills up around the pointer. "Click" said aloud works too. A switch turns the clicking off.
   - If the case is lost, the pointer stops and the camera window says "Hold up the case". It must not jump to a face, a cup or a white wall.
   - Speed and steadiness use the same dials as Hand Control. Only one of the two is on at a time. The camera is on only while the owner has this on.
   - When the AirPods go into the ears, pointing ends and posture begins.
4. Test the case in good and in poor light, and tell the owner honestly how well it follows.

### Walking the 3D bot. Do this before the pointing with the case.

It moves only the bot, never the pointer, and Hand Control itself stays as it is. One click on the new button in the bar under the notch starts it, another click ends it, and the notch can close meanwhile. "Boulder, walk" and "Boulder, stay" do the same. The button is green while it is on.

1. WALK. The owner lets two fingers, index and middle, walk in the air, step by step. The bot walks with `setWalking` for as long as the fingers step. Quick steps: quick bot. It goes toward the side where the hand is in the mirrored camera picture: left, right, up or down. No steps for a third of a second: it stands still.
2. STOP. An open palm toward the camera stops it at once, and it stays there.
3. TOUCH. With this on, a finger moving on the trackpad leads the bot too: it walks after the pointer and stops when the finger lifts. The pointer and all clicks work as always. Taking hold of the bot and dragging it works any time, also when this is off.
4. The bot stays on the screen, remembers its last place, and doesn't stop in front of the notch.
5. It shares the camera with Hand Control. If Hand Control is on, it pauses while the bot walks and goes on afterwards, so one hand never does two things. The camera is off when both are off. Use the small camera window with the blue dots, so the owner sees that his fingers are found.
6. Count how many of 20 walks and 20 stops it gets right, and tell the owner.

## 3, brain: the auto typer as a bubble (`windows.png`, 2 and 3)

1. A small floating window of its own, 460 by 430. The keyboard button at the notch, the sidebar and "Boulder, auto typer" open it. It works with Boulder closed.
2. It floats above other apps without taking the typing place from them. It can be dragged, remembers its place, and S, M and L change its size.
3. All settings of today's auto typer page stay, with the same names and values: tone, typing, speed, mistakes, "Measure my speed". The ones that don't fit are under "More". "Paste" takes the clipboard. "Clean up" removes the stars, number signs and long dashes that AIs leave in.
4. START: 3 seconds to click the place. Then the window shrinks to the tiny bubble with the app's name, progress, pause and stop. It moves aside if it covers the place where it types. At the end it says "Done" and stays tiny; a click makes it big again.
5. Now it says "Done, but the app changed something in it" after one word with a new line. Find out why. If it was only a capital letter or an empty line at the end, "Done" is enough.
