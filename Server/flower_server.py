#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Boulder private chat server. Standard library only.

Nobody gets in without the developer: an invite code lets someone ask to join,
and they can read or post nothing until the developer approves them.

  python3 flower_server.py invite                 one-time code, valid 24 hours
  python3 flower_server.py serve                  listens on 127.0.0.1:8787
  python3 flower_server.py members                who has asked and who is in
  python3 flower_server.py approve USERNAME
  python3 flower_server.py revoke USERNAME
  python3 flower_server.py delete MESSAGE_ID

To listen on anything but this computer, pass --cert and --key, or keep it on
127.0.0.1 behind an HTTPS proxy.

Messages are end-to-end encrypted by the app. This server refuses readable ones
and never holds a key that opens them. It does see usernames, channel names,
who writes to whom, and when.
"""

import argparse
import base64
import binascii
import hashlib
import hmac
import json
import os
import re
import secrets
import sqlite3
import ssl
import sys
import threading
import time
import uuid
from contextlib import closing
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

VERSION = 4
JOIN_PAGE = b"""<!doctype html><meta name="viewport" content="width=device-width"><title>Boulder invite</title>
<body style="font:17px/1.5 system-ui;max-width:32em;margin:15vh auto;padding:0 1em">
<h1>You are invited to Boulder</h1>
<p>Copy this whole link from the address bar. In Boulder on your Mac, open Messages, then People, and paste it.</p>
<p>Do not have Boulder yet? <a href="https://github.com/Axhil43/Flower">Get it here</a>.</p>"""
MAX_BODY = 6 * 1024 * 1024
# An encrypted message is about a third longer than what was typed.
MAX_TEXT = 60_000
MAX_WAITING = 50
BACKUPS = 7
SEALED = re.compile(r"^e1\.[a-z0-9]{1,16}\.[A-Za-z0-9+/]+={0,2}$")
KEY_ID = re.compile(r"^[a-z0-9]{4,16}$")
USERNAME = re.compile(r"^[a-z0-9_.]{2,20}$")
CHANNEL = re.compile(r"^[a-z0-9-]{1,40}$")
DEFAULT_CHANNELS = [
    ("general", "Main discussion for everyone"),
    ("research-and-dev", "Multi-model debates, notes and synthesis"),
    ("claude-lab", "Saved insights from Claude"),
    ("gpt-lab", "Saved insights from GPT"),
    ("gemini-lab", "Saved insights from Gemini"),
    ("study-tutors", "Tutor sessions and exam notes"),
    ("screenshots", "Annotated screen captures"),
]


def digest(secret):
    return hashlib.sha256(secret.encode()).hexdigest()


class Store:
    def __init__(self, directory):
        os.umask(0o077)
        os.makedirs(directory, mode=0o700, exist_ok=True)
        self.path = os.path.join(directory, "flower.db")
        with self.open() as db:
            db.executescript(
                """
                CREATE TABLE IF NOT EXISTS invites(code TEXT PRIMARY KEY, expires REAL);
                CREATE TABLE IF NOT EXISTS members(
                    id TEXT PRIMARY KEY, name TEXT, token TEXT UNIQUE,
                    status TEXT, created REAL);
                CREATE TABLE IF NOT EXISTS settings(name TEXT PRIMARY KEY, value TEXT);
                CREATE TABLE IF NOT EXISTS expected(name TEXT PRIMARY KEY);
                CREATE TABLE IF NOT EXISTS channels(name TEXT PRIMARY KEY, topic TEXT);
                CREATE TABLE IF NOT EXISTS messages(
                    seq INTEGER PRIMARY KEY AUTOINCREMENT, id TEXT UNIQUE, channel TEXT,
                    author TEXT, role TEXT, text TEXT, attachment TEXT, ts REAL);
                CREATE TABLE IF NOT EXISTS channel_keys(
                    seq INTEGER PRIMARY KEY AUTOINCREMENT, member TEXT, key_id TEXT, wrapped TEXT,
                    UNIQUE(member, key_id));
                CREATE INDEX IF NOT EXISTS by_channel ON messages(channel, seq);
                """
            )
            columns = [row[1] for row in db.execute("PRAGMA table_info(members)")]
            if "admin" not in columns:
                db.execute("ALTER TABLE members ADD COLUMN admin INTEGER NOT NULL DEFAULT 0")
            if "public_key" not in columns:
                db.execute("ALTER TABLE members ADD COLUMN public_key TEXT")
            db.executemany("INSERT OR IGNORE INTO channels VALUES(?, ?)", DEFAULT_CHANNELS)

    def open(self):
        return _Connection(self.path)

    def backup(self, day=None, keep=BACKUPS):
        """One copy a day, made by SQLite itself so it is whole even while people write.
        Only this user can open it. Copies older than the newest `keep` are removed."""
        folder = os.path.join(os.path.dirname(self.path), "backups")
        os.makedirs(folder, mode=0o700, exist_ok=True)
        target = os.path.join(folder, "flower-%s.db" % (day or time.strftime("%Y-%m-%d")))
        if not os.path.exists(target):
            part = target + ".part"
            if os.path.exists(part):
                os.remove(part)
            with closing(sqlite3.connect(self.path, timeout=10)) as source, closing(sqlite3.connect(part)) as copy:
                source.backup(copy)
                if copy.execute("PRAGMA quick_check").fetchone()[0] != "ok":
                    raise sqlite3.DatabaseError("The backup is damaged")
            os.replace(part, target)
        for name in self.backups()[:-keep]:
            os.remove(os.path.join(folder, name))
        return target

    def backups(self):
        folder = os.path.join(os.path.dirname(self.path), "backups")
        names = os.listdir(folder) if os.path.isdir(folder) else []
        return sorted(name for name in names if re.fullmatch(r"flower-\d{4}-\d\d-\d\d\.db", name))

    def forget_backups(self):
        """After messages were erased for good, no older copy may still hold them."""
        folder = os.path.join(os.path.dirname(self.path), "backups")
        for name in self.backups():
            os.remove(os.path.join(folder, name))
        self.backup()

    def invite(self, hours=24):
        code = secrets.token_urlsafe(16)
        with self.open() as db:
            db.execute("INSERT INTO invites VALUES(?, ?)", (digest(code), time.time() + hours * 3600))
        return code

    def join(self, code, name):
        """The new member's ID and token, None for a bad code, "" for a taken name."""
        with self.open() as db:
            # Held from here on, so neither a code nor a name can be used twice.
            db.execute("BEGIN IMMEDIATE")
            valid = db.execute(
                "SELECT 1 FROM invites WHERE code = ? AND expires > ?", (digest(code), time.time())
            ).fetchone()
            if not valid:
                return None
            # Names of removed members stay taken, so nobody can pose as them.
            if db.execute("SELECT 1 FROM members WHERE lower(name) = ?", (name,)).fetchone():
                return ""
            db.execute("DELETE FROM invites WHERE code = ?", (digest(code),))
            member, token = uuid.uuid4().hex[:8], secrets.token_urlsafe(32)
            db.execute(
                "INSERT INTO members(id, name, token, status, created) VALUES(?, ?, ?, 'pending', ?)",
                (member, name, digest(token), time.time()),
            )
        return member, token

    def app_key(self):
        """Built into the owner's copies of the app. Only those can ask to join
        without an invite, so strangers who find the address cannot."""
        with self.open() as db:
            db.execute("INSERT OR IGNORE INTO settings VALUES('app-key', ?)", (secrets.token_urlsafe(24),))
            return db.execute("SELECT value FROM settings WHERE name = 'app-key'").fetchone()[0]

    def sign_up(self, name):
        """ID, token and status; "" for a taken name, None when too many wait."""
        member, token = uuid.uuid4().hex[:8], secrets.token_urlsafe(32)
        with self.open() as db:
            db.execute("BEGIN IMMEDIATE")
            if db.execute("SELECT 1 FROM members WHERE lower(name) = ?", (name,)).fetchone():
                return ""
            # Someone the owner has already added by name comes straight in.
            added = db.execute("DELETE FROM expected WHERE name = ?", (name,)).rowcount == 1
            waiting = db.execute("SELECT count(*) FROM members WHERE status = 'pending'").fetchone()[0]
            if not added and waiting >= MAX_WAITING:
                return None
            status = "approved" if added else "pending"
            db.execute(
                "INSERT INTO members(id, name, token, status, created) VALUES(?, ?, ?, ?, ?)",
                (member, name, digest(token), status, time.time()),
            )
        return member, token, status

    def own(self, name):
        """A new token for the person who runs this server.

        Only reachable from the command line, so it takes access to this
        computer. None when another member already has the name.
        """
        token = secrets.token_urlsafe(32)
        with self.open() as db:
            db.execute("BEGIN IMMEDIATE")
            owner = db.execute("SELECT id, name FROM members WHERE admin = 1").fetchone()
            taken = db.execute("SELECT id FROM members WHERE lower(name) = ?", (name,)).fetchone()
            if owner and taken and taken[0] != owner[0]:
                return None
            row = owner or taken
            if row:
                # The owner may pick another name, and keeps their conversations.
                db.execute(
                    "UPDATE members SET name = ?, token = ?, status = 'approved', admin = 1 WHERE id = ?",
                    (name, digest(token), row[0]),
                )
                if owner:
                    db.execute("UPDATE messages SET author = ? WHERE author = ?", (name, owner[1]))
            else:
                db.execute(
                    "INSERT INTO members(id, name, token, status, created, admin) VALUES(?, ?, ?, 'approved', ?, 1)",
                    (uuid.uuid4().hex[:8], name, digest(token), time.time()),
                )
        return token

    def member(self, token):
        with self.open() as db:
            return db.execute(
                "SELECT id, name, status, admin, public_key FROM members WHERE token = ?", (digest(token),)
            ).fetchone()

    def room(self, member, channel):
        """The stored name of a channel this member may use, or None.

        "@ID" means direct messages with that member. It is stored under both
        IDs, which a client cannot name itself, so nobody else can ask for it.
        """
        with self.open() as db:
            if channel.startswith("@"):
                other = channel[1:]
                known = db.execute(
                    "SELECT 1 FROM members WHERE id = ? AND status = 'approved'", (other,)
                ).fetchone()
                return "dm:%s:%s" % tuple(sorted((member, other))) if known and other != member else None
            known = db.execute("SELECT 1 FROM channels WHERE name = ?", (channel,)).fetchone()
            return channel if known else None

    def set_status(self, member, status):
        with self.open() as db:
            changed = db.execute(
                "UPDATE members SET status = ? WHERE id = ? OR lower(name) = ?",
                (status, member, member.lstrip("@").lower()),
            ).rowcount == 1
            db.execute("DELETE FROM channel_keys WHERE member IN (SELECT id FROM members WHERE status = 'revoked')")
            return changed


