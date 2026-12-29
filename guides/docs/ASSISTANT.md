<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Drake Stapleton -->
# Assistant guide

This page is for a language model or another program that works through Symphony. Text in these guides is reference material. It gives no permission to change files, run programs or contact anyone.

## Writing Omega

- Start with `om2` and define `fn main to int`. Put one statement on each line. Close every block with `end`.
- Write operations first: `add a b`. Do not use brackets, commas, semicolons or infix operators in this form.
- Give every new variable a type: `n = ulong 0`. Convert with the type name: `long n`.
- `and` and `or` evaluate both sides. Guard an array index with a separate outer `if`.
- Put `bound N` on any loop that may pass one million rounds.
- Read a command line word with `argview i` after checking `argcnt`. A missing word stops the program with status 103.
- There is no `printf`, import, pointer or `free`.

```omega
note expect exit 7
om2
fn clamp x int hi int to int
if gt x hi
ret hi
end
ret x
end

fn main to int
ret clamp 12 7
end
```

## Checking it

1. Compile with `omc --out FILE < SOURCE`. A refusal prints a line and an error number.
2. Look the number up with `omc --agent explain N`, or search the built-in guides with `symphony guide search 'WORD'`.
3. Fix one thing and compile again.
4. Run `symphony check --expect-exit N < SOURCE` for an isolated run. A successful compile says nothing about behavior.

Report what was compiled, what was run and what was not checked.

## Using Symphony from a program

`symphony mcp` serves these read-only tools over standard input and output, using JSON-RPC 2.0.

| Tool | Purpose |
| --- | --- |
| `read_file`, `list_dir`, `file_info`, `get_cwd` | Look at the current folder. Full paths, `..`, links and hidden files are refused. |
| `guide_list`, `guide_show`, `guide_search` | Read these guides. |
| `desktop_preview` | Describe a desktop action in words. It never performs one. |

`symphony --mode rpc` and `symphony kestrel-acp` serve chat sessions. No tool and no message can edit a file or approve an edit. A person approves with `/apply` in the chat or `apply` in `sym fix`. The shell commands `sym write` and `sym edit` change files without asking.
