<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Drake Stapleton -->
# Chapter 1: Getting started

An Omega program is a plain text file that ends in `.om`. Each line holds one statement. Comments start with the word `note`. A program starts at `fn main to int`, and the number it returns becomes its exit status.

```omega
note expect exit 0
text msg "Hello\n"
fn main to int
n = write 1 msg 0 len msg
if ne n long len msg
ret 1
end
ret 0
end
```

Save that as `hello.om`. The compiler reads the source on standard input and writes a finished program.

```sh
omc --out hello < hello.om
chmod +x hello
./hello
echo $?
```

The result is one self-contained file. It needs no installed libraries.

If the compiler refuses the source, it names the line and an error number, such as `omc: line 2: error 3`. Run `omc --agent explain 3` for the meaning, a likely cause and an example. The compiler also uses the error number as its own exit status.

Only run the output of a compile that exited with 0.

Next: [The language](02-language.md)
