# Running EDRAK

For the team. How to set up a laptop stands in [README.md](../README.md). Deploying comes here with task 5.8, back up and
restore with task 8.3.

## Commands of the team

They work on the database of the settings (`EDRAK_DATABASE_URL`), so on a laptop without settings they work on the
laptop's own. From the main folder, or on the server in the folder of the server:

```
uv run python -m edrak_server.cli --member NAME COMMAND
```

`NAME` is your own name. Every command is written to the table `admin_actions` with your name, the time and a keyed hash
of the account's id, never the email. A command that was refused changed nothing and is not written down.

| What | Command |
|---|---|
| Make 5 invites that work for 14 days | `invites 5` |
| Make 5 invites that work for 30 days | `invites 5 --days 30` |
| Look at an account | `show` |
| Mark a verified business with its official sites | `verify --sites bank.com.eg bank.example` |
| Take the mark away | `unverify` |
| Close an account and sign its phone out | `suspend` |
| Open it again. The person signs in as usual | `restore` |
| Delete an account for ever. It asks you to type DELETE | `delete` |

**Which account?** The command asks for the email. Do not type an email into the command itself: the terminal keeps every
command. If you know the account id, it may stand right after the command: `suspend 0cb344bc-…`.

**Invites** are shown once, because only their keyed hashes are saved. Each works for one new account. Send them to one
person each, not to a group.

**A verified business** gets the mark in every chat and call, and its sites count as official when links are checked. So
before `verify`:

1. Check that the account belongs to the company: ask over a number or an address that stands on its official site, not
   one that the account gave you.
2. Write only the site that the company owns, such as `bank.com.eg`. It includes `www.bank.com.eg`. The command refuses
   endings that many people share, such as `com.eg` or `github.io`.
3. `verify` replaces the whole list, so name all sites each time.

**Deleting** closes the account at once. The rows follow within 7 days (rule R9 of the plan). That job comes with phase 8;
until then the closed account stays in the database.
