<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Drake Stapleton -->
# Chapter 2: The language

## Reading an expression

The operation comes first, followed by its values. `add a b` means a plus b. Every operation takes a fixed number of values, so nesting needs no brackets. `add mul r r 4` always means r times r, plus 4.

| Kind | Words |
| --- | --- |
| Arithmetic | `add` `sub` `mul` `div` `rem` `neg` |
| Bits | `and` `or` `xor` `not` `shl` `shr` |
| Comparison | `eq` `ne` `lt` `le` `gt` `ge` |
| Decimals | `fsqrt` `fabs` `fmin` `fmax` |

`and` and `or` always evaluate both sides. If the second check is only safe when the first one holds, put it in a nested `if`.

## Types

| Signed | Unsigned | Size |
| --- | --- | --- |
| `byte` | `uchar` | 8 bits |
| `short` | `ushort` | 16 bits |
| `int` | `uint` | 32 bits |
| `long` | `ulong` | 64 bits |

There are also `bool`, `f32` and `f64`. Nothing converts by itself. Write the type name to convert, as in `ulong x`. A new variable needs a known type, so write `n = int 5`, not `n = 5`.

## Functions, conditions and loops

Parameters are written as name and type pairs. Every block closes with `end`.

```omega
note expect exit 21
fn gcd a uint b uint to uint
while ne b 0 bound 100
t = rem a b
a = b
b = t
end
ret a
end

fn main to int
ret int gcd uint 1071 uint 462
end
```

A `while` loop has a limit on how many times it may run. The limit is 1,000,000 unless you write `bound N`. Going past it stops the program. `for i ulong 10` counts from 0 to 9. `break` leaves a loop and `continue` starts its next pass.

## Arrays and text

`new` makes a local array with a type, a length and a starting value. `get` reads an element and `put` writes one. An array always knows its length. A function that receives an array says whether it only reads it (`view`) or may change it (`edit`).

```omega
note expect exit 60
om2
fn total a view int * to int
s = int 0
for i ulong len a
s = add s get a i
end
ret s
end

fn main to int
a = new int 3 0
put a 0 10
put a 1 20
put a 2 30
ret total view a
end
```

The first line `om2` turns on the second version of the language, which adds arrays of any length as parameters, among other things. A function whose result you do not need still has to be used, for example `r = f x`.

A `text` line at the top of the file declares fixed bytes. `global` declares a fixed-size array that every function can use.

## Command line

`argcnt` is the number of command line words, counting the program name. In `om2`, `argview 1` is the first word after the name, ready to read without copying.

```omega
note expect exit 5
om2
fn size word view uchar * to int
ret int len word
end

fn main to int
if lt argcnt 2
ret 5
end
ret size argview 1
end
```

Next: [Memory and safety](03-memory-and-safety.md)
