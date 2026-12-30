# SPDX-License-Identifier: GPL-3.0-or-later
import base64
import io
import json
import os
import stat
import sys
import tempfile
import threading
import unittest
import urllib.error
import urllib.request

import flower_server as fs


def sealed(text):
    """Stands in for what the app sends; the server only checks the form."""
    return "e1.abcd1234." + base64.b64encode(text.encode()).decode()


KEY = base64.b64encode(b"k" * 32).decode()


class ServerTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.store = fs.Store(os.path.join(self.directory.name, "data"))
        self.server = fs.make_server(self.store, "127.0.0.1", 0)
        fs.Handler.log_message = lambda *args: None
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.base = "http://127.0.0.1:%d/v1/" % self.server.server_address[1]

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.directory.cleanup()

    def call(self, path, body=None, token=None):
        request = urllib.request.Request(
            self.base + path, data=None if body is None else json.dumps(body).encode()
        )
        if token:
            request.add_header("Authorization", "Bearer " + token)
        try:
            with urllib.request.urlopen(request, timeout=5) as response:
                return response.status, json.load(response)
        except urllib.error.HTTPError as error:
            with error:
                return error.code, json.load(error)

    def member(self, name="Sam", approve=True):
        status, data = self.call("join", {"code": self.store.invite(), "name": name})
        self.assertEqual(status, 201)
        if approve:
            self.store.set_status(data["member_id"], "approved")
        return data

    def test_nothing_is_readable_without_a_token(self):
        for path in ("channels", "messages?channel=general", "me"):
            self.assertEqual(self.call(path)[0], 401)
        self.assertEqual(self.call("messages", {"channel": "general", "text": "x"})[0], 401)
        self.assertEqual(self.call("channels", token="guess")[0], 401)

    def test_join_needs_a_valid_single_use_code(self):
        self.assertEqual(self.call("join", {"code": "nope", "name": "Eve"})[0], 403)
        code = self.store.invite()
        self.assertEqual(self.call("join", {"code": code, "name": "Sam"})[0], 201)
        self.assertEqual(self.call("join", {"code": code, "name": "Eve"})[0], 403)

    def test_expired_code_is_refused(self):
        self.assertIsNone(self.store.join(self.store.invite(hours=-1), "Eve"))

    def test_pending_member_waits_for_the_developer(self):
        data = self.member(approve=False)
        self.assertEqual(self.call("me", token=data["token"])[1]["status"], "pending")
        self.assertEqual(self.call("channels", token=data["token"])[0], 403)
        self.store.set_status(data["member_id"], "approved")
        self.assertEqual(self.call("channels", token=data["token"])[0], 200)

    def test_revoking_cuts_access_at_once(self):
        data = self.member()
        self.store.set_status(data["member_id"], "revoked")
        self.assertEqual(self.call("channels", token=data["token"])[0], 403)
        self.assertEqual(self.call("me", token=data["token"])[0], 403)

    def test_post_and_read_with_author_from_the_token(self):
        token = self.member("Sam")["token"]
        body = {"channel": "general", "text": sealed("hello"), "author": "Developer", "role": "Claude"}
        self.assertEqual(self.call("messages", body, token)[0], 201)
        messages = self.call("messages?channel=general", token=token)[1]["messages"]
        self.assertEqual([(m["author"], m["role"], m["text"]) for m in messages], [("sam", "You", sealed("hello"))])

    def test_bad_input_is_rejected(self):
        token = self.member()["token"]
        for body in (
            {"channel": "general", "text": "  "},
            {"channel": "general", "text": 5},
            {"channel": "general", "text": "\ud800"},
            {"channel": "general", "text": sealed("x"), "attachment": 5},
        ):
            self.assertIn(self.call("messages", body, token)[0], (400, 426), body)
        self.assertEqual(self.call("messages", {"channel": "none", "text": sealed("x")}, token)[0], 404)
        self.assertEqual(self.call("channels", {"name": "Bad Name"}, token)[0], 400)

    def test_guessing_is_rate_limited_but_members_are_not(self):
        token = self.member()["token"]
        codes = [self.call("join", {"code": "x", "name": "Eve"})[0] for _ in range(12)]
        self.assertEqual(codes[-1], 429)
        self.assertEqual(self.call("channels", token=token)[0], 200)

    def test_a_blocked_address_cannot_use_even_a_good_code(self):
        for _ in range(12):
            self.call("join", {"code": "x", "name": "Eve"})
        self.assertEqual(self.call("join", {"code": self.store.invite(), "name": "Eve"})[0], 429)

    def test_attachments_are_fetched_separately_by_members_only(self):
        token = self.member()["token"]
        self.call("messages", {"channel": "general", "text": sealed("shot"), "attachment": sealed("png")}, token)
        message = self.call("messages?channel=general", token=token)[1]["messages"][0]
        self.assertIs(message["has_attachment"], True)
        self.assertNotIn("attachment", message)
        path = "attachment?id=" + message["id"]
        self.assertEqual(self.call(path)[0], 401)
        self.assertEqual(self.call(path, token=token)[1]["attachment"], sealed("png"))

    def test_direct_messages_stay_between_two_people(self):
        sam, ana, eve = self.member("Sam"), self.member("Ana"), self.member("Eve")
        to = lambda person: "@" + person["member_id"]
        status, sent = self.call("messages", {"channel": to(ana), "text": sealed("hi"), "attachment": sealed("img")}, sam["token"])
        self.assertEqual(status, 201)
        read = lambda channel, who: self.call("messages?channel=" + channel, token=who["token"])
        for channel, who in ((to(ana), sam), (to(sam), ana)):
            messages = read(channel, who)[1]["messages"]
            self.assertEqual([(m["text"], m["author"], m["channel"]) for m in messages], [(sealed("hi"), "sam", channel)])
        for person in (sam, ana):
            self.assertEqual(read(to(person), eve)[1]["messages"], [])
        ids = sorted((sam["member_id"], ana["member_id"]))
        self.assertEqual(read("dm:%s:%s" % tuple(ids), eve)[0], 404)
        self.assertEqual(self.call("messages", {"channel": "dm:%s:%s" % tuple(ids), "text": sealed("x")}, eve["token"])[0], 404)
        self.assertEqual(self.call("channels", {"name": "dm:a:b", "topic": ""}, eve["token"])[0], 400)
        picture = "attachment?id=" + sent["id"]
        self.assertEqual(self.call(picture, token=ana["token"])[0], 200)
        self.assertEqual(self.call(picture, token=eve["token"])[0], 404)
        self.assertEqual(read(to(eve), eve)[0], 404)
        self.store.set_status(ana["member_id"], "revoked")
        self.assertEqual(read(to(ana), sam)[0], 404)

    def test_usernames_are_unique_and_a_refused_one_keeps_the_code(self):
        self.member("Sam")
        code = self.store.invite()
        self.assertEqual(self.call("join", {"code": code, "name": "@SAM"})[0], 409)
        self.assertEqual(self.call("join", {"code": code, "name": "not ok"})[0], 400)
        self.assertEqual(self.call("join", {"code": code, "name": "@Sam.2"})[1]["name"], "sam.2")
        # Without a valid code, nobody can find out which names exist.
        self.assertEqual(self.call("join", {"code": "nope", "name": "sam"})[0], 403)

    def test_strangers_scanning_do_not_lock_anyone_out(self):
        for _ in range(30):
            self.assertEqual(self.call("../.env")[0], 404)
        self.member("Sam")

    def test_visitors_behind_the_proxy_are_limited_one_by_one(self):
        def join(code, visitor):
            request = urllib.request.Request(
                self.base + "join", data=json.dumps({"code": code, "name": "eve"}).encode(),
                headers={"X-Forwarded-For": visitor})
            try:
                with urllib.request.urlopen(request, timeout=5) as response:
                    return response.status
            except urllib.error.HTTPError as error:
                with error:
                    return error.code
        self.assertEqual([join("x", "203.0.113.5") for _ in range(12)][-1], 429)
        self.assertEqual(join(self.store.invite(), "203.0.113.9"), 201)

    def test_the_owner_invites_approves_and_removes(self):
        owner = self.store.own("akhil")
        self.assertTrue(self.call("me", token=owner)[1]["admin"])
        code = self.call("invites", {}, owner)[1]["code"]
        sam = self.call("join", {"code": code, "name": "sam"})[1]
        self.assertEqual(self.call("channels", token=sam["token"])[0], 403)
        waiting = [m for m in self.call("members", token=owner)[1]["members"] if m["status"] == "pending"]
        self.assertEqual([m["name"] for m in waiting], ["sam"])
        change = lambda status: self.call("members", {"id": sam["member_id"], "status": status}, owner)[0]
        self.assertEqual(change("approved"), 200)
        self.assertEqual(self.call("channels", token=sam["token"])[0], 200)
        self.assertEqual(change("declined"), 404)
        self.assertEqual(change("revoked"), 200)
        self.assertEqual(self.call("channels", token=sam["token"])[0], 403)
        self.assertEqual(self.call("members", {"id": self.call("me", token=owner)[1]["member_id"],
                                               "status": "revoked"}, owner)[0], 400)

    def test_members_cannot_act_as_the_owner(self):
        token = self.member("Sam")["token"]
        self.assertEqual(self.call("invites", {}, token)[0], 403)
        self.assertEqual(self.call("members", token=token)[0], 403)
        self.assertEqual(self.call("members", {"id": "x", "status": "approved"}, token)[0], 403)
        self.assertFalse(self.call("me", token=token)[1]["admin"])

    def test_becoming_the_owner_replaces_the_old_token(self):
        old = self.member("Akhil")["token"]
        new = self.store.own("akhil")
        self.assertEqual(self.call("me", token=old)[0], 401)
        self.assertEqual(self.call("me", token=new)[1]["name"], "akhil")

    def test_the_owner_cannot_take_a_friends_name_but_can_rename(self):
        first = self.store.own("akhil")
        self.call("messages", {"channel": "general", "text": sealed("hi")}, first)
        bob = self.member("Bob")["token"]
        self.assertIsNone(self.store.own("bob"))
        self.assertEqual(self.call("me", token=bob)[1]["name"], "bob")
        second = self.store.own("flower")
        self.assertEqual(self.call("me", token=first)[0], 401)
        self.assertTrue(self.call("me", token=second)[1]["admin"])
        self.assertEqual(self.call("messages?channel=general", token=second)[1]["messages"][0]["author"], "flower")

    def test_strangers_cannot_send_large_requests(self):
        self.assertEqual(self.call("join", {"code": "x" * 5000, "name": "eve"})[0], 413)

    def sign_up(self, name, key=None):
        return self.call("signup", {"key": self.store.app_key() if key is None else key, "name": name})

    def test_signing_up_in_the_app_waits_for_the_owner(self):
        owner = self.store.own("akhil")
        self.assertEqual(self.sign_up("eve", key="guess")[0], 403)
        status, sam = self.sign_up("@Sam")
        self.assertEqual((status, sam["name"], sam["status"]), (201, "sam", "pending"))
        self.assertEqual(self.call("channels", token=sam["token"])[0], 403)
        self.assertEqual(self.sign_up("sam")[0], 409)
        # Adding someone who already waits lets them in.
        self.assertEqual(self.call("expected", {"name": "@sam"}, owner)[0], 200)
        self.assertEqual(self.call("channels", token=sam["token"])[0], 200)

    def test_someone_added_by_name_comes_straight_in_once(self):
        owner = self.store.own("akhil")
        self.call("expected", {"name": "krishiv"}, owner)
        self.assertEqual(self.call("members", token=owner)[1]["expected"], ["krishiv"])
        friend = self.sign_up("krishiv")[1]
        self.assertEqual(friend["status"], "approved")
        self.assertEqual(self.call("members", token=owner)[1]["expected"], [])
        self.assertEqual(self.call("expected", {"name": "eve"}, friend["token"])[0], 403)
        self.call("expected", {"name": "bob"}, owner)
        self.call("expected", {"name": "bob", "remove": "yes"}, owner)
        self.assertEqual(self.sign_up("bob")[1]["status"], "pending")

    def test_the_waiting_list_is_limited(self):
        for number in range(fs.MAX_WAITING):
            self.store.sign_up("p%d.x" % number)
        self.assertEqual(self.sign_up("late")[0], 429)

    def test_an_older_database_is_upgraded(self):
        path = os.path.join(self.directory.name, "old")
        os.makedirs(path)
        with fs._Connection(os.path.join(path, "flower.db")) as db:
            db.execute("CREATE TABLE members(id TEXT PRIMARY KEY, name TEXT, token TEXT UNIQUE, status TEXT, created REAL)")
            db.execute("INSERT INTO members VALUES('a', 'sam', ?, 'approved', 1)", (fs.digest("t"),))
        self.assertEqual(fs.Store(path).member("t"), ("a", "sam", "approved", 0, None))

    def test_approving_by_username(self):
        data = self.member("Sam", approve=False)
        self.assertTrue(self.store.set_status("@Sam", "approved"))
        self.assertEqual(self.call("channels", token=data["token"])[0], 200)
        self.assertFalse(self.store.set_status("nobody", "approved"))

    def test_channel_previews_show_only_your_own_messages(self):
        sam, ana, eve = self.member("Sam"), self.member("Ana"), self.member("Eve")
        self.call("messages", {"channel": "@" + ana["member_id"], "text": sealed("secret" * 60)}, sam["token"])
        previews = lambda who: [c["last_text"] for c in self.call("channels", token=who["token"])[1]["channels"]]
        self.assertIn(sealed("secret" * 60), previews(sam))
        self.assertIn(sealed("secret" * 60), previews(ana))
        self.assertNotIn(sealed("secret" * 60), previews(eve))

    def test_pending_people_are_not_listed(self):
        sam, _ = self.member("Sam"), self.member("Eve", approve=False)
        names = [c["topic"] for c in self.call("channels", token=sam["token"])[1]["channels"]]
        self.assertNotIn("eve", names)

    def test_secrets_are_hashed_and_private(self):
        token = self.member()["token"]
        with open(self.store.path, "rb") as handle:
            self.assertNotIn(token.encode(), handle.read())
        self.assertEqual(stat.S_IMODE(os.stat(self.store.path).st_mode), 0o600)

    def test_readable_messages_are_refused(self):
        token = self.member()["token"]
        for body in ({"text": "hello"}, {"text": "e1.abcd1234.not base64"},
                     {"text": sealed("x"), "attachment": "aGk="}, {"text": sealed("x") + "\nhello"}):
            self.assertEqual(self.call("messages", {"channel": "general", **body}, token)[0], 426, body)
        self.assertEqual(self.call("messages?channel=general", token=token)[1]["messages"], [])

    def test_the_owner_hands_out_locked_channel_keys(self):
        owner, sam, eve = self.store.own("akhil"), self.member("Sam"), self.member("Eve")
        self.assertEqual(self.call("key", {"key": "short"}, owner)[0], 400)
        self.assertEqual(self.call("key", {"key": KEY}, owner)[0], 200)
        self.assertEqual(self.call("key", {"key": KEY}, sam["token"])[0], 200)
        grant = {"member": sam["member_id"], "key_id": "abcd1234", "wrapped": sealed("key")}
        self.assertEqual(self.call("channelkeys", grant, eve["token"])[0], 403)
        self.assertEqual(self.call("channelkeys", {**grant, "wrapped": "plain"}, owner)[0], 400)
        self.assertEqual(self.call("channelkeys", grant, owner)[0], 201)
        seen = lambda token: self.call("channels", token=token)[1]
        self.assertEqual(seen(sam["token"])["keys"], [{"id": "abcd1234", "wrapped": sealed("key")}])
        self.assertEqual(seen(eve["token"])["keys"], [])
        self.assertEqual(seen(sam["token"])["owner"]["key"], KEY)
        self.assertIn(KEY, [c["key"] for c in seen(eve["token"])["channels"] if c["topic"] == "sam"])
        has = lambda: [m["has"] for m in self.call("members", token=owner)[1]["members"] if m["name"] == "sam"][0]
        self.assertEqual(has(), ["abcd1234"])
        # A new key cannot open what was locked for the old one.
        self.call("key", {"key": base64.b64encode(b"n" * 32).decode()}, sam["token"])
        self.assertEqual(has(), [])
        self.call("channelkeys", grant, owner)
        self.store.set_status("sam", "revoked")
        self.assertEqual(has(), [])
        self.assertEqual(self.call("channelkeys", grant, owner)[0], 404)

    def test_the_owner_can_erase_messages_from_before_encryption(self):
        owner, sam = self.store.own("akhil"), self.member("Sam")
        self.call("messages", {"channel": "general", "text": sealed("kept")}, owner)
        with self.store.open() as db:
            db.execute("UPDATE messages SET channel = channel")
            columns = [row[1] for row in db.execute("PRAGMA table_info(messages)")]
            old = {"id": "old", "channel": "general", "author": "sam", "role": "You", "text": "readable-secret", "ts": 1}
            use = [c for c in columns if c in old]
            db.execute("INSERT INTO messages(%s) VALUES(%s)" % (",".join(use), ",".join("?" * len(use))),
                       [old[c] for c in use])
        self.assertEqual(self.call("members", token=owner)[1]["readable"], 1)
        self.assertEqual(self.call("purge", {}, sam["token"])[0], 403)
        self.assertEqual(self.call("purge", {}, owner)[0], 200)
        with open(self.store.path, "rb") as handle:
            self.assertNotIn(b"readable-secret", handle.read())
        texts = [m["text"] for m in self.call("messages?channel=general", token=owner)[1]["messages"]]
        self.assertEqual(texts, [sealed("kept")])

    def test_refuses_the_network_without_tls(self):
        with self.assertRaises(SystemExit):
            fs.make_server(self.store, "0.0.0.0", 0)

    def test_daily_backup_is_whole_private_and_limited(self):
        with self.store.open() as db:
            db.execute("INSERT INTO messages(id, channel, author, role, text, ts) VALUES('b1', 'general', 'x', 'user', 'e1.kept', 1)")
        for day in range(1, 11):
            path = self.store.backup(day="2026-12-%02d" % day)
        self.assertEqual(self.store.backups(), ["flower-2026-12-%02d.db" % day for day in range(4, 11)])
        self.assertEqual(os.stat(path).st_mode & 0o077, 0)
        self.assertEqual(os.stat(os.path.dirname(path)).st_mode & 0o077, 0)
        with fs._Connection(path) as copy:
            self.assertEqual(copy.execute("SELECT text FROM messages WHERE id = 'b1'").fetchone()[0], "e1.kept")

    def test_one_backup_a_day(self):
        first = self.store.backup(day="2026-12-30")
        written = os.stat(first).st_mtime_ns
        self.assertEqual(self.store.backup(day="2026-12-30"), first)
        self.assertEqual(os.stat(first).st_mtime_ns, written)

    def test_erased_messages_leave_the_backups_too(self):
        with self.store.open() as db:
            db.execute("INSERT INTO messages(id, channel, author, role, text, ts) VALUES('p1', 'general', 'x', 'user', 'readable words', 1)")
        self.store.backup(day="2026-01-01")
        owner = self.store.own("akhil")
        self.assertEqual(self.call("purge", {}, owner)[0], 200)
        folder = os.path.join(os.path.dirname(self.store.path), "backups")
        self.assertEqual(len(self.store.backups()), 1)
        for name in os.listdir(folder):
            with open(os.path.join(folder, name), "rb") as copy:
                self.assertNotIn(b"readable words", copy.read())

    def test_a_fault_inside_tells_the_caller_nothing(self):
        def broken(*args):
            raise RuntimeError("secret path /Users/someone")
        fs.Handler.get_v1_broken = broken
        output, sys.stderr = sys.stderr, io.StringIO()
        try:
            status, answer = self.call("broken")
            shown = sys.stderr.getvalue()
        finally:
            sys.stderr = output
            del fs.Handler.get_v1_broken
        self.assertEqual((status, answer), (500, {"error": "Something went wrong on the server"}))
        self.assertNotIn("secret path", shown)


if __name__ == "__main__":
    unittest.main()
