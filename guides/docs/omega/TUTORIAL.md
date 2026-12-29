<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Drake Stapleton -->
# Omega tutorial

This tutorial builds a small program that counts the lines in its input. Each step is a complete program you can compile.

## Step 1: read the input

`read 0 buf 0 len buf` asks for input and returns the number of bytes it received. Zero means the input has ended and a negative number means an error.

```omega
note expect exit 0
fn main to int
buf = new uchar 4096 0
n = read 0 buf 0 len buf
if lt n 0
ret 1
end
ret 0
end
```

## Step 2: look at every byte

One `read` may return only part of the input, so the program reads in a loop. Byte 10 is the end of a line. `count` starts as `ulong 0`, which gives it a type.

```omega
note expect exit 0
fn main to int
buf = new uchar 4096 0
count = ulong 0
while true bound 9223372036854775807
n = read 0 buf 0 len buf
if lt n 0
ret 1
end
if eq n 0
break
end
for i ulong ulong n
if eq get buf i 10
count = add count 1
end
end
end
if gt count 255
count = 255
end
ret int count
end
```

The result comes back as the exit status, which can only hold 0 to 255.

## Step 3: print the number

Omega has no built-in way to print a number, so this version writes the digits itself, from the last to the first.

```omega
note expect exit 0
note expect output 0
fn print_number v ulong to int
digits = new uchar 21 10
p = ulong 20
while true bound 20
p = sub p 1
put digits p uchar add rem v 10 48
v = div v 10
if eq v 0
break
end
end
size = sub ulong 21 p
if ne write 1 digits p size long size
ret 1
end
ret 0
end

fn main to int
buf = new uchar 4096 0
count = ulong 0
while true bound 9223372036854775807
n = read 0 buf 0 len buf
if lt n 0
ret 1
end
if eq n 0
break
end
for i ulong ulong n
if eq get buf i 10
count = add count 1
end
end
end
ret print_number count
end
```

Compile it and try it on a file.

```sh
omc --out lines < lines.om
chmod +x lines
./lines < README.md
```

## Step 4: ask Symphony to check your work

`symphony check` compiles a program and, if you say what to expect, runs it in an isolated process.

```sh
symphony check --input 'one
two
' --expect-line 2 < lines.om
```

The [reference](REFERENCE.md) explains every error number.
