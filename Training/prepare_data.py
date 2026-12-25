#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Builds training data for Boulder's study tutor.

  python3 prepare_data.py                            MathDial only
  python3 prepare_data.py ~/Downloads/flower-training.jsonl
                                                     plus your own corrections

Downloads MathDial (tutoring talks by real teachers, CC BY 4.0, Macina et al.
2023, https://github.com/eth-nlped/mathdial) and writes flower_tutor.jsonl, one
conversation per line.
"""

import json
import re
import sys
import urllib.request

SOURCE = "https://raw.githubusercontent.com/eth-nlped/mathdial/main/data/train.jsonl"
MOVE = re.compile(r"^\((probing|focus|telling|generic)\)\s*", re.I)
# Your own corrections are few, so they are repeated to count for more.
REPEAT_OWN = 5


def from_mathdial(row):
    """The student speaks as the user and the teacher as the assistant."""
    opening = "Can you help me with this problem?\n\n%s\n\nMy attempt:\n%s" % (
        row["question"].strip(), row["student_incorrect_solution"].replace("\\n", "\n").strip())
    turns = [{"role": "user", "content": opening}]
    for part in row["conversation"].split("|EOM|"):
        speaker, colon, text = part.strip().partition(":")
        text = MOVE.sub("", text.strip()).strip()
        if not colon or not text:
            continue
        role = "assistant" if speaker.strip().lower() == "teacher" else "user"
        if turns[-1]["role"] == role:
            turns[-1]["content"] += "\n\n" + text
        else:
            turns.append({"role": role, "content": text})
    while turns and turns[-1]["role"] != "assistant":
        turns.pop()
    return turns


def main():
    with urllib.request.urlopen(SOURCE, timeout=60) as reply:
        rows = [json.loads(line) for line in reply.read().decode().splitlines() if line.strip()]
    talks = [turns for turns in map(from_mathdial, rows) if len(turns) >= 2]
    print("MathDial conversations:", len(talks))
    for path in sys.argv[1:]:
        with open(path, encoding="utf-8") as file:
            own = [json.loads(line)["messages"] for line in file if line.strip()]
        print("Your own examples from %s: %d" % (path, len(own)))
        talks += own * REPEAT_OWN
    with open("flower_tutor.jsonl", "w", encoding="utf-8") as file:
        for turns in talks:
            file.write(json.dumps({"conversations": turns}, ensure_ascii=False) + "\n")
    print("Wrote flower_tutor.jsonl with %d conversations" % len(talks))


if __name__ == "__main__":
    main()
