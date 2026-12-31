<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Drake Stapleton -->
# Kestrel

Kestrel splits one terminal window into several. Each part, called a pane, runs its own program, and you can switch between them, watch their progress and close them separately. It includes Symphony, a coding assistant that can open files, explain them and suggest edits that you approve before anything is saved.

Both programs are written in [Omega](https://omegese.com), a small programming language that turns source code directly into a finished program.

**This is an early release.** It has been tested only on Linux on 64-bit ARM computers. It does not run on Windows, macOS or Intel and AMD computers. Expect missing features and rough edges, and keep backups of files you care about.

## What works without an AI

- Splitting the window, opening tabs and running any program in a pane.
- Reopening the same layout and folders later.
- Opening files in Symphony with `/read FILE`, and reading its built-in guides.
- Showing the progress of long jobs.

**Chat needs an AI service running on the same computer.** Kestrel does not include one and does not download one. Without a compatible service, a question in Symphony is answered with "Local Omega is unavailable. Start your local AI service, then try again." The `sym` program shows the same sentence, and for a question it adds "Symphony could not answer. The goal is saved locally." Everything else keeps working. [Connect an AI service](#connect-an-ai-service) explains exactly what it looks for.

Kestrel and Symphony send no usage reports. They contact no service on the internet by themselves. A few commands start other programs or open a web page if you ask them to, and those can use the network.

## Start it

After [building](#build-it), open a terminal in your project folder and run Kestrel by its full path:

```sh
/path/to/kestrel/build/kestrel
```

It opens with Symphony in the first pane. Type `/read README.md` and press Enter to open a file, or `/help` to see the commands. Keep the files `kestrel` and `symphony` in the same folder, because Kestrel looks for Symphony beside itself.

For an ordinary shell instead, run `kestrel --shell`.

### Keys

Press **Ctrl-B**, let go, then press one of these.

| Key | What it does |
| --- | --- |
| `v` or `s` | Split side by side, or one above the other |
| `n` or `p` | Go to the next or previous pane |
| `t` | Open a new tab |
| `[` or `]` | Go to the previous or next tab |
| `a` or `c` | Open a new tab with Symphony, or with a shell |
| `1` to `9` | Jump to a pane by number |
| `+`, `-` or `z` | Resize the pane, or zoom it |
| `u`, `d` or `0` | Scroll up, scroll down, or return to the end |
| `g` or `?` | Show progress of all panes, or show help |
| `r` or `e` | Restart a pane that ended, or open a shell in its place |
| `x` | Close the pane |
| `D` | Disconnect from a named workspace |
| `q`, then `y` | Close everything and quit |

### Useful commands in Symphony

| Type | What happens |
| --- | --- |
| `/read FILE` | Shows a text file |
| `/ask FILE QUESTION` | Asks the AI about one file |
| `/fix FILE CHANGE` | Shows a proposed edit |
| `/create FILE GOAL` | Shows a proposed new file |
| `/apply` or `/reject` | Saves the proposal, or throws it away |
| `/undo` | Reverses the last saved edit if the file has not changed since |
| `/new`, `/quit` | Starts over, or closes Symphony |

In this chat, your files change only when you type `/apply` or `/undo`. The separate `sym` program also has direct commands, such as `sym write FILE TEXT`, that change a file as soon as you run them. The [Symphony manual](guides/Symphony.md) covers the rest. It is also built in: `symphony guide show Symphony.md`.

## Build it

You need a Linux ARM64 computer with `make`, `curl` and the usual command line tools. Nothing gets installed on your system.

**1. Get the project** and open its folder in a terminal.

**2. Download the Omega compiler** into that folder. It is one file of about 14 MB.

```sh
curl -fL -o omc https://raw.githubusercontent.com/drakestapleton/omega-mv/a121e51614fa873035df4a8628f6620b71c6fe62/seed/out/omc
chmod +x omc
sha256sum -c compiler.sha256
```

The last command must print `omc: OK`. The build repeats this check and refuses any other compiler. If you already have the right one somewhere else, skip the download and add `OMC=/full/path/to/omc` to the commands below.

**3. Build.**

```sh
make
```

This takes a few seconds and creates three programs in the `build` folder: `kestrel`, `symphony`, and `sym`, a version of Symphony for scripts and single commands.

**4. Test (optional).**

```sh
make test
```

The tests also need `bwrap` (the bubblewrap package), `tmux`, `strace`, `jq` and GNU `time`. They run in private temporary folders, use no AI service and leave your settings alone. The full-screen tests expect the library folders used by Debian and Ubuntu.

| Setting | Value |
| --- | --- |
| Compiler source | `https://omegese.com/git/omega-mv.git` at commit `a121e51614fa873035df4a8628f6620b71c6fe62`, file `seed/out/omc`. The download above comes from its [copy on GitHub](https://github.com/drakestapleton/omega-mv). |
| Compiler SHA-256 | `952ca536b931865fafb84cb7b38933331daeb1fdb5bf8cafb974f9715a1f621d` |

Two builds with the same compiler give identical files. The project includes the few Omega library files it needs, listed in [omega/README.md](omega/README.md).

## Connect an AI service

Symphony talks only to the computer it runs on, at `http://127.0.0.1:18090`. To use another port, set `SYM_BACKEND_PORT` before you start Kestrel:

```sh
SYM_BACKEND_PORT=8080 /path/to/kestrel/build/kestrel
```

The address `127.0.0.1` is fixed on purpose, so your questions and files are not sent to another computer by Symphony. An invalid port number turns chat off instead of falling back to the default.

It is made for the inference engine of the Omega project. **Common local AI servers will not work as they are**, because Symphony checks who provides the model. A service works if it follows these rules:

1. `GET /v1/models` returns a JSON list in the OpenAI style. It must contain exactly one model with `"owned_by"` set to `omega-native` or `omega-universal`. The model `qwen4-35b-a3b-nvfp4` owned by `omega-gb10-gpu` is also accepted.
2. `POST /v1/chat/completions` accepts OpenAI style messages, with and without `"stream": true`.
3. Every reply names the same model as the list. For `qwen4-35b-a3b-nvfp4` the reply must say `qwen4_moe_text`.
4. It accepts a second connection while the first one is still being answered. That connection may stay silent for a moment.
5. A streamed reply uses `Content-Type: text/event-stream` without chunked transfer encoding. Each `chat.completion.chunk` record holds one choice with only text in `delta.content`. The last record has an empty `delta` and `"finish_reason": "stop"`, followed by `data: [DONE]`.

A service that cannot meet these rules needs a small adapter in front of it.

Symphony asks for the list in rule 1 before every question, on every port, and sends nothing else if the answer is wrong. It opens the connection for the question before it asks, and uses only that one. A program that takes the port after that gets nothing. This protects you from reaching the wrong service by mistake. It is a check of names, not a password, so a program that copies those names would pass.

## More about Kestrel

**Work from a laptop.** Kestrel and your jobs stay on the Linux computer, and the laptop only shows the screen. From the laptop, run this one command, using the full path to `kestrel` on the other computer:

```sh
ssh -t mycomputer '/path/to/kestrel/build/kestrel join work --shell'
```

The first time, it starts a workspace named `work` in the background. Every later time, it brings you back to the same one. Closing the lid or losing the connection leaves it running, and a new `join` takes over from the old window. Press Ctrl-B then `D` to leave on purpose, or Ctrl-B then `q` and `y` to end it. It does not survive a restart of the Linux computer. Leave out `--shell` to start with Symphony.

**Keep a workspace in a terminal of its own.** Run `kestrel serve work` in one terminal and `kestrel attach work` in another. Only programs of your own user account can attach. Press Ctrl-B then `D` to disconnect and attach again later. The programs keep running as long as the first terminal stays open. One viewer can attach at a time.

**Reopen a layout.** `kestrel --layout /private/folder/work.jsonl` remembers tabs, splits and folders. Opening it again starts fresh programs in the same places. The file never contains commands or screen contents. Keep it in a folder only you can write to.

**Show progress.** Inside a pane, `kestrel run NAME 'first command' 'second command'` runs commands in order and shows how many are done. `kestrel report NAME working 2 5` shows 40 percent. The states are `idle`, `working`, `blocked`, `error`, `done` and `clear`. Programs can also report status with OSC 7501 or OSC 9;4 messages. A percentage is whatever the program claims.

**Export status.** `--snapshot FILE` keeps a small JSON file with the state of every pane, for other programs to read. It can include titles, model names and step descriptions.

**Scrollback.** `--history LINES` sets how many lines each pane remembers. The default is 2000.

**What a pane can see.** Kestrel passes only basic settings to the programs it starts: your home folder, user name, language, time zone, temporary folder, program path, `SYM_BACKEND_PORT` and `OMC`. Other variables are left out, including any passwords or keys stored in them. The shell is `/bin/bash` when the computer has it, and `/bin/sh` otherwise.

Run `kestrel --help` for every option.

## Privacy and safety

- A chat in a Kestrel pane is kept in memory only and is gone when you close it. Copies of edited files, used for undo, are saved in a `.sym` folder in your project. The `sym` program keeps its history in `~/.symphony`. Other windows that connect to Symphony may store chats in `.symphony-sessions` in your project. All of it is ordinary unencrypted text. Leave these folders out of anything you publish.
- File commands in Symphony and `sym` accept only names inside the current folder. They refuse full paths, `..` and symbolic links, also when undoing an edit and when a folder is swapped for a link while the command runs. Settings where you choose a place yourself, such as `--layout FILE` or `sym guide export FOLDER`, can point anywhere. The [manual](guides/Symphony.md#names-and-full-paths) lists them all.
- This is a set of checks, not a sandbox. Use Symphony in folders you trust.
- The AI and connected programs can send and receive text. They cannot run a file command or approve an edit.
- Kestrel and Symphony open no network ports.
- An AI can be wrong. Read a proposed edit before you apply it.
- Project notes, which need a separate notes service, are off unless you set them up. The [manual](guides/Symphony.md) explains how.

## What is missing

- Any system other than Linux on 64-bit ARM.
- Images, mouse support and full compatibility with every terminal program. Some emoji and combined characters may be drawn incorrectly.
- Edits to several files at once, and voice or pictures in chat.
- An independent security review.

## Credits and license

Kestrel is free to use, change and share under the [MIT license](LICENSE).

Independent project. Not affiliated with or endorsed by Stencil Labs or the Oh My Pi authors.

Its design follows two open source projects: [Tern](https://github.com/stencil-hq/tern) for the workspace, and [Oh My Pi](https://github.com/can1357/oh-my-pi) for the assistant. [NOTICE](NOTICE) says what came from where. `kestrel licenses` and `symphony licenses` print the full license texts.
