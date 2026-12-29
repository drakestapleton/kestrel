<!-- SPDX-License-Identifier: MIT -->
<!-- Copyright (c) 2026 Drake Stapleton -->
# Omega library files

These seven files are copied from the [Omega](https://omegese.com) repository, `https://omegese.com/git/omega-mv.git`, at commit `f8b11f31429c7b9e0b6746314becdbccfdeeaeb2`, so that Kestrel builds without a second checkout. They keep their original paths.

| File | Used for |
| --- | --- |
| `seed/json/json.om` | Reading JSON |
| `gpu/tile/sha256_dyn.om` | SHA-256 checksums |
| `seed/omc/uni/omc_compose.om` | Joining source files before they are compiled |
| `seed/uncol/uncol_front.om` | `sym convert`, which translates small programs from other languages |
| `seed/ng/infix/infix_front.om`, `seed/ng/infix/om_fmt.om` | Converting between the two ways of writing Omega |
| `si/harness/skills/omega-turing-swarm/turing_score.om` | `sym turing` scoring |

The code is unchanged. Only comments differ: contact details and internal references were removed. The compiler itself is not included. The [main README](../README.md) says where to get it.
