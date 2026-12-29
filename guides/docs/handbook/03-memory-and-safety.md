<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Drake Stapleton -->
# Chapter 3: Memory and safety

Omega has no pointers and no manual memory release. Local arrays disappear when their function returns. Every array access is checked, either by the compiler or while the program runs.

## What the compiler refuses

- Mixing types without writing the conversion.
- Reading a name that does not exist, or writing a variable that is never read.
- Passing the same array twice in one call, or passing a `global` array to a function.
- Writing through a `view`.
- A function that can reach its end without returning its value.

## What stops a running program

A stopped program exits with 100 plus the number in this table.

| Number | Reason |
| --- | --- |
| 1 | Division by zero |
| 2 | A signed result that does not fit its type |
| 3 | An index outside an array |
| 4 | A loop that passed its limit |
| 5 | A conversion that does not fit |
| 6 | A shift that is too large, or too much local array space |

Unsigned arithmetic wraps around instead of stopping. This program asks for the fourth element of a three element array, so it stops with status 103.

```omega
note expect exit 103
fn at i ulong to int
a = new int 3 7
ret get a i
end

fn main to int
ret at 3
end
```

## Memory that grows

`global NAME TYPE *` declares an array that starts empty. `r = enlarge NAME n` makes room for at least n elements and keeps the old ones. It returns a negative number if the system refuses. The memory is released when the program ends.

```omega
note expect exit 9
global pool int *

fn main to int
r = enlarge pool 1000
if lt r 0
ret 1
end
put pool 999 9
ret get pool 999
end
```

## Limits of these checks

The checks stop a program from reading or writing outside its own arrays. They do not prove that the program does what you wanted. They do not limit what files or programs it may open. Test the result, and run code you do not trust in a sandbox.
