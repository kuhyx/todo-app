# This app holds your to do list

We do not use this app since 2026-12-31.
The Notes page of `todoImplementer` shows all its notes.
This code still runs the note store for that page.
`scripts/deploy.sh` puts just that store live.
`install_arch.sh` still builds the app for the `PC`.

## These links help you start

We built this app on the base `Flutter` code.
These three links can help you learn `Flutter`.

- [This page](https://docs.flutter.dev/get-started/learn-flutter) shows you the main parts.
- [This guide](https://docs.flutter.dev/get-started/codelab) helps you write your first app.
- [This list](https://docs.flutter.dev/reference/learning-resources) points you to more ways to learn.

[The main site](https://docs.flutter.dev/) has guides, code, and tips on phone apps.
It also has a full `API` list.

## You can reach your notes from the shell

`bin/todo_note.dart` adds, lists, reads, and drops notes from the shell.
It does not need the app.
It joins the sync as one more node.
It keeps its own `node_id` and `CRDT` log in `$XDG_DATA_HOME/todo-cli`.
If you have not set that path, it picks `~/.local/share/todo-cli`.
It needs the `Firebase` session of the desktop app in `~/.config/todo/firebase_auth.json`.
You can fill that file with `python3 ~/src/utils/crdt-sync/tool/seed_session.py --app todo`.

```sh
dart run bin/todo_note.dart --text "Title

body" --priority high --status in_progress     # it prints the tag of the new note
echo "Title" | dart run bin/todo_note.dart     # it reads the text from the pipe
dart run bin/todo_note.dart --list             # it lists each note with its tag, rank, state, and name
dart run bin/todo_note.dart --get <id>         # it prints the whole note
dart run bin/todo_note.dart --delete <id>      # it drops the note
```

`--list` and `--get` do not push your notes.
`--data-dir <dir>` sets up a scratch node.
The tool gives back three codes.
`0` means a clean run.
`1` means a failed sync, a failed sign in, or no such note.
`2` means bad flags.
`lib/cli/` holds all the core code.
`test/cli/` holds the tests for that code.
`--help` lists each flag.

## You keep your notes and sign-in after an `uninstall`

The app saves a `Markdown` copy of your notes in `/sdcard/Todo`.
An `uninstall` leaves that copy on the phone.
The next install reads the notes back from it.
`syncLoginMirror` saves your sign-in in `/sdcard/kuhy-sync/login.json`.
It saves the `Firebase` key and the `E2E` word there.
The app needs `All files access` to use that file.
The app asks you for it once.
You can grant it by hand with `adb shell appops set PACKAGE MANAGE_EXTERNAL_STORAGE allow`.
Those files hold plain text, so any app with `All files access` can read them.
A `PC` that holds the phone can read them too.
You stop the copy when you set `LoginMirror.directory = null` in `lib/main.dart`.

## You can drive the app on your phone

`android_ui` lets you tap and type on the phone.
It finds each spot by its text, not by its place on the screen.
You can find it in `~/src/testsAndMisc`.
We keep it out of this code.

```bash
cd ~/src/testsAndMisc && .venv/bin/python -m python_pkg.android_ui \
    -s 23181JEGR08034 --display self dump
```

You can reach the same tool through `MCP` as `android-ui`.
This line starts it: `.venv/bin/python -m python_pkg.android_ui.mcp_server`.
The `.mcp.json` file in `~/src/testsAndMisc` sets it up.
`~/src/testsAndMisc/python_pkg/android_ui/README.md` lists the tools and the ways they fail.
