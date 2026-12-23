# SPDX-License-Identifier: GPL-3.0-or-later
import json
import os
import stat
import tempfile
import threading
import unittest
import urllib.error
import urllib.request

import flower_server as fs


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
        body = {"channel": "general", "text": "hello", "author": "Developer", "role": "Claude"}
        self.assertEqual(self.call("messages", body, token)[0], 201)
        messages = self.call("messages?channel=general", token=token)[1]["messages"]
        self.assertEqual([(m["author"], m["role"], m["text"]) for m in messages], [("sam", "Claude", "hello")])

    def test_bad_input_is_rejected(self):
        token = self.member()["token"]
        for body in (
            {"channel": "general", "text": "  "},
            {"channel": "general", "text": "x", "role": "System"},
            {"channel": "general", "text": "x", "role": []},
            {"channel": "general", "text": 5},
            {"channel": "general", "text": "\ud800"},
        ):
            self.assertEqual(self.call("messages", body, token)[0], 400, body)
        self.assertEqual(self.call("messages", {"channel": "none", "text": "x"}, token)[0], 404)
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
        self.call("messages", {"channel": "general", "text": "shot", "attachment": "aGk="}, token)
        message = self.call("messages?channel=general", token=token)[1]["messages"][0]
        self.assertIs(message["has_attachment"], True)
        self.assertNotIn("attachment", message)
        path = "attachment?id=" + message["id"]
        self.assertEqual(self.call(path)[0], 401)
        self.assertEqual(self.call(path, token=token)[1]["attachment"], "aGk=")

    def test_direct_messages_stay_between_two_people(self):
        sam, ana, eve = self.member("Sam"), self.member("Ana"), self.member("Eve")
        to = lambda person: "@" + person["member_id"]
        status, sent = self.call("messages", {"channel": to(ana), "text": "hi", "attachment": "aW1n"}, sam["token"])
        self.assertEqual(status, 201)
        read = lambda channel, who: self.call("messages?channel=" + channel, token=who["token"])
        for channel, who in ((to(ana), sam), (to(sam), ana)):
            messages = read(channel, who)[1]["messages"]
            self.assertEqual([(m["text"], m["author"], m["channel"]) for m in messages], [("hi", "sam", channel)])
        for person in (sam, ana):
            self.assertEqual(read(to(person), eve)[1]["messages"], [])
        ids = sorted((sam["member_id"], ana["member_id"]))
        self.assertEqual(read("dm:%s:%s" % tuple(ids), eve)[0], 404)
        self.assertEqual(self.call("messages", {"channel": "dm:%s:%s" % tuple(ids), "text": "x"}, eve["token"])[0], 404)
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
        self.call("messages", {"channel": "general", "text": "hi"}, first)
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
        self.assertEqual(fs.Store(path).member("t"), ("a", "sam", "approved", 0))

    def test_approving_by_username(self):
        data = self.member("Sam", approve=False)
        self.assertTrue(self.store.set_status("@Sam", "approved"))
        self.assertEqual(self.call("channels", token=data["token"])[0], 200)
        self.assertFalse(self.store.set_status("nobody", "approved"))

    def test_channel_previews_show_only_your_own_messages(self):
        sam, ana, eve = self.member("Sam"), self.member("Ana"), self.member("Eve")
        self.call("messages", {"channel": "@" + ana["member_id"], "text": "secret"}, sam["token"])
        previews = lambda who: [c["last_text"] for c in self.call("channels", token=who["token"])[1]["channels"]]
        self.assertIn("secret", previews(sam))
        self.assertIn("secret", previews(ana))
        self.assertNotIn("secret", previews(eve))

    def test_pending_people_are_not_listed(self):
        sam, _ = self.member("Sam"), self.member("Eve", approve=False)
        names = [c["topic"] for c in self.call("channels", token=sam["token"])[1]["channels"]]
        self.assertNotIn("eve", names)

    def test_secrets_are_hashed_and_private(self):
        token = self.member()["token"]
        with open(self.store.path, "rb") as handle:
            self.assertNotIn(token.encode(), handle.read())
        self.assertEqual(stat.S_IMODE(os.stat(self.store.path).st_mode), 0o600)

    def test_refuses_the_network_without_tls(self):
        with self.assertRaises(SystemExit):
            fs.make_server(self.store, "0.0.0.0", 0)


if __name__ == "__main__":
    unittest.main()
