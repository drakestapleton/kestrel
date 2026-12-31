<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Drake Stapleton -->
# Symphony manual

Symphony is a coding assistant for the terminal. It runs in Kestrel by default, or by itself with `symphony`. The `sym` program offers the same tools as single commands.

This is an early release, tested only on Linux on 64-bit ARM computers.

## Chat

Type a question and press Enter. Escape stops a reply. The Up key brings back your last question. Chat needs an AI service on this computer. Everything marked "local" below works without one.

| Type | What it does |
| --- | --- |
| `/read FILE` | Local. Show a text file from the project. |
| `/ask FILE QUESTION` | Ask about one file in a separate request. |
| `/fix FILE CHANGE` | Propose an edit to a file. |
| `/create FILE GOAL` | Propose a new file. |
| `/apply`, `/reject` | Local. Save the proposal, or discard it. |
| `/undo` | Local. Reverse this pane's last edit if the file is unchanged since. |
| `/code TASK` | Write a small Omega program and check it with the compiler. |
| `/check FILE.om` | Local. Compile an Omega file without running it. |
| `/model`, `/status` | Show the AI service in use. |
| `/session` | Local. Show whether and where this chat is stored. |
| `/new`, `/retry`, `/quit` | Start over, send the last question again, or leave. |

A proposal is only shown until you type `/apply`. File names contain no spaces and follow the rules in [Names and full paths](#names-and-full-paths). Avoid changing a file in another program while you review a proposal for it.

`symphony ask 'QUESTION'` answers one question and exits. `symphony ask-stdin` reads the question from its input.

## The AI service

Symphony connects to `http://127.0.0.1:18090`. Set `SYM_BACKEND_PORT` to use another port. The address itself cannot be changed. The project README lists what a compatible service must do.

Before every question, `symphony` and `sym` ask the service which model it runs. If the answer is not one of the expected names, no question and no file is sent and you see "Local Omega is unavailable." The check compares names. It cannot recognize a program that imitates them.

## Where chats are kept

A chat in the terminal is kept in memory only. It is gone when you type `/new` or close Symphony.

Chats from a window that connects through `symphony kestrel-acp` or `symphony --mode rpc` are stored in `.symphony-sessions` in the project folder, readable only by you. A checksum detects damage. It is not a signature. Stopped or failed replies are not stored.

```sh
symphony sessions export ID      # print a stored chat
symphony sessions forget ID      # delete it
```

Use `current` instead of an ID for the latest `--mode rpc` chat.

## Checked Omega programs

`symphony code` asks the AI for an Omega program and compiles it before showing it to you. If you say what to expect, the program also runs in an isolated process. It gets up to two chances to repair a mistake.

```sh
symphony code --expect-exit 7 'Return the smaller of 12 and 7 from main.'
symphony repair --expect-exit 45 'Main returns the sum of 1 to 9.' < broken.om
symphony check --expect-exit 0 < program.om
```

`check` needs no AI. More checks are `--input TEXT`, `--expect-stdout TEXT`, `--expect-line TEXT` and `--call 'FUNCTION VALUES' --expect-exit N`. A passing check covers only the cases you gave.

These commands accept only the compiler this project was built with. They look for it at the full path in `OMC`, then at `~/.local/bin/omc`. They also use the `om-fmt` program from the build folder if it is at the path in `SYMPHONY_FMT` or at `~/.local/opt/symphony/om-fmt`. Without it, the AI writes in the compiler's basic notation.

## Two models together

`symphony cooperate` is for people who run two Omega engines at once. A 14B model writes a program and a Qwen4 model reviews it. Only a reviewed program that also passes the compiler and your checks is printed.

```sh
symphony cooperate code --expect-exit 7 'Return the smaller of 12 and 7 from main.'
symphony cooperate plan 'Plan tests for a bounded counter.'
```

The writer is expected on port 18093 (`SYM_14B_PORT`) and the reviewer on port 18091 (`SYM_QWEN4_PORT`). This feature needs those exact model types. It has been tested against simulated services in this release.

## Files with sym

These commands are local. `sym write`, `sym edit` and `sym undo` change the file as soon as you run them, without asking again. They work only as commands that you or your own scripts run. The AI, a chat message or a connected program cannot trigger them.

```sh
sym ls                       # list files
sym read FILE
sym grep FILE WORD
sym glob '**/*.om'
sym write FILE TEXT
sym edit FILE OLD NEW        # OLD must appear exactly once
sym undo
sym todo add TEXT            # also: list, done NUMBER
```

`sym fix FILE GOAL` asks the AI for an edit, shows it, and saves it only if you type `apply`.

### Names and full paths

All file commands take a name inside the current folder, such as `notes.txt` or `src/main.om`. This applies to `/read`, `/ask`, `/fix`, `/create`, `/check`, `/apply` and `/undo` in the chat, to `sym ls`, `read`, `grep`, `glob`, `write`, `edit`, `fix` and `undo`, and to the file tools of `symphony mcp`. They refuse:

- a name that starts with `/`, even if it leads back into the folder
- a name with `..` in it
- a symbolic link, or a folder on the way that is one

`./` and doubled slashes inside a name are fine, except in `symphony mcp`, which also refuses hidden files.

A few commands work with a place or a program that you name yourself. These may be anywhere on your computer:

| Where | What it does there |
| --- | --- |
| `kestrel --layout FILE`, `--snapshot FILE` | Reads and saves the layout, or saves the status |
| `kestrel -e /full/path/program` | Runs the program |
| `sym guide export FOLDER`, `sym guide open FOLDER` | Writes a copy of the guides. It never replaces a different file. A name with `..` is refused. |
| `sym enroll FOLDER` | Copies your history to and from the folder |
| `SYM_HOME`, `SYM_SESSION_DIR`, `--session-dir FOLDER` | Stores history or chats. Must be a full path to a private folder. |
| `sym convert --lang-spec FILE` | Reads a language description |
| `sym compare`, `sym lsp`, `sym debug`, `sym adapter`, `sym hive ... --adapter` and `--calibrate` | Run the programs you name. `--calibrate` also reads the example files you name. |
| `OMC`, `SYM_OMC`, `SYMPHONY_FMT`, `SYM_STT`, `SYM_EXTENSIONS` | Name the compiler, the formatter, the speech recognizer or the extensions folder |

These commands open each folder on the way once and keep it open until they are done, so a folder that is swapped for a link in the meantime is not followed. Right before saving, they look at the path again. If it no longer leads to the same folder, they refuse and save nothing. This needs the usual `/proc` of Linux. Without it every file command refuses.

What this does not cover:

- A folder moved to another place in the last instant, after that final look. The file is then saved in the folder you named, wherever it has gone.
- Another program running under your account. It can still change the files themselves at the same moment. These checks are not a sandbox.

Undo copies are in the `.sym` folder of the project. Undo refuses a file that changed after the edit. An interrupted write can leave a damaged file, so keep your own backups.

## History with sym

`sym "GOAL"` asks one question and saves the exchange in `~/.symphony`. Set `SYM_HOME` to another private folder to keep a separate history.

```sh
sym resume "FOLLOW-UP"       # continue the latest exchange
sym projects                 # list saved exchanges
sym note "TEXT"              # save a note without using the AI
sym export                   # print everything
sym forget --local           # delete the local history
```

`sym enroll FOLDER` copies your whole history to and from a shared folder that you trust, for example one that syncs between your devices. Whoever can read that folder can read your history. Nothing is shared unless you run this command.

## Several questions at once

`sym hive` sends independent questions to the AI service at the same time, at most six at once.

```sh
sym hive plan review "Check the parser" "Check the formatter"
sym hive run review "Check the parser" "Check the formatter"
```

`plan` only shows what would run. `run ... --adapter /full/path/program --allow GOAL...` uses a program of your choice instead. That program runs with your permissions.

## Translate and compare

`sym convert LANGUAGE < FILE > OUT.om` translates small programs into Omega. `sym convert list` shows the languages. Only a limited part of each language is supported, so read and test the result. Add `--build` to compile it as well, with `SYM_OMC` set to the full path of the compiler.

`sym compare OLD NEW < INPUT` runs two programs on the same input and reports any difference. It runs both for real, so use it only on programs you trust.

## Project notes

Notes let Symphony remember facts you choose to save. This feature is **off** and needs your own notes service that follows the Cortex web protocol. No service is included. To turn it on, set all three of these:

| Setting | Meaning |
| --- | --- |
| `SYM_CORTEX_PORT` | The port of your notes service on this computer |
| `CORTEX_TOKEN` | The access token for that service |
| `SYM_CORTEX_AUTO=1` | Allow Symphony to use notes during chat |

`symphony brain help` lists the commands. Nothing is saved unless you use `remember` or `correct`. Kestrel does not pass these settings to its panes, so start `symphony` directly to use notes.

## Working with other programs

| Command | Purpose |
| --- | --- |
| `symphony mcp` | Read-only file and guide tools for another assistant |
| `symphony kestrel-acp`, `symphony --mode rpc` | Chat sessions for a compatible window |
| `sym lsp /full/path/server`, `sym debug gdb` | One round trip with a language server or debugger |
| `sym browser list`, `sym browser open URL` | Use a Chromium debug session on port 9222 |
| `sym voice` | Read text from a speech recognizer you name in `SYM_STT`, after asking permission |
| `sym adapter /full/path/program --allow GOAL` | Send one goal to a program you choose |
| `sym extension NAME` | Run a program from the folder in `SYM_EXTENSIONS` |

Programs you start this way run with your permissions and may use the network.

## Built-in guides

```sh
symphony guide user                 # the handbook
symphony guide list
symphony guide search argview
symphony guide show docs/omega/REFERENCE.md
symphony guide export ./guides-copy
```

`guide export` and `guide open` never replace your files. If the folder already holds a file with the same name as a guide, such as `contents.md`, and it is not exactly the same, the command names that file and stops before it writes anything. Choose an empty or new folder, or move that file away first. Exporting again over an unchanged copy is fine. If an export fails half-way, for example because the disk is full, it removes the files and folders it made itself and leaves everything else alone. If something of its own cannot be removed, the command says so. An export that is killed cannot clean up. After an update the guides may differ from an older copy, so export them to a new folder.

## Licenses

`symphony licenses`, `sym licenses` and `kestrel licenses` print the license texts.