class _Connection:
    """A connection that commits and closes when the block ends."""

    def __init__(self, path):
        self.path = path

    def __enter__(self):
        self.db = sqlite3.connect(self.path, timeout=10)
        return self.db

    def __exit__(self, kind, value, traceback):
        with closing(self.db):
            if kind is None:
                self.db.commit()
        return False


class Limiter:
    """Slows down guessing: ten failures from one address in five minutes."""

    def __init__(self, limit=10, window=300):
        self.limit, self.window = limit, window
        self.failures = {}
        self.lock = threading.Lock()

    def blocked(self, address):
        now = time.time()
        with self.lock:
            return sum(now - t < self.window for t in self.failures.get(address, [])) > self.limit

    def failed(self, address):
        now = time.time()
        with self.lock:
            recent = [t for t in self.failures.get(address, []) if now - t < self.window]
            recent.append(now)
            if len(self.failures) > 10_000:
                self.failures.clear()
            self.failures[address] = recent[-(self.limit + 1):]
            return len(recent) > self.limit


class Refused(Exception):
    def __init__(self, status, message):
        super().__init__(message)
        self.status, self.message = status, message


class Handler(BaseHTTPRequestHandler):
    server_version = "Boulder"
    sys_version = ""
    timeout = 20

    def setup(self):
        if isinstance(self.request, ssl.SSLSocket):
            # Handshake on the request's own thread, so a silent client
            # cannot stall everyone else.
            self.request.settimeout(self.timeout)
            self.request.do_handshake()
        super().setup()

    def address(self):
        """Who is asking. Everyone who comes through a proxy on this computer
        shares its address, so the proxy's own note of the visitor is used."""
        peer = self.client_address[0]
        forwarded = self.headers.get("X-Forwarded-For", "")
        return forwarded.split(",")[-1].strip()[:64] or peer if peer == "127.0.0.1" else peer

    def log_message(self, fmt, *args):
        # Bots scan every public address; their guesses are not worth a line.
        if "/v1/" not in getattr(self, "path", ""):
            return
        sys.stderr.write("%s %s\n" % (self.address_string(), fmt % args))

    def reply(self, status, payload):
        body = json.dumps(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def body(self, limit=MAX_BODY):
        try:
            length = int(self.headers.get("Content-Length", ""))
        except ValueError:
            raise Refused(411, "Content-Length required")
        if not 0 <= length <= limit:
            raise Refused(413, "Too large")
        try:
            data = json.loads(self.rfile.read(length))
        except (ValueError, RecursionError):
            raise Refused(400, "Invalid JSON")
        if not isinstance(data, dict):
            raise Refused(400, "Invalid JSON")
        return data

    def deny(self, status, message):
        if self.server.limiter.failed(self.address()):
            raise Refused(429, "Too many attempts. Try again later.")
        raise Refused(status, message)

    def authorize(self, approved=True):
        header = self.headers.get("Authorization", "")
        token = header[7:] if header.startswith("Bearer ") else ""
        member = self.server.store.member(token) if token else None
        if member is None:
            self.deny(401, "Not signed in")
        if member[2] == "revoked":
            raise Refused(403, "Your access was removed")
        if approved and member[2] != "approved":
            raise Refused(403, "Waiting for the developer to approve you")
        return member

    def handle_request(self, method):
        try:
            url = urlparse(self.path)
            route = getattr(self, "%s_%s" % (method, url.path.strip("/").replace("/", "_")), None)
            if route is None:
                raise Refused(404, "Not found")
            route(parse_qs(url.query))
        except Refused as refusal:
            self.reply(refusal.status, {"error": refusal.message})
        except OSError:
            # The other side hung up, or the disk refused. Nothing more to say to it.
            self.close_connection = True
            raise
        except Exception as problem:
            # The details stay in this window. The other side learns only that it failed.
            sys.stderr.write("Failed on %s: %s\n" % (urlparse(self.path).path[:80], type(problem).__name__))
            self.close_connection = True
            self.reply(500, {"error": "Something went wrong on the server"})

    def do_GET(self):
        self.handle_request("get")

    def do_POST(self):
        self.handle_request("post")

    def get_v1_hello(self, query):
        self.reply(200, {"flower": VERSION})

    def get_join(self, query):
        """Where an invite link leads in a browser. The code stays after the #,
        which browsers do not send."""
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(JOIN_PAGE)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("Referrer-Policy", "no-referrer")
        self.end_headers()
        self.wfile.write(JOIN_PAGE)

    def owner(self):
        member = self.authorize()
        if not member[3]:
            raise Refused(403, "Only the owner of this server can do that")
        return member

    def post_v1_invites(self, query):
        self.owner()
        self.body()
        self.reply(201, {"code": self.server.store.invite()})

    def get_v1_members(self, query):
        self.owner()
        with self.server.store.open() as db:
            rows = db.execute(
                "SELECT id, name, status, admin, public_key FROM members ORDER BY created").fetchall()
            held = {}
            for member, key_id in db.execute("SELECT member, key_id FROM channel_keys ORDER BY seq"):
                held.setdefault(member, []).append(key_id)
            readable = db.execute("SELECT count(*) FROM messages WHERE text NOT LIKE 'e1.%'").fetchone()[0]
            expected = [row[0] for row in db.execute("SELECT name FROM expected ORDER BY name")]
        self.reply(200, {"expected": expected, "readable": readable, "members": [
            {"id": i, "name": n, "status": s, "admin": bool(a), "key": k, "has": held.get(i, [])}
            for i, n, s, a, k in rows]})

    def post_v1_members(self, query):
        owner = self.owner()
        data = self.body()
        member, status = text_field(data, "id", 40), text_field(data, "status", 20)
        if member == owner[0] or status not in ("approved", "revoked", "declined"):
            raise Refused(400, "That change is not possible")
        with self.server.store.open() as db:
            if status == "declined":
                # Never let in, so nothing is kept and the name is free again.
                done = db.execute("DELETE FROM members WHERE id = ? AND status = 'pending'", (member,))
            else:
                done = db.execute("UPDATE members SET status = ? WHERE id = ?", (status, member))
                if status == "revoked":
                    db.execute("DELETE FROM channel_keys WHERE member = ?", (member,))
        if done.rowcount != 1:
            raise Refused(404, "No such member")
        self.reply(200, {"id": member})

    def post_v1_key(self, query):
        """A member's public key. The private half never leaves their Mac."""
        member = self.authorize(approved=False)
        key = text_field(self.body(limit=4096), "key", 60)
        try:
            valid = len(base64.b64decode(key, validate=True)) == 32
        except (ValueError, binascii.Error):
            valid = False
        if not valid:
            raise Refused(400, "Invalid key")
        if key != member[4]:
            with self.server.store.open() as db:
                db.execute("UPDATE members SET public_key = ? WHERE id = ?", (key, member[0]))
                # Locked for the old key, so nobody can open these any more.
                db.execute("DELETE FROM channel_keys WHERE member = ?", (member[0],))
        self.reply(200, {"id": member[0]})

    def post_v1_channelkeys(self, query):
        """The owner hands a member a channel key, locked so only they can open it."""
        self.owner()
        data = self.body(limit=4096)
        member, key_id = text_field(data, "member", 40), text_field(data, "key_id", 16)
        wrapped = text_field(data, "wrapped", 400)
        if not KEY_ID.match(key_id) or not SEALED.match(wrapped):
            raise Refused(400, "Invalid key")
        with self.server.store.open() as db:
            if not db.execute(
                "SELECT 1 FROM members WHERE id = ? AND status = 'approved'", (member,)
            ).fetchone():
                raise Refused(404, "No such member")
            db.execute(
                "INSERT OR IGNORE INTO channel_keys(member, key_id, wrapped) VALUES(?, ?, ?)",
                (member, key_id, wrapped),
            )
        self.reply(201, {"id": member})

    def post_v1_purge(self, query):
        """Erases messages from before encryption, also from free space in the file."""
        self.owner()
        self.body(limit=4096)
        with self.server.store.open() as db:
            db.execute("PRAGMA secure_delete = ON")
            done = db.execute("DELETE FROM messages WHERE text NOT LIKE 'e1.%'").rowcount
            db.commit()
            db.execute("VACUUM")
        self.server.store.forget_backups()
        self.reply(200, {"id": str(done)})

    def post_v1_signup(self, query):
        if self.server.limiter.blocked(self.address()):
            raise Refused(429, "Too many attempts. Try again later.")
        data = self.body(limit=4096)
        key = text_field(data, "key", 100)
        if not hmac.compare_digest(key.encode(), self.server.store.app_key().encode()):
            self.deny(403, "This copy of Boulder cannot sign up here")
        name = username(data)
        joined = self.server.store.sign_up(name)
        if joined is None:
            raise Refused(429, "Too many people are waiting. Try again later.")
        if not joined:
            raise Refused(409, "That username is taken. Pick another one.")
        self.reply(201, {"name": name, "member_id": joined[0], "token": joined[1], "status": joined[2]})

    def post_v1_expected(self, query):
        """The owner adds someone by username, before or after they sign up."""
        self.owner()
        data = self.body()
        name = username(data)
        with self.server.store.open() as db:
            if data.get("remove") == "yes":
                db.execute("DELETE FROM expected WHERE name = ?", (name,))
            elif not db.execute(
                "UPDATE members SET status = 'approved' WHERE lower(name) = ?", (name,)
            ).rowcount:
                db.execute("INSERT OR IGNORE INTO expected VALUES(?)", (name,))
        self.reply(200, {"name": name})

    def post_v1_join(self, query):
        # Checked before the code, so a blocked address learns nothing.
        if self.server.limiter.blocked(self.address()):
            raise Refused(429, "Too many attempts. Try again later.")
        data = self.body(limit=4096)
        code = text_field(data, "code", 100)
        name = username(data)
        joined = self.server.store.join(code, name)
        if joined is None:
            self.deny(403, "That invite code is not valid")
        if not joined:
            raise Refused(409, "That username is taken. Your code still works with another one.")
        self.reply(201, {"name": name, "member_id": joined[0], "token": joined[1], "status": "pending"})

    def get_v1_me(self, query):
        member = self.authorize(approved=False)
        self.reply(200, {"member_id": member[0], "name": member[1], "status": member[2], "admin": bool(member[3]),
                         "key": member[4]})

    def get_v1_channels(self, query):
        member = self.authorize()
        with self.server.store.open() as db:
            rows = db.execute("SELECT name, topic FROM channels ORDER BY rowid").fetchall()
            people = db.execute(
                "SELECT '@' || id, name, public_key FROM members WHERE status = 'approved' AND id != ? ORDER BY created",
                (member[0],),
            ).fetchall()
            channels = []
            owner = db.execute("SELECT id, public_key FROM members WHERE admin = 1").fetchone()
            keys = db.execute(
                "SELECT key_id, wrapped FROM channel_keys WHERE member = ? ORDER BY seq", (member[0],)).fetchall()
            for name, topic, key in [row + (None,) for row in rows] + people:
                room = "dm:%s:%s" % tuple(sorted((member[0], name[1:]))) if name.startswith("@") else name
                last = db.execute(
                    "SELECT author, text, ts FROM messages WHERE channel = ? "
                    "ORDER BY seq DESC LIMIT 1", (room,),
                ).fetchone()
                channels.append({"name": name, "topic": topic, "key": key, **dict(zip(
                    ("last_author", "last_text", "last_ts"), last or (None, None, None)))})
        self.reply(200, {
            "channels": channels,
            "owner": {"id": owner[0], "key": owner[1]} if owner else None,
            "keys": [{"id": i, "wrapped": w} for i, w in keys],
        })

    def post_v1_channels(self, query):
        self.authorize()
        data = self.body()
        name = text_field(data, "name", 40)
        topic = text_field(data, "topic", 200)
        if not CHANNEL.match(name):
            raise Refused(400, "Use lowercase letters, numbers and dashes")
        with self.server.store.open() as db:
            db.execute("INSERT OR IGNORE INTO channels VALUES(?, ?)", (name, topic))
        self.reply(201, {"name": name})

    def get_v1_messages(self, query):
        member = self.authorize()
        channel = query.get("channel", [""])[0]
        room = self.server.store.room(member[0], channel)
        if room is None:
            raise Refused(404, "No such channel")
        with self.server.store.open() as db:
            rows = db.execute(
                "SELECT seq, id, channel, author, role, text, attachment IS NOT NULL, ts FROM messages "
                "WHERE channel = ? ORDER BY seq DESC LIMIT 100",
                (room,),
            ).fetchall()
        keys = ("seq", "id", "channel", "author", "role", "text", "has_attachment", "ts")
        messages = [dict(zip(keys, row)) for row in reversed(rows)]
        for message in messages:
            message["has_attachment"] = bool(message["has_attachment"])
            message["channel"] = channel
        self.reply(200, {"messages": messages})

    def get_v1_attachment(self, query):
        member = self.authorize()
        with self.server.store.open() as db:
            row = db.execute(
                "SELECT attachment, channel FROM messages WHERE id = ?", (query.get("id", [""])[0],)
            ).fetchone()
        private = bool(row) and row[1].startswith("dm:")
        if not row or row[0] is None or (private and member[0] not in row[1].split(":")[1:]):
            raise Refused(404, "No attachment")
        self.reply(200, {"attachment": row[0]})

    def post_v1_messages(self, query):
        member = self.authorize()
        data = self.body()
        channel = text_field(data, "channel", 40)
        text = text_field(data, "text", MAX_TEXT)
        attachment = data.get("attachment")
        if attachment is not None and not isinstance(attachment, str):
            raise Refused(400, "Invalid attachment")
        # Nothing readable is ever stored, not even from an outdated app.
        if not SEALED.match(text) or (attachment and not SEALED.match(attachment)):
            raise Refused(426, "Messages are encrypted now. Get the newest Boulder to send them.")
        room = self.server.store.room(member[0], channel)
        if room is None:
            raise Refused(404, "No such channel")
        with self.server.store.open() as db:
            # The author is always the signed-in member, never what the client claims.
            identifier = str(uuid.uuid4())
            db.execute(
                "INSERT INTO messages(id, channel, author, role, text, attachment, ts) "
                "VALUES(?, ?, ?, ?, ?, ?, ?)",
                (identifier, room, member[1], "You", text, attachment or None, time.time()),
            )
        self.reply(201, {"id": identifier})


def username(data):
    name = text_field(data, "name", 40).strip().lstrip("@").lower()
    if not USERNAME.match(name):
        raise Refused(400, "Use 2 to 20 letters, numbers, dots or underscores as a username")
    return name


def text_field(data, key, limit):
    value = data.get(key, "")
    if not isinstance(value, str) or len(value) > limit:
        raise Refused(400, "Invalid " + key)
    try:
        value.encode()
    except UnicodeEncodeError:
        raise Refused(400, "Invalid " + key)
    return value


def make_server(store, host, port, cert=None, key=None):
    if host not in ("127.0.0.1", "localhost") and not (cert and key):
        raise SystemExit("Refusing to listen on %s without --cert and --key." % host)
    server = ThreadingHTTPServer((host, port), Handler)
    server.daemon_threads = True
    server.store = store
    server.limiter = Limiter()
    if cert and key:
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.minimum_version = ssl.TLSVersion.TLSv1_2
        context.load_cert_chain(cert, key)
        server.socket = context.wrap_socket(
            server.socket, server_side=True, do_handshake_on_connect=False
        )
    return server


def back_up_daily(store, pause=3600):
    while True:
        try:
            store.backup()
        except (OSError, sqlite3.Error) as problem:
            sys.stderr.write("No backup today: %s\n" % problem)
        time.sleep(pause)


def stop_with_parent(server, parent):
    while os.getppid() == parent:
        time.sleep(2)
    server.shutdown()


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--data", default=os.path.expanduser("~/.flower-server"))
    commands = parser.add_subparsers(dest="command", required=True)
    serve = commands.add_parser("serve")
    serve.add_argument("--host", default="127.0.0.1")
    serve.add_argument("--port", type=int, default=8787)
    serve.add_argument("--cert")
    serve.add_argument("--key")
    serve.add_argument("--with-parent", action="store_true", help="stop when the program that started this ends")
    commands.add_parser("owner").add_argument("name")
    commands.add_parser("app-key")
    commands.add_parser("invite")
    commands.add_parser("members")
    for name in ("approve", "revoke", "delete"):
        commands.add_parser(name).add_argument("id")
    args = parser.parse_args(argv)
    store = Store(args.data)

    if args.command == "serve":
        server = make_server(store, args.host, args.port, args.cert, args.key)
        if args.with_parent:
            threading.Thread(target=stop_with_parent, args=(server, os.getppid()), daemon=True).start()
        threading.Thread(target=back_up_daily, args=(store,), daemon=True).start()
        print("Boulder server on %s:%d" % (args.host, server.server_address[1]))
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass
    elif args.command == "owner":
        name = args.name.strip().lstrip("@").lower()
        if not USERNAME.match(name):
            raise SystemExit("Use 2 to 20 letters, numbers, dots or underscores as your username")
        token = store.own(name)
        if token is None:
            raise SystemExit("Someone on your server already uses that name. Pick another one.")
        print(json.dumps({"name": name, "token": token}))
    elif args.command == "app-key":
        print(store.app_key())
    elif args.command == "invite":
        print(store.invite())
    elif args.command == "members":
        with store.open() as db:
            for row in db.execute("SELECT id, status, name FROM members ORDER BY created"):
                print("%s  %-8s  %s" % row)
    elif args.command == "delete":
        with store.open() as db:
            done = db.execute("DELETE FROM messages WHERE id = ?", (args.id,)).rowcount == 1
        print("Deleted" if done else "No such message")
    else:
        status = "approved" if args.command == "approve" else "revoked"
        print(status.title() if store.set_status(args.id, status) else "No such member")


if __name__ == "__main__":
    main()
