#!/usr/bin/env bash
# Expanded GOLF (v2) test suite + bootstrap ladder.
#
#   ../SEEDS  --pins------->  v1c      (the frozen minimal compiler, a release binary)
#   v1c       --compiles-->  seed     ; self/seed.golf,  compiler logic in v1 GOLF
#   seed      --compiles-->  golf2    ; self/golf2.golf, compiler logic in v2 GOLF
#   golf2     --compiles-->  golf2'   ; same source — require golf2 == golf2'
#   golf2'    --compiles-->  examples using the new operators
#
# Since M-SELF the compiler's logic is written in v2 GOLF (self/golf2.golfj,
# encoded into self/golf2.golf), so the last rung is a TRUE self-hosting
# fixpoint: golf2 compiles its own source back to itself, byte for byte.
#
# self/seed.golf is the bootstrap rung and nothing more. It carries the same
# compiler in v1 GOLF, purely so v1c — which has never heard of v2 — can build
# something able to compile golf2.golf. Because v1c embeds *v1's* template blob
# it emits different bytes than golf2 would, but that divergence stops there:
# `seed` is only ever used to produce golf2, and is never compared against
# anything. Hence no "seed-stable" line any more — there is nothing to report.
#
# The gate is golf2 == golf2': both are built from self/golf2.golf, embed the
# same blob, and emit the same code for the same source, so iterate 1 of the
# self-hosted compiler has already converged.
set -u
cd "$(dirname "$0")/.."
EXP=$(pwd); SEED_ROOT=$(cd "$EXP/.." && pwd)
. "$EXP/tools/seed.sh"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
pass=0; fail=0
ok(){ printf '  \033[32mok\033[0m   %s\n' "$1"; pass=$((pass+1)); }
no(){ printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail+1)); }

echo "Regenerate the generated compiler sources (self/seed.golf, self/golf2.golf)"
python3 tools/mkblob2.py 2>&1 | sed 's/^/  /'

echo "Bootstrap ladder"
ensure_seed v1c && ok "v1c (pinned release binary, ../SEEDS)" || { no "v1c unavailable"; exit 1; }
"$SEED" < self/seed.golf > "$TMP/seed" 2>/dev/null && chmod +x "$TMP/seed" \
  && ok "v1c compiles self/seed.golf -> seed" || no "v1c compiles seed.golf"
# The rung M-SELF bought: the compiler's own logic, written in v2 GOLF, built by
# the bootstrap seed.
"$TMP/seed" < self/golf2.golf > "$TMP/golf2" 2>/dev/null && chmod +x "$TMP/golf2" \
  && [ -s "$TMP/golf2" ] && ok "seed compiles self/golf2.golf -> golf2" || no "seed compiles golf2.golf"
# W19: golf2 optimizes (the seed does not), so the seed-built golf2 is the
# unoptimized build of an optimizing compiler.  golf2 -n emits exactly the
# seed's bytes; golf2' (built by golf2) is the optimized build, and the
# fixpoint is one rung up: golf2' compiles itself back to itself.
"$TMP/golf2" -n < self/golf2.golf 2>/dev/null | cmp -s - "$TMP/golf2" \
  && ok "golf2 -n builds itself exactly as the seed does (W19)" || no "golf2 -n != seed's golf2"
"$TMP/golf2" < self/golf2.golf > "$TMP/golf2p" 2>/dev/null && chmod +x "$TMP/golf2p"
"$TMP/golf2p" < self/golf2.golf > "$TMP/golf2pp" 2>/dev/null
cmp -s "$TMP/golf2p" "$TMP/golf2pp" \
  && ok "golf2 self-hosts (fixpoint: golf2' == golf2'')" || no "golf2 fixpoint (golf2' == golf2'')"
# Everything below this line exercises the converged self-hosted compiler.
cp -f "$TMP/golf2" "$TMP/golf2s"     # W19: the seed's build, kept for the golfref -n check
cp -f "$TMP/golf2p" "$TMP/golf2"
# W19: golf2n is `golf2 -n`, the optimizer off — the bytes the seed emits, so
# every seed == golf2 parity check below compares the seed with golf2n.
printf '#!/bin/sh\nexec "%s" -n "$@"\n' "$TMP/golf2" > "$TMP/golf2n"; chmod +x "$TMP/golf2n"

echo "The v2 compiler still handles all of v1"
"$TMP/golf2" < examples/v1/hello.golf > "$TMP/h" 2>/dev/null && chmod +x "$TMP/h"
[ "$("$TMP/h" 2>/dev/null)" = "Hello, world!" ] && ok "golf2 compiles v1 hello.golf" || no "golf2 hello"
"$TMP/golf2" < examples/v1/fizzbuzz.golf > "$TMP/fb" 2>/dev/null && chmod +x "$TMP/fb"
[ "$("$TMP/fb" 2>/dev/null | sed -n '15p')" = "FizzBuzz" ] && ok "golf2 compiles v1 fizzbuzz.golf" || no "golf2 fizzbuzz"

echo "New operators (Milestone 1): \$ AND | OR = XOR ~ NOT > SHR"
run(){ "$TMP/golf2" > "$TMP/p" 2>/dev/null && chmod +x "$TMP/p" && "$TMP/p"; }
[ "$(printf '%s' '12 10$48+)' | run)" = "8" ] && ok "AND" || no "AND"
[ "$(printf '%s' '13 10=48+)' | run)" = "7" ] && ok "XOR" || no "XOR"
[ "$(printf '%s' '4 1|48+)'   | run)" = "5" ] && ok "OR"  || no "OR"
[ "$(printf '%s' '40 3>48+)'  | run)" = "5" ] && ok "SHR" || no "SHR"
[ "$(printf '%s' '0~1+48+)'   | run)" = "0" ] && ok "NOT" || no "NOT"
"$TMP/golf2" < examples/bitwise.g2 > "$TMP/bw" 2>/dev/null && chmod +x "$TMP/bw"
[ "$("$TMP/bw" 2>/dev/null)" = "87550" ] && ok "examples/bitwise.g2 -> 87550" || no "bitwise.g2"

echo "Code page (Jelly-style byte<->glyph): ± neg ⊕ inc ⊖ dec ² sqr ⊗ dbl ⊘ hlv"
atom(){ python3 tools/codepage.py encode | "$TMP/golf2" > "$TMP/p" 2>/dev/null && chmod +x "$TMP/p" && "$TMP/p"; }
[ "$(printf '%s' '3\sqr48+)'        | atom)" = "9" ] && ok "atom sqr"     || no "atom sqr"
[ "$(printf '%s' '2\dbl48+)'        | atom)" = "4" ] && ok "atom dbl"     || no "atom dbl"
[ "$(printf '%s' '9\hlv48+)'        | atom)" = "4" ] && ok "atom hlv"     || no "atom hlv"
[ "$(printf '%s' '5\neg\inc\neg48+)'| atom)" = "4" ] && ok "atoms neg/inc/dec" || no "atoms neg/inc"
python3 tools/codepage.py encode < examples/atoms.golfj > "$TMP/atoms.gb" 2>/dev/null \
  && ok "encode examples/atoms.golfj" || no "encode atoms.golfj"
"$TMP/golf2" < "$TMP/atoms.gb" > "$TMP/atoms" 2>/dev/null && chmod +x "$TMP/atoms"
[ "$("$TMP/atoms" 2>/dev/null)" = "957444" ] && ok "code-page program compiles -> 957444" || no "code-page program"
python3 tools/codepage.py decode -m < "$TMP/atoms.gb" | python3 tools/codepage.py encode \
  | cmp -s - "$TMP/atoms.gb" && ok "code page round-trips exactly" || no "code page round-trip"

echo "Grown atom set: » gt ≡ eq ⌈ max ⌊ min ÷ sdv ∣ smd"
[ "$(printf '%s' '7 3\gt1+48+)' | atom)" = "0" ] && ok "gt"  || no "gt"
[ "$(printf '%s' '5 5\eq1+48+)' | atom)" = "0" ] && ok "eq"  || no "eq"
[ "$(printf '%s' '4 9\max48+)'  | atom)" = "9" ] && ok "max" || no "max"
[ "$(printf '%s' '4 9\min48+)'  | atom)" = "4" ] && ok "min" || no "min"
[ "$(printf '%s' '17 5\sdv48+)' | atom)" = "3" ] && ok "sdv" || no "sdv"
[ "$(printf '%s' '17 5\smd48+)' | atom)" = "2" ] && ok "smd" || no "smd"

echo "Raw scalar atoms (prelude-internal, never polymorphic): ﹢ ﹣ ﹡ ⊓ ⊔ ﹤"
[ "$(printf '%s' '3 4\radd48+)'   | atom)" = "7" ] && ok "radd" || no "radd"
[ "$(printf '%s' '9 4\rsub48+)'   | atom)" = "5" ] && ok "rsub" || no "rsub"
[ "$(printf '%s' '2 3\rmul48+)'   | atom)" = "6" ] && ok "rmul" || no "rmul"
[ "$(printf '%s' '4 9\rmin48+)'   | atom)" = "4" ] && ok "rmin" || no "rmin"
[ "$(printf '%s' '4 9\rmax48+)'   | atom)" = "9" ] && ok "rmax" || no "rmax"
[ "$(printf '%s' '3 4\rlt1+48+)'  | atom)" = "0" ] && ok "rlt"  || no "rlt"

# @@ W1-M4ATOMS @@
echo "M4 atoms: ≺ slt ≻ sgt (signed compare), ≪ shl ≫ sar, ⊙ fetch ⊛ store (64-bit)"
# slt/sgt are where signed differs from unsigned: -5 <s 3 is true, but as u64
# -5 is huge so v1's `<` would say false (and print 1 instead of 0).
[ "$(printf '%s' '0 5-3\slt1+48+)'   | atom)" = "0" ] && ok "slt (-5 <s 3)"  || no "slt"
[ "$(printf '%s' '3 0 5-\sgt1+48+)'  | atom)" = "0" ] && ok "sgt (3 >s -5)"  || no "sgt"
[ "$(printf '%s' '1 3\shl48+)'       | atom)" = "8" ] && ok "shl (1<<3)"     || no "shl"
[ "$(printf '%s' '16 2\sar48+)'      | atom)" = "4" ] && ok "sar (16>>2)"    || no "sar"
[ "$(printf '%s' '0 8-1\sar 6+48+)'  | atom)" = "2" ] && ok "sar (-8>>1=-4)" || no "sar negative"
# -1 >>a 63 is -1; an unsigned shr would give 1 and print 2 instead of 0.
[ "$(printf '%s' '0 1-63\sar1+48+)'  | atom)" = "0" ] && ok "sar keeps the sign bit" || no "sar sign"
# 64-bit cell round-trip through free scratch 0x4F0048 (REGISTRY.md §3).  Not
# 0x4F0040 any more: W8 gave that cell to the entry-`rsp` stash.
[ "$(printf '%s' '7 5177416\store 5177416\fetch48+)' | atom)" = "7" ] \
  && ok "store + fetch (64-bit cell round-trip)" || no "store/fetch"

echo "Quotations: ′ ref (push a word's address), ⍎ exec (indirect call)"
[ "$(printf '%s' ':d\dbl;3\refd\exec48+)' | atom)" = "6" ] && ok "ref + exec (′word)" || no "ref/exec"
[ "$(printf '%s' '3 4\ref+\exec48+)' | atom)" = "7" ] && ok "ref + exec (′atom, auto-wrapped)" || no "ref atom"

echo "List type (prelude library): A alloc R range L len I index S sum N num M map F fold Q print"
python3 tools/codepage.py encode < lib/prelude.golfj > "$TMP/pre.gb"    # encoded prelude
printf '\f' >> "$TMP/pre.gb"   # + the form feed golfc puts after it: lines count from the program (W11-3B)
gc(){ cat "$TMP/pre.gb" <(python3 tools/codepage.py encode) | "$TMP/golf2" > "$TMP/p" 2>/dev/null \
        && chmod +x "$TMP/p" && "$TMP/p"; }
# W13-I: gcp / grefp are gc / gref with only the prelude the program reaches,
# as tools/golfc compiles it (tools/golfprune.py; see the W13-I block).
gcpre(){ python3 tools/codepage.py encode > "$TMP/gcp.gb" \
  && python3 tools/golfprune.py "$TMP/pre.gb" "$TMP/gcp.gb" > "$TMP/gcp.src" && cat "$TMP/gcp.gb" >> "$TMP/gcp.src"; }
gcp(){ gcpre && "$TMP/golf2" < "$TMP/gcp.src" > "$TMP/p" 2>/dev/null && chmod +x "$TMP/p" && "$TMP/p"; }
grefp(){ gcpre && python3 boot/golfref.py < "$TMP/gcp.src" > "$TMP/prefp" 2>/dev/null \
  && chmod +x "$TMP/prefp" && "$TMP/prefp" 2>/dev/null; }
[ "$(printf '%s' '5R L N E'    | gc)" = "5" ]    && ok "range + len"       || no "range/len"
[ "$(printf '%s' '10R 4 I N E' | gc)" = "4" ]    && ok "index"             || no "index"
[ "$(printf '%s' '100R S N E'  | gc)" = "4950" ] && ok "sum of range(100)"  || no "sum range"
[ "$(printf '%s' '12345N E'    | gc)" = "12345" ]&& ok "decimal printer"   || no "printer"
[ "$(printf '%s' '5R\ref\dblMSNE'      | gc)" = "20" ] && ok "map (′atom double, sum)" || no "map"
[ "$(printf '%s' '6R 0\ref\maxFNE'     | gc)" = "5" ]  && ok "fold (′atom max)"  || no "fold"
[ "$(printf '%s' ':d\dbl;5R\refdMQE'   | gc)" = "0 2 4 6 8 " ] && ok "map (′word) + print" || no "map/print"
[ "$(printf '%s' ':i\inc;4R\refiMPNE'  | gc)" = "24" ]  && ok "product"  || no "product"
[ "$(printf '%s' '5RVQE'               | gc)" = "4 3 2 1 0 " ] && ok "reverse" || no "reverse"
[ "$(printf '%s' ':e2%;10R\refeWSNE'   | gc)" = "20" ]  && ok "filter (even, sum)" || no "filter"
tools/golfc -j examples/lists.golfj "$TMP/lists" 2>/dev/null
[ "$("$TMP/lists" 2>/dev/null)" = "$(printf '4950\n20\n5')" ] && ok "golfc examples/lists.golfj" || no "lists.golfj"

echo "Strings (M5): “...“ literal, O puts, U chars->list, J join; list ops reuse"
[ "$(printf '%s' '“Hello, world!“O'    | gc)" = "Hello, world!" ] && ok "string literal + puts" || no "puts"
[ "$(printf '%s' '“abcde“@N'           | gc)" = "5" ]        && ok "string length via @"  || no "str len"
[ "$(printf '%s' '“stressed“UVJ'       | gc)" = "desserts" ] && ok "reverse via list ops"  || no "str reverse"
[ "$(printf '%s' ':k\inc;“abc“U\refkMJ'| gc)" = "bcd" ]      && ok "map over a string"     || no "map str"
tools/golfc -j examples/strings.golfj "$TMP/str" 2>/dev/null
[ "$("$TMP/str" 2>/dev/null)" = "$(printf 'Hello, world!\ndesserts\nIfmmp')" ] && ok "golfc examples/strings.golfj" || no "strings.golfj"

echo "Named variables (M3): →x store, ←x load (global name-indexed bank)"
[ "$(printf '%s' '5→a3→b←a←b-48+)'      | atom)" = "2" ]  && ok "store / load"    || no "vars"
[ "$(printf '%s' '1→a2→b←b48+)←a48+)'   | atom)" = "21" ] && ok "swap via vars"   || no "vars swap"
[ "$(printf '%s' '7→a3→b←a←b+←a←b-*N10)'| gc)"   = "40" ] && ok "(a+b)*(a-b), no juggling" || no "vars expr"
tools/golfc -j examples/vars.golfj "$TMP/vars" 2>/dev/null
[ "$("$TMP/vars" 2>/dev/null)" = "40" ] && ok "golfc examples/vars.golfj" || no "vars.golfj"

echo "Reference oracle (boot/golfref.py): Python v2 compiler, differential check"
oracle(){ cat <(python3 tools/codepage.py encode < lib/prelude.golfj) \
              <(python3 tools/codepage.py encode < "examples/$1.golfj") \
            | python3 boot/golfref.py > "$TMP/o$1" 2>/dev/null \
            && chmod +x "$TMP/o$1" && "$TMP/o$1" 2>/dev/null; }
[ "$(oracle lists)" = "$(printf '4950\n20\n5')" ] \
  && ok "oracle: lists.golfj behaves identically"     || no "oracle lists.golfj"
[ "$(oracle vars)"  = "40" ] \
  && ok "oracle: vars.golfj behaves identically"      || no "oracle vars.golfj"
[ "$(oracle strings)" = "$(printf 'Hello, world!\ndesserts\nIfmmp')" ] \
  && ok "oracle: strings.golfj behaves identically"   || no "oracle strings.golfj"
# vectorize.golfj says the same three programs twice — the explicit ⊞/closure
# half, then the M-VEC bare-operator half — so its output is those three lines
# repeated.  Any divergence between the halves shows up here as a diff.
VECOUT=$(printf '0 2 4 6 8 \n14\n10 11 12 13 14 \n0 2 4 6 8 \n14\n10 11 12 13 14 ')
[ "$(oracle vectorize)" = "$VECOUT" ] \
  && ok "oracle: vectorize.golfj behaves identically" || no "oracle vectorize.golfj"

echo "Vectorization (M-JELLY slice): ⊞ zip (elementwise), broadcast via closures"
[ "$(printf '%s' '5R5R\ref+ZSNE'      | gc)" = "20" ] && ok "zip (′atom +) then sum" || no "zip"
[ "$(printf '%s' '4R4R\ref*ZSNE'      | gc)" = "14" ] && ok "dot product (′atom *)" || no "dot"
[ "$(printf '%s' '10→k:f←k+;5R′fMQE' | gc)" = "10 11 12 13 14 " ] && ok "broadcast (closure)" || no "broadcast"
tools/golfc -j examples/vectorize.golfj "$TMP/vec" 2>/dev/null
[ "$("$TMP/vec" 2>/dev/null)" = "$VECOUT" ] && ok "golfc examples/vectorize.golfj" || no "vectorize.golfj"
# The point of the file: the two halves are the same programs, so the first three
# printed lines and the last three must be equal.
VECHALF=$("$TMP/vec" 2>/dev/null | head -3)
[ -n "$VECHALF" ] && [ "$VECHALF" = "$("$TMP/vec" 2>/dev/null | tail -3)" ] \
  && ok "vectorize.golfj: the bare operators agree with ⊞ and the closure" || no "vectorize halves agree"

# Insertion anchors: each wave adds its tests directly under its own anchor, so
# concurrent waves never touch the same line. Comment-only; keep them in order.

# @@ W1-SOUND @@
echo "Totality (M-SOUND): every list word is correct on empty input; re-entrant scratch"
[ "$(printf '%s' '0R S N'          | gc)" = "0" ]    && ok "sum of the empty list"        || no "empty sum"
[ "$(printf '%s' '0R L N'          | gc)" = "0" ]    && ok "len of the empty list"        || no "empty len"
[ "$(printf '%s' '0R\ref\dblML N'  | gc)" = "0" ]    && ok "map over the empty list"      || no "empty map"
[ "$(printf '%s' ':e2%;0R\refeWL N'| gc)" = "0" ]    && ok "filter over the empty list"   || no "empty filter"
[ "$(printf '%s' '0RVL N'          | gc)" = "0" ]    && ok "reverse of the empty list"    || no "empty reverse"
[ "$(printf '%s' '\str\str UL N'   | gc)" = "0" ]    && ok "chars of the empty string"    || no "empty chars"
[ "$(printf '%s' '3R5R\ref+ZL N'   | gc)" = "3" ]    && ok "zip truncates to the shorter list" || no "zip min length"
[ "$(printf '%s' '5R3R\ref+ZQ'     | gc)" = "0 2 4 " ] && ok "zip never reads past the shorter list" || no "zip overread"
[ "$(printf '%s' ':g3RS;5R\refgMQE'| gc)" = "3 3 3 3 3 " ] && ok "re-entrant scratch (mapped fn calls range+sum)" || no "nested HOF"
[ "$(printf '%s' '100R S N'        | gc)" = "4950" ] && ok "regression: sum of range(100)" || no "regression sum"

# @@ W2-TAG @@
echo "Shape polymorphism (M-TAG): T shape test, D dispatcher, ∔ ∸ ⨰ ⩍ ⩌"
# The heap bounds are runtime cells (0x4F0034 base, 0x4F0038 span), set by the
# prelude's top-level init.  W6B/M-MEM made that init ask the kernel (`0⌸`), so
# the base is the ASLR-shifted program break and cannot be spelled out here; what
# is still checkable — and is the property this test always meant — is that the
# heap lies above everything statically addressed, i.e. above the BSS top, which
# M-MEM shrank from 0xC00000 to 0x600000.  W6B's own block checks the rest.
[ "$(printf '%s' '5177396@ 6291456\rlt1\radd N E' | gc)" = "1" ] \
  && ok "heap-bounds cells initialized (base above the 0x600000 BSS top)" || no "heap bounds cells"
[ "$(printf '%s' '5R T N E'  | gc)" = "0" ] && ok "T: a heap address is a list" || no "T list"
[ "$(printf '%s' '7 T N E'   | gc)" = "1" ] && ok "T: a small int is an int"    || no "T int"
# The one that would break a naive signed test: -1 is 0xFFFF… , above the heap.
[ "$(printf '%s' '0 1-T N E' | gc)" = "1" ] && ok "T: a -1 compare flag is an int" || no "T flag"
[ "$(printf '%s' '3 4\vadd N E'    | gc)" = "7" ]  && ok "∔ int,int  (fn applied directly)" || no "vadd int,int"
# D must be TRANSPARENT for scalars — M-VEC routes the bare + through it, so an
# int,int ∔ has to equal an int,int +, bit for bit.  D never parks a or b in
# 32-bit scratch, so -1 stays -1: had it, @ would zero-extend to 4294967295 and
# this would print 4294967300 rather than 4.
[ "$(printf '%s' '0 1- 5\vadd N E' | gc)" = "$(printf '%s' '0 1- 5+N E' | gc)" ] \
  && ok "∔ int,int is bit-identical to + (operands keep 64 bits)" || no "vadd width"
[ "$(printf '%s' '4R4R\vmul S N E' | gc)" = "14" ] && ok "⨰ list,list (via Z: dot product)" || no "vmul list,list"
[ "$(printf '%s' '5R10\vadd Q E'   | gc)" = "10 11 12 13 14 " ] && ok "∔ list,int (via K)" || no "vadd list,int"
[ "$(printf '%s' '3 5R\vadd S N E' | gc)" = "25" ] && ok "∔ int,list (via G)" || no "vadd int,list"
# K and G are separate words because fn need not commute: 10 ∸ ⍳3, not ⍳3 ∸ 10.
[ "$(printf '%s' '10 3R\vsub Q E'  | gc)" = "10 9 8 " ]   && ok "∸ int,list keeps the operand order" || no "vsub int,list"
[ "$(printf '%s' '5R2\vmin Q E'    | gc)" = "0 1 2 2 2 " ] && ok "⩍ list,int" || no "vmin list,int"
[ "$(printf '%s' '1 3R\vmax Q E'   | gc)" = "1 1 2 " ]     && ok "⩌ int,list" || no "vmax int,list"
[ "$(printf '%s' '0R 5\vadd L N E' | gc)" = "0" ] && ok "∔ over the empty list (K is total)" || no "empty vadd K"
[ "$(printf '%s' '5 0R\vadd L N E' | gc)" = "0" ] && ok "∔ over the empty list (G is total)" || no "empty vadd G"
# Nesting: h x = ∑(x ∔ ⍳2) = x + (x+1) = 2x+1, so ⍳3 maps to 1 3 5.  Proves D
# (and the G it dispatches to) survives being called from inside €'s own loop —
# every one of D/G/R/S restores the scratch € is holding.
[ "$(printf '%s' ':h2R\vadd S;3R\refh M Q E' | gc)" = "1 3 5 " ] \
  && ok "D/K/G re-enter safely inside map (h x = 2x+1)" || no "nested dispatch"
tools/golfc -j examples/polymorphic.golfj "$TMP/poly" 2>/dev/null
[ "$("$TMP/poly" 2>/dev/null)" = "$(printf '14\n25\n10 9 8 \n7')" ] \
  && ok "golfc examples/polymorphic.golfj" || no "polymorphic.golfj"
[ "$(oracle polymorphic)" = "$(printf '14\n25\n10 9 8 \n7')" ] \
  && ok "oracle: polymorphic.golfj behaves identically" || no "oracle polymorphic.golfj"

# @@ W2-CHAIN @@
echo "Tacit combinators (M-CHAIN): ∘ compose ⇉ pipeline ⑂ fork — quotations built at runtime"
# ∘ writes a 39-byte thunk [prologue][mov rax,f; call rax][mov rax,g; call rax]
# [epilogue] into the code arena and returns its address, so ⍎ calls it like any
# compiled word.  d = ⊗ double, i = ⊕ increment; (d ∘ i)(5) = i(d 5) = 11.
[ "$(printf '%s' ':d\dbl;:i\inc;5\refd\refi\comp\exec N E' | gc)" = "11" ] \
  && ok "compose (′d ∘ ′i applied to 5)" || no "compose"
# W12-O2: the thunk is an A block on the (RWX) list heap.  Its address is
# UNTAGGED, so a composed quotation still classifies as an int (T = 1), never
# as a list, and it lies inside [heap base, base+span).
[ "$(printf '%s' ':d\dbl;:i\inc;\refd\refi\comp T N E' | gc)" = "1" ] \
  && ok "a composed quotation is an int (an untagged address)" || no "compose is an int"
[ "$(printf '%s' ':d\dbl;:i\inc;\refd\refi\comp 5177396@\rsub 5177400@\rlt1\radd N E' | gc)" = "0" ] \
  && ok "a composed quotation lies on the list heap (W12-O2)" || no "compose on the heap"
[ "$(printf '%s' ':d\dbl;:i\inc;5\refd\refi\comp\refd\comp\exec N E' | gc)" = "22" ] \
  && ok "compose of a composed quotation: d(i(d 5))" || no "compose of compose"
[ "$(printf '%s' ':d\dbl;:i\inc;:c\refd\refi\comp\exec;5R\refcMQE' | gc)" = "1 3 5 7 9 " ] \
  && ok "compose inside map (a fresh thunk per element, 2x+1)" || no "compose in map"
# ⑂ fork: the APL/J train.  mean = ÷(∑, ≢); ∑(0..4)=10, ≢=5, 10÷5=2.
[ "$(printf '%s' '5R\refS\refL\ref\sdv\fork N E' | gc)" = "2" ] \
  && ok "fork: mean of range(5) = ÷(∑, ≢)" || no "fork mean"
[ "$(printf '%s' ':e\refS\refL\ref\sdv\fork;5R\refe\exec N E' | gc)" = "2" ] \
  && ok "fork reached through an extra ⍎ indirection" || no "fork via exec"
# fork inside map: f and g are looping words, so this only works if every frame
# nests.  means of [0,1] and [0,1,2,3] are 1÷2=0 and 6÷4=1.
# The three hand-built lists below spell out the cell layout, so W4A restrided
# them: cells are 8 bytes and are written with ⊛ (\store), not 4 and !.
[ "$(printf '%s' ':m\refS\refL\ref\sdv\fork;3A 2&\store2R&8\radd\store4R&16\radd\store\refmMQE' | gc)" = "0 1 " ] \
  && ok "fork inside map (nested scratch frames)" || no "fork in map"
# ⇉ pipeline over a hand-built quotation list [′d, ′i]: 3 cells = len + 2 addrs.
[ "$(printf '%s' ':d\dbl;:i\inc;5 3A 2&\store\refd&8\radd\store\refi&16\radd\store\pipe N E' | gc)" = "11" ] \
  && ok "pipeline: 5 threaded through [′d, ′i]" || no "pipeline"
[ "$(printf '%s' '5 1A 0&\store\pipe N E' | gc)" = "5" ] \
  && ok "pipeline over an empty quotation list is the identity" || no "empty pipeline"
# Until W12-O2 the thunks lived in a fixed 64 KB arena at 0x4D0000 that held
# exactly 1680 of them (the 1681st was "compose arena exhausted", exit 1, rather
# than an overrun into the →x bank).  Now each thunk is an A block, so there is
# no cap: 100000 live composes fit, and the canary variable is intact.
arena(){ cat "$TMP/pre.gb" <(python3 tools/codepage.py encode) | "$TMP/golf2" \
           > "$TMP/ar" 2>/dev/null; chmod +x "$TMP/ar"
         "$TMP/ar" >"$TMP/ar.out" 2>"$TMP/ar.err"; echo "$?"; }
compose_n(){ printf ':d\\dbl;:i\\inc;1234\\setv 0{\\refd\\refi\\comp_ 1\\radd"%s\\rlt1\\radd}_ \\getv N E' "$1"; }
[ "$(compose_n 1681 | arena)" = "0" ] && [ "$(cat "$TMP/ar.out")" = "1234" ] \
  && ok "1681 composes, the old cap plus one, run (W12-O2)" || no "compose 1681"
[ "$(compose_n 100000 | arena)" = "0" ] && [ "$(cat "$TMP/ar.out")" = "1234" ] \
  && ok "100000 live composes fit, and the canary is intact" || no "compose 100000"
[ ! -s "$TMP/ar.err" ] && ok "... with nothing written to fd 2" || no "compose 100000 stderr"
# brk memory is R+W but not executable by default.  W12-O2 mprotected the heap
# RWX so thunks could live there; W13-H made closures data and dropped that, so
# heap bytes are data again.  A bare 0xC3 (`ret`) on the heap, made the flush
# hook (called at the end of the program), faults instead of returning; ⍎ no
# longer jumps to heap addresses at all (it takes them for closure records).
[ "$(printf '%s' '1\alloc\seth 195\geth, \geth?N E' | gc)" = "195" ] \
  && ok "a heap byte written through the allocator reads back" || no "heap rw"
[ "$(printf '%s' '1\alloc\seth 195\geth, \geth 5179792\store' | arena)" = "139" ] \
  && ok "... and jumping to it faults: the heap is not executable (W13-H; W12-O2 made it RWX)" || no "heap x"
[ "$(printf '%s' '3000000\range_ 1\alloc\seth 195\geth, \geth 5179792\store' | arena)" = "139" ] \
  && ok "... nor is memory the heap grew into after startup" || no "heap x grown"
tools/golfc -j examples/chain.golfj "$TMP/chain" 2>/dev/null
[ "$("$TMP/chain" 2>/dev/null)" = "$(printf '11\n2\n11')" ] && ok "golfc examples/chain.golfj" || no "chain.golfj"
[ "$(oracle chain)" = "$(printf '11\n2\n11')" ] \
  && ok "oracle: chain.golfj behaves identically" || no "oracle chain.golfj"
# @@ W3-VEC @@
echo "Implicit vectorization (M-VEC): the bare + - * ⌈ ⌊ dispatch on shape"
# Each of the five now compiles to [cmp qword [hook],0; je scalar; (a|b) <u heap
# base ? scalar : call [hook]; scalar]. The hook cells (0x4F0100 + 8*op byte) are
# BSS, and the prelude's last line installs ∔ ∸ ⨰ ⩌ ⩍ into them — so a program
# with the prelude vectorizes, and the compiler binary (which never runs one)
# keeps its cells zero and stays byte-for-byte scalar. Hence the fixpoint above.
[ "$(printf '%s' '4R3+QE'      | gc)" = "3 4 5 6 " ]   && ok "+ list,int  (broadcast via K)"     || no "vec + list,int"
[ "$(printf '%s' '10 4R-QE'    | gc)" = "10 9 8 7 " ]  && ok "- int,list  (broadcast via G, order kept)" || no "vec - int,list"
[ "$(printf '%s' '4R4R*SNE'    | gc)" = "14" ]         && ok "* list,list (dot product via Z)"   || no "vec * list,list"
[ "$(printf '%s' '4R4R+SNE'    | gc)" = "12" ]         && ok "+ list,list (elementwise via Z)"   || no "vec + list,list"
[ "$(printf '%s' '5R 2\max QE' | gc)" = "2 2 2 3 4 " ] && ok "⌈ list,int  (broadcast max)"       || no "vec max list,int"
[ "$(printf '%s' '5R 2\min QE' | gc)" = "0 1 2 2 2 " ] && ok "⌊ list,int  (broadcast min)"       || no "vec min list,int"
[ "$(printf '%s' '3 4+NE'      | gc)" = "7" ]          && ok "+ int,int   (unchanged)"           || no "vec + int,int"
[ "$(printf '%s' '0R3+LNE'     | gc)" = "0" ]          && ok "+ over the empty list"             || no "vec + empty"
# Filter safety. The template's (a|b) <u heap-base test is CONSERVATIVE, never
# authoritative: `<` yields -1, which looks like a huge address and does reach
# the hook — D then re-tests both operands exactly and applies the raw scalar
# add, so -1 + 1 is 0 and not a wild memory access.
[ "$(printf '%s' ':c3 4<1+;cNE' | gc)" = "0" ] \
  && ok "a -1 flag reaches the hook and falls back to the scalar op" || no "vec flag safety"
# Without the prelude nothing installs a hook, so the check falls straight
# through to the untouched v1 template.
[ "$(printf '%s' '4 3+48+)' | atom)" = "7" ] \
  && ok "no prelude: bare + is still exactly the scalar op" || no "vec scalar preservation"
# h x = ∑(x + ⍳2) = 2x+1: the dispatch happens inside a mapped word, so D/G/R/S
# all have to nest (each saves its own scratch frame).
[ "$(printf '%s' ':h2R+S;3R\refhMQE' | gc)" = "1 3 5 " ] \
  && ok "bare + broadcasting inside a mapped word (h x = 2x+1)" || no "vec inside map"
# Differential: boot/golfref.py emits the same polymorphic templates as golf2.
gref(){ cat <(python3 tools/codepage.py encode < lib/prelude.golfj) \
            <(python3 tools/codepage.py encode) | python3 boot/golfref.py > "$TMP/ovec" 2>/dev/null \
          && chmod +x "$TMP/ovec" && "$TMP/ovec" 2>/dev/null; }
[ "$(printf '%s' '4R3+QE 4R4R*SNE' | gref)" = "$(printf '%s' '4R3+QE 4R4R*SNE' | gc)" ] \
  && ok "oracle: the bare ops vectorize identically" || no "oracle vec"

# @@ W4-CELLS @@
echo "64-bit list cells (M4): negatives survive storage; N prints signed"
# N grew a sign check, so a negative prints as -n instead of its u64 image.
# Before W4A this printed 18446744073709551611.
[ "$(printf '%s' '0 5-NE' | gc)" = "-5" ] && ok "N prints a negative signed" || no "signed print"
# THE core proof of the widening: m x = x-2 maps ⍳5 to [-2 -1 0 1 2], and every
# one of those goes through a heap cell.  With 4-byte cells the two negatives
# came back as 4294967294 / 4294967295.
[ "$(printf '%s' ':m2\rsub;5R\refmMQE' | gc)" = "-2 -1 0 1 2 " ] \
  && ok "negative elements survive a list round trip (8-byte cells)" || no "negative elements"
# The parked-broadcast-scalar fix: K/G stash the scalar in s7, which used to be a
# 32-bit cell, so -3 came back as 4294967293 (and the last sum wrapped to 0).
[ "$(printf '%s' '0 3-4R+QE' | gc)" = "-3 -2 -1 0 " ] \
  && ok "a negative broadcast scalar keeps 64 bits through K/G" || no "broadcast scalar width"
# S's accumulator is a 64-bit scratch cell now, so a sum that crosses zero works.
[ "$(printf '%s' ':m2\rsub;5R\refmMSNE' | gc)" = "0" ] \
  && ok "sum crossing zero (-2-1+0+1+2)" || no "sum crossing zero"
# Regressions through the widened cells: M-VEC broadcast, an M-CHAIN fork, and a
# mapped word that itself loops (spill frames are 64 bytes now, 4096 deep since W10-C).
[ "$(printf '%s' '4R3+QE' | gc)" = "3 4 5 6 " ] \
  && ok "regression: M-VEC broadcast through widened cells" || no "widened vec broadcast"
[ "$(printf '%s' '5R\refS\refL\ref\sdv\fork NE' | gc)" = "2" ] \
  && ok "regression: fork mean through widened cells" || no "widened fork"
[ "$(printf '%s' ':g3RS;5R\refgMQE' | gc)" = "3 3 3 3 3 " ] \
  && ok "regression: nested HOF at 64-byte spill frames" || no "widened nested HOF"

# @@ W6-LIT @@
# W6A ------------------------------------------------------------------------
echo "Big literals (M4): a constant wider than 32 bits"
# `push imm32` SIGN-EXTENDS, so 0..2^31-1 was every constant a GOLF program could
# name: 4294967296 arrived as -4294967296 and 2147483648 as -2147483648.  The
# compiler's `W` word (self/golf2.golfj) now tests `v >> 31` and emits
# `mov rax, <imm64>; push rax` — 11 bytes instead of 5 — when the value needs it.
[ "$(printf '%s' '4294967296 N E'      | gc)" = "4294967296" ] \
  && ok "2^32 (the first value push imm32 cannot carry)" || no "big literal 2^32"
[ "$(printf '%s' '2147483648 N E'      | gc)" = "2147483648" ] \
  && ok "2^31 (fits 32 bits, but push imm32 would negate it)" || no "big literal 2^31"
[ "$(printf '%s' '2147483647 N E'      | gc)" = "2147483647" ] \
  && ok "2^31-1 (the largest literal that still fits imm32)" || no "boundary 2^31-1"
[ "$(printf '%s' '4294967295 1+N E'    | gc)" = "4294967296" ] \
  && ok "carrying across the 32-bit boundary at run time" || no "carry over 2^32"
[ "$(printf '%s' '9007199254740991 N E'| gc)" = "9007199254740991" ] \
  && ok "2^53-1 (well past anything 32 bits can hold)" || no "big literal 2^53"
[ "$(printf '%s' ':b4294967296;b N E'  | gc)" = "4294967296" ] \
  && ok "a big literal inside a user word" || no "big literal in a word"
[ "$(printf '%s' '4294967296 4294967296+N E' | gc)" = "8589934592" ] \
  && ok "two big literals through the polymorphic + (both re-test as ints)" || no "big literal arithmetic"
# The prelude is not involved: the emitter is the compiler's, so it works bare.
[ "$(printf '%s' '4294967296 32\shr48+)' | atom)" = "1" ] \
  && ok "no prelude: the high dword of 2^32 is 1" || no "bare big literal"
# The ENCODING itself, not just the value — a literal that fitted before must
# still compile to exactly the five bytes it always did, or every compiled
# program on the ladder would shift.  `)` follows each literal (since W11-1C its
# template opens with the flush-hook load, 48 8b 04 25 ...; it was 6a 01 58).
w6alit(){ printf '%s' "$1" | "$TMP/golf2" 2>/dev/null | od -An -tx1 -v | tr -d ' \n'; }
case "$(w6alit '5)')" in
  *6805000000488b0425*) ok "5 is still push imm32 (68 05 00 00 00)";;
  *)                no "small literal encoding changed";; esac
case "$(w6alit '2147483647)')" in
  *68ffffff7f488b0425*) ok "2^31-1 is still push imm32 (68 ff ff ff 7f)";;
  *)                no "2^31-1 encoding";; esac
case "$(w6alit '2147483648)')" in
  *48b8000000800000000050488b0425*) ok "2^31 switches to mov rax,imm64; push rax";;
  *)                            no "2^31 encoding";; esac
case "$(w6alit '4294967296)')" in
  *48b8000000000100000050488b0425*) ok "2^32 as mov rax,imm64; push rax";;
  *)                            no "2^32 encoding";; esac
# Differential: the encodings are the whole point here, so boot/golfref.py has to
# agree byte for byte, not merely behave the same.
printf '%s' '4294967296 5 2147483648 1099511627775 0)' > "$TMP/w6alit.src"
"$TMP/golf2" < "$TMP/w6alit.src" > "$TMP/w6alit.g2" 2>/dev/null
python3 boot/golfref.py < "$TMP/w6alit.src" > "$TMP/w6alit.ref" 2>/dev/null
cmp -s "$TMP/w6alit.g2" "$TMP/w6alit.ref" \
  && ok "oracle: identical bytes for a program of mixed-width literals" || no "oracle big-literal bytes"
W6ABIG=$(printf '4294967296\n2147483648\n4294967296\n1099511627775\n86400\n43200000000000')
tools/golfc -j examples/bignum.golfj "$TMP/bignum" 2>/dev/null
[ "$("$TMP/bignum" 2>/dev/null)" = "$W6ABIG" ] && ok "golfc examples/bignum.golfj" || no "bignum.golfj"
[ "$(oracle bignum)" = "$W6ABIG" ] \
  && ok "oracle: bignum.golfj behaves identically" || no "oracle bignum.golfj"
# @@ W6-MEM @@
# W6B --------------------------------------------------------------- M-MEM ---
echo "Growable heap (M-MEM): ⌸ brk, the list heap is the kernel's, not a BSS hole"
# The atom on its own, no prelude: brk(0) reads the break, brk(a) moves it and
# reports the break in effect afterwards.
[ "$(printf '%s' '0 0\brk\rlt1\radd48+)' | atom)" = "0" ] \
  && ok "⌸ brk(0) returns a non-zero program break" || no "brk read"
[ "$(printf '%s' '0\brk 4096\radd\brk 0\brk\rsub1\radd48+)' | atom)" = "1" ] \
  && ok "⌸ brk(p+4096) moves the break and reports the new one" || no "brk grow"
# p_memsz shrank from 0x800000 to 0x200000, so the BSS ends at 0x600000 and the
# return stack starts there instead of at 0xC00000.  Everything above is heap.
[ "$(printf '%s' '0\brk 6291456\rlt1\radd48+)' | atom)" = "1" ] \
  && ok "the break starts above the shrunken BSS (0x600000)" || no "brk above bss"
# The prelude's init publishes what the kernel gave into A's base/span cells.
# The base is ASLR-shifted (observed anywhere from ~0x1C00000 to ~0x3B000000),
# so only its relation to the static image is assertable — never its value.
# W9-2A/M-TAG2: a list VALUE is addr | 0x7FFF<<48 (W11-1A; 2^48 before), so the address is masked out with
# (v<<16)>>16 before it is compared against the window.
[ "$(printf '%s' '0 5177400@\rlt1\radd N E' | gc)" = "0" ] \
  && ok "heap span cell is non-zero (brk handed back the initial chunk)" || no "brk heap span"
[ "$(printf '%s' '5⍳16\shl16> 5177396@\rsub 5177400@\rlt1\radd N E' | gc)" = "0" ] \
  && ok "a fresh list lands inside [base, base+span)" || no "list inside bounds"
# Nothing that is not a list may fall inside the moved window: the M-CHAIN thunk
# arena, a word address and a -1 flag all still classify as ints.
[ "$(printf '%s' '5⍳T N E' | gc)"      = "0" ] && ok "T: a brk-heap address is a list" || no "brk T list"
[ "$(printf '%s' '5046272 T N E' | gc)" = "1" ] \
  && ok "T: the 0x4D0000 thunk arena is still outside the heap" || no "brk T arena"
[ "$(printf '%s' ':d\dbl;\refd T N E' | gc)" = "1" ] \
  && ok "T: a word address is still outside the heap" || no "brk T word"
# The milestone itself.  The old static heap was 7,340,032 bytes between
# 0x500000 and the return stack, so a list of 917,504 cells or more walked off
# the end and segfaulted; 200000⍳ (1.6 MB) fitted even then, 2000000⍳ (16 MB)
# never could.  Both are one A call, so the break moves exactly once each.
[ "$(printf '%s' '200000⍳≢ṄE'  | gc)" = "200000" ]  \
  && ok "200000⍳ — a 1.6 MB list"  || no "200000 range"
[ "$(printf '%s' '2000000⍳≢ṄE' | gc)" = "2000000" ] \
  && ok "2000000⍳ — a 16 MB list, twice the whole old BSS" || no "2000000 range"
[ "$(printf '%s' '2000000⍳1999999⊇ṄE' | gc)" = "1999999" ] \
  && ok "the last cell of a 16 MB list is intact" || no "big index"
[ "$(printf '%s' '917504⍳≢ṄE'  | gc)" = "917504" ]  \
  && ok "917504⍳ — the exact size that overran the old static heap" || no "917504 range"
# A big map: a second list of the same size, so the heap grows a second time.
[ "$(printf '%s' ':d\dbl;1000000⍳\refdM 999999⊇ṄE' | gc)" = "1999998" ] \
  && ok "map over 1,000,000 elements (two 8 MB lists live at once)" || no "big map"
# Growth must keep the span covering lists allocated BEFORE it, or the older one
# would stop classifying as a list the moment the heap moved.
[ "$(printf '%s' '300000⍳→a300000⍳_←a 299999⊇ṄE' | gc)" = "299999" ] \
  && ok "an older list survives a heap growth" || no "span after growth"
[ "$(printf '%s' '300000⍳→a300000⍳_←a T N E' | gc)" = "0" ] \
  && ok "T still classifies an older list after the span grew" || no "T after growth"
[ "$(printf '%s' '200000⍳→a200000⍳_←a 3+ 199999⊇ṄE' | gc)" = "200002" ] \
  && ok "M-VEC broadcast over a big list across a growth" || no "big vec broadcast"
# The other side of the shrink: the return stack starts at the BSS top, so it
# moved from 0xC00000 to 0x600000 and now has 0x600000-0x4F1000 = 1.08 MB, i.e.
# ~138k frames, entirely to itself — where before it shared 7 MB with the heap
# and lost a frame for every 8 bytes allocated.  r recurses n+1 deep.
[ "$(printf '%s' ':r"[^]\dec r;50000 r N E' | gc)" = "0" ] \
  && ok "50,000-deep recursion on the relocated return stack" || no "return stack depth"
tools/golfc -j examples/bigheap.golfj "$TMP/big" 2>/dev/null
[ "$("$TMP/big" 2>/dev/null)" = "$(printf '1000000\n1999998\n999999')" ] \
  && ok "golfc examples/bigheap.golfj" || no "bigheap.golfj"
[ "$(oracle bigheap)" = "$(printf '1000000\n1999998\n999999')" ] \
  && ok "oracle: bigheap.golfj behaves identically" || no "oracle bigheap.golfj"
# W6B ----------------------------------------------------------------------
# @@ W7-DOCS @@
# W7A ------------------------------------------------------ doc assertions ---
# The prose is part of the build.  Every number quoted in ../README.md,
# DESIGN.md and REGISTRY.md is pulled back out with grep/sed here and compared
# against the artifact it describes, so a doc that drifts fails loudly instead
# of lying quietly.  The keys are distinctive phrases the docs were written to
# carry, and w7num/w7hex refuse a key that does not match EXACTLY ONE line — so
# deleting or duplicating a row is caught too, not just editing its number.
echo "Docs match reality (W7A): README/DESIGN/REGISTRY numbers vs the artifacts"
W7README="$EXP/../README.md"
w7num(){ # w7num <file> <unique key> -> that line's **bold** integer
  local n; n=$(grep -cF "$2" "$1" 2>/dev/null)
  [ "$n" = 1 ] || { printf 'KEY-MATCHED-%s-LINES' "${n:-0}"; return; }
  grep -F "$2" "$1" | grep -oE '\*\*[0-9]+\*\*' | head -1 | tr -d '*'
}
w7hex(){ # w7hex <file> <unique key> -> that line's **bold** hex constant
  local n; n=$(grep -cF "$2" "$1" 2>/dev/null)
  [ "$n" = 1 ] || { printf 'KEY-MATCHED-%s-LINES' "${n:-0}"; return; }
  grep -F "$2" "$1" | grep -oE '\*\*0x[0-9A-Fa-f]+\*\*' | head -1 | tr -d '*'
}
# The machine side of every comparison, computed once.
python3 - > "$TMP/w7a.facts" <<'PY'
import sys
sys.path.insert(0, "tools")
import mkblob2, codepage
alloc  = {b for b, *_ in mkblob2.ATOMS}
alloc |= {(x[0] if isinstance(x[0], int) else ord(x[0])) for x in codepage.LIB}
alloc |= {x[0] for x in codepage.COMPILER}
hi = [b for b in alloc if b >= 0x91]
print("atoms",  len(mkblob2.ATOMS))
print("blob",   len(mkblob2.build_blob2()))
print("memsz",  hex(mkblob2.MEMSZ))
print("rstack", hex(mkblob2.RSTACK_TOP))
print("rsdec",  mkblob2.RSTACK_TOP)
# The return stack runs from RSTACK_TOP down to the top of the W9-2C guard page
# (RSTACK_FLOOR, one page above the 0x4F bank), 8 bytes a frame; the docs quote
# it in thousands.
print("frames", (mkblob2.RSTACK_TOP - mkblob2.RSTACK_FLOOR) // 8 // 1000)
print("hiused", len(hi))
print("hifree", 111 - len(hi))
PY
w7fact(){ awk -v k="$1" '$1==k{print $2}' "$TMP/w7a.facts"; }
# Op bytes of a glyph program: encode drops the #-comments, and neither capstone
# holds a significant space, so stripping layout whitespace leaves the ops.
w7ops(){ python3 tools/codepage.py encode < "$1" | tr -d '[:space:]' | wc -c | tr -d ' '; }

W7ATOMS=$(w7fact atoms)
W7RA=$(sed -n 's/.*\*\*\([0-9][0-9]*\) operator atoms\*\*.*/\1/p' "$W7README" | head -1)
[ "$W7RA" = "$W7ATOMS" ] \
  && ok "README.md quotes $W7ATOMS operator atoms = len(mkblob2.ATOMS)" \
  || no "README.md atom count is '$W7RA', mkblob2.ATOMS has $W7ATOMS"
[ "$(w7num DESIGN.md 'operator atoms in')" = "$W7ATOMS" ] \
  && ok "DESIGN.md quotes $W7ATOMS operator atoms = len(mkblob2.ATOMS)" \
  || no "DESIGN.md atom count is '$(w7num DESIGN.md 'operator atoms in')', not $W7ATOMS"

# Self-referential: this suite's assertion total is the number of its own
# ok-call sites (one per assertion; the `case` blocks put theirs on the ok
# branch), which is what the final "Result:" line prints when nothing fails.
W7SITES=$(grep -oE 'ok +"' test/run2.sh | wc -l | tr -d ' ')
W7RT=$(sed -n 's/.*\*\*\([0-9][0-9]*\) assertions green\*\*.*/\1/p' "$W7README" | head -1)
[ "$W7RT" = "$W7SITES" ] \
  && ok "README.md quotes $W7SITES assertions = this suite's own total" \
  || no "README.md claims '$W7RT' assertions, run2.sh has $W7SITES"
[ "$(w7num DESIGN.md 'assertions in the run2 suite')" = "$W7SITES" ] \
  && ok "DESIGN.md quotes $W7SITES assertions = this suite's own total" \
  || no "DESIGN.md run2 count is '$(w7num DESIGN.md 'assertions in the run2 suite')', not $W7SITES"
# selfcheck.sh loops over its example list, so its total is a runtime fact: ask
# it.  It is a fraction of a second and writes nothing into the repo.
W7SC=$(bash test/selfcheck.sh 2>/dev/null | sed -n 's/^Result: \([0-9]*\) passed, \([0-9]*\) failed$/\1 \2/p')
[ "$W7SC" = "$(w7num DESIGN.md 'assertions in the selfcheck suite') 0" ] \
  && ok "DESIGN.md quotes test/selfcheck.sh's real total (${W7SC% *} passed, 0 failed)" \
  || no "DESIGN.md selfcheck count vs actual: '$(w7num DESIGN.md 'assertions in the selfcheck suite') 0' vs '$W7SC'"
# Same for the M-TOOL differential suite.  It is the slowest of the three (it
# compiles five GOLF programs and walks the ladder twice), which is why it is
# asked for its total rather than having it counted statically — and why this is
# the only place run2.sh pays for it.
W7GT=$(bash test/gtools.sh 2>/dev/null | sed -n 's/^Result: \([0-9]*\) passed, \([0-9]*\) failed$/\1 \2/p')
[ "$W7GT" = "$(w7num DESIGN.md 'assertions in the gtools differential suite') 0" ] \
  && ok "DESIGN.md quotes test/gtools.sh's real total (${W7GT% *} passed, 0 failed)" \
  || no "DESIGN.md gtools count vs actual: '$(w7num DESIGN.md 'assertions in the gtools differential suite') 0' vs '$W7GT'"

[ "$(w7num DESIGN.md 'the generated bootstrap seed')" = "$(wc -c < self/seed.golf)" ] \
  && ok "DESIGN.md's self/seed.golf size matches wc -c ($(wc -c < self/seed.golf) bytes)" \
  || no "DESIGN.md seed size '$(w7num DESIGN.md 'the generated bootstrap seed')' vs $(wc -c < self/seed.golf)"
[ "$(w7num DESIGN.md 'the generated v2 compiler')" = "$(wc -c < self/golf2.golf)" ] \
  && ok "DESIGN.md's self/golf2.golf size matches wc -c ($(wc -c < self/golf2.golf) bytes)" \
  || no "DESIGN.md golf2 size '$(w7num DESIGN.md 'the generated v2 compiler')' vs $(wc -c < self/golf2.golf)"
[ "$(w7num DESIGN.md 'the template blob itself')" = "$(w7fact blob)" ] \
  && ok "DESIGN.md's template-blob size matches build_blob2() ($(w7fact blob) bytes)" \
  || no "DESIGN.md blob size '$(w7num DESIGN.md 'the template blob itself')' vs $(w7fact blob)"

[ "$(w7num DESIGN.md 'the capstone, in op bytes')" = "$(w7ops examples/capstone.golfj)" ] \
  && ok "DESIGN.md's capstone size matches the encoded file ($(w7ops examples/capstone.golfj) op bytes)" \
  || no "DESIGN.md capstone '$(w7num DESIGN.md 'the capstone, in op bytes')' vs $(w7ops examples/capstone.golfj)"
[ "$(w7num DESIGN.md 'the legacy capstone, in op bytes')" = "$(w7ops examples/legacy_capstone.golfj)" ] \
  && ok "DESIGN.md's legacy-capstone size matches the encoded file ($(w7ops examples/legacy_capstone.golfj) op bytes)" \
  || no "DESIGN.md legacy capstone '$(w7num DESIGN.md 'the legacy capstone, in op bytes')' vs $(w7ops examples/legacy_capstone.golfj)"

# M-MEM's two numbers are one number: p_memsz and the return-stack top move
# together (mkblob2 derives RSTACK_TOP from MEMSZ), and REGISTRY.md §3 spells
# the top in both hex and decimal, so check the row's two columns against it.
[ "$(w7hex DESIGN.md 'the v2 p_memsz')" = "$(w7fact memsz)" ] \
  && ok "DESIGN.md's p_memsz matches mkblob2.MEMSZ ($(w7fact memsz))" \
  || no "DESIGN.md p_memsz '$(w7hex DESIGN.md 'the v2 p_memsz')' vs $(w7fact memsz)"
W7REG=$(awk -F'|' '/mkblob2.RSTACK_TOP/{gsub(/[ `]/,"",$2); gsub(/[ `]/,"",$3); print $2"/"$3; exit}' REGISTRY.md)
[ "$(w7hex DESIGN.md 'the return-stack top address')" = "$(w7fact rstack)" ] \
  && [ "$W7REG" = "$(w7fact rstack)/$(w7fact rsdec)" ] \
  && ok "DESIGN.md and REGISTRY.md §3 both give the return-stack top as $(w7fact rstack) / $(w7fact rsdec)" \
  || no "return-stack top: DESIGN '$(w7hex DESIGN.md 'the return-stack top address')', REGISTRY '$W7REG', real $(w7fact rstack)/$(w7fact rsdec)"
[ "$(w7num DESIGN.md 'clean return-stack frames')" = "$(w7fact frames)" ] \
  && ok "DESIGN.md's ~$(w7fact frames)k return-stack frames matches the measured span" \
  || no "DESIGN.md frame count '$(w7num DESIGN.md 'clean return-stack frames')' vs $(w7fact frames)"

# M-MEM deleted the fixed heap base and the 0xC00000 stack top: no memory-map
# row may resurrect either, and nothing in §1.2 may still be unshipped.
W7STALE=$(grep -cE '^\| `0x500000`|^\| `0xC00000`|shipping in wave' REGISTRY.md)
[ "$W7STALE" = "0" ] \
  && ok "REGISTRY.md has no fixed-heap-base row, no 0xC00000 row, no unshipped status" \
  || no "REGISTRY.md still carries $W7STALE stale row(s) (0x500000 / 0xC00000 / 'shipping in wave')"
[ "$(grep -F 'are now spent, leaving' REGISTRY.md | grep -oE '\*\*[0-9]+\*\*' | tr -d '*' | tr '\n' '/')" \
    = "$(w7fact hiused)/$(w7fact hifree)/" ] \
  && ok "REGISTRY.md §1: $(w7fact hiused) high op bytes spent, $(w7fact hifree) free — matches the tables" \
  || no "REGISTRY.md high-byte budget is stale (real: $(w7fact hiused) spent, $(w7fact hifree) free)"

# The README quotes programs, not just numbers.  Both halves are pinned: the
# bare spellings are the ones examples/capstone.golfj carries, the long ones are
# examples/legacy_capstone.golfj's — and then both are RUN, and must print what
# the README says they print.
W7PIN=0
for s in '4⍳4⍳*∑' '3→k“Hello“U←k+J'; do
  grep -qF "$s" "$W7README" && grep -qF "$s" examples/capstone.golfj || W7PIN=1
done
for s in '4⍳4⍳′*⊞∑' '3→k:f←k+;“Hello“U′f€J'; do
  grep -qF "$s" "$W7README" && grep -qF "$s" examples/legacy_capstone.golfj || W7PIN=1
done
[ "$W7PIN" = 0 ] \
  && ok "README.md's spellings are verbatim the ones capstone/legacy_capstone pin" \
  || no "a README spelling is not in the example that pins it"
W7DOCOUT=$(printf '%s' '5⍳′²€∑Ṅ␤4⍳4⍳*∑Ṅ␤4⍳3+⍕␤“Hello“U1+J␤3→k“Hello“U←k+J␤5⍳′∑′≢′÷⑂Ṅ␤100⍳∑Ṅ␤' | gc)
[ "$W7DOCOUT" = "$(printf '30\n14\n3 4 5 6 \nIfmmp\nKhoor\n2\n4950')" ] \
  && ok "every bare one-liner quoted in README.md prints what README.md claims" \
  || no "a README one-liner printed something else: $W7DOCOUT"
W7LEGOUT=$(printf '%s' '4⍳4⍳′*⊞∑Ṅ␤“Hello“U′⊕€J␤3→k:f←k+;“Hello“U′f€J␤' | gc)
[ "$W7LEGOUT" = "$(printf '14\nIfmmp\nKhoor')" ] \
  && ok "every long-form one-liner quoted in README.md still prints the same" \
  || no "a README long-form one-liner printed something else: $W7LEGOUT"
# W7A -------------------------------------------------------------------------

# Wave 8 (M-TOOL) anchors.  Unlike the waves above, several of these run in
# parallel, so they are spaced out: git merges two inserts cleanly only when the
# hunks do not share context lines.  Add tests directly under your own anchor and
# leave the blank lines around the others alone.

# @@ W8-SYS @@
echo "Raw syscalls (M-TOOL): ⎈ sys — a1 a2 a3 num ⎈ -> result"
# Before this op GOLF's entire I/O surface was `(` and `)`: one byte from fd 0,
# one byte to fd 1. ⎈ pops rax, rdx, rsi, rdi in that order, so a call reads
# left-to-right in argument order and unused arguments are simply pushed as 0.
# A “…“ literal pushes the address of its 4-byte length field, so its text
# starts at addr+4 and its length is `@` of the address — hence →s / ←s here
# rather than a hand-counted byte count.
[ "$(printf '%s' '“hello from sys“→s 1←s4\radd←s@1\sys_' | atom)" = "hello from sys" ] \
  && ok "⎈ write(1, buf, n) — the first syscall GOLF can spell" || no "sys write"
# The kernel's return value is pushed back unchanged: write returns the count.
[ "$(printf '%s' '“hello from sys“→s 1←s4\radd←s@1\sys N E' | gc)" = "hello from sys14" ] \
  && ok "⎈ pushes the kernel's return value (write -> 14)" || no "sys write count"
# ...and a NEGATIVE ERRNO on failure — the raw kernel convention, not libc's
# -1-plus-errno. close() of a never-opened fd is EBADF on every kernel, whatever
# RLIMIT_NOFILE happens to be, so -9 is stable.
[ "$(printf '%s' '999999 0 0 3\sys N E' | gc)" = "-9" ] \
  && ok "⎈ returns a negative errno (close of a bogus fd -> -EBADF)" || no "sys errno"
# read(0, buf, 4). The load segment is RWX, so the bytes of a “    “ literal are
# a perfectly legal scratch buffer. This one needs a stdin of its own: the
# helpers above hand theirs to the compiler, so it is already at EOF by the time
# the compiled program runs.
printf '%s' '“    “→s 0←s4\radd 4 0\sys N E ←s O E' \
  | python3 tools/codepage.py encode > "$TMP/sysrd.gb"
cat "$TMP/pre.gb" "$TMP/sysrd.gb" | "$TMP/golf2" > "$TMP/sysrd" 2>/dev/null && chmod +x "$TMP/sysrd"
[ "$(printf 'GOLF' | "$TMP/sysrd" 2>/dev/null)" = "$(printf '4\nGOLF')" ] \
  && ok "⎈ read(0, buf, 4) straight into a string literal's bytes" || no "sys read"
# exit(42): the one-argument shape, with 0 pushed for the two arguments the call
# does not use. This is what lets a GOLF tool fail a build.
printf '%s' '42 0 0 60\sys' | atom >/dev/null 2>&1
[ "$?" = 42 ] && ok "⎈ exit(42) — unused arguments are just 0" || no "sys exit"
# `syscall` clobbers rcx and r11 and nothing else GOLF depends on: no value is
# ever live in a register across ops, and rbp — the return-stack pointer — is
# untouched, so a word can syscall and still return to its caller.
[ "$(printf '%s' ':w“in a word“→s 1←s4\radd←s@1\sys_;w E 7 8+N E' | gc)" = "$(printf 'in a word\n15')" ] \
  && ok "⎈ inside a word: the return stack (rbp) survives the syscall" || no "sys in word"
# ⎈ is a pure template, so boot/golfref.py needed no edit — it builds its
# TEMPLATES from mkblob2.ATOMS. This is what proves the inheritance is real.
[ "$(printf '%s' '“hello from sys“→s 1←s4\radd←s@1\sys N E' | gref)" = "hello from sys14" ] \
  && ok "oracle: ⎈ auto-inherited from ATOMS, byte-identical behaviour" || no "oracle sys"

# @@ W8-ARGV @@
echo "argv (M-TOOL): STARTUP stashes the entry rsp at 0x4F0040, so argc/argv are reachable"
# The kernel enters the process with rsp pointing at argc (argv[i] at rsp+8+8*i),
# but GOLF uses rsp AS its data stack, so the very first push destroys it.
# STARTUP — tools/mkblob2.STARTUP2, the only code that runs before any push —
# now stashes it at 5177408 (0x4F0040, REGISTRY.md §3).  That cell holds a STACK
# address, far above 2^32 on Linux x86-64, so it and every argv[i] pointer it
# leads to must be read with the 64-bit ⊙ \fetch; the 32-bit @ would truncate.
# No prelude needed: the stash is in the program's own prologue.
[ "$(printf '%s' '5177408\fetch 2147483647\gt1+48+)' | atom)" = "0" ] \
  && ok "the entry rsp is above 2^31 (so @ would truncate it)" || no "entry rsp width"
# gc compiles to "$TMP/p" and runs it with no extra arguments, so argc is 1 and
# argv[0] is that absolute temp path — its first byte is '/' (47).
[ "$(printf '%s' '5177408\fetch\fetch N E' | gc)" = "1" ] \
  && ok "argc is 1 (5177408 ⊙ ⊙)" || no "argc"
[ "$(printf '%s' '5177408\fetch 8\radd\fetch?N E' | gc)" = "47" ] \
  && ok "argv[0] starts with '/' (5177408 ⊙ 8 ﹢ ⊙)" || no "argv[0] first byte"
# Walk argv[0] to its NUL.  The temp path's length is not fixed, but the harness
# always names the binary "p", so the byte before the NUL is.  The pointer stays
# on the data stack throughout: →x/←x is a 4-byte bank and would truncate it.
[ "$(printf '%s' '5177408\fetch 8\radd\fetch 0→n{"←n\radd?←n\inc→n 0\eq}←n\radd 2\rsub?)E' | gc)" = "p" ] \
  && ok "walking argv[0] to its NUL lands on the last byte" || no "argv[0] walk"
# Real arguments.  gc's exact pipeline, except that the compiled program is run
# with the helper's own arguments — gc cannot forward them, since every other
# case in this file wants a bare invocation.
garg(){ cat "$TMP/pre.gb" <(python3 tools/codepage.py encode) | "$TMP/golf2" > "$TMP/p" 2>/dev/null \
          && chmod +x "$TMP/p" && "$TMP/p" "$@"; }
[ "$(printf '%s' '5177408\fetch\fetch N E' | garg one two)" = "3" ] \
  && ok "argc counts the real arguments" || no "argc with arguments"
[ "$(printf '%s' '5177408\fetch 16\radd\fetch?)E' | garg one two)" = "o" ] \
  && ok "argv[1] at entry_rsp+16" || no "argv[1]"
[ "$(printf '%s' '5177408\fetch 24\radd\fetch?)E' | garg one two)" = "t" ] \
  && ok "argv[2] at entry_rsp+24" || no "argv[2]"
# A whole argument, the way a tool will read a file name: measure it, then emit
# it byte by byte.  n is a count and fits the 4-byte variable bank; the pointer
# does not, so it lives on the stack and is duplicated with " each iteration.
[ "$(printf '%s' '5177408\fetch 16\radd\fetch 0→n{"←n\radd?←n\inc→n 0\eq}←n 1\rsub→n 0→i{"←i\radd?)←i\inc→i ←i←n\eq}_E' | garg one two)" = "one" ] \
  && ok "argv[1] read out in full (measure, then emit)" || no "argv[1] string"
# The System V entry contract in one line: argv[argc] is NULL (envp follows it).
[ "$(printf '%s' '5177408\fetch"\fetch\inc 8\rmul\radd\fetch N E' | garg one two)" = "0" ] \
  && ok "argv[argc] is NULL (the argv array is terminated)" || no "argv NULL terminator"
# Oracle parity.  boot/golfref.py must emit the SAME startup stub: if it still
# emitted v1's, the cell would be BSS-zero and 5177408 ⊙ ⊙ would fault on a null
# pointer.  gref runs its binary as "$TMP/ovec" — again argc 1, argv[0] from '/'.
[ "$(printf '%s' '5177408\fetch\fetch N E 5177408\fetch 8\radd\fetch?N E' | gref)" = "$(printf '1\n47')" ] \
  && ok "oracle: golfref.py stashes the entry rsp too" || no "oracle argv"

# @@ W8-TOOLLIB @@
echo "Tool library lib/tio.golfj (M-TOOL): a die · b open · c read · d write · e slurp · f flush · g emit · h argv"
# gc compiles the prelude and nothing else, so the tool libraries need a helper
# of their own: prelude + tio + the case.  It also FORWARDS its arguments to the
# compiled program, which is the only way a NUL-terminated path gets in — a
# “…“ literal is a counted block, not a C string, so argv is what `b` is fed.
python3 tools/codepage.py encode < lib/tio.golfj > "$TMP/tio.gb"
# prn FILES…: the prelude pruned to what FILES reach, then FILES — the whole
# prelude plus a tool library no longer fits the image cap (W16).
prn(){ cat "$@" > "$TMP/prn.gb"; python3 tools/golfprune.py "$TMP/pre.gb" "$TMP/prn.gb"; cat "$TMP/prn.gb"; }
tio(){ python3 tools/codepage.py encode > "$TMP/tio.c.gb"; prn "$TMP/tio.gb" "$TMP/tio.c.gb" | "$TMP/golf2" > "$TMP/tp" 2>/dev/null \
         && chmod +x "$TMP/tp" && "$TMP/tp" "$@"; }
printf 'GOLF tio\n' > "$TMP/tio-in"                    # 9 bytes, this harness's own file
# The library's whole point in one line, used twice below (a small file and a
# big one): open argv[1], slurp it, push every byte back out through g, flush.
tiocat='1 h 0 b e→n→p 0→i ←n 0\eq[{←p←i\radd?g ←i1\radd→i ←i←n\rlt1\radd}]f'
[ "$(printf '%s' '72g 73g f' | tio)" = "HI" ] \
  && ok "g emit + f flush (one write syscall, not two)" || no "emit/flush"
[ "$(printf '%s' '“abc“→s 1 ←s4\radd ←s@ d' | tio)" = "abc" ] \
  && ok "d write-all (fd buf n ->)" || no "write-all"
[ "$(printf '%s' '1 h 0 b e N E _' | tio "$TMP/tio-in")" = "9" ] \
  && ok "b open(argv[1]) + e slurp -> the file's length" || no "open/slurp length"
# The whole round trip: this is `cat`, and it is what the tools are made of.
[ "$(printf '%s' "$tiocat" | tio "$TMP/tio-in")" = "GOLF tio" ] \
  && ok "e slurp -> g emit round trip (cat)" || no "slurp/emit round trip"
# c reads ONCE, into whatever buffer it is given: a “    “ literal's own bytes
# do fine, the load segment being RWX.  4 of the 9 bytes, so got is 4, not 9.
[ "$(printf '%s' '1 h 0 b→v “    “→s ←v ←s4\radd 4 c N E ←s O E' | tio "$TMP/tio-in")" = "$(printf '4\nGOLF')" ] \
  && ok "c read(fd, buf, 4) -> a short read is a normal answer" || no "read once"
# An empty file: slurp's read loop is a DO-while, so EOF on the first read has
# to fall straight out with len 0, and a flush with nothing pending is a no-op.
: > "$TMP/tio-empty"
[ "$(printf '%s' '1 h 0 b e N E _ f' | tio "$TMP/tio-empty")" = "0" ] \
  && ok "e slurp of an empty file -> 0 (the guard case)" || no "slurp empty"
# Growth.  The buffer starts at 65536 bytes and doubles by allocating a fresh
# block and copying, so a 200003-byte file exercises the copy loop twice — and
# proves the copy is exact, since the bytes come back out through g.
python3 -c "
import random, sys
random.seed(7)                       # a fixed seed: the same file every run
sys.stdout.buffer.write(random.randbytes(200003))" > "$TMP/tio-big"
[ "$(printf '%s' '1 h 0 b e N E _' | tio "$TMP/tio-big")" = "200003" ] \
  && ok "e slurp grows past 65536 bytes (200003)" || no "slurp growth"
printf '%s' "$tiocat" | tio "$TMP/tio-big" > "$TMP/tio-big.out"
cmp -s "$TMP/tio-big" "$TMP/tio-big.out" \
  && ok "200003 bytes survive slurp + emit byte for byte" || no "slurp/emit large"
# The emitter auto-flushes at 8192, so 20000 bytes need three writes and no
# help from the caller beyond the final f.
printf '%s' '0→i{65g ←i1\radd→i ←i 20000\rlt1\radd}f' | tio > "$TMP/tio-flush.out"
[ "$(wc -c < "$TMP/tio-flush.out")" = "20000" ] \
  && ok "g auto-flushes when the 8192-byte buffer fills" || no "emit auto-flush"
# Slurping fd 0 needs a stdin of its own — the helper hands its own to the
# compiler — so this case builds the binary first and then feeds it, once from
# a file and once from a PIPE, where a short read is the rule and not the
# exception.  `build/gencode < self/golf2.golfj` is exactly this shape.
printf '%s' '0 e N E _' | python3 tools/codepage.py encode > "$TMP/tioslurp.gb"
prn "$TMP/tio.gb" "$TMP/tioslurp.gb" | "$TMP/golf2" > "$TMP/tps" 2>/dev/null && chmod +x "$TMP/tps"
[ "$("$TMP/tps" < "$TMP/tio-big" 2>/dev/null)" = "200003" ] \
  && ok "e slurp of fd 0 (a redirected file)" || no "slurp stdin"
[ "$(cat "$TMP/tio-big" | "$TMP/tps" 2>/dev/null)" = "200003" ] \
  && ok "e slurp of fd 0 (a pipe: every read comes up short)" || no "slurp pipe"
# Writing a file: open with w=1 (O_WRONLY|O_CREAT|O_TRUNC, 0644) and point the
# emitter at the fd by storing it in the library's cell (REGISTRY.md §3).
printf '%s' '2 h 1 b 5177520\store 79g 75g 10g f' | tio "$TMP/tio-in" "$TMP/tio-out" >/dev/null 2>&1
[ "$(cat "$TMP/tio-out" 2>/dev/null)" = "OK" ] \
  && ok "b open(w=1) creates a file the emitter writes into" || no "open for writing"
# argv, bounds-checked: h answers 0 past the end instead of reading envp.
[ "$(printf '%s' '9 h N E 1 h?N E' | tio one two)" = "$(printf '0\n111')" ] \
  && ok "h argv[i], and 0 for i >= argc" || no "argv helper"
# The error policy, end to end: a missing file is a message on fd 2 and status
# 1, not a 0 length that quietly produces an empty artifact.
printf '%s' '1 h 0 b _ “not reached“O' | python3 tools/codepage.py encode > "$TMP/tiodie.gb"
prn "$TMP/tio.gb" "$TMP/tiodie.gb" | "$TMP/golf2" > "$TMP/tpd" 2>/dev/null && chmod +x "$TMP/tpd"
tiomsg=$("$TMP/tpd" "$TMP/no-such-file-here" 2>&1 >/dev/null); tiost=$?
[ "$tiost" = 1 ] && [ "$tiomsg" = "tio: cannot open file for reading" ] \
  && ok "a die: open of a missing file -> fd 2 + exit 1" || no "die on open failure"
# X/Y discipline: d and e take a spill frame, so they nest inside a prelude
# looping word the way every scratch-using word must.  (W11-1C: N E buffer in
# the prelude's output buffer, apart from tio's, so ‹flush› puts the sum out
# ahead of what f writes.)
[ "$(printf '%s' ':x 65\radd"g;5R′xM S N E‹flush› f' | tio)" = "$(printf '335\nABCDE')" ] \
  && ok "g inside a map (scratch survives the nesting)" || no "emit in map"
[ "$(printf '%s' ':y“ab“→s 1 ←s4\radd ←s@ d 7;3R′yM S N E' | tio)" = "$(printf 'ababab21')" ] \
  && ok "d inside a map (X/Y frame nests)" || no "write-all in map"

echo "Tool text library (lib/ttext.golfj): byte ranges, compare/find, decimal, hex"
# These words are NOT in the prelude, so the gc helper above cannot see them:
# gtools/build prepends lib/t*.golfj only to programs under gtools/.  Hence gtt,
# the same pipeline with lib/ttext.golfj spliced in between.  A "text buffer"
# here is a raw (addr, len) PAIR on the data stack — what read(2) hands back —
# so a “…“ literal is fed in as ←s 4﹢ (its bytes) plus ←s @ (its 4-byte length
# prefix).  Flags are zero-is-true, like `T` and like `[` itself; not-found and
# bad-digit are -1, which is why every check below prints with the signed Ṅ.
python3 tools/codepage.py encode < lib/ttext.golfj > "$TMP/ttext.gb"
gtt(){ python3 tools/codepage.py encode > "$TMP/tt.c.gb"; prn "$TMP/ttext.gb" "$TMP/tt.c.gb" | "$TMP/golf2" > "$TMP/p" 2>/dev/null \
         && chmod +x "$TMP/p" && "$TMP/p"; }
# i is-digit, j is-ASCII-letter.  195 is a UTF-8 lead byte: Python's isalpha()
# would call the character it starts a letter, j calls it not one (by design —
# see the divergence note in lib/ttext.golfj's header).
[ "$(printf '%s' '53 i N E 120 i N E 113 j N E 53 j N E 195 j N E' | gtt)" = "$(printf '0\n1\n0\n1\n1')" ] \
  && ok "i is-digit / j is-ASCII-letter (zero-is-true; 0x80+ is not a letter)" || no "i/j classify"
# k is the hex-digit value AND the is-hex-digit test: it is negative for a byte
# that is not one, so `k 0≺` is the flag in the same polarity as i and j.
[ "$(printf '%s' '102 k N E 65 k N E 103 k N E 102 k 0\slt N E 103 k 0\slt N E' | gtt)" = "$(printf '15\n10\n-1\n0\n-1')" ] \
  && ok "k hex-digit value, -1 when it is not one (and is-hex-digit is k 0≺)" || no "k hexval"
# l: a hex PAIR -> one byte.  This is every wave-3 tool's inner loop over
# data/blob.hex and data/codepage.tsv, so both cases and both failures matter.
[ "$(printf '%s' '“a7“→a ←a4\radd l N E “FF“→b ←b4\radd l N E “00“→c ←c4\radd l N E “z0“→d ←d4\radd l N E “0z“→e ←e4\radd l N E' | gtt)" \
   = "$(printf '167\n255\n0\n-1\n-1')" ] \
  && ok "l two hex digits -> a byte (either digit bad -> -1)" || no "l hex pair"
# m: copy n bytes.  The guarded n == 0 case must copy nothing at all.
[ "$(printf '%s' '“abcdef“→s “......“→d ←s4\radd ←d4\radd 3 m ←d O E ←s4\radd ←d4\radd 0 m ←d O E' | gtt)" \
   = "$(printf 'abc...\nabc...')" ] \
  && ok "m copy n bytes (and n == 0 copies none)" || no "m memcpy"
# n: (value, bytes consumed).  "99" with len 2 is a number at the very END of a
# buffer — no terminator to stop on, so only the length may stop it.  "0" is the
# value a "while v != 0" parser loses, and len 0 / a non-digit are the two ways
# a caller learns there was no number here at all.
[ "$(printf '%s' '“123x“→s ←s4\radd 4 n →u N E ←u N E' | gtt)" = "$(printf '123\n3')" ] \
  && ok "n parse decimal -> value + bytes consumed" || no "n decimal"
[ "$(printf '%s' '“99“→s ←s4\radd 2 n →u N E ←u N E “0“→t ←t4\radd 1 n →u N E ←u N E' | gtt)" \
   = "$(printf '99\n2\n0\n1')" ] \
  && ok "n at the very end of a buffer, and n of \"0\"" || no "n end/zero"
[ "$(printf '%s' '“x9“→s ←s4\radd 2 n →u N E ←u N E ←s4\radd 0 n →u N E ←u N E' | gtt)" \
   = "$(printf '0\n0\n0\n0')" ] \
  && ok "n on a non-digit and on an EMPTY range -> (0, 0)" || no "n empty"
# o: unsigned decimal INTO a buffer.  The prelude's Ṅ can do neither of these —
# it writes to fd 1, and it is signed, so it renders 2^64-1 as "-1".
[ "$(printf '%s' '“......“→b 0 ←b4\radd o N E ←b O E “......“→c 90210 ←c4\radd o N E ←c O E' | gtt)" \
   = "$(printf '1\n0.....\n5\n90210.')" ] \
  && ok "o format decimal into a buffer -> bytes written (0 -> \"0\")" || no "o format"
# The largest value these words support, both ways: 2^64-1 does not fit a GOLF
# literal, so it can only get onto the stack through n — and only o can print it.
[ "$(printf '%s' '“18446744073709551615“→s ←s4\radd ←s@ n →u “                    “→b ←b4\radd o →c ←b O E ←c N E ←u N E' | gtt)" \
   = "$(printf '18446744073709551615\n20\n20')" ] \
  && ok "n/o round-trip 18446744073709551615 (the largest value supported)" || no "n/o u64 max"
# p reads both ways: "starts with" and, at equal lengths, "these are equal".  A
# needle longer than the haystack is 1 WITHOUT reading past the end, which is
# what makes it safe to sweep to a buffer's last byte; an empty needle is 0.
[ "$(printf '%s' '“hello world“→s “hello“→t ““→e
←s4\radd 11 ←t4\radd ←t@ p N E ←s4\radd 11 ←s4\radd 5 p N E ←s4\radd 5 ←t4\radd 5 p N E
←s4\radd 3 ←t4\radd ←t@ p N E ←s4\radd 11 ←e4\radd ←e@ p N E ←s4\radd 0 ←e4\radd 0 p N E' | gtt)" \
   = "$(printf '0\n0\n0\n1\n0\n0')" ] \
  && ok "p starts-with / range-equal (short haystack 1, empty needle 0)" || no "p compare"
[ "$(printf '%s' '“hello world“→s “world“→t “hellp“→v ←s4\radd 11 ←t4\radd 5 p N E ←s4\radd 5 ←v4\radd 5 p N E' | gtt)" \
   = "$(printf '1\n1')" ] \
  && ok "p says no (and stops at the first differing byte)" || no "p mismatch"
# q: the byte finder.  0 is a legitimate answer, so absent must be -1, not 0.
[ "$(printf '%s' '“hello world“→s ←s4\radd 11 108 q N E ←s4\radd 11 100 q N E ←s4\radd 11 122 q N E ←s4\radd 0 104 q N E' | gtt)" \
   = "$(printf '2\n10\n-1\n-1')" ] \
  && ok "q find a byte (absent -1, EMPTY range -1)" || no "q find byte"
# r: the sequence finder, p in a sweep.  It must find a needle that is NOT at
# offset 0 — the bug that a stop flag of the wrong polarity hides perfectly.
[ "$(printf '%s' '“abcabd“→w “abd“→x “abc“→y ““→e
←w4\radd 6 ←x4\radd 3 r N E ←w4\radd 6 ←y4\radd 3 r N E
←w4\radd 6 “zz“→z ←z4\radd 2 r N E ←w4\radd 2 ←x4\radd 3 r N E ←w4\radd 6 ←e4\radd 0 r N E' | gtt)" \
   = "$(printf '3\n0\n-1\n-1\n0')" ] \
  && ok "r find a sequence (late hit, absent -1, over-long -1, empty 0)" || no "r find seq"
# Re-entrancy.  These words hold their state in the prelude's s0..s7 under an
# X/Y spill frame, so they may be called from inside a €map — and r calls p in
# its inner loop, which is the same property one level down.
[ "$(printf '%s' '“hello world“→s :z _ ←s4\radd 11 111 q ; 5R\refz M Q E :c _ ←s4\radd 11 “world“→t ←t4\radd 5 r ; 5R\refc M Q E 100R S N E' | gtt)" \
   = "$(printf '4 4 4 4 4 \n6 6 6 6 6 \n4950')" ] \
  && ok "ttext words nest inside €map (X/Y frame; prelude scratch survives)" || no "ttext re-entrancy"
# The thing the library exists for: one real record of data/blob.hex, decoded
# with these words alone.  "A7 07 58 5A 5E 5F 0F 05 50" is ⎈ \sys's own
# template — key 0xA7, seven body bytes — so the count l reports must agree with
# the length byte the record declares.
[ "$(printf '%s' '“A7 07 58 5A 5E 5F 0F 05 50“→s ←s@ 1\radd 3/→z ←s4\radd l N E ←s4\radd 3\radd l N E ←z 2\rsub N E' | gtt)" \
   = "$(printf '167\n7\n7')" ] \
  && ok "a real data/blob.hex record: key 167, 7 declared, 7 pairs decoded" || no "blob.hex record"
# The -1 marker survives a →x/←x round trip.  It did NOT while W8 was being
# built: the bank was four bytes per name and ←x zero-extended, so `q →x ←x 0≺`
# saw 4294967295, never took its not-found branch, and a loop bound derived from
# it ran about four billion times.  W8A/M3W widened the bank to eight bytes and
# made ←x a full 64-bit load, which fixed it at the source.  Kept as a
# REGRESSION test rather than deleted: every ttext word that reports "not found"
# does it with -1, and narrowing the bank again would break all of them at once,
# silently and far from the change.
[ "$(printf '%s' '“abc“→s ←s4\radd 3 122 q N E ←s4\radd 3 122 q →x ←x N E' | gtt)" \
   = "$(printf '%s\n%s' -1 -1)" ] \
  && ok "not-found -1 survives a →x/←x round trip (needs M3W's 64-bit bank)" || no "-1 through a variable"

echo "Tool library lib/tutf.golfj (M-TOOL): data/codepage.tsv as an in-memory table"
python3 tools/codepage.py encode < lib/tutf.golfj > "$TMP/tutf.gb" 2>/dev/null \
  && ok "encode lib/tutf.golfj" || no "encode lib/tutf.golfj"
# prelude + tutf + program.  The program source arrives on gt's stdin (the
# process substitution reads it), and the compiled binary is then handed the
# real data/codepage.tsv -- `t` takes a BUFFER, not a path, so the table library
# is testable with no file I/O and no dependency on lib/tio.golfj.
gt(){ python3 tools/codepage.py encode > "$TMP/tu.c.gb"; prn "$TMP/tutf.gb" "$TMP/tu.c.gb" | "$TMP/golf2" > "$TMP/tup" 2>/dev/null \
        && chmod +x "$TMP/tup" && "$TMP/tup" < data/codepage.tsv; }
# Every case first slurps stdin into a heap buffer and hands `t` (buf len); `t`
# leaves the record count, which the lookup cases drop with `_`.  `\gets` is
# `\get` + `s`, the longest-known-mnemonic-prefix rule doing exactly what the
# \sqr48 case below tests.
TL='5000A\setb\getb\setp{(\setc\getc 0\eq[\getc\getp,\getp\inc\setp]\getc 0\eq}\getb\getp\getb\rsub t'
CPY="import sys;sys.path.insert(0,'tools');import codepage as c"
[ "$(printf '%s' "$TL N E" | gt)" = "$(python3 -c "$CPY;print(len(c.all_rows()))")" ] \
  && ok "t parses every row of data/codepage.tsv" || no "t record count"
# A multi-byte glyph, matched on the RAW byte stream with no UTF-8 decoding:
# E2 8A 95 is ⊕, i.e. \inc = 0x81 = 129, three bytes consumed.
[ "$(printf '%s' "$TL _ 4A\setq 226\getq,138\getq1\radd,149\getq2\radd,\getq\getq3\radd v\setk\setj\getj N 32)\getk N E" | gt)" = "129 3" ] \
  && ok "v: glyph ⊕ -> 0x81, 3 bytes" || no "v multi-byte glyph"
# ...and the same word answers for the five glyphs that ARE ASCII (~ $ | = >).
# codepage.encode consults the glyph table BEFORE the ASCII passthrough, so a
# port must call v first even though today the two agree.
[ "$(printf '%s' "$TL _ 4A\setq 126\getq,\getq\getq1\radd v\setk\setj\getj N 32)\getk N E" | gt)" = "126 1" ] \
  && ok "v: ASCII glyph ~ -> 0x7E, 1 byte" || no "v ASCII glyph"
# The window is honoured: two thirds of ⊕ is not ⊕, so nothing may match.
[ "$(printf '%s' "$TL _ 4A\setq 226\getq,138\getq1\radd,\getq\getq2\radd v\setk_\getk N E" | gt)" = "0" ] \
  && ok "v: a glyph truncated by e does not match" || no "v window"
# LONGEST KNOWN MNEMONIC PREFIX, the rule the whole encoder hangs on: the alpha
# run "sqrp" is \sqr (0x83 = 131) and then the word p -- three letters, not a
# failure, exactly as \sqr48 is \sqr then 48.
[ "$(printf '%s' "$TL _ \strsqrp\str\setj\getj4\radd\getj4\radd\getj@\radd w\setk\setj\getj N 32)\getk N E" | gt)" = "131 3" ] \
  && ok "w: \\sqrp -> \\sqr 0x83, 3 letters (longest prefix)" || no "w longest prefix"
# An encode-only LIB row: \range and ⍳ both encode to the call byte of the
# letter word R, 0x52 = 82.
[ "$(printf '%s' "$TL _ \strrange\str\setj\getj4\radd\getj4\radd\getj@\radd w\setk\setj\getj N 32)\getk N E" | gt)" = "82 5" ] \
  && ok "w: \\range -> 0x52 (a letter-keyed LIB row still encodes)" || no "w encode-only row"
# ...but 0x52 must NOT decode back to ⍳.  That is the asymmetry the mode column
# exists for: a low byte could equally be a *user* word named R.
[ "$(printf '%s' "$TL _ 82 x\setk_\getk N 32)82 y\setk_\getk N E" | gt)" = "0 0" ] \
  && ok "x/y: 0x52 is E- and does not decode" || no "x/y encode-only row"
# ⎈ \sys 0xA7 = 167, the last M4 slot and wave 8's own op: >= 0x80, so ED, so it
# encodes from its mnemonic and decodes to both glyph (E2 8E 88) and mnemonic.
[ "$(printf '%s' "$TL _ \strsys\str\setj\getj4\radd\getj4\radd\getj@\radd w\setk\setj\getj N 32)\getk N E" | gt)" = "167 3" ] \
  && ok "w: \\sys -> 0xA7" || no "w sys"
[ "$(printf '%s' "$TL _ 167 x\setk\setj\getk N 0\setm\getk 0\eq[{32)\getj\getm\radd?N\getm\inc\setm\getm\getk\eq}]E 167 y\setk\setj 0\setm\getk 0\eq[{\getj\getm\radd?)\getm\inc\setm\getm\getk\eq}]E" | gt)" = "$(printf '3 226 142 136\nsys')" ] \
  && ok "x/y: 0xA7 decodes to ⎈ and to \\sys" || no "x/y sys"
# All 256 bytes at once, against the oracle: total glyph + mnemonic bytes over
# every byte codepage.decode would spell out.  Grows with the table on its own.
[ "$(printf '%s' "$TL _ 0\seti 0\setn{\geti x\setk_\getn\getk\radd\setn \geti y\setk_\getn\getk\radd\setn \geti\inc\seti\geti 256\eq}\getn N E" | gt)" \
  = "$(python3 -c "$CPY;print(sum(len(c.BYTE2GLYPH[b].encode())+len(c.BYTE2MNEM[b]) for b in range(256) if b>=128 and b in c.BYTE2GLYPH))")" ] \
  && ok "x/y agree with codepage.py over all 256 bytes" || no "x/y whole byte space"

# @@ W8-TOOLS @@


echo "Capstone: lists + higher-order + vectorization + strings + variables together"
CAPOUT=$(printf '30\n14\n5\nKhoor')
tools/golfc -j examples/capstone.golfj "$TMP/cap" 2>/dev/null
[ "$("$TMP/cap" 2>/dev/null)" = "$CAPOUT" ] && ok "golfc examples/capstone.golfj" || no "capstone.golfj"
[ "$(oracle capstone)" = "$CAPOUT" ] \
  && ok "oracle: capstone.golfj behaves identically" || no "oracle capstone.golfj"

# W7B ------------------------------------------------ legacy spellings -------
# W7B rewrote the capstone to let the bare polymorphic + and * do the looping.
# The forms it dropped are not deprecated — they are how a list meets any
# function that is NOT one of the five hooked operators — so the pre-M-VEC
# capstone is kept verbatim as examples/legacy_capstone.golfj and pinned here.
# The two files are the same program written two ways; the binding assertion is
# that they print the same bytes, not merely that each prints something.
echo "Legacy spellings (W7B): the explicit forms the capstone shrank away from"
tools/golfc -j examples/legacy_capstone.golfj "$TMP/lcap" 2>/dev/null
[ "$("$TMP/lcap" 2>/dev/null)" = "$CAPOUT" ] \
  && ok "golfc examples/legacy_capstone.golfj" || no "legacy_capstone.golfj"
[ "$("$TMP/lcap" 2>/dev/null)" = "$("$TMP/cap" 2>/dev/null)" ] \
  && ok "the shrunken capstone prints exactly what the explicit spellings did" || no "capstone vs legacy output"
[ "$(oracle legacy_capstone)" = "$CAPOUT" ] \
  && ok "oracle: legacy_capstone.golfj behaves identically" || no "oracle legacy_capstone.golfj"
# ⊞ zip-with a ′atom quotation, and broadcast hand-built from a variable, a
# closure word and ′f€ — line 2 and line 4 of the old capstone, on their own.
[ "$(printf '%s' '4R4R\ref*ZSNE'          | gc)" = "14" ] \
  && ok "legacy: ⊞ zip-with ′* still dots two lists"  || no "legacy zip"
[ "$(printf '%s' '3→k:f←k+;“Hello“U′fMJE' | gc)" = "Khoor" ] \
  && ok "legacy: closure + ′f€ still Caesar-shifts a string" || no "legacy closure map"
[ "$(printf '%s' '“Hello“U\ref\incMJE'    | gc)" = "Ifmmp" ] \
  && ok "legacy: ′⊕€ still maps an atom over a string" || no "legacy atom map string"
# And the shrink is real, measured on the code page rather than on the prose:
# encode drops every #-comment, and neither of these two programs contains a
# significant space (no space-separated literals, no space inside a “...“), so
# deleting the remaining layout whitespace leaves exactly the op bytes.
opbytes(){ python3 tools/codepage.py encode < "$1" | tr -d '[:space:]' | wc -c; }
W7BNEW=$(opbytes examples/capstone.golfj)
W7BOLD=$(opbytes examples/legacy_capstone.golfj)
[ "$W7BNEW" -lt "$W7BOLD" ] \
  && ok "capstone is $W7BNEW op bytes, down from $W7BOLD" || no "capstone did not shrink ($W7BNEW vs $W7BOLD)"
# W7B -------------------------------------------------------------------------

# @@ W8-VARS @@
# W8A ------------------------------------------------------------- M3W -------
echo "64-bit variable bank (M3W): →x / ←x round-trip a full 64-bit value"
# The bank at 0x4E0000 was 4 bytes per name and ←x was a `mov eax`, so a wide
# value came back truncated and zero-extended: 4294967296→x←x printed 0 and
# 0 5-→x←x printed 4294967291.  Stride 4 -> 8 plus a REX.W on both templates,
# in self/golf2.golfj AND mkblob2's v1-GOLF seed cases AND boot/golfref.py.
[ "$(printf '%s' '4294967296→x←xṄ␤' | gc)" = "4294967296" ] \
  && ok "2^32 survives →x/←x (was 0)"            || no "wide value through the bank"
[ "$(printf '%s' '0 5-→x←xṄ␤' | gc)" = "-5" ] \
  && ok "-5 survives →x/←x (was 4294967291)"     || no "negative through the bank"
[ "$(printf '%s' '9007199254740991→x←x1+Ṅ␤' | gc)" = "9007199254740992" ] \
  && ok "2^53-1 survives the bank and still increments" || no "2^53 through the bank"
# A list value is an address, and after M3W a tag bit anywhere above bit 31
# would survive it too — which is why NEXT_STEPS puts this before any tag work.
[ "$(printf '%s' '5⍳→a←aTṄ␤←a⍕␤' | gc)" = "$(printf '0\n0 1 2 3 4 ')" ] \
  && ok "a list address round-trips and still classifies as a list" || no "list through the bank"
# Two names must not overlap at the wider stride: 8*'a' and 8*'b' are 8 apart,
# so a full-width store to one may not touch the other.
[ "$(printf '%s' '4294967295→a4294967294→b←aṄ␤←bṄ␤' | gc)" = "$(printf '4294967295\n4294967294')" ] \
  && ok "adjacent names keep their own 8-byte cells"   || no "bank stride overlap"
[ "$(printf '%s' '7→a3→b←a←b+←a←b-*Ṅ10)' | gc)" = "40" ] \
  && ok "regression: (a+b)*(a-b) is still 40"    || no "M3 regression"
# The ENCODING, not just the value (W19: with the optimizer off, golf2n): →x is `pop rax; mov [bank+8*'x'], rax` and
# ←x is `mov rax,[bank+8*'x']; push rax`.  'x' is 120, so the cell is
# 0x4E0000+960 = 0x4E03C0 -> c0034e00 little-endian.
w8enc(){ printf '%s' "$1" | python3 tools/codepage.py encode | "$TMP/golf2n" 2>/dev/null \
           | od -An -tx1 -v | tr -d ' \n'; }
case "$(w8enc '5→x←x)')" in
  *5848890425c0034e00*) ok "→x is pop rax; mov [0x4E03C0], rax (REX.W, stride 8)";;
  *)                    no "→x encoding";; esac
case "$(w8enc '5→x←x)')" in
  *488b0425c0034e0050*) ok "←x is mov rax,[0x4E03C0]; push rax (REX.W, stride 8)";;
  *)                    no "←x encoding";; esac
# Differential: the oracle transcribes the same two cases, so it must agree byte
# for byte and not merely behave the same.
printf '%s' '5→x←x 4294967296→y←y_)' | python3 tools/codepage.py encode > "$TMP/w8a.src"
"$TMP/golf2" < "$TMP/w8a.src" > "$TMP/w8a.g2" 2>/dev/null
python3 boot/golfref.py < "$TMP/w8a.src" > "$TMP/w8a.ref" 2>/dev/null
cmp -s "$TMP/w8a.g2" "$TMP/w8a.ref" \
  && ok "oracle: identical bytes for a program using → and ←" || no "oracle var-bank bytes"
# W8A --------------------------------------------------------------------------
# W8B ---------------------------------------------------------- M-CHAIN2 ------
echo "Chain definitions (M-CHAIN2): ⊚name f g h; is the train, without the ′s"
# ⊚ (0xB0) is a compiler prefix, not a template: it opens a definition whose body
# is a list of LINKS.  The link count decides the shape — 1 is a call, 2 are two
# calls, 3 are ′f ′g ′h ⑂, more are the fork then plain calls — so nothing is
# needed at run time that ⑂ did not already provide.
[ "$(printf '%s' '\chainm∑≢÷;5⍳mṄ␤' | gc)" = "2" ] \
  && ok "3 links: mean of ⍳5 = ÷(∑, ≢)"          || no "chain fork"
[ "$(printf '%s' '\chains∑;5⍳sṄ␤' | gc)" = "10" ] \
  && ok "1 link: a plain call"                   || no "chain 1 link"
[ "$(printf '%s' '\chaind∑\dbl;5⍳dṄ␤' | gc)" = "20" ] \
  && ok "2 links: ⊗(∑ x) — atop"                 || no "chain 2 links"
[ "$(printf '%s' '\chainq∑≢÷\dbl;5⍳qṄ␤' | gc)" = "4" ] \
  && ok "4 links: the fork, then the rest in turn" || no "chain 4 links"
[ "$(printf '%s' '\chainz;7zṄ␤' | gc)" = "7" ] \
  && ok "0 links: the identity"                  || no "chain 0 links"
# THE claim of the milestone: the sugar is not a new mechanism, it is the same
# bytes.  Compile both spellings of mean and require identical binaries.
printf '%s' '\chainm∑≢÷;5⍳mṄ␤'   | python3 tools/codepage.py encode > "$TMP/w8b.sugar"
printf '%s' ':m\ref∑\ref≢\ref\sdv\fork;5⍳mṄ␤' | python3 tools/codepage.py encode > "$TMP/w8b.expl"
cat "$TMP/pre.gb" "$TMP/w8b.sugar" > "$TMP/w8b.s.src"; cat "$TMP/pre.gb" "$TMP/w8b.expl" > "$TMP/w8b.e.src"
"$TMP/golf2" < "$TMP/w8b.s.src" > "$TMP/w8b.s.bin" 2>/dev/null
"$TMP/golf2" < "$TMP/w8b.e.src" > "$TMP/w8b.e.bin" 2>/dev/null
cmp -s "$TMP/w8b.s.bin" "$TMP/w8b.e.bin" \
  && ok "⊚m∑≢÷; compiles to exactly the bytes of :m′∑′≢′÷⑂;" || no "chain sugar bytes"
# A chain link may be an ATOM as well as a word — ÷ above is one, and ′ auto-
# wraps it in a thunk.  Here every link is an atom: ⊗ ⊕ then ∣ (mod).
[ "$(printf '%s' '\chainr\dbl\inc\smd;7rṄ␤' | gc)" = "6" ] \
  && ok "links may be atoms (⊗ ⊕ ∣ over 7 = 14 mod 8)" || no "chain atom links"
# A chain is an ordinary word: it can be ′-referenced, mapped, and called from
# another chain.  Means of [0,1] and [0,1,2,3] are 0 and 1.
[ "$(printf '%s' '\chainm∑≢÷;3⍶2&\store2⍳&8\radd\store4⍳&16\radd\store\refm€⍕␤' | gc)" = "0 1 " ] \
  && ok "a chain word maps like any other"       || no "chain in map"
# The explicit spelling is not deprecated and still works, and ′ — whose body
# became the shared word X — is unchanged for words and for atoms alike.
[ "$(printf '%s' '5⍳\ref∑\ref≢\ref\sdv\forkṄ␤' | gc)" = "2" ] \
  && ok "regression: the explicit ′∑′≢′÷⑂ fork"  || no "explicit fork"
[ "$(printf '%s' ':d\dbl;3\refd\exec48+)' | atom)" = "6" ] \
  && ok "regression: ′word through the shared X" || no "ref word via X"
[ "$(printf '%s' '3 4\ref+\exec48+)' | atom)" = "7" ] \
  && ok "regression: ′atom auto-wrapping through the shared X" || no "ref atom via X"
# Only tokens no earlier case claims become links, so a chain body is not a
# general body: the structural bytes keep their ordinary meanings and do not
# count as links.  Pinned on the BYTES, since the resulting word is nonsense to
# run — a literal is emitted where it stands, while links are deferred — but it
# must be exactly the nonsense the explicit spelling gives, or a future case
# reordering has changed the language silently.
printf '%s' '\chainc∑7≢÷;'   | python3 tools/codepage.py encode > "$TMP/w8b.dig1"
printf '%s' ':c7\ref∑\ref≢\ref\sdv\fork;' | python3 tools/codepage.py encode > "$TMP/w8b.dig2"
cat "$TMP/pre.gb" "$TMP/w8b.dig1" > "$TMP/w8b.d1.src"; cat "$TMP/pre.gb" "$TMP/w8b.dig2" > "$TMP/w8b.d2.src"
"$TMP/golf2" < "$TMP/w8b.d1.src" > "$TMP/w8b.d1.bin" 2>/dev/null
"$TMP/golf2" < "$TMP/w8b.d2.src" > "$TMP/w8b.d2.bin" 2>/dev/null
cmp -s "$TMP/w8b.d1.bin" "$TMP/w8b.d2.bin" \
  && ok "a digit in a chain body is a literal in place, and is not a link" || no "chain digit"
tools/golfc -j examples/chaindef.golfj "$TMP/chd" 2>/dev/null
[ "$("$TMP/chd" 2>/dev/null)" = "$(printf '2\n10\n20\n4')" ] \
  && ok "golfc examples/chaindef.golfj" || no "chaindef.golfj"
[ "$(oracle chaindef)" = "$(printf '2\n10\n20\n4')" ] \
  && ok "oracle: chaindef.golfj behaves identically" || no "oracle chaindef.golfj"
"$TMP/golf2" < <(cat "$TMP/pre.gb" <(python3 tools/codepage.py encode < examples/chaindef.golfj)) > "$TMP/chd.g2" 2>/dev/null
python3 boot/golfref.py < <(cat "$TMP/pre.gb" <(python3 tools/codepage.py encode < examples/chaindef.golfj)) > "$TMP/chd.ref" 2>/dev/null
cmp -s "$TMP/chd.g2" "$TMP/chd.ref" \
  && ok "oracle: identical bytes for a program of chain definitions" || no "oracle chain bytes"
# W8B --------------------------------------------------------------------------

und(){ cat "$TMP/pre.gb" <(python3 tools/codepage.py encode) > "$TMP/u.src"
       "$TMP/golf2" < "$TMP/u.src" > "$TMP/u.out" 2>"$TMP/u.err"; echo "$?"; }
echo "Per-call locals (M-FRAME): ⊡name … ; owns a frame, ⇒x / ⇐x reach its slots"
# The bug this fixes: the variable bank behind →x/←x is GLOBAL, one cell per
# name for the whole program, so a recursive word's frames overwrite each other
# and the answer is quietly wrong.  sum-1..n is the shortest thing that shows it.
[ "$(printf '%s' '\dlocs"0-[_0^]\lseta\lgeta1-s\lgeta+;10sN E' | gc)" = "55" ] \
  && ok "recursion through a local is correct at depth (sum 1..10 = 55)" || no "local recursion"
[ "$(printf '%s' ':g"0-[_0^]\setn\getn1-g\getn+;10gN E' | gc)" = "10" ] \
  && ok "... and the global bank still gives the old wrong answer (10)" || no "global recursion regression"
# Eight one-letter locals, a..h, each its own cell.  Pushed 1..8, so a=8 (popped first) and
# h=1 (popped last); a+h is 9 only if no two names share a slot.
[ "$(printf '%s' '\dlocf\lseta\lsetb\lsetc\lsetd\lsete\lsetf\lsetg\lseth\lgeta\lgeth+;1 2 3 4 5 6 7 8 fN E' | gc)" = "9" ] \
  && ok "all eight slots a..h are distinct" || no "eight slots"
# A frame belongs to the CALL, so locals nest through higher-order words.
[ "$(printf '%s' '\dlocd\lseta\lgeta\lgeta+;3R\refdMQE' | gc)" = "0 2 4 " ] \
  && ok "a ⊡ word works as a mapped function" || no "local in map"
# `^` is why ⊡ is a separate definition form: an early return has to release the
# frame, and a single-pass compiler cannot size one per definition (see
# tools/mkblob2.py's M-FRAME note).  Both exits of the same word:
[ "$(printf '%s' '\dlocc\lseta\lgeta0\slt1+[42^]\lgeta;0 5-cN E' | gc)" = "42" ] \
  && ok "^ inside a ⊡ word releases the frame and returns" || no "caret in frame word"
[ "$(printf '%s' '\dlocc\lseta\lgeta0\slt1+[42^]\lgeta;7cN E' | gc)" = "7" ] \
  && ok "... and the ordinary exit of that same word still works" || no "frame word normal exit"
# Opt-in is the whole design: a `:` word must be untouched, or 50,000-deep
# recursion (asserted above) would not still pass.  A ⊡ frame is a cell per
# local named (M-FRAME2), plus the return address.
[ "$(printf '%s' ':r"[^]\dec r;50000 r N E' | gc)" = "0" ] \
  && ok "a plain : word is unchanged — 50,000 deep still works" || no "opt-in regression"
# Unchecked, ⇒z is displacement 200 — a NEGATIVE disp8 (-56), landing in the
# frame of a word not yet called — and ⇒A wraps to 0 and silently aliases slot a.
# Since W12-Z3 a ⊡ word takes ⇒z (its table gives it a slot), so the fixed-slot
# case is a : word's.
[ "$(printf '%s' ':f\lsetz;1fN' | und)" = "2" ] \
  && [ "$(cat "$TMP/u.err")" = "GOLF: local out of range z at line 1" ] \
  && ok "a slot name past h is refused outside ⊡, not silently wrapped" || no "lset range"
[ "$(printf '%s' '\dlocf\lgetA;1fN' | und)" = "2" ] \
  && [ "$(cat "$TMP/u.err")" = "GOLF: local out of range A at line 1" ] \
  && ok "... and one before a, which would have aliased slot a" || no "lget range"
tools/golfc -j examples/locals.golfj "$TMP/loc" 2>/dev/null
[ "$("$TMP/loc" 2>/dev/null)" = "$(printf '55\n10\n0 2 4 6 8 \nneg\n0\n7')" ] \
  && ok "golfc examples/locals.golfj" || no "locals.golfj"
[ "$(oracle locals)" = "$(printf '55\n10\n0 2 4 6 8 \nneg\n0\n7')" ] \
  && ok "oracle: locals.golfj behaves identically" || no "oracle locals.golfj"
"$TMP/golf2" < <(cat "$TMP/pre.gb" <(python3 tools/codepage.py encode < examples/locals.golfj)) > "$TMP/loc.g2" 2>/dev/null
python3 boot/golfref.py < <(cat "$TMP/pre.gb" <(python3 tools/codepage.py encode < examples/locals.golfj)) > "$TMP/loc.ref" 2>/dev/null
cmp -s "$TMP/loc.g2" "$TMP/loc.ref" \
  && ok "oracle: identical bytes for a program using locals" || no "oracle locals bytes"

echo "Diagnostics: an undefined word is reported, not compiled to a jump to zero"
# v1's `e` emitted `call rel32` with rel32 = dict[name] - (p+4) without ever
# looking at dict[name].  For a name that was never defined that cell is
# BSS-zero, so the call targeted a wild address: the COMPILE reported success
# and the binary died with SIGSEGV the moment the word was reached.  A word name
# is a single byte, so that was the symptom of every typo — and, since a word
# must be defined before use, of every attempt at mutual recursion.
[ "$(printf '%s' '5qN' | und)" = "2" ] \
  && ok "a call to an undefined word exits 2 instead of emitting the call" || no "undefined word status"
[ "$(cat "$TMP/u.err")" = "GOLF: undefined word q at line 1" ] \
  && ok "... naming the offending byte, on fd 2" || no "undefined word message"
[ ! -s "$TMP/u.out" ] \
  && ok "... and no partial binary reaches fd 1" || no "undefined word stdout"
# The forward reference is what mutual recursion needs.  M-DIAG made it exit 2
# naming b; since W10-A a one-byte name may be defined later, like a long one
# (M2), so this now compiles and runs — b's call site is patched by :b.
[ "$(printf '%s' ':a"0-[_0^]1-b;:b"0-[_1^]1-a;5aN' | und)" = "0" ] && [ -z "$(cat "$TMP/u.err")" ] \
  && chmod +x "$TMP/u.out" && [ "$("$TMP/u.out")" = "1" ] \
  && ok "mutual recursion between one-byte words compiles and runs (W10-A)" || no "mutual recursion"
# The check must not fire on anything legitimate: every word the prelude and the
# examples define is defined before use, and an ATOM has a template, so it never
# reaches the dictionary lookup at all.
[ "$(printf '%s' '100\range\sum N E' | und)" = "0" ] && [ -s "$TMP/u.out" ] \
  && ok "a valid program still compiles, exit 0" || no "valid program regression"
[ -z "$(cat "$TMP/u.err")" ] && ok "... with fd 2 silent" || no "valid program stderr"

# Gap-fix waves (W9): one anchor per agent task; each task adds its tests
# directly under its own anchor and nowhere else.  Keep them in order.
# @@ W9-1A-SIGNED @@
echo "W9-1A: ⌈ ⌊ (and ⩌ ⩍) are SIGNED; ⊔ ⊓ stay unsigned"
# Before W9-1A, ⌈ ⌊ compared unsigned (cmovb/cmova): max(-5,3) was -5.
[ "$(printf '%s' '0 5-3\max N E' | gc)" = "3" ]    && ok "⌈ signed: max(-5,3) = 3"   || no "signed max -5 3"
[ "$(printf '%s' '3 0 5-\max N E' | gc)" = "3" ]   && ok "⌈ signed: max(3,-5) = 3"   || no "signed max 3 -5"
[ "$(printf '%s' '0 5-3\min N E' | gc)" = "-5" ]   && ok "⌊ signed: min(-5,3) = -5"  || no "signed min -5 3"
[ "$(printf '%s' '3 0 5-\min N E' | gc)" = "-5" ]  && ok "⌊ signed: min(3,-5) = -5"  || no "signed min 3 -5"
[ "$(printf '%s' '0 5- 0 3-\max N E' | gc)" = "-3" ] && [ "$(printf '%s' '0 5- 0 3-\min N E' | gc)" = "-5" ] \
  && ok "⌈ ⌊ signed with both operands negative" || no "signed max/min both negative"
# The bare scalar template itself (no prelude, so no hook): cmovl / cmovg.
[ "$(printf '%s' '0 5-3\max 48+)' | atom)" = "3" ] && [ "$(printf '%s' '0 5-3\min 53+)' | atom)" = "0" ] \
  && ok "⌈ ⌊ scalar templates are signed without the prelude" || no "bare signed max/min"
[ "$(printf '%s' '0 5-3\vmax N E 0 5-3\vmin N E' | gc)" = "$(printf '3\n-5')" ] \
  && ok "⩌ ⩍ int,int signed" || no "vmax/vmin signed"
[ "$(printf '%s' '5R 2-0\max QE' | gc)" = "0 0 0 1 2 " ] && ok "⌈ list,int: [-2..2] ⌈ 0 = 0 0 0 1 2" || no "vec signed max list,int"
[ "$(printf '%s' '0 5R 2-\min QE' | gc)" = "-2 -1 0 0 0 " ] && ok "⌊ int,list: 0 ⌊ [-2..2]" || no "vec signed min int,list"
[ "$(printf '%s' '5R 2- 5R 3-\max QE 5R 2- 5R 3-\min QE' | gc)" = "$(printf -- '-2 -1 0 1 2 \n-3 -2 -1 0 1 ')" ] \
  && ok "⌈ ⌊ list,list elementwise with negatives" || no "vec signed max/min list,list"
[ "$(printf '%s' '5R 2-0\vmax QE 5R 2-0\vmin QE' | gc)" = "$(printf -- '0 0 0 1 2 \n-2 -1 0 0 0 ')" ] \
  && ok "⩌ ⩍ list,int elementwise signed" || no "vmax/vmin list signed"
# The extremes: d = b-a overflows here, but the compare is a ≻ a+d = a ≻ b, exact.
# W11-1A: the top int is 0x7FFF<<48 - 1 now — [0x7FFF<<48, 2^63) is the list tag's band.
[ "$(printf '%s' '9223090561878065151 1 63\shl\vmax N E 9223090561878065151 1 63\shl\vmin N E' | gc)" \
    = "$(printf -- '9223090561878065151\n-9223372036854775808')" ] \
  && ok "⩌ ⩍ at the largest int (0x7FFF<<48 - 1) vs INT64_MIN" || no "vmax/vmin extremes"
[ "$(printf '%s' '6R 3-0 9-\ref\maxFNE' | gc)" = "2" ] && ok "fold ′⌈ over negatives (seed -9) = 2" || no "fold signed max"
# ⊔ ⊓ stay UNSIGNED — the prelude's pointer math depends on it: -5 is 2^64-5.
[ "$(printf '%s' '0 5-3\rmax N E 0 5-3\rmin N E' | gc)" = "$(printf -- '-5\n3')" ] \
  && ok "⊔ ⊓ still unsigned: rmax(-5,3) = -5, rmin(-5,3) = 3" || no "raw max/min unsigned"
[ "$(printf '%s' '0 5-3\max N E 5R 2-0\min QE' | gref)" = "$(printf '%s' '0 5-3\max N E 5R 2-0\min QE' | gc)" ] \
  && ok "oracle: signed ⌈ ⌊ identical in golfref" || no "oracle signed max/min"

# @@ W9-1B-STRINGS @@
echo "String literals are literal (W9-1B): verbatim UTF-8 between two “, one escape \\“"
[ "$(printf '%s' '“a\nb“O' | gc)" = 'a\nb' ] \
  && ok "“a\\nb“ prints a backslash-n, not a mnemonic error" || no "literal backslash in a string"
[ "$(printf '%s' '“say \“hi\““O' | gc)" = 'say “hi“' ] \
  && ok "\\“ inside a literal is the character “" || no "string escape \\“"
[ "$(printf '%s' '“héllo ⊕ 🗲“O' | gc)" = 'héllo ⊕ 🗲' ] \
  && ok "non-ASCII text and glyphs inside a literal stay their UTF-8 bytes" || no "UTF-8 in a string"
[ "$(printf '%s' '“a # b“O E 7N' | gc)" = "$(printf 'a # b\n7')" ] \
  && ok "# inside a literal is text, not a comment" || no "# in a string"
[ "$(printf '%s' '\strsqr “O“ ⊕\strO' | gc)" = 'sqr  ⊕' ] \
  && ok "\\str opens and closes too; either spelling closes either" || no "\\str delimiters"
printf '%s' '“Ď“O' | python3 tools/codepage.py encode > "$TMP/s8e.out" 2> "$TMP/s8e.err"
[ "$?" = 1 ] && grep -q 'cannot contain byte 0x8E' "$TMP/s8e.err" \
  && ok "a literal whose UTF-8 holds 0x8E (Ď = C4 8E) is an encode error" || no "0x8E in a string accepted"
printf '%s' '“héllo \“x\“ ⊕\\str 1N“#“O' > "$TMP/srt.src"
python3 tools/codepage.py encode < "$TMP/srt.src" > "$TMP/srt.gb"
python3 tools/codepage.py decode < "$TMP/srt.gb" | python3 tools/codepage.py encode | cmp -s - "$TMP/srt.gb" \
  && python3 tools/codepage.py decode -m < "$TMP/srt.gb" | python3 tools/codepage.py encode | cmp -s - "$TMP/srt.gb" \
  && [ "$(python3 tools/codepage.py decode < "$TMP/srt.gb")" = '“héllo \“x\“ ⊕\\str 1N“#“O' ] \
  && ok "decode renders a literal verbatim and round-trips it (glyph and -m form)" || no "string decode round trip"

# @@ W9-1C-REFDIAG @@
echo "Diagnostics: ′name of an undefined name is reported, not wrapped as an atom"
# `X` (the ′ case, and every chain link) read a name with no dictionary entry as
# an ATOM and wrapped its template in a thunk — so `′typo` built a thunk around a
# template that does not exist, the compile reported success, and the binary
# died with SIGILL.  X now checks the blob too and hands a byte that is neither
# to `e`, which is the undefined-word diagnostic already.
[ "$(printf '%s' '3⍳′q€⍕' | und)" = "2" ] \
  && ok "′ of an undefined name exits 2 instead of building a thunk" || no "ref undefined status"
[ "$(cat "$TMP/u.err")" = "GOLF: undefined word q at line 1" ] \
  && ok "... with the same message as a plain call, on fd 2" || no "ref undefined message"
[ ! -s "$TMP/u.out" ] && ok "... and no partial binary on fd 1" || no "ref undefined stdout"
[ "$(printf '%s' '⊚mq≢÷;5⍳mṄ' | und)" = "2" ] && [ "$(cat "$TMP/u.err")" = "GOLF: undefined word q at line 1" ] \
  && ok "a chain link to an undefined name is reported the same way" || no "chain link undefined"
# Atoms and defined words keep compiling, to the bytes they did before.
[ "$(printf '%s' '3⍳′⊗€⍕' | gc)" = "0 2 4 " ] && ok "′⊗ still auto-wraps the atom"  || no "ref ⊗"
[ "$(printf '%s' '3⍳′²€⍕' | gc)" = "0 1 4 " ] && ok "′² still auto-wraps the atom"  || no "ref ²"
[ "$(printf '%s' '3 4\ref+\exec48+)' | atom)" = "7" ] && ok "′+ still auto-wraps (bare, no prelude)" || no "ref +"
[ "$(printf '%s' ':d2*;3⍳′d€⍕' | gc)" = "0 2 4 " ] && ok "′ of a defined word still pushes its body" || no "ref word"

# @@ W9-1D-REFERENCE @@
echo "Language reference (REFERENCE.md): generated tables, every op byte, tutorial"
# Section 3 of REFERENCE.md is codepage.py's own output, spliced between two
# marker lines; it must be the CURRENT output, or the reference has drifted.
python3 - > "$TMP/w9d.blk" <<'PY'
import sys
sys.path.insert(0, "tools")
import codepage
t = open("REFERENCE.md", encoding="utf-8").read()
a, z = t.find(codepage.REF_BEGIN), t.find(codepage.REF_END)
sys.stdout.write(t[a + len(codepage.REF_BEGIN) + 1:z] if 0 <= a < z else "NO MARKERS")
PY
python3 tools/codepage.py reference | cmp -s - "$TMP/w9d.blk" \
  && ok "REFERENCE.md's generated block = codepage.py reference" \
  || no "REFERENCE.md generated block is stale: python3 tools/codepage.py reference --update REFERENCE.md"
# Every allocated byte (atoms, compiler ops, library words) and every v1 core
# op is named in the file as `0xNN`, so nothing allocated goes undocumented.
w9dmiss=$(python3 - <<'PY'
import sys
sys.path.insert(0, "tools"); sys.path.insert(0, "boot")
import codepage, v1
t = open("REFERENCE.md", encoding="utf-8").read()
bs = {b for b, *_ in codepage.all_rows()} | {ord(k) for k in v1.TEMPLATES}
print(" ".join(f"0x{b:02X}" for b in sorted(bs) if f"`0x{b:02X}`" not in t))
PY
)
[ -z "$w9dmiss" ] && ok "every allocated op byte and v1 op appears in REFERENCE.md" \
  || no "REFERENCE.md does not mention: $w9dmiss"
# Ṅ prints SIGNED decimal (the code page used to say unsigned).
[ "$(printf '%s' '0 1-\num\nl' | gc)" = "-1" ] \
  && python3 tools/codepage.py table | grep -q 'Ṅ .*print signed decimal' \
  && ok "Ṅ prints signed decimal, and the code page says so" || no "Ṅ signed doc/behaviour"
# The tutorial: every ```golfj block between the TUTORIAL markers is followed by
# a ```text block of its exact stdout (trailing spaces ignored).  Compile each
# with the prelude and compare; one assertion covers them all.
rm -rf "$TMP/w9tut"; mkdir -p "$TMP/w9tut"
w9dn=$(python3 - "$TMP/w9tut" <<'PY'
import re, sys
t = open("REFERENCE.md", encoding="utf-8").read()
a, z = t.find("<!-- TUTORIAL BEGIN -->"), t.find("<!-- TUTORIAL END -->")
pairs = re.findall(r"```golfj\n(.*?)```\s*```text\n(.*?)```", t[a:z], re.S) if 0 <= a < z else []
for i, (src, out) in enumerate(pairs, 1):
    open(f"{sys.argv[1]}/{i}.golfj", "w", encoding="utf-8").write(src)
    open(f"{sys.argv[1]}/{i}.out", "w", encoding="utf-8").write(out)
print(len(pairs))
PY
)
w9dbad=""
for f in "$TMP"/w9tut/*.golfj; do
  [ -e "$f" ] || continue
  got=$(gc < "$f" | sed 's/[[:space:]]*$//')
  want=$(sed 's/[[:space:]]*$//' "${f%.golfj}.out")
  [ "$got" = "$want" ] || { w9dbad="$w9dbad $(basename "$f" .golfj)"; no "tutorial example $(basename "$f" .golfj) prints '$got', REFERENCE.md says '$want'"; }
done
[ "$w9dn" -ge 6 ] 2>/dev/null && [ "$w9dn" -le 10 ] && [ -z "$w9dbad" ] \
  && ok "all $w9dn REFERENCE.md tutorial examples compile and print their documented output" \
  || no "tutorial: $w9dn examples extracted (need 6-10), failing:$w9dbad"

# @@ W9-2A-TAG2 @@
echo "M-TAG2: a list value is addr | 0x7FFF<<48; T and the M-VEC filter test the tag, not a range"
# The regression the range test could not pass: the heap BASE, read out of A's
# cell as a plain integer, sat inside [base, base+span) and so was dispatched
# as a list.  It is an int now, and bare + is scalar on it.
[ "$(printf '%s' '5⍳_ 5177396@ 1+ 5177396@ 1\radd≡N E' | gc)" = "-1" ] \
  && ok "the heap base as an INTEGER: bare + is scalar addition" || no "tag2 base int +"
[ "$(printf '%s' '5⍳_ 5177396@ T N E' | gc)" = "1" ] \
  && ok "T: an integer equal to a heap address is an int" || no "tag2 base T"
[ "$(printf '%s' '5⍳16\shl16> T N E' | gc)" = "1" ] \
  && ok "T: a list's untagged address is an int" || no "tag2 raw addr T"
[ "$(printf '%s' '5⍳16\shl16>→a ←a 3* ←a 3\rmul≡N E' | gc)" = "-1" ] \
  && ok "bare * on an untagged heap address is scalar" || no "tag2 raw addr *"
[ "$(printf '%s' '5⍳48>N E' | gc)" = "32767" ] \
  && ok "a list value carries the tag: v >> 48 == 0x7FFF" || no "tag2 tag bits"
[ "$(printf '%s' '0 1-T N E' | gc)" = "1" ] && ok "T: -1 is still an int" || no "tag2 -1"
[ "$(printf '%s' '0 1 63\shl- T N E' | gc)" = "1" ] && ok "T: -2^63 is an int" || no "tag2 min int"
[ "$(printf '%s' '0 1000000000000000-T N E 0 1000000000000000- 7+N E' | gc)" = "$(printf '1\n-999999999999993')" ] \
  && ok "a large negative is an int, and bare + is scalar on it" || no "tag2 big negative"
[ "$(printf '%s' '1 48\shl T N E 32767 48\shl1\rsub T N E 1 63\shl1\rsub T N E 5⍳T N E' | gc)" = "$(printf '1\n1\n1\n0')" ] \
  && ok "T: 2^48 and 0x7FFF<<48 - 1 are ints; since W17 2^63-1 (tagged, but no heap there) is an int too" || no "tag2 edges"
[ "$(printf '%s' '5⍳→x←x T N E ←x Q E ←x 10+Q E' | gc)" = "$(printf '0\n0 1 2 3 4 \n10 11 12 13 14 ')" ] \
  && ok "a list round-trips through →x/←x and still vectorizes" || no "tag2 var round trip"
# Lists of lists: R's result stored as an element stays a tagged list, so it
# indexes, measures and vectorizes like the outer one.
[ "$(printf '%s' '2A 1&\store 3⍳&8\radd\store 32767 48\shl| "T N E "0 I T N E "0 I Q E 0 I 100+Q E' | gc)" = "$(printf '0\n0\n0 1 2 \n100 101 102 ')" ] \
  && ok "a list of lists stores and indexes; the inner element is a tagged list" || no "tag2 nested"
[ "$(printf '%s' ':s3⍳;3⍳\refs M "L N E 1 I"L N E ∑N E' | gc)" = "$(printf '3\n3\n3')" ] \
  && ok "map building a list per element (inner lists keep the tag)" || no "tag2 map of lists"
# A hand-built block from A is a raw address: every list word accepts it (the
# masking is idempotent), but it is an INT to T and the bare operators until it
# is tagged with 32767 48≪|.
[ "$(printf '%s' '3A 2&\store 5&8\radd\store 6&16\radd\store "S N E "T N E 32767 48\shl| 1+Q E' | gc)" = "$(printf '11\n1\n6 7 ')" ] \
  && ok "hand-built list: list words take it raw; tagging it makes it vectorize" || no "tag2 hand-built"

# @@ W9-2B-CHECKS @@
echo "Runtime checks (W9-2B): I bounds, ÷ ∣ divide by zero — message on fd 2, exit 1"
# Before W9-2B `3⍳9⊇Ṅ` printed whatever cell lay past the block (0) and exit 0,
# and `7 0÷` died of SIGFPE (status 136).  w92b runs a prelude program and
# prints its status; stdout and stderr land in $TMP/c.out / $TMP/c.err.
w92b(){ cat "$TMP/pre.gb" <(python3 tools/codepage.py encode) | "$TMP/golf2" > "$TMP/c" 2>/dev/null \
          && chmod +x "$TMP/c" && "$TMP/c" > "$TMP/c.out" 2> "$TMP/c.err"; echo "$?"; }
w92bdied(){ [ "$1" = 1 ] && [ "$(cat "$TMP/c.err")" = "GOLF: $2" ] && [ "$(cat "$TMP/c.out")" = "$3" ]; }
w92bdied "$(printf '%s' '7N E 3R 9 I N E' | w92b)" "index out of range" "7" \
  && ok "3⍳ then ⊇9: exit 1, message on fd 2, only the earlier 7 on fd 1" || no "index past the end"
w92bdied "$(printf '%s' '3R 3 I N E' | w92b)" "index out of range" "" \
  && ok "index == len is out of range" || no "index == len"
w92bdied "$(printf '%s' '3R 0 1- I N E' | w92b)" "index out of range" "" \
  && ok "a negative index is out of range (one unsigned compare)" || no "negative index"
w92bdied "$(printf '%s' '0R 0 I N E' | w92b)" "index out of range" "" \
  && ok "any index into the empty list is out of range" || no "empty-list index"
[ "$(printf '%s' '5R 0 I N E 5R 4 I N E 5R2*3 I N E' | gc)" = "$(printf '0\n4\n6')" ] \
  && ok "valid indexes unchanged (first, last, a computed list)" || no "valid index"
[ "$(printf '%s' '4R\ref\dblM S N E 3R 4R \ref\radd Z Q E 6R V Q E' | gc)" = "$(printf '12\n0 2 4 \n5 4 3 2 1 0 ')" ] \
  && ok "map / zip / reverse (I in their loops) unchanged" || no "loops over I"
w92bdied "$(printf '%s' '7 0\sdv N E' | w92b)" "divide by zero" "" \
  && ok "7 0÷: exit 1 with the message, not SIGFPE" || no "÷ by zero"
w92bdied "$(printf '%s' '5N E 7 0\smd N E' | w92b)" "divide by zero" "5" \
  && ok "7 0∣: exit 1 with the message, earlier output kept" || no "∣ by zero"
w92bdied "$(printf '%s' '7 0\ref\sdv\exec N E' | w92b)" "divide by zero" "" \
  && ok "′÷ (the auto-wrapped thunk) checks too" || no "′÷ by zero"
[ "$(printf '%s' '7 0\sdv' | atom 2>&1; echo "rc=$?")" = "$(printf 'GOLF: divide by zero\nrc=1')" ] \
  && ok "the bare ÷ template checks without the prelude" || no "bare ÷ by zero"
[ "$(printf '%s' '7 2\sdv N E 0 7-2\sdv N E 7 0 2-\sdv N E 0 7- 0 2-\sdv N E' | gc)" = "$(printf -- '3\n-3\n-3\n3')" ] \
  && ok "÷ signed, truncating, unchanged: 7/2 -7/2 7/-2 -7/-2 = 3 -3 -3 3" || no "÷ signs"
[ "$(printf '%s' '7 2\smd N E 0 7-2\smd N E 7 0 2-\smd N E 0 7- 0 2-\smd N E' | gc)" = "$(printf -- '1\n-1\n1\n-1')" ] \
  && ok "∣ signed, sign of the dividend, unchanged: 1 -1 1 -1" || no "∣ signs"
# INT64_MIN ÷ -1 is the other x86 #DE.  Defined, wrapping: ÷ is INT64_MIN, ∣ is 0.
[ "$(printf '%s' '1 63\shl 0 1-\sdv N E 1 63\shl 0 1-\smd N E 5 0 1-\sdv N E 5 0 1-\smd N E' | gc)" \
    = "$(printf -- '-9223372036854775808\n0\n-5\n0')" ] \
  && ok "INT64_MIN ÷ -1 = INT64_MIN and ∣ -1 = 0 (no trap); 5 ÷ -1 = -5" || no "INT64_MIN / -1"
[ "$(printf '%s' '5N E 7 0\sdv N E' | gref; echo "rc=$?")" = "$(printf '5\nrc=1')" ] \
  && [ "$(printf '%s' '7 0 2-\sdv N E 1 63\shl 0 1-\smd N E' | gref)" = "$(printf -- '-3\n0')" ] \
  && ok "oracle: golfref emits the same checked ÷ ∣" || no "oracle ÷ ∣"

# @@ W9-2C-GUARD @@
echo "Return-stack guard (W9-2C): the page below the return stack is PROT_NONE"
# STARTUP2 mprotects [0x4F1000, 0x4F2000), so a runaway recursion faults on the
# guard (SIGSEGV, 139) before it reaches the 0x4F bank, the variable bank or the
# code arena.  Before W9-2C a 200,000-deep plain recursion exited 0 having
# silently overwritten all three.  w9g compiles its argument and leaves the exit
# status in $w9grc and (bounded) stdout in $w9gout; it is called directly, not at
# the end of a pipe, so the two variables survive.  The braces send bash's own
# "Segmentation fault" notice to /dev/null with the program's stderr.
w9g(){ printf '%s' "$1" | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - \
         | "$TMP/golf2" > "$TMP/p" 2>/dev/null && chmod +x "$TMP/p"
       { "$TMP/p" > "$TMP/w9g.out"; } 2>/dev/null; w9grc=$?
       w9gout=$(head -c 64 "$TMP/w9g.out"); }
w9g ':r"[^]\dec r;200000 r N E'
[ "$w9grc" = 139 ] && [ -z "$w9gout" ] \
  && ok "200,000-deep plain : recursion dies with SIGSEGV (139) instead of exiting 0" \
  || no "200,000-deep recursion: rc $w9grc, output '$w9gout' (want 139, nothing)"
# Since M-FRAME2 (W9-4D) a ⊡ frame is one cell per local named, so the word
# names all eight one-letter locals to keep its 72-byte frame.
# W13-A: the word is r, not c — it names a local c, and a bare c is that
# local since S4 (bare locals), so `c` would no longer recurse.
w9g '\dlocr\lseta\lgetb\lgetc\lgetd\lgete\lgetf\lgetg\lgeth_______\lgeta0\slt1+[0^]\lgeta1-r;20000rN E'
[ "$w9grc" = 139 ] && [ -z "$w9gout" ] \
  && ok "a ⊡ word (72-byte frames) recursing 20,000 deep dies the same way" \
  || no "20,000-deep ⊡ recursion: rc $w9grc, output '$w9gout' (want 139, nothing)"
# The canary: every level checks that →x still holds 12345 and prints B and exits
# if not.  Unguarded (the syscall NOPed out) this prints B — the return stack
# reaches the variable bank first; guarded the fault must come first.
w9g '12345→x:r"[^]←x12345≡[66)E]\dec r;200000 r N E'
[ "$w9grc" = 139 ] && [ -z "$w9gout" ] \
  && ok "... and the fault comes before a →x canary in the variable bank is overwritten" \
  || no "canary: rc $w9grc, output '$w9gout' (want 139, nothing)"
w9g '12345→x:r"[^]←x12345≡[66)E]\dec r;138000 r N←xN E'
[ "$w9grc" = 0 ] && [ "$w9gout" = "012345" ] \
  && ok "138,000 deep (the documented ≈138k) still runs clean, canary intact" \
  || no "138,000-deep recursion: rc $w9grc, output '$w9gout'"
# Every v2 binary carries the guard, the compilers included: golf2 (built by the
# seed, which embeds the same blob) and anything golf2 emits start with STARTUP2.
# The seed itself is built by the frozen v1c with v1's startup and has none.
W9GS=$(python3 -c 'import sys; sys.path.insert(0,"tools"); import mkblob2; print(mkblob2.STARTUP2.hex())')
[ "$(od -An -tx1 -j120 -N${#W9GS} "$TMP/golf2" | tr -d ' \n' | cut -c1-${#W9GS})" = "$W9GS" ] \
  && [ "$(od -An -tx1 -j120 -N${#W9GS} "$TMP/p" | tr -d ' \n' | cut -c1-${#W9GS})" = "$W9GS" ] \
  && ok "golf2 and the programs it emits both open with the guarded STARTUP2" \
  || no "STARTUP2 (with guard) not at offset 120 of golf2 / an emitted program"

# @@ W9-3A-NAMES @@
echo "Long names (M2): ‹name› wherever a one-byte name can stand, forward references"
# Ten long-named words, defined with all three headers and used as calls,
# quotations and chain links.  The digits after a name are a literal, not part
# of the name: the › is what ends it.
cat > "$TMP/m2ten.golfj" <<'EOF'
:‹square›²;
:‹cube›"‹square›*;
:‹inc›⊕;
:‹dec›⊖;
:‹double›⊗;
:‹half›⊘;
⊚‹mean›∑≢÷;
⊚‹sumsq›′‹square›€∑;
⊡‹hyp›⇒a⇒b⇐a‹square›⇐b‹square›+;
:‹ten›10;
5‹square›Ṅ␤3‹cube›Ṅ␤‹ten›‹inc›‹double›‹half›‹dec›Ṅ␤
5⍳‹mean›Ṅ␤4⍳‹sumsq›Ṅ␤3 4‹hyp›Ṅ␤
EOF
tools/golfc -P -j "$TMP/m2ten.golfj" "$TMP/m2ten" 2>/dev/null   # -P: the whole prelude, as pre.gb (W13-I)
[ "$("$TMP/m2ten" 2>/dev/null | tr '\n' ' ')" = "25 27 10 2 14 25 " ] \
  && ok "ten long-named words: :, ⊚ and ⊡ headers, calls, ′ inside a chain" || no "ten long names"
python3 tools/codepage.py encode < "$TMP/m2ten.golfj" | cat "$TMP/pre.gb" - > "$TMP/m2ten.src"
python3 boot/golfref.py < "$TMP/m2ten.src" > "$TMP/m2ten.ref" 2>/dev/null
cmp -s "$TMP/m2ten" "$TMP/m2ten.ref" \
  && ok "oracle: identical bytes for the long-name program" || no "oracle long-name bytes"
[ "$(printf '%s' ':\lnamesq\rname\sqr;7\lnamesq\rname N E' | gc)" = "49" ] \
  && ok "the ASCII spelling \\lname…\\rname is the same token" || no "lname/rname mnemonics"
# A long name's cell is 0x4E0000 + 8*(256+index) — past every one-byte name's —
# so ‹a› and a, ‹count› and c are four different variables.
[ "$(printf '%s' '1→a2→‹a›3→c4→‹count›←aṄ←‹a›Ṅ←cṄ←‹count›Ṅ' | gc)" = "1234" ] \
  && ok "long-named variables never collide with one-byte ones" || no "long variables"
[ "$(printf '%s' '0 7-→‹neg›←‹neg›Ṅ 4294967296→‹big›←‹big›Ṅ' | gc)" = "-74294967296" ] \
  && ok "... and are full 64-bit cells, like the bank they extend" || no "long variables 64-bit"
[ "$(printf '%s' ':‹twice›⊗;4⍳′‹twice›€⍕␤5′‹twice›⍎Ṅ' | gc)" = "$(printf '0 2 4 6 \n10')" ] \
  && ok "′‹name› is a quotation for € and ⍎" || no "quotation of a long name"
[ "$(printf '%s' '⊚‹avg›∑≢÷;6⍳‹avg›Ṅ:‹s›∑;:‹l›≢;⊚‹avg2›‹s›‹l›÷;8⍳‹avg2›Ṅ' | gc)" = "23" ] \
  && ok "a chain definition with a long name, and with long-named links" || no "chain with a long name"
# Mutual recursion: ‹even› calls ‹odd› before ‹odd› exists.  The call is emitted
# with a placeholder on ‹odd›'s pending list and patched by its definition.
# Zero is true, so 0 = yes.
[ "$(printf '%s' ':‹even›"[_0^]⊖‹odd›;:‹odd›"[_1^]⊖‹even›;10‹even›Ṅ7‹even›Ṅ7‹odd›Ṅ1000‹odd›Ṅ' | gc)" = "0101" ] \
  && ok "mutual recursion :‹even›…‹odd›…; :‹odd›…‹even›…; is correct" || no "mutual recursion"
[ "$(printf '%s' '3′‹later›⍎Ṅ:‹later›⊗;′‹later›_' | gc)" = "6" ] \
  && ok "′ of a long name defined further down (a jmp thunk, patched)" || no "forward quotation"
[ "$(printf '%s' ':‹ab›1;:‹abc›2;:‹a›3;‹abc›Ṅ‹ab›Ṅ‹a›Ṅ' | gc)" = "213" ] \
  && ok "‹ab› ‹abc› ‹a› are three names (no prefix collision)" || no "long-name prefixes"
[ "$(printf '%s' '5‹nope›Ṅ' | und)" = "2" ] && [ "$(cat "$TMP/u.err")" = "GOLF: undefined word ‹nope› at line 1" ] \
  && [ ! -s "$TMP/u.out" ] \
  && ok "a long name never defined: GOLF: undefined word ‹nope›, exit 2, no binary" || no "undefined long name"
[ "$(printf '%s' ':‹f›‹g›;1Ṅ' | und)" = "2" ] && [ "$(cat "$TMP/u.err")" = "GOLF: undefined word ‹g› at line 1" ] \
  && ok "... reported at end of input, even from inside a definition" || no "undefined long name in a body"
[ "$(printf '%s' '5qṄ' | und)" = "2" ] && [ "$(cat "$TMP/u.err")" = "GOLF: undefined word q at line 1" ] \
  && ok "a one-byte name never defined: same message as before (at end of input since W10-A)" || no "one-byte undefined regression"
[ "$(printf '%s' '‹a b›' | und)" = "2" ] && [ "$(cat "$TMP/u.err")" = "GOLF: bad long name ‹a› at line 1" ] \
  && ok "a byte outside 0-9 A-Z a-z _ - is rejected" || no "bad long-name byte"
[ "$(printf '%s' '‹›' | und)" = "2" ] && [ "$(printf '%s' '‹abc' | und)" = "2" ] \
  && [ "$(printf '%s' '‹abcdefghijabcdefghijabcdefghijabcdefghijabcdefghijabcdefghijk›' | und)" = "2" ] \
  && ok "an empty, unterminated or 61-byte long name is rejected" || no "empty/unterminated/long"
# The prelude's own long names (W9-4C on) share the 1024 (256 until W10-A): und
# compiles with the prelude, so the user program's first refused name is
# number 1025 - P.
w93p=$(grep -a -v '^ *#' lib/prelude.golfj | grep -a -oE '‹[0-9A-Za-z_-]+›' | sort -u | wc -l | tr -d ' ')
# W16: the whole prelude no longer leaves room in the 192 KB image for ~450
# empty words, so these two tests compile with the prelude pruned (as golfc
# does) and count the long names of what is kept, w93q (an empty program's).
undp(){ python3 tools/codepage.py encode > "$TMP/up.gb" \
  && python3 tools/golfprune.py "$TMP/pre.gb" "$TMP/up.gb" > "$TMP/u.src" && cat "$TMP/up.gb" >> "$TMP/u.src"
  "$TMP/golf2" < "$TMP/u.src" > "$TMP/u.out" 2>"$TMP/u.err"; echo "$?"; }
# pn PROG: the number of long names in the prelude pruned for PROG.
pn(){ printf '%s' "$1" | python3 tools/codepage.py encode > "$TMP/up0.gb"
  python3 tools/golfprune.py "$TMP/pre.gb" "$TMP/up0.gb" | python3 -c 'import sys,re; print(len(set(re.findall(rb"\xb4([^\xb5]*)\xb5", sys.stdin.buffer.read()))))'; }
w93q=$(pn '')
w93n=""; for k in $(seq 1 $((1025 - w93q))); do w93n="$w93n:‹w$k›;"; done
[ "$(printf '%s' "$w93n" | undp)" = "2" ] && [ "$(cat "$TMP/u.err")" = "GOLF: too many long names ‹w$((1025 - w93q))› at line 1" ] \
  && [ "$(printf '%s' "${w93n%:*}" | undp)" = "0" ] \
  && ok "the 1025th long name is refused (1024 fit the table; $w93q of them are the pruned prelude's)" || no "too many long names"
# The other half of the contract: a program without ‹ compiles to the bytes it
# always did.  Against the compiler logic of the commit before M2 (rebuilt with
# today's blob, so a template change elsewhere does not count) when this clone
# has that commit; against the oracle's untouched one-byte path when it does not.
W93BASE=102ab8c
w93ref=""
if git cat-file -e "$W93BASE^{commit}" 2>/dev/null \
   && git show "$W93BASE:expanded/self/golf2.golfj" > "$TMP/pre-m2.golfj" 2>/dev/null; then
  python3 - "$TMP/pre-m2.golfj" > "$TMP/pre-m2.golf" <<'PY'
import sys; sys.path.insert(0, "tools"); import mkblob2, codepage
enc = codepage.encode(open(sys.argv[1], encoding="utf-8").read())
sys.stdout.buffer.write(enc.replace(mkblob2.BLOB_MARKER, mkblob2.blob_escape()))
PY
  "$TMP/golf2" < "$TMP/pre-m2.golf" > "$TMP/pre-m2" 2>/dev/null && chmod +x "$TMP/pre-m2" && w93ref=pre-m2
fi
# Since W9-4C the prelude itself defines long-named words (‹readall› …), which
# a pre-M2 compiler cannot read, so this comparison feeds both compilers the
# prelude with every `:‹name›…;` definition cut out (the encoded bytes, walked
# so a `;` inside “…“ or after ' does not end one), and skips the examples that
# use ‹ themselves — the contract under test is "a program without ‹".
# Since W11-0 one-byte words call a long name too (I, ∘ and ⌫ raise their
# errors through ‹throw›): such a call outside a definition is cut as well,
# which leaves those failure paths without their exit — harmless, as both
# compilers get the same cut prelude and nothing here takes a failure path.
# Since W11-1C the printers N E O J Q emit through ‹_1c_put› (the output
# buffer): that call is cut to a raw `)` instead, so the cut prelude still
# prints, unbuffered, exactly what it used to.
# Since W11-2D the list words enter through ‹_2d_chk› (the mask plus the
# use-after-free check) and their loops index through ‹_2d_ix›: those calls
# are cut to the bare mask `16\shl16>` and to `I`, what they replaced.
python3 - lib/prelude.golfj > "$TMP/pre-m1.gb" <<'PY'
import sys; sys.path.insert(0, "tools"); import mkblob2, codepage
import re
src = open(sys.argv[1], encoding="utf-8").read()
b = codepage.encode(src)
# W18: a one-byte word that calls a native routine ‹_nX› (A, ⧺ ↑ …) gets the
# routine's blob inline instead, `N bytes then ⍎, which is what the call runs.
nat = {}
for m in re.finditer(rb":" + bytes([mkblob2.LNAME_BYTE]) + rb"(_n\w+)" + bytes([mkblob2.RNAME_BYTE]) + rb"`(\d+) ", b):
    e = m.end() + int(m.group(2)) + len(codepage.encode("⍎"))
    nat[m.group(1)] = b[m.start(1) + len(m.group(1)) + 1:e]
# W19: a routine mknative.py writes as its Golf twin instead (`:‹_nA›1;`) gets
# that body inline, when it is a plain one with no long name in it.
L, R = bytes([mkblob2.LNAME_BYTE]), bytes([mkblob2.RNAME_BYTE])
for m in re.finditer(rb":" + L + rb"(_n\w+)" + R + rb"([^" + L + rb";`]*);", b):
    nat[m.group(1)] = m.group(2)
out, i, skip = bytearray(), 0, False
while i < len(b):
    c = b[i]
    if c in (0x3A, mkblob2.FRAME_BYTE) and b[i+1:i+2] == bytes([mkblob2.LNAME_BYTE]): skip = True   # W13-D: ⊡‹name› too
    if c == mkblob2.LNAME_BYTE and not skip:
        j = b.index(mkblob2.RNAME_BYTE, i) + 1
        if b[i+1:j-1] == b"_1c_put": out += b")"   # W11-1C: the raw byte write
        if b[i+1:j-1] == b"_2d_chk": out += codepage.encode("16\\shl16>")   # W11-2D: the bare mask
        if b[i+1:j-1] == b"_2d_ix": out += b"I"   # W11-2D: the loops' index is I
        if b[i+1:j-1] in nat: out += nat[b[i+1:j-1]]   # W18: the native blob inline
        i = j; continue
    if c == 0x27: n = 2
    elif c == 0x60:   # a raw blob: `N, one space, N bytes (W18's NATIVE block)
        j = i + 1
        while 48 <= b[j] <= 57: j += 1
        n = j + 1 + int(b[i+1:j]) - i
    elif c == mkblob2.STR_BYTE: n = b.index(mkblob2.STR_BYTE, i + 1) + 1 - i
    else: n = 1
    if not skip: out += b[i:i+n]
    elif c == 0x3B: skip = False
    i += n
if mkblob2.LNAME_BYTE in out: sys.exit(1)
sys.stdout.buffer.write(out)
PY
cp "$TMP/pre-m1.gb" "$TMP/pre1.gb"   # W9-4B part 2 tests below use this name
w93bad=""; w93n=0; w93f=0
for f in examples/*.golfj examples/bitwise.g2 examples/v1/*.golf gtools/*.golfj; do
  case "$f" in *.golfj) grep -qF '‹' "$f" && continue;; esac
  case "$f" in
    *.golfj) { cat "$TMP/pre-m1.gb"
               case "$f" in gtools/*) for l in lib/t*.golfj; do python3 tools/codepage.py encode < "$l"; done;; esac
               python3 tools/codepage.py encode < "$f"; } > "$TMP/w93.src";;
    *.g2) cat "$TMP/pre-m1.gb" "$f" > "$TMP/w93.src";;
    *) cp "$f" "$TMP/w93.src";;
  esac
  "$TMP/golf2" < "$TMP/w93.src" > "$TMP/w93.new" 2>/dev/null
  # W11-1E: the pre-M2 logic leaves v1's fixed p_filesz (0x10000) in the header;
  # today's compilers write the image's size there, so the old output gets the same.
  if [ "$w93ref" = pre-m2 ]; then "$TMP/pre-m2" < "$TMP/w93.src" > "$TMP/w93.old" 2>/dev/null
    python3 -c 'import sys; f=sys.argv[1]; b=bytearray(open(f,"rb").read()); b[96:104]=len(b).to_bytes(8,"little"); open(f,"wb").write(b)' "$TMP/w93.old"
  else python3 boot/golfref.py < "$TMP/w93.src" > "$TMP/w93.old" 2>/dev/null; fi
  # M-FRAME2 (W9-4D) deliberately changed what a ⊡ word compiles to (its frame
  # is sized to its locals), so a program using ⊡ is held to the same OUTPUT
  # as the pre-M2 build instead; every other program still to the same bytes.
  if grep -q '⊡\|\\dloc' "$f"; then
    chmod +x "$TMP/w93.new" "$TMP/w93.old"
    w93o=$("$TMP/w93.old" 2>&1 </dev/null); w93w=$("$TMP/w93.new" 2>&1 </dev/null)
    { [ -n "$w93o" ] && [ "$w93o" = "$w93w" ]; } || w93bad="$w93bad $f(output)"
    w93f=$((w93f+1))
  else cmp -s "$TMP/w93.new" "$TMP/w93.old" || w93bad="$w93bad $f"; fi
  w93n=$((w93n+1))
done
[ -z "$w93bad" ] && [ "$w93n" -gt 20 ] && [ -s "$TMP/pre-m1.gb" ] && [ "$w93f" -ge 1 ] \
  && ok "every existing example and gtools program compiles to the same bytes as before M2 (${w93ref:-oracle}, $w93n programs; the $w93f using ⊡ to the same output, M-FRAME2)" \
  || no "M2 changed the bytes of:$w93bad"

# @@ W9-3B-NESTED @@
echo "Nested lists (W9-3B): recursive ⍕, ≣ match, ⍤ depth, + - * ⌈ ⌊ to any depth"
# Before W9-3B `3⍳′⍳€⍕` printed three heap addresses and `+` stopped one level
# down.  `:s⍳′⍳€;4⍳′s€` is a depth-3 list [[],[[]],[[],[0]],[[],[0],[0,1]]].
[ "$(printf '%s' '5⍳⍕␤0⍳⍕␤' | gc)" = "$(printf '0 1 2 3 4 \n')" ] \
  && ok "⍕ of a flat list (and an empty one) prints exactly as before" || no "w93b flat show"
[ "$(printf '%s' '3⍳′⍳€⍕' | gc)" = "[] [0] [0 1] " ] \
  && ok "⍕ prints inner lists in brackets: 3⍳′⍳€ -> [] [0] [0 1]" || no "w93b nested show"
[ "$(printf '%s' ':s⍳′⍳€;4⍳′s€⍕' | gc)" = "[] [[]] [[] [0]] [[] [0] [0 1]] " ] \
  && ok "⍕ recurses to depth 3" || no "w93b depth-3 show"
[ "$(printf '%s' ':p"⍕␤;:s⍳′⍳€;3⍳′s€′p€⍕' | gc)" = "$(printf '\n[] \n[] [0] \n[] [[]] [[] [0]] ')" ] \
  && ok "⍕ called from inside a map leaves the map's scratch intact" || no "w93b show in map"
[ "$(printf '%s' '3⍳3⍳≣Ṅ␤3⍳2⍳≣Ṅ␤3 3≣Ṅ␤3 4≣Ṅ␤' | gc)" = "$(printf -- '-1\n0\n-1\n0')" ] \
  && ok "≣: equal/unequal flat lists and ints (-1 true, 0 false)" || no "w93b match flat"
[ "$(printf '%s' '3 3⍳≣Ṅ␤3⍳3≣Ṅ␤0⍳0≣Ṅ␤' | gc)" = "$(printf '0\n0\n0')" ] \
  && ok "≣: an int never matches a list" || no "w93b match int-list"
[ "$(printf '%s' '3⍳′⍳€3⍳′⍳€≣Ṅ␤3⍳′⍳€4⍳′⍳€≣Ṅ␤3⍳′⍳€3⍳≣Ṅ␤:s⍳′⍳€;4⍳′s€4⍳′s€≣Ṅ␤4⍳′s€4⍳′⍳€≣Ṅ␤' | gc)" = "$(printf -- '-1\n0\n0\n-1\n0')" ] \
  && ok "≣ recurses: equal nested lists match; length, shape or depth mismatches do not" || no "w93b match nested"
[ "$(printf '%s' '5⍤Ṅ␤0 7-⍤Ṅ␤3⍳⍤Ṅ␤0⍳⍤Ṅ␤3⍳′⍳€⍤Ṅ␤:s⍳′⍳€;4⍳′s€⍤Ṅ␤' | gc)" = "$(printf '0\n0\n1\n1\n2\n3')" ] \
  && ok "⍤: int 0, flat list 1, empty list 1, list of lists 2, depth 3" || no "w93b depth"
[ "$(printf '%s' '3⍳′⍳€ 10+⍕␤10 3⍳′⍳€-⍕␤3⍳′⍳€ 3*⍕␤' | gc)" = "$(printf '[] [10] [10 11] \n[] [10] [10 9] \n[] [0] [0 3] ')" ] \
  && ok "bare + - * broadcast a scalar into every depth (both sides)" || no "w93b deep scalar"
[ "$(printf '%s' ':s⍳′⍳€;4⍳′s€ 100+⍕' | gc)" = "[] [[]] [[] [100]] [[] [100] [100 101]] " ] \
  && ok "bare + broadcasts through three levels" || no "w93b deep scalar 3"
[ "$(printf '%s' '3⍳′⍳€"+⍕␤3⍳′⍳€"*⍕␤3⍳′⍳€ 3⍳+⍕␤' | gc)" = "$(printf '[] [0] [0 2] \n[] [0] [0 1] \n[] [1] [2 3] ')" ] \
  && ok "two nested lists combine elementwise; list+list of lists broadcasts per element" || no "w93b deep elementwise"
[ "$(printf '%s' '3⍳′⍳€ 0 5-⌊⍕␤3⍳′⍳€ 1⌈⍕␤3⍳′⍳€ 7∔⍕␤' | gc)" = "$(printf '[] [-5] [-5 -5] \n[] [1] [1 1] \n[] [7] [7 8] ')" ] \
  && ok "⌊ ⌈ stay signed at depth; ∔ called directly recurses too" || no "w93b deep min/max"

# @@ W9-3C-FREE @@
echo "M-MEM2 (W9-3C): ⌫ free — a size-classed free list in front of A's bump pointer"
# Every A block has a header cell [cap] in front of the address A returns; ⌫
# pushes a block on its class's list (heads at 0x4F00C0..0x4F00F8) and A pops
# the head of the matching class before bumping.  The program break (0⌸) is the
# witness: a loop that frees what it maps stays flat, the same loop without ⌫
# climbs by one 72-byte block per iteration (the break moves in 1 MB steps,
# so ~71 MB, not exactly 72).
[ "$(printf '%s' ':d\dbl;5R→l 0\brk→b 1000000→i{←l\refdM\free←i1-"→i0\eq}0\brk←b-N E ←l Q E' | gc)" = "$(printf '0\n0 1 2 3 4 ')" ] \
  && ok "1,000,000 × (map, ⌫): the program break does not move" || no "free loop keeps brk flat"
w93c=$(printf '%s' ':d\dbl;5R→l 0\brk→b 3000000→i{←l\refdM_←i1-"→i0\eq}0\brk←b-N E' | gc)
# W17: the collector now takes back what the loop drops (3,000,000 blocks of
# 72 bytes ran up ~216 MB of break before), so the break grows by about one
# collection threshold (64 MB).
[ "$w93c" -lt 100663296 ] 2>/dev/null \
  && ok "the same loop without ⌫ keeps the break bounded: the collector frees it ($w93c bytes)" || no "no-free loop: break grew '$w93c', want < 96 MB (W17 collector)"
[ "$(printf '%s' '5R"→a\free 5R←a\rsub1\rlt N E 3A"→b\free 3A←b\rsub1\rlt N E' | gc)" = "$(printf -- '-1\n-1')" ] \
  && ok "a freed block is reused by the next same-size request (tagged list and raw A block)" || no "free reuse"
# Classes are powers of two (4 8 … 256 cells) so any request of the class fits:
# 5R takes 6 cells, 7R 8 — both class 8.  Above 256 cells one list, head-only fit.
[ "$(printf '%s' '5R→a←a\free 7R"←a\rsub1\rlt N E Q E 1000R→a←a\free 900R"←a\rsub1\rlt N E∑N E' | gc)" = "$(printf -- '-1\n0 1 2 3 4 5 6 \n-1\n404550')" ] \
  && ok "reuse within a size class (5⍳→7⍳, 1000⍳→900⍳), contents fresh" || no "class reuse"
[ "$(printf '%s' '5R→a←a\free 100R"←a\rsub1\rlt N E∑N E 5R←a\rsub1\rlt N E 1000R\free 2000R∑N E' | gc)" = "$(printf -- '0\n4950\n-1\n1999000')" ] \
  && ok "a different-size request bumps instead; the freed block waits for its own class" || no "different sizes"
[ "$(printf '%s' '5R→a 5R→b ←a\free←b\free 5R←b\rsub1\rlt N E 5R←a\rsub1\rlt N E 5R"←a\rsub1\rlt N E ←b\rsub1\rlt N E' | gc)" = "$(printf -- '-1\n-1\n0\n0')" ] \
  && ok "the free list is LIFO; once it is empty A bumps a fresh block" || no "free list LIFO"
[ "$(printf '%s' '5R"→a\free 5R\free 5R←a\rsub1\rlt N E' | gc)" = "-1" ] \
  && ok "a reused block can be freed again (A restores its header)" || no "free after reuse"
[ "$(printf '%s' ':s3R;4R\refsM"0 I\free"1 I\free\free 3R"Q E 3R Q E' | gc)" = "$(printf '0 1 2 \n0 1 2 ')" ] \
  && ok "freeing inner lists and the outer list of a list of lists" || no "nested free"
w93cf(){ cat "$TMP/pre.gb" <(python3 tools/codepage.py encode) | "$TMP/golf2" > "$TMP/c" 2>/dev/null \
           && chmod +x "$TMP/c" && "$TMP/c" > "$TMP/c.out" 2> "$TMP/c.err"; echo "$?"; }
w93cdied(){ [ "$1" = 1 ] && [ "$(cat "$TMP/c.err")" = "GOLF: $2" ] && [ "$(cat "$TMP/c.out")" = "$3" ]; }
w93cdied "$(printf '%s' '7N E 7\free 8N E' | w93cf)" "free of a non-heap value" "7" \
  && ok "⌫ of an int: exit 1, message on fd 2" || no "free of an int"
w93cdied "$(printf '%s' '“abc“\free' | w93cf)" "free of a non-heap value" "" \
  && ok "⌫ of a string literal (code segment) is refused too" || no "free of a string"
w93cdied "$(printf '%s' '5R"\free\free' | w93cf)" "double free" "" \
  && ok "⌫ twice on one block: exit 1, double free" || no "double free"
[ "$(printf '%s' ':d\dbl;5R→l 3→i{←l\refdM"Q E\free←i1-"→i0\eq}100R\refdM\free 9R∑N E' | gref)" \
    = "$(printf '%s' ':d\dbl;5R→l 3→i{←l\refdM"Q E\free←i1-"→i0\eq}100R\refdM\free 9R∑N E' | gc)" ] \
  && ok "oracle: golfref runs the same free list" || no "oracle free"

# @@ W9-4A-LISTWORDS1 @@
echo "List words (W9-4A): ⧺ cat, ↑ take, ↓ drop — new tagged lists, inputs untouched"
[ "$(printf '%s' '2⍳2⍳⧺⍕' | gc)" = "0 1 0 1 " ] && ok "⧺: 2⍳2⍳⧺ -> 0 1 0 1" || no "cat basic"
[ "$(printf '%s' '0⍳3⍳⧺⍕E 3⍳0⍳⧺⍕E 0⍳0⍳⧺≢N E 3⍳4⍳⧺≢N E' | gc)" = "$(printf '0 1 2 \n0 1 2 \n0\n7')" ] \
  && ok "⧺: empty on either side / both, result length via ≢" || no "cat empty/len"
[ "$(printf '%s' '“foo“⊃“bar“⊃⧺⊐E' | gc)" = "foobar" ] && ok "⧺ of two strings' code lists, printed by ⊐" || no "cat strings"
[ "$(printf '%s' '3⍳2⍳⧺T N E 3⍳2⍳⧺10+⍕' | gc)" = "$(printf '0\n10 11 12 10 11 ')" ] \
  && ok "⧺'s result is a tagged list (T, bare + vectorizes)" || no "cat tag"
[ "$(printf '%s' '5⍳0↑≢N E 5⍳5↑⍕E 5⍳9↑⍕E 5⍳2↑⍕E 0⍳3↑≢N E' | gc)" = "$(printf '0\n0 1 2 3 4 \n0 1 2 3 4 \n0 1 \n0')" ] \
  && ok "↑: n=0, n=len, n>len (whole list), 2, empty input" || no "take"
[ "$(printf '%s' '5⍳0 2-↑⍕E 5⍳0 9-↑⍕E 5⍳0 1 63≪-↑⍕E' | gc)" = "$(printf '3 4 \n0 1 2 3 4 \n0 1 2 3 4 ')" ] \
  && ok "↑: n<0 takes the last |n| (APL), clamped; -2^63 too" || no "take negative"
[ "$(printf '%s' '5⍳0↓⍕E 5⍳5↓≢N E 5⍳9↓≢N E 5⍳2↓⍕E 0⍳3↓≢N E' | gc)" = "$(printf '0 1 2 3 4 \n0\n0\n2 3 4 \n0')" ] \
  && ok "↓: n=0, n=len, n>len (empty), 2, empty input" || no "drop"
[ "$(printf '%s' '5⍳0 2-↓⍕E 5⍳0 9-↓≢N E 0⍳0 3-↓≢N E 5⍳0 1 63≪-↓≢N E' | gc)" = "$(printf '0 1 2 \n0\n0\n0')" ] \
  && ok "↓: n<0 drops the last |n| (APL), clamped" || no "drop negative"
[ "$(printf '%s' '5⍳2↑T N E 5⍳2↓T N E' | gc)" = "$(printf '0\n0')" ] && ok "↑/↓ results are tagged lists" || no "take/drop tag"
[ "$(printf '%s' '3⍳→a 2⍳→b ←a←b⧺_ ←a 1↑_ ←a 1↓_ ←a 0 1-↑_ ←a⍕E ←b⍕E' | gc)" = "$(printf '0 1 2 \n0 1 ')" ] \
  && ok "⧺/↑/↓ leave their inputs unchanged" || no "inputs unchanged"
[ "$(printf '%s' '2A 1&\store 3⍳&8\radd\store 32767 48≪| 5⍳1↑⧺"≢N E"0⊇100+⍕E 1⊇N E' | gc)" = "$(printf '2\n100 101 102 \n0')" ] \
  && ok "⧺ carries a nested (tagged inner) list through unchanged" || no "cat nested"
tools/golfc -j examples/listwords.golfj "$TMP/lw" 2>/dev/null
LWOUT=$(printf '0 1 2 0 1 \n0 1 \n2 3 4 5 \n4 5 \n0 1 2 3 \n6\ngol is fun')
[ "$("$TMP/lw" 2>/dev/null)" = "$LWOUT" ] && ok "golfc examples/listwords.golfj" || no "listwords.golfj"
[ "$(oracle listwords)" = "$LWOUT" ] && ok "oracle: listwords.golfj behaves identically" || no "oracle listwords.golfj"

# @@ W9-4B-LISTWORDS2 @@
echo "List words (W9-4B): ⍋ sort (new list, signed, O(n log n)), ∊ member"
[ "$(printf '%s' '0⍳⍋≢N E 1⍳5+⍋⍕E 5⍳⍋⍕E 5⍳⌽⍋⍕E' | gc)" = "$(printf '0\n5 \n0 1 2 3 4 \n0 1 2 3 4 ')" ] \
  && ok "⍋: empty, one element, already sorted, reverse sorted" || no "sort basic"
[ "$(printf '%s' '6⍳⌽3- 4⍳⧺⍋⍕E 7⍳⌽7⍳⌽⧺0 5-+⍋⍕' | gc)" = "$(printf -- '-3 -2 -1 0 0 1 1 2 2 3 \n-5 -5 -4 -4 -3 -3 -2 -2 -1 -1 0 0 1 1 ')" ] \
  && ok "⍋: duplicates and negatives sort signed" || no "sort dup/neg"
[ "$(printf '%s' '1⍳32767 48≪1\rsub+ 1⍳0 1 63≪-+⧺ 1⍳0 1-+⧺ 1⍳5+⧺⍋⍕' | gc)" = "-9223372036854775808 -1 5 9223090561878065151 " ] \
  && ok "⍋: the full signed int range, -2^63 .. 0x7FFF<<48 - 1 (W11-1A)" || no "sort extremes"
[ "$(printf '%s' ':f7919*1000%500-;37⍳′f€⍋⍕' | gc)" = "$(python3 -c 'print(" ".join(str(x) for x in sorted(i*7919%1000-500 for i in range(37))), end=" ")')" ] \
  && ok "⍋: 37 scrambled values (odd length, runs of unequal width) match Python's sorted" || no "sort scrambled"
[ "$(printf '%s' '5⍳⌽→a ←a⍋_ ←a⍕E 5⍳⌽⍋T N E 3⍳⌽⍋10+⍕' | gc)" = "$(printf '4 3 2 1 0 \n0\n10 11 12 ')" ] \
  && ok "⍋ leaves its input unchanged and returns a tagged list" || no "sort input/tag"
[ "$(printf '%s' '3⍳′⍳€⌽′⍋€⍕' | gc)" = "[0 1] [0] [] " ] && ok "⍋ mapped over a list of lists" || no "sort in map"
W94T=$(date +%s%N)
W94B=$(printf '%s' '100000⍳"∑N E⌽"⍋"0⊇N E"99999⊇N E"∑N E≢N E 0⊇N E' | gc)
W94T=$(( ($(date +%s%N) - W94T) / 1000000 ))
[ "$W94B" = "$(printf '4999950000\n0\n99999\n4999950000\n100000\n99999')" ] && [ "$W94T" -lt 3000 ] \
  && ok "⍋ of 100,000 reversed elements: first/last right, ∑ kept, input intact, under 3 s" || no "sort 100k (${W94T} ms): $W94B"
[ "$(printf '%s' '5⍳3∊N 5⍳7∊N 5⍳0∊N 5⍳4∊N 0⍳0∊N 5⍳0 2-+0 2-∊N 5⍳0 2-+0 3-∊N 5⍳0 1-∊N' | gc)" = "01001011" ] \
  && ok "∊: hits (0) and misses (1), first/last element, negatives, empty list" || no "member"
[ "$(printf '%s' ':m→v 3⍳←v∊;5⍳′m€⍕E 3⍳′⍳€"1⊇∊N 3⍳′⍳€2⍳∊N' | gc)" = "$(printf '0 0 0 1 1 \n01')" ] \
  && ok "∊ inside a map; an inner list is found only as the same (tagged) list" || no "member map/nested"
echo "More list words (W9-4B part 2): ‹slice› ‹indexof› ‹unique› ‹flatten› (long-named prelude words)"
[ "$(printf '%s' '5⍳1 3‹slice›⍕E 5⍳0 5‹slice›⍕E 5⍳3 9‹slice›⍕E 5⍳2 0‹slice›≢N E 5⍳1 0 1-‹slice›≢N E' | gc)" \
    = "$(printf '1 2 3 \n0 1 2 3 4 \n3 4 \n0\n0')" ] \
  && ok "‹slice›: middle, whole, n clamped to what is left, n=0, n<0 -> empty" || no "slice basic"
[ "$(printf '%s' '5⍳5 1‹slice›≢N E 5⍳9 1‹slice›≢N E 5⍳0 1-1‹slice›⍕E 5⍳0 2-9‹slice›⍕E 5⍳0 9-2‹slice›⍕E 0⍳0 3‹slice›≢N E 0⍳0 1-3‹slice›≢N E' | gc)" \
    = "$(printf '0\n0\n4 \n3 4 \n0 1 \n0\n0')" ] \
  && ok "‹slice›: i=len / i>len empty; i<0 counts from the end, clamped to 0; empty input" || no "slice edges"
[ "$(printf '%s' '5⍳→a ←a1 2‹slice›T N E ←a⍕E 3⍳′⍳€1 2‹slice›⍕E' | gc)" = "$(printf '0\n0 1 2 3 4 \n[0] [0 1] ')" ] \
  && ok "‹slice›: tagged result, input untouched, inner lists carried" || no "slice tag/nested"
[ "$(printf '%s' '5⍳0‹indexof›N 5⍳4‹indexof›N 5⍳2‹indexof›N 5⍳7‹indexof›N 0⍳0‹indexof›N' | gc)" = "042-1-1" ] \
  && ok "‹indexof›: first, last, middle, absent -1, empty -1" || no "indexof basic"
[ "$(printf '%s' '3⍳3⍳⧺2‹indexof›N E 5⍳0 3-+0 1-‹indexof›N E 3⍳′⍳€"1⊇‹indexof›N E 3⍳′⍳€1⍳‹indexof›N E' | gc)" = "$(printf '2\n2\n1\n-1')" ] \
  && ok "‹indexof›: first of duplicates, negatives, an inner list only as the same tagged list" || no "indexof dup/neg/nested"
[ "$(printf '%s' '0⍳‹unique›≢N E 1⍳5+‹unique›⍕E 5⍳‹unique›⍕E 5⍳"⧺"⧺⌽‹unique›⍕E' | gc)" = "$(printf '0\n5 \n0 1 2 3 4 \n4 3 2 1 0 ')" ] \
  && ok "‹unique›: empty, one, all distinct, duplicates keep first-occurrence order" || no "unique basic"
[ "$(printf '%s' '7⍳⌽7⍳⧺0 3-+‹unique›⍕E 1⍳1 63≪+1⍳0 1-+⧺1⍳1 63≪+⧺0⍳⧺1⍳0 1-+⧺‹unique›⍕E' | gc)" \
    = "$(printf '3 2 1 0 -1 -2 -3 \n-9223372036854775808 -1 ')" ] \
  && ok "‹unique›: negatives and duplicates; -1, -2^63 and an empty tail" || no "unique neg/dup"
[ "$(printf '%s' ':h1024*;3000⍳′h€"⧺‹unique›"≢N E∑N E 5⍳→a ←a"⧺‹unique›T N E ←a⍕E' | gc)" = "$(printf '3000\n4606464000\n0\n0 1 2 3 4 ')" ] \
  && ok "‹unique›: multiples of 1024 (hash spread), tagged result, input untouched" || no "unique hash/tag"
W94U=$(date +%s)
W94UO=$(printf '%s' ':h7∣;10000⍳′h€10000⍳⌽⧺10000⍳⧺‹unique›"≢N E"0⊇N E"9999⊇N E∑N E' | gc)
W94U=$(( $(date +%s) - W94U ))
[ "$W94UO" = "$(printf '10000\n0\n7\n49995000')" ] && [ "$W94U" -lt 10 ] \
  && ok "‹unique› of 30,000 cells (10,000 distinct): first-seen order, compile+run ${W94U} s" || no "unique 10k (${W94U} s): $W94UO"
W94UB=$(printf '%s' '200000⍳"⧺‹unique›≢N' > "$TMP/u10k.golfj"; tools/golfc -j "$TMP/u10k.golfj" "$TMP/u10k" 2>/dev/null; \
        python3 -c 'import subprocess,sys,time; t=time.time(); r=subprocess.run([sys.argv[1]],capture_output=True); print(r.stdout.decode(), int((time.time()-t)*1000))' "$TMP/u10k")
[ "${W94UB% *}" = "200000" ] && [ "${W94UB#* }" -lt 1000 ] \
  && ok "‹unique› of 400,000 cells runs in ${W94UB#* } ms (hash set, not O(n²))" || no "unique 400k timing: $W94UB"
[ "$(printf '%s' '3⍳′⍳€‹flatten›⍕E :s⍳′⍳€;4⍳′s€‹flatten›⍕E 2⍳3⍳′⍳€⧺‹flatten›⍕E' | gc)" = "$(printf '0 0 1 \n0 0 0 1 \n0 1 0 0 1 ')" ] \
  && ok "‹flatten›: depth 2, depth 3, ints mixed with inner lists" || no "flatten nested"
[ "$(printf '%s' '0⍳‹flatten›≢N E :z_0⍳;5⍳‹flatten›⍕E 3⍳′z€‹flatten›≢N E 3⍳′⍳€‹flatten›⍤N E 5⍳→a ←a‹flatten›T N E ←a⍕E' | gc)" \
    = "$(printf '0\n0 1 2 3 4 \n0\n1\n0\n0 1 2 3 4 ')" ] \
  && ok "‹flatten›: empty, already flat (a copy), only empty inner lists, depth 1, tagged, input untouched" || no "flatten edges"
[ "$(printf '%s' ':‹wrap›→‹v›2A 1&\store←‹v›&8\radd\store 32767 48≪|;5⍳200→i{‹wrap›←i1-"→i0\eq}"≢N E‹flatten›⍕E' | gc)" = "$(printf '1\n0 1 2 3 4 ')" ] \
  && ok "‹flatten› of a list nested 201 deep (no recursion, so no spill frames per level)" || no "flatten deep"
[ "$(printf '%s' ':s⍳′⍳€;4⍳′s€"‹flatten›_⍕E' | gc)" = "[] [[]] [[] [0]] [[] [0] [0 1]] " ] \
  && ok "‹flatten› leaves its nested input intact" || no "flatten input"
# The prelude's long names cost one-byte programs nothing: compiled after the
# full prelude and after the prelude with the four definitions cut out (pre1.gb,
# built by the M2 check above), a program differs only by the prelude's growth,
# and the tail of the binary — at least the program's own code — is identical.
# (A CALL into a prelude word is a rel32, so it moves by exactly that growth;
# these three programs make none.)
w94s=""
for u in "'H)'i)10)" ':s"*;7s48+)' '7 3≻1+48+)9²⊕"→q←q*10%48+)'; do
  python3 tools/codepage.py encode <<< "$u" > "$TMP/w94u.gb"
  cat "$TMP/pre.gb" "$TMP/w94u.gb" | "$TMP/golf2" > "$TMP/w94a" 2>/dev/null
  cat "$TMP/pre1.gb" "$TMP/w94u.gb" | "$TMP/golf2" > "$TMP/w94b" 2>/dev/null
  "$TMP/golf2" < /dev/null > "$TMP/w94e" 2>/dev/null
  "$TMP/golf2" < "$TMP/w94u.gb" > "$TMP/w94c" 2>/dev/null
  w94s="$w94s $(python3 -c 'import sys; a,b,c,e=(open(f,"rb").read() for f in sys.argv[1:5]); n=0
while n<min(len(a),len(b)) and a[-1-n]==b[-1-n]: n+=1
print(len(a)-len(b), int(n>=len(c)-len(e)>0))' "$TMP/w94a" "$TMP/w94b" "$TMP/w94c" "$TMP/w94e")"
done
w94d=$(cat "$TMP/pre.gb" | "$TMP/golf2" 2>/dev/null | wc -c); w94d1=$(cat "$TMP/pre1.gb" | "$TMP/golf2" 2>/dev/null | wc -c)
[ "$w94s" = " $((w94d-w94d1)) 1 $((w94d-w94d1)) 1 $((w94d-w94d1)) 1" ] \
  && ok "one-byte programs: only the prelude part of the binary changes (+$((w94d-w94d1)) bytes), the program's code is identical" \
  || no "long-named prelude words changed a one-byte program's code:$w94s (prelude +$((w94d-w94d1)))"
w94ct=$(python3 -c 'import subprocess,sys,time; t=time.time(); subprocess.run([sys.argv[1]],stdin=open(sys.argv[2],"rb"),stdout=subprocess.DEVNULL); print(int((time.time()-t)*1000))' "$TMP/golf2" "$TMP/pre.gb")
[ "$w94ct" -lt 1000 ] && ok "compiling the whole prelude (four long names included) takes ${w94ct} ms" || no "prelude compile time ${w94ct} ms"
W94P=':s⍳′⍳€;5⍳1 3‹slice›⍕E 5⍳"⧺‹unique›⍕E 5⍳3‹indexof›N E 4⍳′s€‹flatten›⍕E'
[ "$(printf '%s' "$W94P" | gref)" = "$(printf '%s' "$W94P" | gc)" ] \
  && ok "oracle: golfref runs the four long-named words identically" || no "oracle long-named list words"

# @@ W9-4C-INPUT @@
echo "Input words (W9-4C): ‹readall› ‹readline› ‹words› ‹num› ‹ints› ‹args› ‹getc›"
# gc cannot feed a program stdin (its stdin IS the source), so gin compiles the
# program given as $1 and runs it on gin's own stdin, with any further
# arguments as the program's argv.
gin(){ printf '%s' "$1" | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$TMP/pin" 2>/dev/null \
         && chmod +x "$TMP/pin" && shift && "$TMP/pin" "$@"; }
[ "$(printf '1 2 3' | gin '‹ints›∑Ṅ␤')" = "6" ] && ok "NEXT_STEPS's acceptance test: '1 2 3' on stdin sums to 6" || no "ints sum"
[ "$(printf '' | gin '‹readall›≢Ṅ ‹readall›T Ṅ ‹readline›Ṅ≢Ṅ ‹ints›≢Ṅ ‹getc›Ṅ')" = "00100-1" ] \
  && ok "empty stdin: ‹readall› an empty (tagged) list, ‹readline› EOF flag 1, ‹ints› empty, ‹getc› -1" || no "empty input"
[ "$(printf 'ab\n\ncd\nlast' | gin ':‹l›‹readline›"Ṅ[⊐]␤;‹l›‹l›‹l›‹l›‹l›‹l›')" = "$(printf '0ab\n0\n0cd\n0last\n1\n1')" ] \
  && ok "‹readline› line by line: an empty line, a last line without '\\n', then EOF (and EOF again)" || no "readline lines"
[ "$(printf 'x 1\ny 2\n' | gin '‹readline›_⊐␤‹getc›Ṅ␤‹readall›⊐')" = "$(printf 'x 1\n121\n 2')" ] \
  && ok "‹readline›, ‹getc› and ‹readall› share one buffer and interleave" || no "shared buffer"
[ "$(printf 'hello\nworld\n' | gin '‹readall›⊐')" = "$(printf 'hello\nworld')" ] && ok "‹readall› echoed with ⊐ (cat)" || no "readall cat"
[ "$(printf '  foo bar\t\tbaz  ' | gin '‹readall›‹words›"≢Ṅ⍕ “   “⊃‹words›≢Ṅ 0⍳‹words›≢Ṅ')" = "3[102 111 111] [98 97 114] [98 97 122] 00" ] \
  && ok "‹words›: runs of spaces/tabs, leading/trailing blanks, no empty words; blank and empty input" || no "words"
[ "$(printf ' a\n\n b\r\nc\x0bd\x0ce' | gin '‹readall›‹words›′≢€⍕')" = "1 1 1 1 1 " ] \
  && ok "‹words› splits on all of 9-13 and 32" || no "words whitespace set"
[ "$(printf '' | gin '“-42“⊃‹num›Ṅ␤“+9x“⊃‹num›Ṅ␤“ 007“⊃‹num›Ṅ␤“abc“⊃‹num›Ṅ␤“-“⊃‹num›Ṅ␤0⍳‹num›Ṅ␤“-9223372036854775808“⊃‹num›Ṅ')" \
     = "$(printf -- '-42\n9\n7\n0\n0\n0\n-9223372036854775808')" ] \
  && ok "‹num›: signs, leading blanks, stops at a non-digit, garbage and empty give 0, -2^63" || no "num"
[ "$(printf -- ' -5\n+7 10\t\t x 3 -0 12abc' | gin '‹ints›⍕')" = "-5 7 10 0 3 0 12 " ] \
  && ok "‹ints›: negative numbers parse; a non-number word counts as 0" || no "ints negative"
[ "$(printf '' | gin '‹args›"≢Ṅ⍕' one 'a b' '')" = "3[111 110 101] [97 32 98] [] " ] \
  && [ "$(printf '' | gin '‹args›≢Ṅ')" = "0" ] \
  && ok "‹args› sees argv[1..] (a space inside one, an empty one); none gives an empty list" || no "args"
python3 -c 'import sys; sys.stdout.write("".join("%d\n" % (i*7919 % 100003 - 50000) for i in range(200000)))' > "$TMP/big.in"
W94C=$(gin '‹readall›"≢Ṅ␤∑Ṅ␤' < "$TMP/big.in")
[ "$W94C" = "$(python3 -c 'd=open("'"$TMP/big.in"'","rb").read(); print(len(d)); print(sum(d))')" ] && [ "$(wc -c < "$TMP/big.in")" -gt 1000000 ] \
  && ok "a $(wc -c < "$TMP/big.in")-byte input is read fully (length and byte sum)" || no "1 MB readall: $W94C"
[ "$(gin '‹ints›"≢Ṅ␤∑Ṅ' < "$TMP/big.in")" = "$(python3 -c 'v=[i*7919 % 100003 - 50000 for i in range(200000)]; print(len(v)); print(sum(v))')" ] \
  && ok "‹ints› of that input: 200000 numbers, sum matches Python" || no "1 MB ints"
tools/golfc -j examples/input.golfj "$TMP/input" 2>/dev/null </dev/null
[ "$(printf 'a list\n3 -4 10\n' | "$TMP/input" x y 2>/dev/null)" = "$(printf 'a list\n9\nx\ny')" ] \
  && ok "golfc examples/input.golfj (first line, sum of the rest, the arguments)" || no "input.golfj"
[ "$(printf 'a list\n3 -4 10\n' | oracle input)" = "$(printf 'a list\n9')" ] \
  && ok "oracle: input.golfj behaves identically (no arguments)" || no "oracle input.golfj"

# @@ W9-4D-FRAMES @@
echo "Sized frames (M-FRAME2, W9-4D): a ⊡ word reserves one cell per local it names"
# ⊡ emits `sub rbp, imm32` and every `^` an `add rbp, imm32`, each immediate left
# holding the previous site; `;` walks that list and writes 8*k into each, k the
# number of distinct locals (a..h or ‹long›) named in the definition.
w94dbin(){ printf '%s' "$1" | python3 tools/codepage.py encode | "$TMP/golf2n" > "$TMP/w94d.bin" 2>/dev/null; }  # W19: unoptimized bytes
w94dhas(){ python3 -c 'import sys; d=open(sys.argv[1],"rb").read(); print(d.count(bytes.fromhex(sys.argv[2])))' "$TMP/w94d.bin" "$1"; }
w94dbin '⊡t⇒a⇒‹b›⇐a⇐‹b›+"[^]1+;'
[ "$(w94dhas 4881ed10000000)" = 1 ] && [ "$(w94dhas 4881c510000000)" = 2 ] \
  && [ "$(w94dhas 4883ed40)" = 0 ] \
  && ok "two locals: sub rbp,16 once, add rbp,16 at the ^ and at ; (no 64-byte slab)" \
  || no "two-local frame bytes: sub×$(w94dhas 4881ed10000000) add×$(w94dhas 4881c510000000)"
w94dbin '⊡z"[^]1-;'
[ "$(w94dhas 4881ed00000000)" = 1 ] && [ "$(w94dhas 4881c500000000)" = 2 ] \
  && ok "zero locals: the frame is 0 cells (k = 0 is allowed)" || no "zero-local frame bytes"
# Measured, not just read off the bytes: 24-byte frames (two locals + the return
# address) go 40,000 deep; the same word naming eight locals has 72-byte frames,
# which hit the W9-2C guard page long before that (≈15k).
w9g '⊡c"⇒a⇒‹d›⇐a[0^]⇐a1-c⇐‹d›+;40000cN E'
[ "$w9grc" = 0 ] && [ "$w9gout" = "800020000" ] \
  && ok "a two-local ⊡ word recurses 40,000 deep (24-byte frames)" \
  || no "two-local depth: rc $w9grc, output '$w9gout'"
w9g '⊡r"⇒a⇒‹d›⇐b⇐c⇐e⇐f⇐g⇐h______⇐a[0^]⇐a1-r⇐‹d›+;40000rN E'   # r: see W13-A above
[ "$w9grc" = 139 ] && [ -z "$w9gout" ] \
  && ok "... the same word naming eight locals hits the guard page (72-byte frames)" \
  || no "eight-local depth: rc $w9grc, output '$w9gout' (want 139)"
w9g '⊡‹z›"[^]1-‹z›;100000‹z›N E'
[ "$w9grc" = 0 ] && [ "$w9gout" = "0" ] \
  && ok "a zero-local ⊡ word recurses 100,000 deep, like a : word" || no "zero-local depth: rc $w9grc"
[ "$(printf '%s' '⊡‹sum›"[_0^]⇒‹acc›⇐‹acc›1-‹sum›⇐‹acc›+;30000‹sum›N E' | gc)" = "450015000" ] \
  && ok "one long-named local: ‹sum› of 1..30000 = n(n+1)/2 at depth" || no "long local recursion"
[ "$(printf '%s' '⊡‹m›⇒a⇒‹x›⇒b⇐a⇐‹x›-⇐b*⇐a+;2 7 3‹m›N E' | gc)" = "-5" ] \
  && ok "long and one-letter locals mixed in one word" || no "mixed locals"
# Sixteen distinct slots, one-letter and long interleaved: pushed 1..16, so the
# first popped (a) is 16 and the last (‹i16›) is 1, and ‹i9› (9th) is 8.
[ "$(printf '%s' '⊡f⇒a⇒‹i2›⇒b⇒‹i4›⇒c⇒‹i6›⇒d⇒‹i8›⇒‹i9›⇒e⇒‹i11›⇒f⇒‹i13›⇒g⇒‹i15›⇒‹i16›⇐a10000*⇐‹i9›100*+⇐‹i16›+;1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16fN E' | gc)" = "160801" ] \
  && ok "sixteen mixed locals get sixteen distinct slots" || no "sixteen locals"
# Every level leaves through an early ^ — the base case's and one after the
# recursive call — so a ^ that released the wrong amount would drift rbp by
# 20,000 frames.  Then two frame sizes (one and two cells) calling each other.
[ "$(printf '%s' '⊡‹t›"⇒‹n›⇒a⇐‹n›[0^]⇐‹n›1-‹t›⇐a+0[^]9;20000‹t›N E' | gc)" = "200010000" ] \
  && ok "early ^ exits restore rbp in a sized frame, 20,000 deep" || no "early-exit recursion"
[ "$(printf '%s' '⊡‹ev›⇒‹n›⇐‹n›[1^]⇐‹n›1-‹od›;⊡‹od›⇒‹n›⇐a_⇐‹n›[0^]⇐‹n›1-‹ev›0[^]7;30000‹ev›N 30001‹ev›N E' | gc)" = "10" ] \
  && ok "two frame sizes, mutually recursive through early ^, 30,000 deep" || no "mutual sized frames"
[ "$(printf '%s' '⊡f⇒‹a1›⇒‹a2›⇒‹a3›⇒‹a4›⇒‹a5›⇒‹a6›⇒‹a7›⇒‹a8›⇒‹a9›⇒‹a10›⇒‹a11›⇒‹a12›⇒‹a13›⇒‹a14›⇒‹a15›⇒‹a16›⇒‹a17›;' | und)" = "2" ] \
  && [ "$(cat "$TMP/u.err")" = "GOLF: too many locals ‹a17› at line 1" ] && [ ! -s "$TMP/u.out" ] \
  && ok "a 17th local is refused (16 keep every slot a disp8), exit 2" || no "too many locals"
[ "$(printf '%s' ':g⇐‹x›;' | und)" = "2" ] && [ "$(cat "$TMP/u.err")" = "GOLF: local out of range ‹x› at line 1" ] \
  && ok "a long local outside a ⊡ word is refused (there is no frame to hold it)" || no "long local outside ⊡"
w94dsrc='⊡‹t›"⇒‹n›⇒a⇐‹n›[0^]⇐‹n›1-‹t›⇐a+0[^]9;⊡‹m›⇒a⇒‹x›⇒b⇐a⇐‹x›-⇐b*⇐a+;⊡‹z›1+;50‹t›N 2 7 3‹m›N 4‹z›N'
cat "$TMP/pre.gb" <(printf '%s' "$w94dsrc" | python3 tools/codepage.py encode) > "$TMP/w94d.src"
"$TMP/golf2" < "$TMP/w94d.src" > "$TMP/w94d.g2" 2>/dev/null
python3 boot/golfref.py < "$TMP/w94d.src" > "$TMP/w94d.ref" 2>/dev/null
cmp -s "$TMP/w94d.g2" "$TMP/w94d.ref" \
  && ok "oracle: identical bytes for sized frames (long, mixed, zero locals, ^)" || no "oracle sized-frame bytes"

# W10 — the remaining-limits round: one anchor per task.
# @@ W10-A-NAMES @@
echo "W10-A: forward references for one-byte names; 1024 long names"
# Mutual recursion between one-byte words: a = "is even", b = "is odd", zero is
# true.  (The spelling with ≡ compiles too; ≡ is non-zero on EQUAL, so there the
# `[` fires for n ≠ 0 and both calls return at once — 0, by its own logic.)
[ "$(printf '%s' ':a"0-[_0^]1-b; :b"0-[_1^]1-a; 5aṄ 6aṄ 7bṄ' | gc)" = "100" ] \
  && [ "$(printf '%s' ':a"0≡[_0^]1-b;:b"0≡[_1^]1-a;5aṄ' | gc)" = "0" ] \
  && ok ":a…b; :b…a; mutual recursion between one-byte words" || no "one-byte mutual recursion"
[ "$(printf '%s' '3′d⍎Ṅ 4⍳′d€⍕ :d⊗;' | gc)" = "60 2 4 6 " ] \
  && ok "′x of a one-byte word defined further down (a jmp thunk, patched)" || no "one-byte forward quotation"
[ "$(printf '%s' '⊚mq≢÷; :q∑; 5⍳mṄ' | gc)" = "2" ] \
  && ok "a chain link to a one-byte word defined later" || no "one-byte forward chain link"
# Redefinition keeps its meaning: a call after the first :d binds to it, a call
# before any :d binds to the first, a call after the second to the second.
[ "$(printf '%s' ':f d; :d1; :g d; :d2; :h d; fṄgṄhṄ' | gc)" = "112" ] \
  && ok "forward calls bind to the FIRST definition; a redefinition rebinds only later calls" || no "one-byte redefinition"
# Templates dispatch before words: an atom byte never goes forward, even if a
# word of that byte is defined later.
[ "$(printf '%s' '3⊗Ṅ :⊗99; 3⊗Ṅ' | gc)" = "66" ] \
  && ok "an atom byte is still its template, never a forward call" || no "template before forward"
[ "$(printf '%s' ':‹a›b;5‹a›Ṅ' | und)" = "2" ] && [ "$(cat "$TMP/u.err")" = "GOLF: undefined word b at line 1" ] \
  && [ ! -s "$TMP/u.out" ] \
  && ok "a one-byte name never defined: GOLF: undefined word b at end of input, exit 2, no binary" || no "one-byte undefined at end"
[ "$(printf '%s' '′q_ 1Ṅ' | und)" = "2" ] && [ "$(cat "$TMP/u.err")" = "GOLF: undefined word q at line 1" ] \
  && ok "... and ′q of one never defined, the same" || no "one-byte undefined quotation at end"
# The oracle agrees byte for byte on forward one-byte calls, ′ and chains.
W10AP=':a"0≡[_0^]1-b; :b"0≡[_1^]1-a; 7aṄ 3′d⍎Ṅ ⊚mq≢÷; :q∑; 5⍳mṄ :d⊗;'
cat "$TMP/pre.gb" <(printf '%s' "$W10AP" | python3 tools/codepage.py encode) > "$TMP/w10a.src"
"$TMP/golf2" < "$TMP/w10a.src" > "$TMP/w10a.g2" 2>/dev/null
python3 boot/golfref.py < "$TMP/w10a.src" > "$TMP/w10a.ref" 2>/dev/null
[ -s "$TMP/w10a.g2" ] && cmp -s "$TMP/w10a.g2" "$TMP/w10a.ref" \
  && ok "oracle: identical bytes for one-byte forward references" || no "oracle one-byte forward bytes"
# 1024 long names: every one a word AND a variable (cells 0x4E0800..0x4E27F8),
# two of them called forward, so the table, the heads and the bank all reach
# their ends.  P are the prelude's, so the program adds 1024 - P.  (About 66 KB
# with the prelude: past the old 64 KB image, inside W11-1E's 192 KB cap.)
w93q=$(pn '1→‹a›←‹a›Ṅ'); w10n=$((1024 - w93q)); w10s=""
# (W15: the whole prelude left under 14 KB of the 192 KB image, so only one
# name in eight — and the first and the last two, the ones run — is a variable
# as well; the rest are empty words, 20 bytes each.)
for k in $(seq 1 $w10n); do
  if [ $((k % 8)) = 1 ] || [ "$k" -ge $((w10n-1)) ]; then w10s="$w10s:‹v$k›$k→‹v$k›;"; else w10s="$w10s:‹v$k›;"; fi
done
w10s="‹v$w10n›‹v1›$w10s‹v$((w10n-1))›←‹v1›Ṅ←‹v$((w10n-1))›Ṅ←‹v$w10n›Ṅ"
w10s="${w10s/:‹v$w10n›/:‹z›;:‹v$w10n›}"
[ "$(printf '%s' "$w10s" | undp)" = "2" ] && [ "$(cat "$TMP/u.err")" = "GOLF: too many long names ‹z› at line 1" ] \
  && ok "1024 long names fill the table: one more (‹z›) is refused" || no "1024 cap: $(cat "$TMP/u.err")"
w10s="${w10s/:‹z›;/}"
[ "$(printf '%s' "$w10s" | undp)" = "0" ] && chmod +x "$TMP/u.out" && [ "$("$TMP/u.out")" = "1$((w10n-1))$w10n" ] \
  && ok "$w10n user long names (+ $w93q pruned prelude) as words, one in eight a variable too, the 1024th's cell (0x4E27F8) included" || no "1024 long names run"

# @@ W10-B-V1DIV @@
echo "v1's / % (W10-B): unsigned as ever, but a zero divisor is a clean error, not SIGFPE"
# Before W10-B `7 0/` and `7 0%` died of SIGFPE (status 136): they are v1's
# frozen `xor edx,edx; div rcx` templates.  The v2 blob now OVERRIDES them with
# the W9-2B zero check in front of v1's own tail (tools/mkblob2.py _udivchk).
w92bdied "$(printf '%s' '7 0/N E' | w92b)" "divide by zero" "" \
  && ok "7 0/: exit 1 with the message on fd 2, not SIGFPE" || no "/ by zero"
w92bdied "$(printf '%s' '5N E 7 0%N E' | w92b)" "divide by zero" "5" \
  && ok "7 0%: exit 1 with the message, earlier output kept" || no "% by zero"
w92bdied "$(printf '%s' '7 0\ref/\exec N E' | w92b)" "divide by zero" "" \
  && ok "′/ (the auto-wrapped thunk) checks too" || no "′/ by zero"
[ "$(printf '%s' '7 0%' | atom 2>&1; echo "rc=$?")" = "$(printf 'GOLF: divide by zero\nrc=1')" ] \
  && ok "the bare % template checks without the prelude" || no "bare % by zero"
[ "$(printf '%s' '7 2/N E 7 2%N E 0 1- 2/N E 0 1- 10%N E 0 1- 0 2-/N E 0 7- 2%N E' | gc)" \
    = "$(printf '3\n1\n9223372036854775807\n5\n1\n1')" ] \
  && ok "/ % still UNSIGNED for nonzero divisors (u64 max /2, %10, -1/-2 = 1)" || no "/ % unsigned"
printf '%s' '100 7/N E 100 7%N E 0 1- 3/N E 0 1- 0 2-%N E 1 0/N E' | python3 tools/codepage.py encode \
  | cat "$TMP/pre.gb" - > "$TMP/w10b.src"
"$TMP/golf2" < "$TMP/w10b.src" > "$TMP/w10b.g2" 2>/dev/null
python3 boot/golfref.py < "$TMP/w10b.src" > "$TMP/w10b.ref" 2>/dev/null
cmp -s "$TMP/w10b.g2" "$TMP/w10b.ref" \
  && ok "oracle: identical bytes for checked / %" || no "oracle / % bytes"
chmod +x "$TMP/w10b.ref"
[ "$("$TMP/w10b.ref" 2>&1; echo "rc=$?")" \
    = "$(printf '14\n2\n6148914691236517205\n1\nGOLF: divide by zero\nrc=1')" ] \
  && ok "oracle: the same results and the same clean exit" || no "oracle / % run"

# @@ W10-C-SPILL @@
echo "Spill stack (W10-C): 4096 frames at 0x440000, overflow checked in X"
# X/Y's frames moved from 0x4F0900 (28 frames) to 0x440000..0x47FFFF (4096), so
# nested-list recursion and nested higher-order words go hundreds deep; past the
# end X writes `GOLF: spill stack exhausted` to fd 2 and exits 1.  `w10cn D K`
# pushes K⍳ nested D deep (W10CW defines ‹wrap›: x -> a one-element list [x]).
W10CW=':‹wrap›→‹v›2A 1&\store←‹v›&8\radd\store 32767 48≪|;'
w10cn(){ printf '%s⍳%s→i{‹wrap›←i1-"→i0\\eq}' "$2" "$1"; }
[ "$( { printf '%s' "$W10CW"; w10cn 200 3; printf '⍕E'; } | gc)" = "$(printf '[%.0s' $(seq 200))0 1 2$(printf ']%.0s' $(seq 200)) " ] \
  && ok "⍕ of a list nested 200 deep" || no "⍕ 200 deep"
[ "$( { printf '%s' "$W10CW"; w10cn 100 3; printf '"+⍕E'; } | gc)" = "$(printf '[%.0s' $(seq 100))0 2 4$(printf ']%.0s' $(seq 100)) " ] \
  && ok "+ of a list nested 100 deep with itself" || no "+ 100 deep"
[ "$( { printf '%s' "$W10CW"; w10cn 200 3; printf '""≣N E⍤N E'; w10cn 200 3; w10cn 200 4; printf '≣N E'; } | gc)" \
    = "$(printf -- '-1\n201\n0')" ] \
  && ok "≣ and ⍤ at depth 200 (a list matches itself, not one differing at the core)" || no "≣/⍤ 200 deep"
[ "$( { printf '%s' "$W10CW"; w10cn 3000 3; printf '⍤N E'; w10cn 1500 3; printf '"+⍤N E'; } | gc)" = "$(printf '3001\n1501')" ] \
  && ok "⍤ at depth 3000 and + at depth 1500 (thousands of frames)" || no "⍤ 3000 / + 1500 deep"
w10cerr=$( { printf '%s' "$W10CW"; w10cn 100000 3; printf '⍤N E'; } | cat "$TMP/pre.gb" <(python3 tools/codepage.py encode) | "$TMP/golf2" > "$TMP/p" 2>/dev/null \
           && chmod +x "$TMP/p" && { "$TMP/p" > "$TMP/w10c.out" 2>&1; echo "rc=$?"; } 2>/dev/null)
[ "$w10cerr" = "rc=1" ] && [ "$(cat "$TMP/w10c.out")" = "GOLF: spill stack exhausted" ] \
  && ok "⍤ of a 100,000-deep nesting: 'GOLF: spill stack exhausted', exit 1" \
  || no "spill exhaustion: $w10cerr, '$(head -c 80 "$TMP/w10c.out")'"
grep -q "^| \`0x440000\`–\`0x47FFFF\` | 4456448–4718591 | .*4096 frames" REGISTRY.md \
  && [ "$(grep -a -o '4456448\\radd' lib/prelude.golfj | wc -l)" = 2 ] && grep -a -q '"262144\\rlt\[' lib/prelude.golfj \
  && ok "REGISTRY §3 and prelude X/Y agree on the spill region and its 4096-frame bound" || no "spill region docs/prelude"

# W11 — round 3 (Python/Rust gaps): one marker per task.  A task adds its tests
# directly under its own marker, never below the next one.
# === W11-0 ===
echo "W11-0: ‹throw›, the runtime's one error exit (msg code list -> 'GOLF: msg' on fd 2, exit 1)"
# The stub every prelude error but X's goes through (index, the
# two ⌫ guards); W11-3A makes it catchable.  stdout stays empty, stderr is
# exactly the line, and the routed errors read as they always did.
w110(){ printf '%s' "$1" | gc > "$TMP/w110.out" 2> "$TMP/w110.err"; echo "rc=$? $(wc -c < "$TMP/w110.out") $(cat "$TMP/w110.err")"; }
[ "$(w110 '7Ṅ“boom“U‹throw›8Ṅ')" = "rc=1 1 GOLF: boom" ] && [ "$(w110 '0⍳‹throw›')" = "rc=1 0 GOLF: " ] \
  && [ "$(w110 '3⍳9⊇')" = "rc=1 0 GOLF: index out of range" ] && [ "$(w110 '3⍳"⌫⌫')" = "rc=1 0 GOLF: double free" ] \
  && [ "$(w110 '5⌫')" = "rc=1 0 GOLF: free of a non-heap value" ] \
  && [ "$(w110 '0→i{′⊕′⊖∘_←i1+"→i1700\rlt1+}')" = "rc=0 0 " ] \
  && ok "‹throw›: user message, empty message, and the three routed errors unchanged (no arena error since W12-O2)" || no "‹throw› stub / routed errors"

# === W11-1A ===
echo "W11-1A: the list tag is 0x7FFF<<48; [2^48, 2^49) are ordinary integers again"
# Through W10 a list was addr | 2^48, so 2^48+1 was dispatched as a list by the
# bare + and segfaulted, and big sums of squares printed garbage.
[ "$(printf '%s' '16777216 16777216* 1+Ṅ' | gc)" = "281474976710657" ] \
  && ok "2^24*2^24 + 1 is scalar arithmetic (281474976710657)" || no "w111a 2^48+1"
[ "$(printf '%s' '100000⍳"*∑Ṅ' | gc)" = "333328333350000" ] \
  && ok "sum of squares below 100000 passes through [2^48, 2^49)" || no "w111a sum of squares"
[ "$(printf '%s' '1 48\shl"T Ṅ␤1\rsub T Ṅ␤1 48\shl 2⍳+⍕␤1 49\shl 1\rsub 1+Ṅ' | gc)" \
    = "$(printf '1\n1\n281474976710656 281474976710657 \n562949953421312')" ] \
  && ok "2^48 boundary: 2^48 and 2^48-1 are ints, 2^48 broadcasts as a scalar, 2^49-1 + 1" || no "w111a 2^48 boundary"
[ "$(printf '%s' '0 5-"T Ṅ␤3+Ṅ␤0 1 48\shl-"T Ṅ␤1-Ṅ␤0 5-3⍳*⍕' | gc)" \
    = "$(printf '1\n-2\n1\n-281474976710657\n0 -5 -10 ')" ] \
  && ok "negatives (top bits 0xFFFF) stay ints, scalar and broadcast" || no "w111a negatives"
[ "$(printf '%s' '32766 48\shl"T Ṅ␤1+Ṅ␤3⍳48>Ṅ' | gc)" = "$(printf '1\n9222809086901354497\n32767')" ] \
  && ok "0x7FFE<<48 is an int; a list's top 16 bits are 0x7FFF" || no "w111a band edge"

# === W11-1B ===
echo "W11-1B: file I/O — ‹open› ‹create› ‹close› ‹fread› ‹fwrite› ‹readfile› ‹writefile›"
# w111b compiles the program and runs it INSIDE a fresh temp dir, so relative
# paths like “x.txt“ land there; it prints `rc=<status> <stdout>|<stderr>`.
mkdir -p "$TMP/w111b/d"
w111b(){ printf '%s' "$1" | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$TMP/w111b/p" 2>/dev/null \
          && chmod +x "$TMP/w111b/p" && (cd "$TMP/w111b" && ./p > p.out 2> p.err; echo "rc=$? $(cat p.out)|$(cat p.err)"); }
[ "$(w111b '“hello, file“⊃“w.txt“⊃‹writefile›“w.txt“⊃‹readfile›"⊐␤≢Ṅ')" = "rc=0 hello, file
11|" ] && [ "$(cat "$TMP/w111b/w.txt")" = "hello, file" ] \
  && ok "‹writefile› then ‹readfile›: the file holds the bytes and reads back" || no "writefile/readfile round trip"
[ "$(w111b '7Ṅ“x.txt“⊃‹readfile›⊐')" = "rc=1 7|GOLF: cannot open x.txt (ENOENT)" ] \
  && ok "missing file: GOLF: cannot open x.txt (ENOENT), exit 1" || no "missing file message"
[ "$(w111b '“d“⊃‹readfile›')" = "rc=1 |GOLF: cannot read d (EISDIR)" ] \
  && [ "$(w111b '“d“⊃‹create›')" = "rc=1 |GOLF: cannot create d (EISDIR)" ] \
  && [ "$(w111b '“w.txt/q“⊃‹open›')" = "rc=1 |GOLF: cannot open w.txt/q (ENOTDIR)" ] \
  && [ "$(w111b '0⍳“no/f“⊃‹writefile›')" = "rc=1 |GOLF: cannot create no/f (ENOENT)" ] \
  && ok "errors name the verb and path: EISDIR on read and create, ENOTDIR, ENOENT on create" || no "path error messages"
[ "$(w111b '99‹close›')" = "rc=1 |GOLF: cannot close fd 99 (EBADF)" ] \
  && [ "$(w111b '99 4‹fread›')" = "rc=1 |GOLF: cannot read fd 99 (EBADF)" ] \
  && [ "$(w111b '“ab“⊃99‹fwrite›')" = "rc=1 |GOLF: cannot write fd 99 (EBADF)" ] \
  && ok "fd words name the fd: close, fread, fwrite on fd 99 (EBADF)" || no "fd error messages"
[ "$(w111b '1‹_1b_ename›⊐ 13‹_1b_ename›⊐ 17‹_1b_ename›⊐ 21‹_1b_ename›⊐ 20‹_1b_ename›⊐ 99‹_1b_ename›⊐')" = "rc=0 EPERMEACCESEEXISTEISDIRENOTDIRerrno 99|" ] \
  && ok "errno names: EPERM EACCES EEXIST EISDIR ENOTDIR, and the 'errno N' fallback" || no "errno names"
[ "$(w111b '5179712⊙Ṅ')" = "rc=0 0|" ] && grep -a -q '"5179712\\store‹_1b_ename›' lib/prelude.golfj \
  && ok "the errno goes in the 1B cell 5179712 before the throw (0 until a failure)" || no "errno cell"
[ "$(w111b '“w.txt“⊃‹open›"4‹fread›⊐␤"4‹fread›⊐␤"4‹fread›⊐␤"4‹fread›≢Ṅ"0‹fread›≢Ṅ‹close›')" = "rc=0 hell
o, f
ile
00|" ] && ok "‹fread›: chunks of n bytes, a short last one, then empty at EOF" || no "fread chunks"
[ "$(w111b '“w.txt“⊃‹create›"“ab“⊃&‹fwrite›"“cd“⊃&‹fwrite›‹close›“w.txt“⊃‹readfile›⊐ 0⍳“z.txt“⊃‹writefile›“z.txt“⊃‹readfile›"≢Ṅ T Ṅ')" = "rc=0 abcd00|" ] \
  && [ -e "$TMP/w111b/z.txt" ] && [ ! -s "$TMP/w111b/z.txt" ] \
  && ok "‹create› truncates and ‹fwrite›s append; an empty file reads back as an empty tagged list" || no "create/fwrite/empty"
[ "$(w111b ':‹m›255$;300000⍳′‹m›€“b.txt“⊃‹writefile›“b.txt“⊃‹readfile›"≢Ṅ␤∑Ṅ')" = "rc=0 300000
38246416|" ] && [ "$(wc -c < "$TMP/w111b/b.txt")" = 300000 ] \
  && ok "a 300000-byte file (past the 64 KB first block) round-trips byte for byte" || no "big file"
[ "$(w111b '7Ṅ“ab“⊃1‹fwrite›8Ṅ')" = "rc=0 7ab8|" ] \
  && ok "‹fwrite› to fd 1 drains the 1C buffer first: buffered and direct bytes stay in order" || no "fwrite/buffer order"

# === W11-1C ===
echo "W11-1C: buffered output — Ṅ ⍕ ␤ 🗲 ⊐ through an 8 KB buffer, ‹flush›, flush at every exit"
# Byte-identical output for the big case, then the write count (strace when it
# is installed; the counts are exact: ceil(bytes / 8192) writes, and none for a
# program that prints nothing).
printf '%s' '1000000⍳⍕' | gc > "$TMP/w111c.out"; cp "$TMP/p" "$TMP/w111c.big"
python3 -c "import sys; sys.stdout.write(' '.join(map(str, range(10**6))) + ' ')" > "$TMP/w111c.exp"
cmp -s "$TMP/w111c.out" "$TMP/w111c.exp" \
  && ok "1000000⍳⍕ prints the same 6,888,890 bytes" || no "1000000⍳⍕ output"
printf '%s' ':a_65; 20000⍳′a€⊐' | gc > "$TMP/w111c.20k"
[ "$(wc -c < "$TMP/w111c.20k")" = 20000 ] && [ "$(tr -d A < "$TMP/w111c.20k" | wc -c)" = 0 ] \
  && ok "⊐ of 20000 bytes crosses the 8192-byte buffer twice, nothing lost" || no "buffer wrap"
cp "$TMP/p" "$TMP/w111c.wrap"
if command -v strace >/dev/null 2>&1; then
  w111cw(){ strace -f -e trace=write -o "$TMP/w111c.st" "$@" > /dev/null 2>&1; grep -c '^[0-9]* *write(' "$TMP/w111c.st"; }
  printf '%s' '1 2+_' | gc > /dev/null; cp "$TMP/p" "$TMP/w111c.none"
  [ "$(w111cw "$TMP/w111c.big")" = 841 ] && [ "$(w111cw "$TMP/w111c.wrap")" = 3 ] \
    && [ "$(w111cw "$TMP/w111c.none")" = 0 ] \
    && ok "write(2) calls (strace): 1000000⍳⍕ 841 (was 6,888,890), 20000 bytes 3, no output 0" \
    || no "write counts: $(w111cw "$TMP/w111c.big") $(w111cw "$TMP/w111c.wrap") $(w111cw "$TMP/w111c.none")"
  # ‹readline› flushes before it reads, so a prompt is out before the program blocks.
  printf '%s' '“> “🗲‹readline›_⊐' | gc > /dev/null; cp "$TMP/p" "$TMP/w111c.rl"
  echo hi | strace -e trace=read,write -o "$TMP/w111c.st" "$TMP/w111c.rl" > /dev/null 2>&1
  grep -E '^(read\(0|write\(1)' "$TMP/w111c.st" | head -1 | grep -q '^write(1, "> "' \
    && ok "‹readline› flushes a pending prompt before its first read(2)" || no "prompt before read"
else ok "write counts: strace not installed, skipped"; ok "prompt before read: strace not installed, skipped"; fi
# Every exit flushes: falling off the end, `.` with a status, the ÷ / % divide
# guards, ‹throw› (index error) — and the message lands AFTER the output.
w111c(){ printf '%s' "$1" | gc > "$TMP/w111c.o" 2>&1; echo "rc=$? $(cat "$TMP/w111c.o")"; }
[ "$(w111c '42Ṅ␤')" = "rc=0 42" ] && [ "$(w111c '42Ṅ3.99Ṅ')" = "rc=3 42" ] \
  && [ "$(w111c '7Ṅ␤3⍳9⊇')" = "$(printf 'rc=1 7\nGOLF: index out of range')" ] \
  && [ "$(w111c '7Ṅ␤“boom“⊃‹throw›')" = "$(printf 'rc=1 7\nGOLF: boom')" ] \
  && [ "$(w111c '7Ṅ␤5 0÷')" = "$(printf 'rc=1 7\nGOLF: divide by zero')" ] \
  && [ "$(w111c '7Ṅ␤5 0%')" = "$(printf 'rc=1 7\nGOLF: divide by zero')" ] \
  && ok "flush on exit, on ‘.’, and before ‹throw›/divide-by-zero messages (output first)" || no "exit flush: $(w111c '7Ṅ␤3⍳9⊇')"
[ "$( { printf '%s7Ṅ␤' "$W10CW"; w10cn 100000 3; printf '⍤N E'; } | gc 2>&1)" = "$(printf '7\nGOLF: spill stack exhausted')" ] \
  && ok "X's spill-stack error flushes too: the 7 printed before it comes first" || no "spill error flush order"
# `)` and `(` stay raw (one write/read per byte) but flush the buffer first, so
# mixing them with the printers keeps program order; ⎈ does not, hence ‹flush›.
[ "$(printf '%s' '65)66Ṅ67)“d“🗲69)' | gc)" = "A66CdE" ] \
  && ok "raw ‘)’ between buffered printers keeps program order (it flushes first)" || no "mixed ) order"
[ "$(printf '%s' '5Ṅ1“b“4+1 1⎈_' | gc)" = "b5" ] && [ "$(printf '%s' '5Ṅ‹flush›1“b“4+1 1⎈_' | gc)" = "5b" ] \
  && ok "raw ⎈ write overtakes the buffer unless the program calls ‹flush›" || no "‹flush› + ⎈"
[ "$(printf '%s' '2 5179784⊛5Ṅ' | gc 2>&1 >/dev/null)" = "5" ] \
  && ok "the buffer's fd cell (0x4F0988) redirects the printers (fd 2)" || no "buffer fd cell"
# The flush hook is BSS, filled only by the prelude: a bare program (the compiler
# itself) never calls it — and the oracle compiles the same exit/flush path.
[ "$(printf '%s' '72)73)10)' | atom)" = "HI" ] && [ "$(printf '%s' '5⍳⍕␤7Ṅ' | gref)" = "$(printf '0 1 2 3 4 \n7')" ] \
  && ok "no prelude: ‘)’ is still a raw write; golfref.py flushes at exit too" || no "bare ) / oracle flush"

# === W11-1D ===
echo "W11-1D: text words ‹fmt› ‹hex› ‹parsehex› ‹split› ‹trim› ‹startswith› ‹joinwith› ‹pad›"
# Code lists in, code lists out; every list result is a new list.  124) prints
# `|` so padding and trimming show their edges.
[ "$(printf '%s' '“a, b,c“⊃44‹split›′‹trim›€"≢Ṅ␤"0⊇⊐␤"1⊇⊐␤2⊇⊐␤255‹hex›⊐' | gc)" = "$(printf '3\na\nb\nc\nff')" ] \
  && ok "the done-when pair: “a, b,c“⊃44‹split›′‹trim›€ gives a b c; 255‹hex›⊐ prints ff" || no "w11-1d done-when"
[ "$(printf '%s' '0‹fmt›⊐␤123‹fmt›⊐␤0 45-‹fmt›⊐␤0 1-‹fmt›⊐␤1 63≪‹fmt›⊐␤1 63≪⊖‹fmt›⊐␤10‹fmt›"≢Ṅ⍕' | gc)" \
   = "$(printf '0\n123\n-45\n-1\n-9223372036854775808\n9223372036854775807\n249 48 ')" ] \
  && ok "‹fmt›: 0, positive, negative, -1, INT64_MIN, INT64_MAX; a real code list" || no "w11-1d fmt"
[ "$(printf '%s' '0‹hex›⊐␤3054‹hex›⊐␤0 1-‹hex›⊐␤1 63≪‹hex›⊐␤15‹hex›⊐16‹hex›⊐' | gc)" \
   = "$(printf '0\nbee\nffffffffffffffff\n8000000000000000\nf10')" ] \
  && ok "‹hex›: lowercase, no prefix, negatives as unsigned two's complement" || no "w11-1d hex"
[ "$(printf '%s' '“ff“⊃‹parsehex›Ṅ␤“  -1A“⊃‹parsehex›Ṅ␤“+deadBEEFx9“⊃‹parsehex›Ṅ␤“zz“⊃‹parsehex›Ṅ␤0⍳‹parsehex›Ṅ␤“0x1f“⊃‹parsehex›Ṅ␤“ffffffffffffffff“⊃‹parsehex›Ṅ' | gc)" \
   = "$(printf '255\n-26\n3735928559\n0\n0\n0\n-1')" ] \
  && ok "‹parsehex›: case-blind digits, whitespace and sign, stops at a non-hex byte, bad/empty -> 0, wraps" || no "w11-1d parsehex"
[ "$(printf '%s' '1 63≪"‹hex›‹parsehex›≡Ṅ 0 1-"‹hex›‹parsehex›≡Ṅ 48879"‹hex›‹parsehex›≡Ṅ 0 77-"‹fmt›‹num›≡Ṅ' | gc)" = "-1-1-1-1" ] \
  && ok "‹hex›‹parsehex› and ‹fmt›‹num› round-trip (INT64_MIN, -1, 0xbeef, -77)" || no "w11-1d round trip"
[ "$(printf '%s' '0⍳44‹split›"≢Ṅ0⊇≢Ṅ␤“,a,,b,“⊃44‹split›"≢Ṅ′≢€⍕␤“abc“⊃44‹split›"≢Ṅ0⊇⊐␤“k=v“⊃61‹split›⍕' | gc)" \
   = "$(printf '10\n50 1 0 1 0 \n1abc\n[107] [118] ')" ] \
  && ok "‹split›: empty fields kept (Python str.split), the empty list is one empty field, no sep is one field" || no "w11-1d split"
[ "$(printf '%s' '2⍳9+“ hi  there “⊃⧺2⍳12+⧺‹trim›"≢Ṅ124)⊐124)␤“   “⊃‹trim›≢Ṅ0⍳‹trim›≢Ṅ“x“⊃‹trim›⊐“ab“⊃‹trim›⊐' | gc)" \
   = "$(printf '9|hi  there|\n00xab')" ] \
  && ok "‹trim›: tabs/newlines/CR/spaces both ends, inner kept; all-blank and empty give empty" || no "w11-1d trim"
[ "$(printf '%s' '“abc“⊃“ab“⊃‹startswith›Ṅ“abc“⊃“abc“⊃‹startswith›Ṅ“abc“⊃0⍳‹startswith›Ṅ“ab“⊃“abc“⊃‹startswith›Ṅ“abc“⊃“b“⊃‹startswith›Ṅ0⍳0⍳‹startswith›Ṅ0⍳“a“⊃‹startswith›Ṅ“abc“⊃“ab“⊃‹startswith›[124)]' | gc)" = "0001101|" ] \
  && ok "‹startswith›: 0 on a prefix (zero-is-true like ∊), the empty prefix always, longer prefix 1" || no "w11-1d startswith"
[ "$(printf '%s' '“x,y,z“⊃44‹split›“ - “⊃‹joinwith›⊐␤“a b“⊃32‹split›44‹joinwith›⊐␤0⍳44‹joinwith›≢Ṅ␤“a“⊃32‹split›“--“⊃‹joinwith›⊐␤“,,“⊃44‹split›44‹joinwith›⊐␤3⍳′‹fmt›€0⍳‹joinwith›⊐' | gc)" \
   = "$(printf 'x - y - z\na,b\n0\na\n,,\n012')" ] \
  && ok "‹joinwith›: list or int sep, empty list of lists, one element, inverse of ‹split›" || no "w11-1d joinwith"
[ "$(printf '%s' '42‹fmt›5‹pad›⊐124)␤“abcdef“⊃3‹pad›⊐124)␤0⍳2‹pad›⍕124)“ab“⊃0 3-‹pad›⊐124)' | gc)" = "$(printf '   42|\nabcdef|\n32 32 |ab|')" ] \
  && ok "‹pad›: left-pads with spaces, never truncates, negative width is a copy" || no "w11-1d pad"
# The input is never written, and the words nest inside a map (X/Y frames).
[ "$(printf '%s' '“ a “⊃"‹trim›_"⊐124)"32‹split›_"5‹pad›_"0⍳‹startswith›_⊐124)3⍳′‹fmt›€⍕' | gc)" = "$(printf ' a | a |[48] [49] [50] ')" ] \
  && ok "the text words leave their input unchanged and nest inside €" || no "w11-1d purity/nesting"
# The Python oracle compiles the prelude to the same behaviour.
w111d='“ x,ff , -1A“⊃44‹split›′‹trim›€"′‹parsehex›€⍕"124‹joinwith›⊐0 255-‹fmt›⊐1 63≪‹hex›⊐_'
[ "$(printf '%s' "$w111d" | gref)" = "$(printf '%s' "$w111d" | gc)" ] && [ "$(printf '%s' "$w111d" | gc)" = "0 255 -26 x|ff|-1A-2558000000000000000" ] \
  && ok "oracle: boot/golfref.py runs the text words identically" || no "w11-1d oracle"
# REFERENCE.md's Text examples print what the doc says.
w111dbad=""
while IFS= read -r w111dl; do
  w111dp=${w111dl%%  ->*}; w111dp=${w111dp%"${w111dp##*[! ]}"}; w111dw=${w111dl##*->  }
  [ "$(printf '%s' "$w111dp" | gc)" = "$w111dw" ] || w111dbad="$w111dbad [$w111dp]"
done < <(sed -n '/^### Text$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w111dbad" ] && [ "$(sed -n '/^### Text$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 8 ] \
  && ok "REFERENCE.md's Text examples print what they say" || no "REFERENCE Text examples:$w111dbad"

# === W11-1E ===
echo "W11-1E: the program-size cap is 192 KB (196608 bytes), checked; p_filesz is the image's size"
# Until W11-1E every program was one PT_LOAD with v1's fixed 64 KB p_filesz and
# nothing checked it: a bigger one compiled and then crashed.  Now p_filesz is
# the file's true size and both compilers refuse an image past 0x430000 (the
# W11-1C output buffer, the lowest runtime region; REGISTRY §3).
w11e(){ cat "$TMP/pre.gb" - > "$TMP/e.src"; "$1" < "$TMP/e.src" > "$TMP/e.out" 2>"$TMP/e.err"; echo "$?"; }
w11efsz(){ python3 -c 'import sys; b=open(sys.argv[1],"rb").read(); print(int.from_bytes(b[96:104],"little"), len(b))' "$1"; }
# P(a,b) = `0 0`, a x ⊕ (u bytes each: 4 until W12-O1 put its not-a-number
# check in front, 26 since), b x `&_` (5 bytes), `Ṅ`: gcd(u,5) = 1, so any size
# from P(0,0) up is reachable and the test lands on the cap exactly.
w11eprog(){ python3 -c 'import sys; a,b=int(sys.argv[1]),int(sys.argv[2]); sys.stdout.write("0 0"+"⊕"*a+"&_"*b+"Ṅ_")' "$1" "$2" | python3 tools/codepage.py encode; }
[ "$(w11eprog 0 0 | w11e "$TMP/golf2")" = 0 ] && w11e0=$(stat -c%s "$TMP/e.out") || w11e0=0
w11eu=$(python3 -c 'import sys; sys.path.insert(0,"tools"); import mkblob2; print(len(mkblob2.OVERRIDES[0x81]))')
w11ed=$((196608 - w11e0)); w11eb=0; while [ $(((w11ed - 5*w11eb) % w11eu)) -ne 0 ]; do w11eb=$((w11eb+1)); done
w11ea=$(((w11ed - 5*w11eb) / w11eu))
w11eprog "$w11ea" "$w11eb" > "$TMP/e.cap.g2"
[ "$(w11e "$TMP/golf2" < "$TMP/e.cap.g2")" = 0 ] && [ "$(w11efsz "$TMP/e.out")" = "196608 196608" ] \
  && chmod +x "$TMP/e.out" && [ "$("$TMP/e.out")" = "$w11ea" ] \
  && ok "a program of exactly 196608 bytes (image up to 0x430000) compiles, p_filesz = 196608, runs and prints $w11ea" \
  || no "program at the cap ($w11e0 base, $(cat "$TMP/e.err"))"
cp "$TMP/e.out" "$TMP/e.cap.bin"
python3 boot/golfref.py < "$TMP/e.src" > "$TMP/e.cap.ref" 2>/dev/null
cmp -s "$TMP/e.cap.bin" "$TMP/e.cap.ref" && ok "oracle: golfref emits the same 196608 bytes" || no "oracle at the cap"
# W19: the seed does not optimize, so it meets the cap with its own program,
# sized by golf2n (golf2 -n, the seed's bytes exactly)
[ "$(w11eprog 0 0 | w11e "$TMP/golf2n")" = 0 ] && w11e0n=$(stat -c%s "$TMP/e.out") || w11e0n=0
w11edn=$((196608 - w11e0n)); w11ebn=0; while [ $(((w11edn - 5*w11ebn) % w11eu)) -ne 0 ]; do w11ebn=$((w11ebn+1)); done
w11eprog $(((w11edn - 5*w11ebn) / w11eu)) "$w11ebn" > "$TMP/e.capn.g2"
[ "$(w11e "$TMP/golf2n" < "$TMP/e.capn.g2")" = 0 ] && [ "$(w11efsz "$TMP/e.out")" = "196608 196608" ] && cp "$TMP/e.out" "$TMP/e.capn.bin" \
  && [ "$(w11e "$TMP/seed" < "$TMP/e.capn.g2")" = 0 ] && cmp -s "$TMP/e.out" "$TMP/e.capn.bin" \
  && ok "... and so do seed and golf2 -n, on their own program at the cap (W19)" || no "seed at the cap"
w11eprog $((w11ea + 1)) "$w11eb" > "$TMP/e.over.g2"
[ "$(w11e "$TMP/golf2" < "$TMP/e.over.g2")" = 2 ] && [ "$(cat "$TMP/e.err")" = "GOLF: program too large" ] && [ ! -s "$TMP/e.out" ] \
  && ok "$w11eu bytes (one ⊕) over the cap: GOLF: program too large on fd 2, exit 2, nothing on fd 1" || no "over the cap: $(cat "$TMP/e.err")"
[ "$(w11e "$TMP/seed" < "$TMP/e.over.g2")" = 2 ] && [ ! -s "$TMP/e.out" ] && [ ! -s "$TMP/e.err" ] \
  && ok "... seed exits 2 silently, as for an undefined word" || no "seed over the cap"
[ "$(python3 boot/golfref.py < "$TMP/e.src" 2>"$TMP/e.err" > "$TMP/e.out"; echo $?)" = 2 ] && [ "$(cat "$TMP/e.err")" = "GOLF: program too large" ] \
  && ok "... and golfref says the same" || no "golfref over the cap"
# Far over (a 1 MB program): refused while compiling, before the buffer can
# reach the compiler's own state.
[ "$(w11eprog 262144 0 | w11e "$TMP/golf2")" = 2 ] && [ "$(cat "$TMP/e.err")" = "GOLF: program too large" ] && [ ! -s "$TMP/e.out" ] \
  && ok "a 1 MB program is refused the same way" || no "far over the cap"
# Between the old 64 KB and the new cap, with real work in it: one word of
# 2000 store/load/increment statements, then the list heap and the printers.
# (W13-C..G grew the compiled prelude to 123 KB and cut this to 1000; since
# W13-I it is compiled as golfc does, with only the prelude it reaches.)
w11es=""; for k in $(seq 1 2000); do w11es="$w11es$k→‹x›←‹x›⊕→‹x›"; done
w11es=":‹f›0$w11es←‹x›⊕;‹f›Ṅ 100⍳"'"*∑Ṅ'
printf '%s' "$w11es" | python3 tools/codepage.py encode > "$TMP/e.prog"
[ "$(python3 tools/golfprune.py "$TMP/pre.gb" "$TMP/e.prog" | cat - "$TMP/e.prog" | "$TMP/golf2" > "$TMP/e.out" 2>"$TMP/e.err"; echo $?)" = 0 ] && chmod +x "$TMP/e.out" \
  && [ "$(stat -c%s "$TMP/e.out")" -gt 65536 ] && [ "$("$TMP/e.out")" = "2002328350" ] \
  && ok "a $(stat -c%s "$TMP/e.out")-byte program (> 64 KB) runs: the list heap and the output buffer above the image still work" \
  || no "program past 64 KB: $(cat "$TMP/e.err")"
w11efsz "$TMP/golf2" | { read -r f n; [ "$f" = "$n" ] && [ "$n" -lt 65536 ]; } \
  && ok "golf2's own p_filesz is its size, under the 64 KB its data base (0x410000) needs" || no "golf2 p_filesz"

# === W11-2A ===
echo "W11-2A: ⎘“path“ includes a file (fd-0 swap, nested, include-once, . then lib/)"
# Every include test runs in its own directory: paths resolve against the
# compiler's cwd, then lib/.  w112a <compiler> compiles prelude + stdin there,
# leaving $TMP/inc/p (binary), $TMP/inc/err and the exit status on stdout.
mkdir -p "$TMP/inc/lib" "$TMP/inc/sub"
w112enc(){ python3 tools/codepage.py encode; }
w112a(){ cat "$TMP/pre.gb" <(w112enc) > "$TMP/inc/src"; (cd "$TMP/inc" && "$1" < src > p 2>err; echo $?); }
w112run(){ chmod +x "$TMP/inc/p" && "$TMP/inc/p"; }
printf '%s' ':‹sq›"*;'                 | w112enc > "$TMP/inc/sq.g2"
printf '%s' '⎘“sq.g2“:‹cube›"‹sq›*;'   | w112enc > "$TMP/inc/lib/cube.g2"
printf '%s' '12'                        > "$TMP/inc/twelve.g2"
printf '%s' '# a comment with no newline at the end' > "$TMP/inc/c.g2"
[ "$(printf '%s' '⎘“sq.g2“5‹sq›Ṅ' | w112a "$TMP/golf2")" = 0 ] && [ "$(w112run)" = 25 ] \
  && ok "a program uses a word defined in an included file" || no "include a word: $(cat "$TMP/inc/err")"
cp "$TMP/inc/p" "$TMP/inc/p.one"
printf '%s' ':‹sq›"*;5‹sq›Ṅ' | w112a "$TMP/golf2" > /dev/null
cmp -s "$TMP/inc/p" "$TMP/inc/p.one" && ok "... and compiles to exactly the bytes of the same source written in place" || no "include is not textual"
[ "$(printf '%s' '⎘“sq.g2“⎘“sq.g2“5‹sq›Ṅ⎘“sq.g2“' | w112a "$TMP/golf2")" = 0 ] && cmp -s "$TMP/inc/p" "$TMP/inc/p.one" \
  && ok "a file included three times compiles once (include-once; same bytes as one include)" || no "double include"
[ "$(printf '%s' '⎘“cube.g2“⎘“sq.g2“3‹cube›Ṅ␤4‹sq›Ṅ' | w112a "$TMP/golf2")" = 0 ] && [ "$(w112run)" = "$(printf '27\n16')" ] \
  && ok "nested: lib/cube.g2 (found through lib/) includes sq.g2, which is then not included again" || no "nested include: $(cat "$TMP/inc/err")"
[ "$(printf '%s' '⎘“nope.g2“1Ṅ' | w112a "$TMP/golf2")" = 2 ] && [ "$(cat "$TMP/inc/err")" = "GOLF: cannot include nope.g2 at line 1" ] && [ ! -s "$TMP/inc/p" ] \
  && ok "a missing file: GOLF: cannot include nope.g2 on fd 2, exit 2, nothing on fd 1" || no "missing include: $(cat "$TMP/inc/err")"
[ "$(printf '%s' '⎘“nope.g2“1Ṅ' | w112a "$TMP/seed")" = 2 ] && [ ! -s "$TMP/inc/err" ] && [ ! -s "$TMP/inc/p" ] \
  && ok "... the seed exits 2 silently, as for every compile error" || no "seed missing include"
[ "$(printf '%s' '⎘“twelve.g2“3+Ṅ⎘“c.g2“7Ṅ' | w112a "$TMP/golf2")" = 0 ] && [ "$(w112run)" = "157" ] \
  && ok "a file's end ends its last token: 12 then 3, and a final comment does not eat the includer" || no "token boundary at end of include"
printf '%s' ':‹sq›0;' | w112enc > "$TMP/inc/lib/sq.g2"
[ "$(printf '%s' '⎘“sq.g2“5‹sq›Ṅ' | w112a "$TMP/golf2")" = 0 ] && [ "$(w112run)" = 25 ] \
  && ok "search order: the path as written (cwd) before lib/" || no "search order"
printf '%s' '⎘“sub/me.g2“:‹me›9;' | w112enc > "$TMP/inc/sub/me.g2"
[ "$(printf '%s' '⎘“sub/me.g2“‹me›Ṅ' | w112a "$TMP/golf2")" = 0 ] && [ "$(w112run)" = 9 ] \
  && ok "a file that includes itself is compiled once; a path with a directory works" || no "self include"
for k in 1 2 3 4 5 6 7 8 9; do printf '%s' "⎘“d$((k + 1)).g2“" | w112enc > "$TMP/inc/d$k.g2"; done
printf '%s' '7)' > "$TMP/inc/d8.g2"
[ "$(printf '%s' '⎘“d1.g2“8)' | w112a "$TMP/golf2")" = 0 ] && [ "$(w112run)" = "$(printf '\007\010')" ] \
  && ok "includes nest 8 deep" || no "8-deep include: $(cat "$TMP/inc/err")"
printf '%s' '⎘“d9.g2“' | w112enc > "$TMP/inc/d8.g2"; : > "$TMP/inc/d10.g2"
[ "$(printf '%s' '⎘“d1.g2“' | w112a "$TMP/golf2")" = 2 ] && [ "$(cat "$TMP/inc/err")" = "GOLF: includes nested too deeply d9.g2 at d8.g2 line 1" ] && [ ! -s "$TMP/inc/p" ] \
  && ok "a 9th level: GOLF: includes nested too deeply d9.g2, exit 2" || no "9-deep include: $(cat "$TMP/inc/err")"
w112many=""; for k in $(seq 1 61); do : > "$TMP/inc/e$k.g2"; w112many="$w112many⎘“e$k.g2“"; done
[ "$(printf '%s' "${w112many%⎘“e61.g2“}1Ṅ" | w112a "$TMP/golf2")" = 0 ] && [ "$(w112run)" = 1 ] \
  && [ "$(printf '%s' "${w112many}" | w112a "$TMP/golf2")" = 2 ] && [ "$(cat "$TMP/inc/err")" = "GOLF: too many includes e61.g2 at line 1" ] \
  && ok "60 distinct files may be included; the 61st: GOLF: too many includes e61.g2" || no "include table bound: $(cat "$TMP/inc/err")"
w112long=$(printf 'x%.0s' $(seq 1 251))
[ "$(printf '%s' "⎘“$w112long“" | w112a "$TMP/golf2")" = 2 ] && [ "$(cat "$TMP/inc/err")" = "GOLF: cannot include ${w112long%x} at line 1" ] \
  && [ "$(printf '%s' '⎘5' | w112a "$TMP/golf2")" = 2 ] && [ "$(cat "$TMP/inc/err")" = "GOLF: cannot include  at line 1" ] \
  && [ "$(printf '%s' '⎘“sq.g2' | w112a "$TMP/golf2")" = 2 ] && [ "$(cat "$TMP/inc/err")" = "GOLF: cannot include sq.g2 at line 1" ] \
  && ok "a path over 250 bytes, ⎘ without “, an unclosed path: GOLF: cannot include …, exit 2" || no "bad include syntax: $(cat "$TMP/inc/err")"
w112p='⎘“cube.g2“⎘“twelve.g2“‹cube›Ṅ⎘“d1.g2“'
printf '%s' '7)' > "$TMP/inc/d8.g2"
[ "$(printf '%s' "$w112p" | w112a "$TMP/golf2")" = 0 ] && cp "$TMP/inc/p" "$TMP/inc/p.g2" \
  && [ "$(printf '%s' "$w112p" | w112a "$TMP/golf2n")" = 0 ] && cp "$TMP/inc/p" "$TMP/inc/p.n" \
  && [ "$(printf '%s' "$w112p" | w112a "$TMP/seed")" = 0 ] && cmp -s "$TMP/inc/p" "$TMP/inc/p.n" \
  && (cd "$TMP/inc" && python3 "$EXP/boot/golfref.py" < src > p.ref 2>/dev/null) && cmp -s "$TMP/inc/p.ref" "$TMP/inc/p.g2" \
  && [ "$("$TMP/inc/p.g2")" = "$(printf '1728\007')" ] \
  && ok "seed, golf2 and boot/golfref.py emit the same bytes for nested and repeated includes" || no "include parity (seed/golf2/golfref)"
[ "$(printf '%s' '⎘“nope.g2“' | w112a "$TMP/golf2")" = 2 ] && (cd "$TMP/inc" && python3 "$EXP/boot/golfref.py" < src > p.ref 2>err.ref; [ $? = 2 ]) \
  && [ "$(cat "$TMP/inc/err.ref")" = "GOLF: cannot include nope.g2 at line 1" ] \
  && ok "golfref: the same missing-file message and status" || no "golfref missing include"
[ "$(printf '%s' '\import\strx.g2\str ⎘“y“' | w112enc | od -An -tx1 | tr -d ' \n')" = "b68e782e67328e20b68e798e" ] \
  && [ "$(printf '\266\216a#b\216' | python3 tools/codepage.py decode)" = "⎘“a#b“" ] \
  && ok "⎘ and \\import encode to 0xB6; the encoder leaves the path (a “…“ literal) alone; decode shows ⎘" || no "⎘ encode/decode"
# tools/golfc: an included .golfj is glyph source, so golfc encodes it on the
# way (recursively, one copy per real file); a .g2 include is read raw.
mkdir -p "$TMP/incj/lib"
printf '%s\n' '# squares: glyph source, a comment and a \mnemonic' ':‹sq›"\rmul;' > "$TMP/incj/lib/sqj.golfj"
printf '%s\n' '⎘“sqj.golfj“' ':‹quad›‹sq›‹sq›;   # x^4' > "$TMP/incj/util.golfj"
printf '%s\n' '⎘“util.golfj“⎘“sqj.golfj“⎘“lib/sqj.golfj“⎘“raw.g2“' '3‹quad›Ṅ␤5‹sq›Ṅ␤‹r›Ṅ' > "$TMP/incj/main.golfj"
printf '%s' ':‹r›6;' | w112enc > "$TMP/incj/raw.g2"
printf '%s' '⎘“gone.golfj“1Ṅ' > "$TMP/incj/bad.golfj"
(cd "$TMP/incj" && "$EXP/tools/golfc" -j main.golfj m >/dev/null 2>&1) && [ "$("$TMP/incj/m")" = "$(printf '81\n25\n6')" ] \
  && ok "golfc -j: nested .golfj includes (via lib/) are encoded, a .g2 one read raw, the same file once" || no "golfc -j with .golfj includes"
[ "$(cd "$TMP/incj" && "$EXP/tools/golfc" -j bad.golfj b 2>&1 >/dev/null; echo "rc=$?")" = "$(printf 'GOLF: cannot include gone.golfj at line 1\nrc=2')" ] \
  && ok "golfc -j: a missing .golfj include is reported under its own name, exit 2" || no "golfc missing .golfj include"
# REFERENCE.md's Modules example, cut out of the doc and run as it says.
mkdir -p "$TMP/incr/lib"
sed -n '/^### Modules$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' > "$TMP/incr/ex"
sed -n '/^# lib\/geom.golfj$/,/^$/p' "$TMP/incr/ex" > "$TMP/incr/lib/geom.golfj"
sed -n '/^# main.golfj/,/^```$/p' "$TMP/incr/ex" | grep -v '^```$' > "$TMP/incr/main.golfj"
(cd "$TMP/incr" && "$EXP/tools/golfc" -j main.golfj main >/dev/null 2>&1) && [ "$("$TMP/incr/main")" = 25 ] \
  && grep -q 'prints 25' "$TMP/incr/main.golfj" && grep -q '‹hyp2›' "$TMP/incr/lib/geom.golfj" \
  && ok "REFERENCE.md's Modules example builds with golfc -j and prints 25" || no "REFERENCE Modules example"

# === W11-2B ===
echo "W11-2B: dict and set — ‹hash› ‹dict› ‹put› ‹get› ‹has› ‹del› ‹keys› ‹vals› ‹set› ‹add›"
# A compact (insertion-ordered) open-addressing dict, keys compared with ≣.
# d is changed in place, so `"…‹put›` leaves the same d twice; the tests keep
# one copy with `"` and let the extras pile up.
[ "$(printf '%s' '‹dict›"1 10‹put›_"2 20‹put›_"1 11‹put›_"1‹get›Ṅ32)"2‹get›Ṅ␤"‹keys›⍕␤"‹vals›⍕␤"3‹has›Ṅ"1‹has›Ṅ␤‹keys›≢Ṅ' | gc)" \
   = "$(printf '11 20\n1 2 \n11 20 \n10\n2')" ] \
  && ok "put / get / overwrite in place / has (zero-is-true) / keys / vals" || no "w11-2b basics"
# ‹hash› is FNV-1a 64 over an int's 8 bytes (low first), or over a list's
# elements with inner lists hashed first; Python computes the same numbers.
w112bh=$(python3 -c '
M=2**64; B=0xcbf29ce484222325
def f(h,x):
  for i in range(8): h=((h^((x>>(8*i))&255))*0x100000001b3)%M
  return h
def H(v):
  if isinstance(v,int): return f(B,v%M)
  h=B
  for e in v: h=f(h,H(e) if isinstance(e,list) else e%M)
  return h
s=lambda v: v-M if v>=2**63 else v
print(" ".join(str(s(H(v))) for v in [5,0,-1,[],[0,1,2],[[],[0],[0,1]],[97,98]]))')
[ "$(printf '%s' '5‹hash›Ṅ32)0‹hash›Ṅ32)0 1-‹hash›Ṅ32)0⍳‹hash›Ṅ32)3⍳‹hash›Ṅ32)3⍳′⍳€‹hash›Ṅ32)“ab“⊃‹hash›Ṅ' | gc)" = "$w112bh" ] \
  && ok "‹hash›: FNV-1a 64 of ints, flat and nested lists matches Python" || no "w11-2b hash: $w112bh"
[ "$(printf '%s' '3⍳′⍳€‹hash›3⍳′⍳€‹hash›≡Ṅ“ab“⊃‹hash›“ab“⊃‹hash›≡Ṅ3⍳‹hash›4⍳‹hash›≡Ṅ' | gc)" = "-1-10" ] \
  && ok "‹hash›: ≣-equal (distinct) lists hash equal; different lists differ" || no "w11-2b hash eq"
# Delete, reinsert (goes to the end), delete of a missing key, and churn: 100k
# put+del of distinct keys only ever compacts, so the table stays at cap 8.
[ "$(printf '%s' '‹dict›"5 1‹put›_"6 2‹put›_"7 3‹put›_"6‹del›_"‹keys›⍕"‹vals›⍕"6‹has›Ṅ"9‹del›_"6 4‹put›_"‹keys›⍕‹vals›⍕' | gc)" = "5 7 1 3 15 7 6 1 3 4 " ] \
  && ok "‹del›: removes, a reinserted key goes last, deleting a missing key is a no-op" || no "w11-2b del"
[ "$(printf '%s' '‹dict›→‹d›0→‹i›{←‹d›←‹i›←‹i›‹put›_←‹d›←‹i›‹del›_←‹i›⊕"→‹i›100000≡}←‹d›1⊇Ṅ32)←‹d›‹keys›≢Ṅ32)←‹d›42 1‹put›42‹get›Ṅ' | gc)" = "8 0 1" ] \
  && ok "100k put+del: tombstones are compacted away, the table never grows" || no "w11-2b churn"
# Growth: 1000 keys double the table to 2048 (load <= 1/2), keep insertion
# order and every value.
[ "$(printf '%s' '‹dict›→‹d›0→‹i›{←‹d›←‹i›←‹i›²‹put›_←‹i›⊕"→‹i›1000≡}←‹d›1⊇Ṅ32)←‹d›‹keys›1000⍳≣Ṅ32)←‹d›‹vals›1000⍳"*≣Ṅ32)←‹d›999‹get›Ṅ' | gc)" = "2048 -1 -1 998001" ] \
  && ok "growth: 1000 keys, cap 2048, keys in insertion order, values intact" || no "w11-2b growth"
# List keys: code lists made separately find each other; nested keys; [5] and
# 5 are different keys though they hash alike; the empty list is a key.
[ "$(printf '%s' '‹dict›"“ab“⊃1‹put›_"3⍳′⍳€2‹put›_"5 3‹put›_"5 1⍳+4‹put›_"0⍳5‹put›_"“ab“⊃‹get›Ṅ"3⍳′⍳€‹get›Ṅ"5‹get›Ṅ"1⍳5+‹get›Ṅ"0⍳‹get›Ṅ"2⍳′⍳€‹has›Ṅ"“abc“⊃‹has›Ṅ‹keys›⍕' | gc)" = "1234511[97 98] [[] [0] [0 1]] 5 [5] [] " ] \
  && ok "list keys: ≣ equality, nested lists, [5] vs 5, the empty list" || no "w11-2b list keys"
# Sets on top: ‹add› twice is one member; ‹has› ‹del› ‹keys› work on sets.
[ "$(printf '%s' '‹set›"4‹add›_"2‹add›_"4‹add›_"“x“⊃‹add›_"‹keys›⍕"2‹has›Ṅ"3‹has›Ṅ"2‹del›_"2‹has›Ṅ"‹keys›≢Ṅ‹vals›⍕' | gc)" = "4 2 [120] 01120 0 " ] \
  && ok "sets: ‹set› ‹add› (idempotent), ‹has› ‹del› ‹keys› on a set" || no "w11-2b sets"
w112be(){ printf '%s' "$1" | gc > "$TMP/w112b.out" 2> "$TMP/w112b.err"; echo "rc=$? $(cat "$TMP/w112b.out") $(cat "$TMP/w112b.err")"; }
[ "$(w112be '7Ṅ‹dict›"1 1‹put›_"2‹get›Ṅ')" = "rc=1 7 GOLF: key not found" ] && [ "$(w112be '‹dict›"1 1‹put›_"1‹del›_1‹get›')" = "rc=1  GOLF: key not found" ] \
  && ok "‹get› of a missing (or deleted) key throws: GOLF: key not found, exit 1" || no "w11-2b missing key"
# The done-when pair.  Word count over stdin (two of this repo's docs) matches
# sort | uniq -c once both are sorted the same way.
w112bwc=':‹bump›→‹k›←‹d›←‹k›1←‹d›←‹k›‹has›[_←‹d›←‹k›‹get›⊕]‹put›;:‹show›→‹k›←‹d›←‹k›‹get›Ṅ“ “🗲←‹k›⊐␤0;‹dict›→‹d›‹readall›‹words›′‹bump›€_←‹d›‹keys›′‹show›€_'
printf '%s' "$w112bwc" | gc > /dev/null; cp "$TMP/p" "$TMP/w112bwc"
cat REFERENCE.md DESIGN.md > "$TMP/w112b.in"
"$TMP/w112bwc" < "$TMP/w112b.in" | LC_ALL=C sort > "$TMP/w112b.got"
tr -s ' \t\n\r\v\f' '\n' < "$TMP/w112b.in" | grep -v '^$' | LC_ALL=C sort | uniq -c | awk '{print $1, $2}' | LC_ALL=C sort > "$TMP/w112b.want"
[ -s "$TMP/w112b.want" ] && cmp -s "$TMP/w112b.got" "$TMP/w112b.want" \
  && ok "word count of stdin ($(wc -l < "$TMP/w112b.want") distinct words) matches sort | uniq -c" || no "w11-2b word count"
[ "$("$TMP/w112bwc" < "$TMP/w112b.in" | head -1 | cut -d' ' -f2-)" = "$(tr -s ' \t\n\r\v\f' '\n' < "$TMP/w112b.in" | grep -v '^$' | head -1)" ] \
  && ok "... keys come out in order of first appearance" || no "w11-2b word count order"
# 100,000 int inserts then 100,000 lookups (sum of the values 3i): well under
# 1 s (about 0.05 s here; the bound is generous for slow machines).
printf '%s' '‹dict›→‹d›0→‹i›{←‹d›←‹i›←‹i›3*‹put›_←‹i›⊕"→‹i›100000≡}0→‹s›0→‹i›{←‹s›←‹d›←‹i›‹get›+→‹s›←‹i›⊕"→‹i›100000≡}←‹s›Ṅ32)←‹d›‹keys›≢Ṅ' | gc > /dev/null
cp "$TMP/p" "$TMP/w112bt"; w112bt0=$(date +%s%N); w112bto=$("$TMP/w112bt"); w112bt1=$(date +%s%N)
w112bms=$(( (w112bt1 - w112bt0) / 1000000 ))
[ "$w112bto" = "14999850000 100000" ] && [ "$w112bms" -lt 1000 ] \
  && ok "100k int inserts + 100k lookups: right sum, ${w112bms} ms (< 1000)" || no "w11-2b 100k ($w112bto, ${w112bms} ms)"
# The Python oracle compiles the prelude to the same behaviour.
w112bo='‹dict›"“ab“⊃1‹put›_"3⍳′⍳€2‹put›_"7 3‹put›_"7‹del›_"9 4‹put›_"“ab“⊃‹get›Ṅ"3⍳′⍳€‹get›Ṅ‹keys›⍕7‹hash›Ṅ'
[ "$(printf '%s' "$w112bo" | gref)" = "$(printf '%s' "$w112bo" | gc)" ] && [ "$(printf '%s' "$w112bo" | gc)" = "12[97 98] [[] [0] [0 1]] 9 5465015992139406178" ] \
  && ok "oracle: boot/golfref.py runs the dict words identically" || no "w11-2b oracle"
# REFERENCE.md's "Dicts and sets" examples print (stdout + stderr) what they
# say, trailing spaces aside.
w112bbad=""
while IFS= read -r w112bl; do
  w112bp=${w112bl%%  ->*}; w112bp=${w112bp%"${w112bp##*[! ]}"}; w112bw=${w112bl##*->  }
  w112bg=$(printf '%s' "$w112bp" | gc 2>&1); w112bg=${w112bg%"${w112bg##*[! ]}"}
  [ "$w112bg" = "$w112bw" ] || w112bbad="$w112bbad [$w112bp]"
done < <(sed -n '/^### Dicts and sets$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w112bbad" ] && [ "$(sed -n '/^### Dicts and sets$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 8 ] \
  && ok "REFERENCE.md's Dicts and sets examples print what they say" || no "REFERENCE Dicts examples:$w112bbad"

# === W11-2C ===
echo "W11-2C: ⊸ bind, closures by value (x ′f ⊸ -> ′g; g pushes the captured x, calls f)"
# The done-when line: the VALUE of n is captured when ⊸ runs, so k still adds 10
# after n becomes 99.  (GAPS §2.2's `:f←k+;` reads k at call time instead.)
[ "$(printf '%s' '10→n ←n′+⊸→k 99→n 3⍳←k€⍕' | gc)" = "10 11 12 " ] \
  && ok "10→n ←n′+⊸→k 99→n 3⍳←k€⍕ prints 10 11 12 (value captured, not the variable)" || no "w11-2c capture"
[ "$(printf '%s' '10→k :f←k+; 3⍳′f€⍕ 99→k 3⍳′f€⍕' | gc)" = "10 11 12 99 100 101 " ] \
  && ok "... while a word reading ←k follows the global (the contrast)" || no "w11-2c global contrast"
# x sits ABOVE the element when f runs, so ′- binds the right operand.
[ "$(printf '%s' '3⍳5′-⊸€⍕ 4⍳2′⊇⊸⍎Ṅ' | gc)" = "-5 -4 -3 2" ] \
  && ok "partial application of a binary word: e-5 per element; ′⊇ bound to an index" || no "w11-2c partial"
# A captured LIST: the tagged 64-bit value goes into the thunk whole.
[ "$(printf '%s' '3⍳′⧺⊸→c 2⍳←c⍎⍕ 0⍳←c⍎⍕ 3⍳10+′+⊸→a 3⍳←a⍎⍕ 0⍳′⧺⊸→p 2⍳←p⍎⍕' | gc)" = "0 1 0 1 2 0 1 2 10 12 14 0 1 " ] \
  && ok "binding a list: ⧺ appends the captured list (also the empty one); + adds it elementwise" || no "w11-2c list"
[ "$(printf '%s' '5 1 63≪′+⊸⍎Ṅ 0 1-′⊕⊸⍎Ṅ 7 0 1-′+⊸⍎Ṅ' | gc)" = "-922337203685477580306" ] \
  && ok "the full 64 bits are captured (INT64_MIN, -1)" || no "w11-2c 64-bit"
# Composes with ∘ on either side, binds a composed quotation, binds a bound one.
w112cc=':d⊗;3⍳10′+⊸′d∘€⍕ 3⍳′d10′+⊸∘€⍕ 5′⊗′⊕∘⊸⍎Ṅ 3 4′+⊸⊸⍎Ṅ'
[ "$(printf '%s' "$w112cc" | gc)" = "20 22 24 10 12 14 117" ] \
  && ok "bind composes with ∘ (either side), binds a composed quotation, and binds a bound one" || no "w11-2c compose"
[ "$(printf '%s' "$w112cc" | gref)" = "20 22 24 10 12 14 117" ] \
  && ok "oracle: boot/golfref.py runs ⊸ identically" || no "w11-2c oracle"
# ⊸ inside a map: a fresh thunk per element (X/Y frames nest), each its own x.
[ "$(printf '%s' ':b′⍳⊸;3⍳′b€′⍎€⍕' | gc)" = "[] [0] [0 1] " ] \
  && ok "⊸ inside €: one thunk per element, each with its own x" || no "w11-2c in map"
# W12-O2: a bind is an A block; since W13-H a 3-cell record [f x kind], one
# 4-cell block, 40 bytes with its header in ‹heapstats› (a 72-byte thunk before).
[ "$(printf '%s' '‹heapstats›1′⊕⊸_‹heapstats›→d→c→b→a ←c←a-Ṅ ←d←b-Ṅ' | gc)" = "140" ] \
  && ok "a bind is one 40-byte A block in ‹heapstats› (W13-H record)" || no "w11-2c thunk size"
# No arena bound since W12-O2, for ⊸ alone or mixed with ∘.  The canary v is a
# variable the old arena's overrun would have reached.
w112c(){ printf '1234→v 0→i{%s←i1+"→i%s\\rlt1+}%s←vṄ' "$1" "$2" "${3-}" | arena; }
[ "$(w112c '1′⊕⊸_' 100000)" = 0 ] && [ "$(cat "$TMP/ar.out")" = 1234 ] \
  && ok "100000 live binds fit (the old cap was 1724), canary intact" || no "w11-2c bind arena"
[ "$(w112c '′⊕′⊖∘_1′⊕⊸_' 50000)" = 0 ] && [ "$(cat "$TMP/ar.out")" = 1234 ] \
  && ok "mixing ∘ and ⊸: 50000 pairs fit with the canary intact" || no "w11-2c mixed arena"
# REFERENCE.md's Closures examples print what the doc says.
w112cbad=""
while IFS= read -r w112cl; do
  w112cp=${w112cl%%  ->*}; w112cp=${w112cp%"${w112cp##*[! ]}"}; w112cw=${w112cl##*->  }
  [ "$(printf '%s' "$w112cp" | gc | sed 's/ *$//')" = "$w112cw" ] || w112cbad="$w112cbad [$w112cp]"
done < <(sed -n '/^### Closures$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w112cbad" ] && [ "$(sed -n '/^### Closures$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 5 ] \
  && ok "REFERENCE.md's Closures examples print what they say" || no "REFERENCE Closures examples:$w112cbad"

# === W11-2D ===
echo "W11-2D: use after free — ⌫ poisons the length cell, list words check it; ‹heapstats›"
# ⌫ writes -559038737 into a freed block's length cell (the free-list link
# moved to payload cell 1) and A writes 0 over it on reuse.  Every list word
# enters through ‹_2d_chk› (I clamps a negative length), so a freed list that
# reaches one dies with `GOLF: use after free`, exit 1, stdout flushed first.
[ "$(w110 '7Ṅ5⍳"⌫∑Ṅ')" = "rc=1 1 GOLF: use after free" ] \
  && ok "a freed list passed to ∑: GOLF: use after free, exit 1 (earlier output kept)" || no "uaf sum: $(w110 '7Ṅ5⍳"⌫∑Ṅ')"
w112dbad=""
for w in '≢Ṅ' '⍕' "′⊕€_" '0′+⇤_' '∏_' '2⊇_' '0⊇_' '⌽_' "′⊕⌿_" '⊐' '9⍳⧺_' '9⍳&⧺__' '2↑_' '2↓_' '⍋_' '3∊_' '9⍳≣_' '⍤_' \
         '1+_' '1-_' '2*_' '9⍳+_' '1&-__' '9⍳&*__' "9⍳′+⊞_" '‹words›_' '1 2‹slice›_' '3‹indexof›_' '‹unique›_' '‹flatten›_'; do
  r=$(w110 "5⍳\"⌫$w")
  [ "$r" = "rc=1 0 GOLF: use after free" ] || w112dbad="$w112dbad [$w: $r]"
done
[ -z "$w112dbad" ] && ok "≢ ⍕ € ⇤ ∏ ⊇ ⌽ ⌿ ⊐ ⧺ ↑ ↓ ⍋ ∊ ≣ ⍤ ⊞, bare + - * (D, either side) and the W9 long words all refuse a freed list" \
  || no "uaf entry points:$w112dbad"
[ "$(w110 '3⍳′⍳€"2⊇⌫⍕')" = "rc=1 7 GOLF: use after free" ] \
  && ok "a freed INNER list is caught when ⍕ recurses into it" || no "uaf nested: $(w110 '3⍳′⍳€"2⊇⌫⍕')"
[ "$(w110 '3⍳"⌫⌫')" = "rc=1 0 GOLF: double free" ] && [ "$(w110 '3A"⌫⌫')" = "rc=1 0 GOLF: double free" ] \
  && [ "$(w110 '3⍳9⊇')" = "rc=1 0 GOLF: index out of range" ] && [ "$(w110 '3⍳0 1-⊇')" = "rc=1 0 GOLF: index out of range" ] \
  && ok "double free (list and raw block) and index out of range on a live list are unchanged" || no "uaf: other messages"
[ "$(printf '%s' '5⍳"⌫ 5⍳"≢Ṅ␤"∑Ṅ␤ 3A"⌫ 3A\fetch Ṅ␤ 5⍳"→a⌫ 5⍳_ ←a∑Ṅ' | gc)" = "$(printf '5\n10\n0\n10')" ] \
  && ok "a reused block is live again (A clears the poison, raw blocks too); a stale copy of it is NOT caught" || no "uaf reuse"
[ "$(printf '%s' '‹heapstats›→b→n 5⍳ ‹heapstats›←b-Ṅ␤←n-Ṅ␤ ⌫ 1000⍳"⌫ ‹heapstats›←b-Ṅ␤←n-Ṅ␤' | gc)" = "$(printf '72\n1\n0\n0')" ] \
  && ok "‹heapstats› -> blocks bytes: 5⍳ adds one 72-byte block ((8+1)*8), ⌫ takes it back, a class-7 block too" || no "heapstats basic"
[ "$(printf '%s' ':d⊗;5⍳→l ‹heapstats›→b→n 100000→i{←l′d€"∑_⌫←i1-"→i0≡}‹heapstats›←b-Ṅ␤←n-Ṅ␤ 100→i{←l′d€_←i1-"→i0≡}‹heapstats›←b-Ṅ␤←n-Ṅ' | gc)" \
    = "$(printf '0\n0\n7200\n100')" ] \
  && ok "100,000 × (map, ∑, ⌫): live blocks stay flat; the same loop without ⌫ adds a block per pass" || no "heapstats flat loop"
[ "$(printf '%s' '5⍳"⌫∑Ṅ' | gref; echo " $?")" = " 1" ] \
  && [ "$(printf '%s' ':d⊗;5⍳→l 50→i{←l′d€⌫←i1-"→i0≡}‹heapstats›Ṅ␤Ṅ␤3A"⌫3A\fetch Ṅ_' | gref)" \
       = "$(printf '%s' ':d⊗;5⍳→l 50→i{←l′d€⌫←i1-"→i0≡}‹heapstats›Ṅ␤Ṅ␤3A"⌫3A\fetch Ṅ_' | gc)" ] \
  && ok "oracle: golfref runs the poison, the reuse and ‹heapstats› the same" || no "uaf oracle"
# REFERENCE.md's Memory examples print what the doc says.
w112dbad=""
while IFS= read -r w112dl; do
  w112dp=${w112dl%%  ->*}; w112dp=${w112dp%"${w112dp##*[! ]}"}; w112dw=${w112dl##*->  }
  [ "$(printf '%s' "$w112dp" | gc)" = "$w112dw" ] || w112dbad="$w112dbad [$w112dp]"
done < <(sed -n '/^### Memory$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w112dbad" ] && [ "$(sed -n '/^### Memory$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 4 ] \
  && [ "$(w110 '5⍳"⌫∑Ṅ')" = "rc=1 0 GOLF: use after free" ] \
  && ok "REFERENCE.md's Memory examples print what they say" || no "REFERENCE Memory examples:$w112dbad"

# === W11-3A ===
echo "W11-3A: ‹catch› / ‹throw› — a caught error is its message (a code list), 0 on success"
# ‹catch› arms a handler record (a spill-stack frame: sp bp from ⊷, the old
# chain head) and runs f; ‹throw› with one armed unlinks it and ⊶s back, so
# ‹catch› returns with the message on the stack as it was at the call.
w113(){ printf '%s' "$1" | gc 2>&1; echo " rc=$?"; }
[ "$(printf '%s' '1 2⊷→b→s 3 4 5 ←s←b⊶ ṄṄ ⊷_⊷_\rsubṄ' | gc)" = "218" ] \
  && ok "⊷ ⊶: a saved sp/bp pair drops what was pushed since; ⊷'s sp is rsp before the atom (8 apart)" || no "⊷ ⊶ atoms"
[ "$(w113 ':‹bad›3⍳9⊇;1 2′‹bad›‹catch›⊐␤Ṅ␤Ṅ␤5180160⊙Ṅ5177392@Ṅ')" = "$(printf 'index out of range\n2\n1\n00 rc=0')" ] \
  && ok "′‹bad›‹catch›: the index error comes back as its message, the program goes on (chain and spill stack empty after)" \
  || no "catch index error: $(w113 ':‹bad›3⍳9⊇;1 2′‹bad›‹catch›⊐␤Ṅ␤Ṅ␤5180160⊙Ṅ5177392@Ṅ')"
[ "$(w113 ':‹ok›5 6;1′‹ok›‹catch›ṄṄṄṄ5180160⊙Ṅ5177392@Ṅ')" = "065100 rc=0" ] \
  && ok "success: 0 above f's results, the handler unlinked" || no "catch success"
[ "$(w113 ':‹f›1 2 3“no“⊃‹throw›;7′‹f›‹catch›⊐Ṅ⊷_ ′‹f›‹catch›_ ⊷_\rsubṄ')" = "no78 rc=0" ] \
  && ok "error path: what f pushed is discarded, the depth at ‹catch› restored" || no "catch depth"
[ "$(w113 '7Ṅ“mine“⊃′‹throw›‹catch›⊐8Ṅ_')" = "7mine8 rc=0" ] && [ "$(w113 '7Ṅ“mine“⊃‹throw›8Ṅ')" = "$(printf '7GOLF: mine\n rc=1')" ] \
  && ok "a program's own ‹throw›: caught, or (none armed) GOLF: mine, exit 1, earlier output first" || no "user throw"
[ "$(w113 ':‹in›“inner“⊃‹throw›;:‹out›′‹in›‹catch›⊐“outer“⊃‹throw›;′‹out›‹catch›⊐5180160⊙Ṅ')" = "innerouter0 rc=0" ] \
  && ok "nesting: the inner ‹catch› handles, the outer stays armed for the next throw" || no "catch nesting"
[ "$(w113 ':‹g›‹throw›;:‹h›“again“⊃′‹g›‹catch›‹throw›;′‹h›‹catch›⊐ ′‹h›‹catch›_ ‹h›9Ṅ')" = "$(printf 'againGOLF: again\n rc=1')" ] \
  && ok "rethrow from a handler reaches the outer ‹catch›; with none left it prints and exits 1" || no "rethrow"
# Unwinding: € (spill frames), ⇤, ⊡ frames, nested ⍕ — afterwards a deep op
# works and the spill offset is back to 0.
W113D='5177392@Ṅ␤3000⍳′⍳€′∑€∑Ṅ'
[ "$(w113 ":‹f›\"7≡1+[“seven“⊃‹throw›]⊗;:‹g›10⍳′‹f›€;′‹g›‹catch›⊐␤$W113D")" = "$(printf 'seven\n0\n4495501000 rc=0')" ] \
  && ok "a throw from inside € (map) unwinds its spill frame; a deep map/sum still works" || no "throw in map"
[ "$(w113 ":‹f›\"5≡1+[“five“⊃‹throw›]+;:‹g›10⍳0′‹f›⇤;′‹g›‹catch›⊐␤$W113D")" = "$(printf 'five\n0\n4495501000 rc=0')" ] \
  && ok "a throw from inside ⇤ (fold)" || no "throw in fold"
[ "$(w113 ":‹r›\"0≡[1-1⍳+′‹r›€^]_“deep“⊃‹throw›;3000′‹r›‹catch›⊐␤${W113D}_")" = "$(printf 'deep\n0\n4495501000 rc=0')" ] \
  && ok "a throw 3000 nested maps deep" || no "throw deep in maps"
[ "$(w113 ":‹p›3⍳′⍳€\"2⊇⌫⍕;′‹p›‹catch›␤⊐␤$W113D")" = "$(printf '[] [0] \nuse after free\n0\n4495501000 rc=0')" ] \
  && ok "a throw from inside a nested ⍕ (output before it kept)" || no "throw in nested print"
[ "$(w113 '⊡‹d›⇒a⇒b ⇐a⇐b+ 3⍳9⊇;⊡‹e›⇒a 1 2‹d› ⇐a;⊡‹m›⇒a⇒b 5′‹e›‹catch›⊐ ⇐a⇐bṄṄ 4⍳′⍳€⍕;8 9‹m›_')" = "index out of range89[] [0] [0 1] [0 1 2]  rc=0" ] \
  && ok "a throw out of nested ⊡ words drops their frames; the catcher's own locals are intact" || no "throw through ⊡"
[ "$(w113 ':‹s›“e“⊃‹throw›;:‹t›′‹s›‹catch›_;10⍳′‹t›€⍕')" = "0 1 2 3 4 5 6 7 8 9  rc=0" ] \
  && ok "‹catch› inside a mapped word: the map's own scratch survives each caught throw" || no "catch inside map"
[ "$(w113 ":‹r›1⍳′‹r›€;′‹r›‹catch›⊐␤$W113D")" = "$(printf 'spill stack exhausted\n0\n4495501000 rc=0')" ] \
  && [ "$(w113 ':‹r›1⍳′‹r›€;‹r›')" = "$(printf 'GOLF: spill stack exhausted\n rc=1')" ] \
  && ok "spill stack exhausted: catchable (unwound before its message is built); uncaught unchanged" || no "catch spill exhaustion"
[ "$(w113 ':‹z›7 0/;1 2′‹z›‹catch›⊐ṄṄ:‹y›7 0÷;′‹y›‹catch›_:‹x›7 0∣;′‹x›‹catch›_:‹w›7 0%;′‹w›‹catch›⊐')" = "divide by zero21divide by zero rc=0" ] \
  && [ "$(w113 '5Ṅ7 0÷')" = "$(printf '5GOLF: divide by zero\n rc=1')" ] && [ "$(w113 '5Ṅ7 0%')" = "$(printf '5GOLF: divide by zero\n rc=1')" ] \
  && ok "/ % ÷ ∣ by zero: catchable through the 0x4F0B10 hook; uncaught unchanged" || no "catch divide by zero"
[ "$(w113 ':‹r›"0≡[1-1⍳+′‹r›€^]_7 0÷;3000′‹r›‹catch›⊐_')" = "divide by zero rc=0" ] \
  && ok "a divide by zero 3000 maps deep is caught (unwound before its message is built)" || no "deep div0"
w113o=':‹in›“inner“⊃‹throw›;:‹out›′‹in›‹catch›⊐“outer“⊃‹throw›;′‹out›‹catch›⊐:‹bad›3⍳9⊇;1 2′‹bad›‹catch›⊐ṄṄ:‹r›1⍳′‹r›€;′‹r›‹catch›⊐:‹z›7 0÷;′‹z›‹catch›⊐'
[ "$(printf '%s' "$w113o" | gref)" = "$(printf '%s' "$w113o" | gc)" ] && [ "$(printf '%s' "$w113o" | gc)" = "innerouterindex out of range21spill stack exhausteddivide by zero" ] \
  && ok "oracle: golfref compiles ⊷ ⊶ and runs ‹catch› / ‹throw› the same" || no "catch oracle"
# REFERENCE.md's Errors examples print what the doc says (stderr merged).
w113bad=""
while IFS= read -r w113l; do
  w113p=${w113l%%  ->*}; w113p=${w113p%"${w113p##*[! ]}"}; w113w=${w113l##*->  }
  [ "$(printf '%s' "$w113p" | gc 2>&1 | sed 's/ *$//')" = "$w113w" ] || w113bad="$w113bad [$w113p]"
done < <(sed -n '/^### Errors$/,/^## /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w113bad" ] && [ "$(sed -n '/^### Errors$/,/^## /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 8 ] \
  && ok "REFERENCE.md's Errors examples print what they say" || no "REFERENCE Errors examples:$w113bad"

# === W11-3B ===
echo "W11-3B: compile errors say where (line, file); golf2 -g / golfc -g write a symbol map"
# golf2 counts newlines as it reads (‹read>), per file, and a form feed between
# tokens restarts the count — pre.gb ends with one, as golfc's input does, so
# these lines are the program's own.  w113b <compiler> runs prelude + stdin in
# $TMP/inc (w112a's directory, with its sq.g2), leaving "rc message".
w113b(){ cat "$TMP/pre.gb" <(w112enc) > "$TMP/inc/src"; (cd "$TMP/inc" && $1 < src > p 2>err; echo "$? $(cat err)"); }
[ "$(printf '1Ṅ\n\n5qṄ\n' | w113b "$TMP/golf2")" = "2 GOLF: undefined word q at line 3" ] && [ ! -s "$TMP/inc/p" ] \
  && ok "an undefined word on line 3: GOLF: undefined word q at line 3, exit 2, no binary" || no "undefined line: $(cat "$TMP/inc/err")"
[ "$(printf ':‹a›b;\n\n:‹c›b;\n5‹a›Ṅ' | w113b "$TMP/golf2")" = "2 GOLF: undefined word b at line 1" ] \
  && [ "$(printf '\n\n:f‹g›;\n‹g›\n' | w113b "$TMP/golf2")" = "2 GOLF: undefined word ‹g› at line 3" ] \
  && [ "$(printf '\n\n3⍳′q€⍕' | w113b "$TMP/golf2")" = "2 GOLF: undefined word q at line 3" ] \
  && [ "$(printf '\n⊚m\nq≢÷;5⍳mṄ' | w113b "$TMP/golf2")" = "2 GOLF: undefined word q at line 3" ] \
  && ok "a forward reference never defined is reported at its FIRST use (call, ‹long›, ′, chain link)" || no "first-use line: $(cat "$TMP/inc/err")"
[ "$(printf '\n\n‹a b›' | w113b "$TMP/golf2")" = "2 GOLF: bad long name ‹a› at line 3" ] \
  && [ "$(printf '\n:g⇐‹x›;' | w113b "$TMP/golf2")" = "2 GOLF: local out of range ‹x› at line 2" ] \
  && [ "$(printf '1\n⎘“sq.g2“\n\n⎘“nope.g2“' | w113b "$TMP/golf2")" = "2 GOLF: cannot include nope.g2 at line 4" ] \
  && ok "immediate errors carry the line too (bad long name, local out of range, cannot include)" || no "immediate error lines: $(cat "$TMP/inc/err")"
[ "$(printf '“a\nb“ # c\n`3 x\ny\n\n\nq' | w113b "$TMP/golf2")" = "2 GOLF: undefined word q at line 7" ] \
  && ok "newlines inside a string, a comment's end and a raw blob all count" || no "newline counting: $(cat "$TMP/inc/err")"
w113bp=$(python3 tools/codepage.py encode < lib/prelude.golfj | tr -cd '\n' | wc -c | tr -d ' ')
[ "$(python3 tools/codepage.py encode < lib/prelude.golfj | cat - <(printf '5qN') | "$TMP/golf2" 2>&1 >/dev/null)" \
    = "GOLF: undefined word q at line $((w113bp + 1))" ] \
  && [ "$(printf '1\n2\n\f3\nq' | w113b "$TMP/golf2")" = "2 GOLF: undefined word q at line 2" ] \
  && ok "without the form feed the prelude's $w113bp lines count; a form feed between tokens restarts at line 1" || no "form feed reset"
# Includes: each file has its own count, saved and restored per level; inside
# one the message names it as its ⎘ wrote it.
printf '# a comment\n⎘“sq.g2“\n\n:‹cube›"‹sq›*;\n‹oops›\n' | w112enc > "$TMP/inc/w113cube.g2"
printf '\n\n:‹bad›⇒z;\n' | w112enc > "$TMP/inc/w113loc.g2"
[ "$(printf '1\n⎘“w113cube.g2“\n3‹cube›Ṅ\n' | w113b "$TMP/golf2")" = "2 GOLF: undefined word ‹oops› at w113cube.g2 line 5" ] \
  && [ "$(printf '1\n⎘“sq.g2“\n⎘“w113loc.g2“' | w113b "$TMP/golf2")" = "2 GOLF: local out of range z at w113loc.g2 line 3" ] \
  && ok "an error inside an included file: … at w113cube.g2 line 5 (its own line, its own name)" || no "include error names the file: $(cat "$TMP/inc/err")"
printf '%s' '⎘“d9.g2“' | w112enc > "$TMP/inc/d8.g2"     # W11-2A's chain, 9 deep again
[ "$(printf '1\n⎘“w113cube.g2“\n\n:‹oops›;\n\n\n‹z›' | w113b "$TMP/golf2")" = "2 GOLF: undefined word ‹z› at line 7" ] \
  && [ "$(printf '%s' '⎘“d1.g2“' | w113b "$TMP/golf2")" = "2 GOLF: includes nested too deeply d9.g2 at d8.g2 line 1" ] \
  && ok "the includer's count resumes after a (nested) include; a 9th level is reported inside d8.g2" || no "count across includes: $(cat "$TMP/inc/err")"
w113bbad=""
for w113bs in '1\n⎘“w113cube.g2“\n3‹cube›Ṅ\n' '1\n⎘“sq.g2“\n⎘“w113loc.g2“' '1\n⎘“w113cube.g2“\n\n:‹oops›;\n\n\n‹z›' \
              '1\n⎘“sq.g2“\n\n⎘“nope.g2“' '\n\n‹a b›' '\n‹abc' '\n:f⇒a⇒z;' '1Ṅ\n\n5qṄ\n' '1\n2\n\f3\nq' '⎘“d1.g2“'; do
  w113bg=$(printf "$w113bs" | w113b "$TMP/golf2")
  w113br=$(printf "$w113bs" | w113b "python3 $EXP/boot/golfref.py")
  [ "$w113bg" = "$w113br" ] || w113bbad="$w113bbad [$w113bs: $w113bg | $w113br]"
done
[ -z "$w113bbad" ] && ok "boot/golfref.py reports the same message, place and status for each" || no "golfref positions:$w113bbad"
# golfc: a .golfj program and a .golfj include, through the prelude.
mkdir -p "$TMP/w113/lib"
printf '# helpers\n\n:‹sq›"*;\n‹nope›\n' > "$TMP/w113/lib/h.golfj"
printf '1Ṅ\n⎘“h.golfj“\n5‹sq›Ṅ\n' > "$TMP/w113/a.golfj"
printf '1Ṅ\n\n5qṄ\n' > "$TMP/w113/b.golfj"
[ "$(cd "$TMP/w113" && "$EXP/tools/golfc" -j b.golfj b 2>&1; echo "rc=$?")" = "$(printf 'GOLF: undefined word q at line 3\nrc=2')" ] \
  && [ "$(cd "$TMP/w113" && "$EXP/tools/golfc" -j a.golfj a 2>&1; echo "rc=$?")" = "$(printf 'GOLF: undefined word ‹nope› at h.golfj line 4\nrc=2')" ] \
  && ok "golfc -j: the line is the user's file's (prelude not counted); an included .golfj is named, not its temp copy" || no "golfc lines"
# -g: the map.  golf2 -g writes `name 0xaddr` lines to fd 2 after a good
# compile, the binary unchanged; golfc -g turns that into OUT.map, glyphs and all.
printf ':‹sq›"*;\n:f‹sq›;\n5fṄ\n' > "$TMP/w113/c.golfj"
# -P (W13-I): the whole prelude, so the binary can be compared with pre.gb + c below
(cd "$TMP/w113" && "$EXP/tools/golfc" -P -j -g c.golfj c && "$EXP/tools/golfc" -P -j c.golfj c2) >/dev/null 2>&1
[ "$("$TMP/w113/c")" = 25 ] && cmp -s "$TMP/w113/c" "$TMP/w113/c2" \
  && ok "golfc -g: the binary is byte-identical with and without -g" || no "golfc -g binary"
cat "$TMP/pre.gb" <(w112enc < "$TMP/w113/c.golfj") > "$TMP/w113/c.src"
"$TMP/golf2" -g < "$TMP/w113/c.src" > "$TMP/w113/g.bin" 2> "$TMP/w113/g.map"
"$TMP/seed" -g < "$TMP/w113/c.src" > "$TMP/w113/s.bin" 2>/dev/null
"$TMP/golf2" -g -n < "$TMP/w113/c.src" > "$TMP/w113/n.bin" 2>/dev/null
cmp -s "$TMP/w113/g.bin" "$TMP/w113/c" && cmp -s "$TMP/w113/s.bin" "$TMP/w113/n.bin" \
  && [ "$(grep -c . "$TMP/w113/g.map")" = "$(grep -c . "$TMP/w113/c.map")" ] \
  && ok "golf2 -g: the same binary as golf2 (and golf2 -g -n as the seed), the map on fd 2 ($(grep -c . "$TMP/w113/c.map") words)" || no "golf2 -g"
python3 - "$TMP/w113/c" "$TMP/w113/c.map" "$EXP/boot" <<'PY' && ok "every c.map address is a word body in c (the prologue is there), f's call lands on ‹sq›, ⌫ is a glyph" || no "map vs binary"
import re, sys
sys.path.insert(0, sys.argv[3]); import v1
img = open(sys.argv[1], "rb").read()
words = {}
for ln in open(sys.argv[2], encoding="utf-8"):
    m = re.fullmatch(r"(\S+) 0x([0-9a-f]+)\n", ln)
    assert m, ln
    words[m.group(1)] = int(m.group(2), 16) - 0x400000
pro = bytes(v1.PROLOGUE)
assert all(img[a:a + len(pro)] == pro for a in words.values()), "a body without the prologue"
f = words["f"] + len(pro)                       # f's body: prologue, then call ‹sq›
assert img[f] == 0xE8
assert f + 5 + int.from_bytes(img[f + 1:f + 5], "little", signed=True) == words["‹sq›"]
assert "⌫" in words and "‹throw›" in words and "A" in words
PY
printf '%s' ':‹sq›"*;3‹sq›48+)' > "$TMP/w113/d.g2.src"; w112enc < "$TMP/w113/d.g2.src" > "$TMP/w113/d.g2"
w113bd=$(python3 -c 'import sys; sys.path.insert(0, "tools"); import mkblob2; print("%x" % (0x400000 + 120 + len(mkblob2.STARTUP2) + 5))')
(cd "$TMP/w113" && "$EXP/tools/golfc" -n -g d.g2 d) && [ "$(cat "$TMP/w113/d.map")" = "‹sq› 0x$w113bd" ] && [ "$("$TMP/w113/d")" = 9 ] \
  && ok "golfc -n -g, no prelude: one word, ‹sq› 0x$w113bd (header, startup stub, the jmp over the body)" || no "golfc -n -g: $(cat "$TMP/w113/d.map")"
[ "$(printf '%s' '5qṄ' | w113b "$TMP/golf2 -g")" = "2 GOLF: undefined word q at line 1" ] \
  && ok "a failed compile with -g writes the diagnostic only, no map" || no "-g on error"
# REFERENCE.md's Compile errors example says what golf2 says.
w113bex=$(sed -n '/^### Compile errors$/,/^### /p' REFERENCE.md | grep -m1 -B1 'stderr: GOLF: undefined word q at line 2' | sed 's/ *#.*//')
[ "$(printf '%s' "$w113bex" | w113b "$TMP/golf2")" = "2 GOLF: undefined word q at line 2" ] && grep -q '^### Debugging$' REFERENCE.md \
  && ok "REFERENCE.md's Compile errors example is what golf2 reports; ### Debugging documents -g" || no "REFERENCE compile errors example"

# === W11-3C ===
echo "W11-3C: checked arithmetic — ‹cadd› ‹csub› ‹cmul› throw 'integer overflow'; the bare ops still wrap"
# The literal 9223372036854775807 is fine in a USER program (golf2 reads 64-bit
# literals); INT64_MIN is spelled `1 63\shl`.  The bare - on INT64_MAX would
# list-dispatch (top 16 bits 0x7FFF), so negatives are built with \neg.
[ "$(w110 '7Ṅ9223372036854775807 1‹cadd›Ṅ')" = "rc=1 1 GOLF: integer overflow" ] \
  && [ "$(w110 '9223372036854775807 1‹cadd›Ṅ')" = "rc=1 0 GOLF: integer overflow" ] \
  && ok "INT64_MAX 1 ‹cadd›: GOLF: integer overflow, exit 1 (earlier output flushed)" || no "cadd MAX+1: $(w110 '9223372036854775807 1‹cadd›Ṅ')"
w113cbad=""
for w in '9223372036854775807 1‹cadd›' '1 63\shl 1\neg‹cadd›' '1 63\shl"‹cadd›' '9223372036854775807"‹cadd›' \
         '1 63\shl 1‹csub›' '9223372036854775807 1\neg‹csub›' '0 1 63\shl‹csub›' '1\neg 9223372036854775807‹csub›\neg 2‹csub›' \
         '1\neg 1 63\shl‹cmul›' '1 63\shl 1\neg‹cmul›' '9223372036854775807 2‹cmul›' '3037000500"‹cmul›' \
         '3037000500"\neg‹cmul›' '1 32\shl"‹cmul›' '1 62\shl 2‹cmul›' '1 62\shl\neg 2\neg‹cmul›' '1 63\shl"‹cmul›'; do
  r=$(w110 "$w")
  [ "$r" = "rc=1 0 GOLF: integer overflow" ] || w113cbad="$w113cbad [$w: $r]"
done
[ -z "$w113cbad" ] && ok "boundary overflows: MAX+1, MIN-1, MIN+MIN, MAX+MAX, MIN-1 (sub), MAX-(-1), 0-MIN, -1×MIN, MIN×-1, MAX×2, 3037000500², 2^32², 2^62×2" \
  || no "checked boundary overflows:$w113cbad"
[ "$(printf '%s' '9223372036854775807 0‹cadd›Ṅ␤1 63\shl 1‹cadd›Ṅ␤9223372036854775807 1\neg‹cadd›Ṅ␤9223372036854775807"\neg‹cadd›Ṅ␤1 63\shl 1\neg‹csub›Ṅ␤9223372036854775807 1‹csub›Ṅ␤1\neg 9223372036854775807‹csub›Ṅ␤0 9223372036854775807‹csub›Ṅ␤0 1 63\shl‹cmul›Ṅ␤1 63\shl 0‹cmul›Ṅ␤1 63\shl 1‹cmul›Ṅ␤1\neg 9223372036854775807‹cmul›Ṅ␤3037000499"‹cmul›Ṅ␤3037000499"\neg‹cmul›Ṅ␤1 62\shl\neg 2‹cmul›Ṅ␤4611686018427387903 2‹cmul›Ṅ' | gc)" \
    = "$(printf '9223372036854775807\n-9223372036854775807\n9223372036854775806\n0\n-9223372036854775807\n9223372036854775806\n-9223372036854775808\n-9223372036854775807\n0\n0\n-9223372036854775808\n-9223372036854775807\n9223372030926249001\n-9223372030926249001\n-9223372036854775808\n9223372036854775806')" ] \
  && ok "boundary non-overflows: MAX+0, MIN+1, MIN-(-1), -1-MAX = MIN, 0×MIN, MIN×1, 3037000499², -2^62×2 = MIN" || no "checked boundary non-overflows"
# Differential against Python over 20 values × 20 values × 3 ops: every pair that
# fits gives Python's exact result (and the same as the bare op, where the bare
# op can be used: neither operand in the 0x7FFF list band); every pair that does
# not fit dies with the message.  The programs are encoded once, in one Python.
python3 - "$TMP" <<'PYEOF'
import sys; sys.path.insert(0, "tools"); import codepage
T = sys.argv[1]; M = 1 << 63
V = [0, 1, -1, 2, -2, 7, -1000, 65536, 3037000499, -3037000499, 3037000500, -3037000500,
     1 << 32, (1 << 32) - 1, 1 << 62, -(1 << 62), M - 1, -M, -M + 1, (32767 << 48) + 5]
def lit(v):
    return "1 63\\shl" if v == -M else (f"{-v}\\neg" if v < 0 else str(v))
band = lambda v: (v & ((1 << 64) - 1)) >> 48 == 0x7FFF
ops = [("‹cadd›", "+", lambda a, b: a + b), ("‹csub›", "-", lambda a, b: a - b), ("‹cmul›", "*", lambda a, b: a * b)]
n = 0
for k, (word, bare, f) in enumerate(ops):
    src, want = [], []
    for a in V:
        for b in V:
            r = f(a, b)
            if -M <= r < M:
                src.append(f"{lit(a)} {lit(b)}{word}Ṅ␤"); want.append(str(r))
                if not band(a) and not band(b):
                    src.append(f"{lit(a)} {lit(b)}{bare}Ṅ␤"); want.append(str(r))
            else:
                n += 1
                open(f"{T}/w113c.ov{n}.g2", "wb").write(codepage.encode(f"{lit(a)} {lit(b)}{word}Ṅ"))
    open(f"{T}/w113c.ok{k}.g2", "wb").write(codepage.encode("".join(src)))
    open(f"{T}/w113c.ok{k}.want", "w").write("\n".join(want) + "\n")
open(f"{T}/w113c.nov", "w").write(str(n))
PYEOF
w113cbad=""
for k in 0 1 2; do
  { python3 tools/golfprune.py "$TMP/pre.gb" "$TMP/w113c.ok$k.g2"; cat "$TMP/w113c.ok$k.g2"; } | "$TMP/golf2" > "$TMP/p" 2>/dev/null && chmod +x "$TMP/p" && "$TMP/p" > "$TMP/w113c.got" 2>&1
  cmp -s "$TMP/w113c.got" "$TMP/w113c.ok$k.want" || w113cbad="$w113cbad [op $k: $(diff "$TMP/w113c.got" "$TMP/w113c.ok$k.want" | head -3 | tr '\n' ' ')]"
done
w113cn=$(cat "$TMP/w113c.nov")
for i in $(seq 1 "$w113cn"); do
  cat "$TMP/pre.gb" "$TMP/w113c.ov$i.g2" | "$TMP/golf2" > "$TMP/p" 2>/dev/null && chmod +x "$TMP/p" && "$TMP/p" > "$TMP/w113c.out" 2> "$TMP/w113c.err"
  r="rc=$? $(wc -c < "$TMP/w113c.out") $(cat "$TMP/w113c.err")"
  [ "$r" = "rc=1 0 GOLF: integer overflow" ] || w113cbad="$w113cbad [ov$i: $r]"
done
[ -z "$w113cbad" ] && [ "$w113cn" -gt 100 ] \
  && ok "differential vs Python, 20×20 values × 3 ops: every fitting result exact (= the bare op where usable), all $w113cn overflows throw" \
  || no "checked differential:$w113cbad"
[ "$(printf '%s' '3 4‹cadd›Ṅ␤3 4‹csub›Ṅ␤3037000499"‹cmul›Ṅ␤1\neg 1 63\shl‹cmul›Ṅ' | gref; echo " $?")" = "$(printf '7\n-1\n9223372030926249001\n 1')" ] \
  && ok "oracle: golfref runs ‹cadd› ‹csub› ‹cmul› and the overflow exit the same" || no "checked oracle"
# REFERENCE.md's Checked arithmetic examples print what the doc says.
w113cbad=""
while IFS= read -r w113cl; do
  w113cp=${w113cl%%  ->*}; w113cp=${w113cp%"${w113cp##*[! ]}"}; w113cw=${w113cl##*->  }
  [ "$(printf '%s' "$w113cp" | gc 2>&1)" = "$w113cw" ] || w113cbad="$w113cbad [$w113cp]"
done < <(sed -n '/^### Checked arithmetic$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w113cbad" ] && [ "$(sed -n '/^### Checked arithmetic$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 4 ] \
  && ok "REFERENCE.md's Checked arithmetic examples print what they say" || no "REFERENCE Checked arithmetic examples:$w113cbad"

# === W11-3 integration ===
echo "W11-3 integration: ‹catch› across 3A/3C (overflow caught) and 2A (catch in a program with ⎘)"
[ "$(w110 ':‹f›9223372036854775807 1‹cadd›;′‹f›‹catch›⊐“|“⊃⊐5Ṅ')" = "rc=0 18 " ] && [ "$(cat "$TMP/w110.out")" = "integer overflow|5" ] \
  && ok "′‹f›‹catch› around INT64_MAX 1 ‹cadd› returns 'integer overflow' and the program continues" \
  || no "caught overflow: $(w110 ':‹f›9223372036854775807 1‹cadd›;′‹f›‹catch›⊐“|“⊃⊐5Ṅ')"
printf '%s' ':‹boom›3⍳9⊇;:‹safe›′‹boom›‹catch›;' | w112enc > "$TMP/inc/w113i.g2"
[ "$(printf '%s' '⎘“w113i.g2“′‹boom›‹catch›⊐7Ṅ‹safe›⊐8Ṅ' | w112a "$TMP/golf2")" = 0 ] \
  && [ "$(w112run 2>&1; echo " $?")" = "index out of range7index out of range8 0" ] \
  && ok "‹catch› works in a program that ⎘-includes a file (around an included word, and inside one)" \
  || no "catch with include: $(cat "$TMP/inc/err") $(w112run 2>&1)"

# === W11-4A ===

echo "W11-4A: ⊜ records (constructor, accessors, setters over a plain list); vendor/ as the third include place"
# w114a <compiler> compiles prelude + stdin in $TMP/inc (W11-2A's directory),
# leaving "rc message" and the binary in $TMP/inc/p; w112run runs it.
w114a(){ cat "$TMP/pre.gb" <(w112enc) > "$TMP/inc/src"; (cd "$TMP/inc" && $1 < src > p 2>err; echo "$? $(cat err)"); }
[ "$(printf '%s' '⊜‹point›‹x›‹y›; 3 4‹point›‹point-y›Ṅ' | gc)" = 4 ] \
  && ok "⊜‹point›‹x›‹y›; 3 4‹point›‹point-y›Ṅ prints 4" || no "record accessor"
[ "$(printf '%s' '⊜‹point›‹x›‹y›; 3 4‹point›"‹point-x›Ṅ␤9‹set-point-x›"⍕␤"‹point-x›Ṅ␤"≢Ṅ␤‹point-y›Ṅ' | gc)" = "$(printf '3\n9 4 \n9\n2\n4')" ] \
  && ok "‹set-point-x› stores in place and leaves the record; ⍕ prints its fields; ≢ is the field count" || no "record setter / ⍕"
[ "$(printf '%s' '⊜p a ‹b›
  c ;:‹q›"‹p-c›\\‹p-a›-;1 2 3p"‹q›Ṅ␤"7‹set-p-b›‹p-b›Ṅ␤⍕' | gc)" = "$(printf '2\n7\n1 7 3 ')" ] \
  && ok "one-byte record and field names, whitespace and a newline between fields, mixed with ‹long› ones" || no "one-byte record names"
[ "$(printf '%s' ':‹len2›"‹v-x›²\\‹v-y›²+;⊚‹both›‹v-x›‹v-y›+;⊜‹v›‹x›‹y›;3 4‹v›"‹len2›Ṅ␤‹both›Ṅ␤2⍳′‹mk›€′‹v-y›€⍕:‹mk›"‹v›;' | gc)" = "$(printf '25\n7\n0 1 ')" ] \
  && ok "the words are ordinary: called and chained before the ⊜ (forward references), quoted with ′" || no "record words as names"
[ "$(printf '1Ṅ\n⊜‹point›‹x›‹y›; 3 4‹point›‹point-z›Ṅ' | w114a "$TMP/golf2")" = "2 GOLF: undefined word ‹point-z› at line 2" ] && [ ! -s "$TMP/inc/p" ] \
  && ok "a wrong field: GOLF: undefined word ‹point-z› at line 2, exit 2, no binary" || no "wrong field: $(cat "$TMP/inc/err")"
w114bad=""
for w114c in '⊜‹point›;|2 GOLF: record without fields ‹point› at line 1' \
             '\n⊜‹point›‹x› ‹y›|2 GOLF: record without ; ‹point› at line 2' \
             '⊜p‹x›(;|2 GOLF: bad record field ( at line 1' \
             '⊜(xy;|2 GOLF: bad record name ( at line 1' \
             "⊜‹$(printf 'a%.0s' $(seq 1 55))›‹x›;|2 GOLF: bad long name ‹set-$(printf 'a%.0s' $(seq 1 55))-› at line 1"; do
  w114g=$(printf "${w114c%%|*}" | w114a "$TMP/golf2")
  [ "$w114g" = "${w114c#*|}" ] && [ ! -s "$TMP/inc/p" ] || w114bad="$w114bad [$w114g]"
  w114s=$(printf "${w114c%%|*}" | w114a "$TMP/seed")
  [ "$w114s" = "2 " ] && [ ! -s "$TMP/inc/p" ] || w114bad="$w114bad [seed: $w114s]"
  w114r=$(printf "${w114c%%|*}" | w114a "python3 $EXP/boot/golfref.py")
  [ "$w114r" = "${w114c#*|}" ] || w114bad="$w114bad [golfref: $w114r]"
done
[ -z "$w114bad" ] \
  && ok "malformed ⊜ (no fields, no ;, bad field, bad name, a 61-byte invented name): golf2 and golfref say so with the line, exit 2; the seed exits 2" \
  || no "malformed ⊜:$w114bad"
# 768 names of the program's own (W13-E made the fields reuse the prelude's
# long names while the whole prelude was compiled; since W13-I gcp, like
# golfc, interns only the prelude names the program reaches).
w114many=$(python3 -c 'print("⊜‹r›" + "".join("‹f%d›" % k for k in range(256)) + ";" + " ".join(str(k) for k in range(100, 356)) + "‹r›\"‹r-f255›Ṅ␤\"‹r-f0›Ṅ␤≢Ṅ")')
[ "$(printf '%s' "$w114many" | gcp)" = "$(printf '355\n100\n256')" ] \
  && [ "$(printf '%s' "${w114many/;/‹f256›;}" | w114a "$TMP/golf2")" = "2 GOLF: too many record fields ‹r› at line 1" ] \
  && ok "256 fields (512 invented names) work; a 257th: GOLF: too many record fields ‹r›" || no "record field bound: $(cat "$TMP/inc/err")"
[ "$(printf '%s' '⊜‹p›‹x›;5‹p›"⌫‹p-x›' | gc 2>&1)" = "GOLF: use after free" ] \
  && [ "$(printf '%s' '⊜‹p›‹x›‹y›;3⍳9‹set-p-y›⍕␤1⍳‹p-y›' | gc 2>&1)" = "$(printf '0 9 2 \nGOLF: index out of range')" ] \
  && ok "accessors and setters go through ⊇: use after free and index out of range still apply" || no "record checks"
printf '%s' '⊜‹p›‹x›‹y›;' | w112enc > "$TMP/w114.rec.g2"
printf '%s' ':‹p›2⍳\\&16≪16>16﹢⊛\\&16≪16>8﹢⊛;:‹p-x›0⊇;:‹set-p-x›&0⊇_&16≪16>8﹢⊛;:‹p-y›1⊇;:‹set-p-y›&1⊇_&16≪16>16﹢⊛;' | w112enc > "$TMP/w114.hand.g2"
cat "$TMP/pre.gb" "$TMP/w114.rec.g2" | "$TMP/golf2" > "$TMP/w114.rec" 2>/dev/null
cat "$TMP/pre.gb" "$TMP/w114.hand.g2" | "$TMP/golf2" > "$TMP/w114.hand" 2>/dev/null
cmp -s "$TMP/w114.rec" "$TMP/w114.hand" && [ -s "$TMP/w114.rec" ] \
  && ok "⊜‹p›‹x›‹y›; compiles to exactly the bytes of its five definitions written out (REFERENCE.md, Records)" || no "record expansion is not textual"
# Includes: a record declared in an included file; vendor/ searched after the
# path as written and lib/.
mkdir -p "$TMP/inc/vendor/pkg"
printf '%s' '⊜‹pt›‹x›‹y›;:‹norm2›"‹pt-x›²\\‹pt-y›²+;' | w112enc > "$TMP/inc/vendor/pkg/pt.g2"
printf '%s' ':‹who›1;' | w112enc > "$TMP/inc/vendor/who.g2"
printf '%s' ':‹who›2;' | w112enc > "$TMP/inc/lib/who.g2"
printf '%s' ':‹vend›3;' | w112enc > "$TMP/inc/vendor/vend.g2"
[ "$(printf '%s' '⎘“pkg/pt.g2“3 4‹pt›"‹norm2›Ṅ␤5‹set-pt-x›‹norm2›Ṅ' | w114a "$TMP/golf2")" = "0 " ] && [ "$(w112run)" = "$(printf '25\n41')" ] \
  && ok "a record declared in an included file (found in vendor/) works in the includer" || no "record in include: $(cat "$TMP/inc/err")"
[ "$(printf '%s' '⎘“who.g2“⎘“vend.g2“‹who›Ṅ‹vend›Ṅ' | w114a "$TMP/golf2")" = "0 " ] && [ "$(w112run)" = 23 ] \
  && [ "$(printf '%s' '⎘“nope.g2“' | w114a "$TMP/golf2")" = "2 GOLF: cannot include nope.g2 at line 1" ] \
  && ok "search order: as written, lib/, then vendor/; in none of them: GOLF: cannot include nope.g2" || no "vendor search order: $(cat "$TMP/inc/err")"
w114p='⎘“pkg/pt.g2“⎘“vend.g2“⊜q a ‹b›;3 4‹pt›‹norm2›Ṅ‹vend›Ṅ7 8q9‹set-q-b›"‹q-a›+⍕'
[ "$(printf '%s' "$w114p" | w114a "$TMP/golf2")" = "0 " ] && cp "$TMP/inc/p" "$TMP/inc/p.g2" \
  && [ "$(printf '%s' "$w114p" | w114a "$TMP/golf2n")" = "0 " ] && cp "$TMP/inc/p" "$TMP/inc/p.n" \
  && [ "$(printf '%s' "$w114p" | w114a "$TMP/seed")" = "0 " ] && cmp -s "$TMP/inc/p" "$TMP/inc/p.n" \
  && (cd "$TMP/inc" && python3 "$EXP/boot/golfref.py" < src > p.ref 2>/dev/null) && cmp -s "$TMP/inc/p.ref" "$TMP/inc/p.g2" \
  && [ "$(chmod +x "$TMP/inc/p.g2"; "$TMP/inc/p.g2")" = "25314 16 " ] \
  && ok "seed, golf2 and boot/golfref.py emit the same bytes for records and a vendor/ include" || no "record parity (seed/golf2/golfref)"
[ "$(printf '%s' '\rec\lnamep\rname xy;' | w112enc | od -An -tx1 | tr -d ' \n')" = "b7b470b52078793b" ] \
  && [ "$(printf '\267\264p\265xy;' | python3 tools/codepage.py decode)" = "⊜‹p›xy;" ] \
  && ok "⊜ and \\rec encode to 0xB7; decode shows ⊜" || no "⊜ encode/decode"
# tools/golfc: a .golfj package in vendor/ is encoded on the way, like lib/'s.
mkdir -p "$TMP/w114g/vendor"
printf '%s\n' '# a package' '⊜‹pt›‹x›‹y›;' ':‹sum›"‹pt-x›\\‹pt-y›+;' > "$TMP/w114g/vendor/geo.golfj"
printf '%s\n' '⎘“geo.golfj“' '3 4‹pt›‹sum›Ṅ' > "$TMP/w114g/main.golfj"
(cd "$TMP/w114g" && "$EXP/tools/golfc" -j main.golfj m >/dev/null 2>&1) && [ "$("$TMP/w114g/m")" = 7 ] \
  && ok "golfc -j: a .golfj include found in vendor/ is encoded and compiled (a record inside)" || no "golfc vendor .golfj"
# REFERENCE.md's Records examples print what the doc says.
w114bad=""
while IFS= read -r w114l; do
  w114q=${w114l%%  ->*}; w114q=${w114q%"${w114q##*[! ]}"}; w114w=${w114l##*->  }
  [ "$(printf '%s' "$w114q" | gc 2>&1)" = "$w114w" ] || w114bad="$w114bad [$w114q]"
done < <(sed -n '/^### Records$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w114bad" ] && [ "$(sed -n '/^### Records$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 5 ] \
  && ok "REFERENCE.md's Records examples print what they say" || no "REFERENCE Records examples:$w114bad"

# === W11-4B ===
echo "W11-4B: ‹assert› ‹expect›, exit status 1 after a failure, tools/golftest"
# w114b PROG -> "rc=N" ; stdout+stderr in $TMP/w114b.out
w114b(){ printf '%s' "$1" | gc > "$TMP/w114b.out" 2>&1; echo "rc=$?"; }
[ "$(w114b '1 1≡“a“⊃‹assert›3⍳3⍳“b“⊃‹expect›3⍳′⍳€3⍳′⍳€“c“⊃‹expect›7 7“d“⊃‹expect›')" = "rc=0" ] && [ ! -s "$TMP/w114b.out" ] \
  && ok "passing ‹assert›/‹expect› (ints, lists, nested lists) print nothing and exit 0" || no "passing checks: $(cat "$TMP/w114b.out")"
[ "$(w114b '1 2≡“one is two“⊃‹assert›“after“⊃⊐␤')" = "rc=1" ] && [ "$(cat "$TMP/w114b.out")" = "$(printf 'FAIL: one is two\nafter')" ] \
  && ok "a failing ‹assert› prints FAIL: <msg>, the program carries on, and the end-of-program exit becomes 1" || no "failing assert: $(cat "$TMP/w114b.out")"
[ "$(w114b '0“z“⊃‹assert›1“o“⊃‹assert›2“t“⊃‹assert›5180416⊙Ṅ')" = "rc=1" ] && [ "$(cat "$TMP/w114b.out")" = "$(printf 'FAIL: z\nFAIL: o\nFAIL: t\n3')" ] \
  && ok "‹assert› passes only on -1: 0, 1 (zero-is-true true) and 2 fail; the failure count cell 5180416 counts them" || no "assert convention: $(cat "$TMP/w114b.out")"
[ "$(w114b '3⍳⌽3⍳“r“⊃‹expect›6 7“s“⊃‹expect›0⍳1⍳“e“⊃‹expect›2⍳′⍳€0⍳“n“⊃‹expect›')" = "rc=1" ] \
  && [ "$(cat "$TMP/w114b.out")" = "$(printf 'FAIL: r: expected [0 1 2] got [2 1 0]\nFAIL: s: expected 7 got 6\nFAIL: e: expected [0] got []\nFAIL: n: expected [] got [[] [0]]')" ] \
  && ok "a failing ‹expect› prints expected/got (ints by Ṅ, lists in brackets via ⍕, empty and nested)" || no "failing expect: $(cat "$TMP/w114b.out")"
[ "$(w114b '0“x“⊃‹assert›0.')" = "rc=1" ] && [ "$(w114b '0“x“⊃‹assert›3.')" = "rc=3" ] && [ "$(w114b '1 1≡“x“⊃‹assert›0.')" = "rc=0" ] \
  && ok "after a failure '0.' exits 1, '3.' keeps 3; with no failure '0.' still exits 0" || no "explicit exit after failure"
[ "$(w114b '0“x“⊃‹assert›65)66)␤(Ṅ“y“⊃⊐')" = "rc=1" ] && [ "$(cat "$TMP/w114b.out")" = "$(printf 'FAIL: x\nAB\n0y')" ] \
  && ok "raw ) and ( after a failure still just flush (the exit hook leaves them alone)" || no "raw io after failure: $(cat "$TMP/w114b.out")"
[ "$(w114b ':‹t›0“in“⊃‹assert›“boom“⊃‹throw›;′‹t›‹catch›⊐␤5180416⊙Ṅ')" = "rc=1" ] && [ "$(cat "$TMP/w114b.out")" = "$(printf 'FAIL: in\nboom\n1')" ] \
  && ok "a failure inside a caught ‹catch› still counts and still makes the exit 1" || no "assert in catch: $(cat "$TMP/w114b.out")"
# REFERENCE.md's Testing examples print what the doc says (and exit 1 exactly when they print FAIL:).
w114bbad=""
while IFS= read -r w114bl; do
  w114bp=${w114bl%%  ->*}; w114bp=${w114bp%"${w114bp##*[! ]}"}; w114bw=${w114bl##*->  }
  w114brc=$(w114b "$w114bp"); w114bexp=rc=0; case "$w114bw" in FAIL:*) w114bexp=rc=1;; esac
  [ "$(cat "$TMP/w114b.out")" = "$w114bw" ] && [ "$w114brc" = "$w114bexp" ] || w114bbad="$w114bbad [$w114bp]"
done < <(sed -n '/^### Testing$/,/^## /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w114bbad" ] && [ "$(sed -n '/^### Testing$/,/^## /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 6 ] \
  && ok "REFERENCE.md's Testing examples print what they say" || no "REFERENCE Testing examples:$w114bbad"
# tools/golftest on the shipped passing example and the failing fixture.
w114bgt(){ tools/golftest "$@" > "$TMP/w114b.gt" 2>&1; echo "rc=$?"; }
[ "$(w114bgt examples/tests)" = "rc=0" ] && [ "$(cat "$TMP/w114b.gt")" = "$(printf 'PASS examples/tests/lists_test.golfj\n1 passed, 0 failed')" ] \
  && ok "golftest examples/tests: PASS examples/tests/lists_test.golfj, exit 0" || no "golftest pass: $(cat "$TMP/w114b.gt")"
[ "$(w114bgt test/fixtures/golftest/fail_test.golfj examples/tests)" = "rc=1" ] \
  && [ "$(cat "$TMP/w114b.gt")" = "$(printf 'FAIL test/fixtures/golftest/fail_test.golfj (exit 1)\n  FAIL: one is two\n  FAIL: reverse is identity: expected [0 1 2] got [2 1 0]\n  FAIL: six: expected 7 got 6\nPASS examples/tests/lists_test.golfj\n1 passed, 1 failed')" ] \
  && ok "golftest on the failing fixture: FAIL (exit 1) with its FAIL lines, then the summary; exits 1" || no "golftest fail: $(cat "$TMP/w114b.gt")"
mkdir -p "$TMP/w114b/sub"
printf '1Ṅ\n5qṄ\n' > "$TMP/w114b/sub/bad_test.golfj"
printf '“FAIL: by hand“⊃⊐␤‹flush›0 0 0 60⎈' > "$TMP/w114b/raw_test.golfj"
printf '3⍳9⊇' > "$TMP/w114b/err_test.golfj"
printf '0“never run“⊃‹assert›' > "$TMP/w114b/helper.golfj"
[ "$(w114bgt "$TMP/w114b")" = "rc=1" ] \
  && [ "$(sed "s#$TMP/##" "$TMP/w114b.gt")" = "$(printf 'FAIL w114b/err_test.golfj (exit 1)\n  GOLF: index out of range\nFAIL w114b/raw_test.golfj (exit 0)\n  FAIL: by hand\nFAIL w114b/sub/bad_test.golfj (compile error)\n  GOLF: undefined word q at line 2\n0 passed, 3 failed')" ] \
  && ok "golftest DIR recurses, takes only *_test.golfj; runtime error, FAIL: with exit 0 and compile error all fail" || no "golftest cases: $(cat "$TMP/w114b.gt")"
mkdir -p "$TMP/w114b/none"
[ "$(w114bgt "$TMP/w114b/none")" = "rc=1" ] && grep -q 'no \*_test.golfj found' "$TMP/w114b.gt" \
  && ok "golftest with no test files: 'no *_test.golfj found', exit 1" || no "golftest none: $(cat "$TMP/w114b.gt")"

# === W11-4C ===
echo "W11-4C: ‹stack› prints the data stack non-destructively; tools/golfi is a replay REPL"
[ "$(printf '%s' '‹stack›1 2 3⍳‹stack›⍕‹stack›Ṅ‹stack›_' | gc)" = "$(printf '<0>\n<3> 1 2 [0 1 2]\n0 1 2 <2> 1 2\n2<1> 1')" ] \
  && ok "‹stack›: <depth> then bottom to top, a list via ⍕'s bracketed form, and the stack is left as it was" || no "w11-4c stack basic"
[ "$(printf '%s' '0 1 63\shl 5\neg 3⍳′⍳€0⍳‹stack›' | gc)" = "<5> 0 -9223372036854775808 -5 [[] [0] [0 1]] []" ] \
  && ok "‹stack›: zero, INT64_MIN, negatives, nested and empty lists" || no "w11-4c stack values"
# Inside a word the data stack is the same (return addresses live on the rbp
# stack); inside € the mapped element sits on top of the caller's values; a ⊡
# word's locals frame is not on it either.
[ "$(printf '%s' ':‹s›9‹stack›_;1 2‹s›‹stack›1 2⍳′‹stack›€_⊡‹g›⇒‹a›7‹stack›_;‹g›‹stack›' | gc)" \
    = "$(printf '<3> 1 2 9\n<2> 1 2\n<4> 1 2 1 0\n<4> 1 2 1 1\n<3> 1 2 7\n<2> 1 2')" ] \
  && ok "‹stack› inside a : word, inside €, inside a ⊡ word: the one data stack" || no "w11-4c stack in words"
[ "$(printf '%s' '5 6′‹stack›‹catch›‹stack›' | gc)" = "$(printf '<2> 5 6\n<3> 5 6 0')" ] \
  && ok "‹stack› under ‹catch›" || no "w11-4c stack catch"
w114c='1 2 3⍳3⍳′⍳€‹stack›:‹s›‹stack›;4 ‹s›'
[ "$(printf '%s' "$w114c" | gref)" = "$(printf '%s' "$w114c" | gc)" ] && [ "$(printf '%s' "$w114c" | gc | head -1)" = "<4> 1 2 [0 1 2] [[] [0] [0 1]]" ] \
  && ok "oracle: golfref runs ‹stack› identically" || no "w11-4c stack oracle"
# tools/golfi: a scripted session.  A word defined on line 1 is used two lines
# later; the stack shows after each entry; an undefined word (compile error)
# and an index error (runtime) are reported and dropped, and the session goes
# on as if they never happened; a definition spans two lines; stdin is
# /dev/null (‹readall› gets nothing, no hang); :show :reset :quit.
w114cin=':‹sq›"*;
3 4
‹sq›+
oops
3⍳9⊇
2 3⍳
‹sq›
“sq: “🗲∑Ṅ
:f
1+;
f
‹readall›≢_
:show
:reset
‹stack›
:quit
7'
w114cwant='<0>
<2> 3 4
<1> 19
GOLF: undefined word o
(not kept)
GOLF: index out of range
(not kept)
<3> 19 2 [0 1 2]
<3> 19 2 [0 1 4]
sq: 5
<2> 19 2
<2> 19 2
<2> 19 3
<2> 19 3
:‹sq›"*;
3 4
‹sq›+
2 3⍳
‹sq›
“sq: “🗲∑Ṅ
:f
1+;
f
‹readall›≢_
session cleared
<0>
<0>'
w114cgot=$(printf '%s\n' "$w114cin" | timeout 60 tools/golfi 2>&1)
[ "$w114cgot" = "$w114cwant" ] && ok "golfi: scripted session (define, use 2 lines later, stack each entry, errors dropped, multi-line def, :show :reset :quit)" \
  || no "w11-4c golfi session: $(diff <(printf '%s\n' "$w114cwant") <(printf '%s\n' "$w114cgot") | head -8 | tr '\n' '|')"
# An entry left open at end of input is not run; an error inside a two-line
# entry names its line; -t times every entry.
[ "$(printf ':g\nzz;\n1[2\n' | tools/golfi 2>&1)" = "$(printf 'GOLF: undefined word z at line 2 of this entry\n(not kept)\nincomplete entry at end of input\n(not kept)')" ] \
  && ok "golfi: an error's line within a multi-line entry; an unfinished entry at EOF is dropped" || no "w11-4c golfi open/line"
w114ct=$(printf '1\n2\n' | tools/golfi -t | grep -c '^([0-9.]* s)$')
[ "$w114ct" = 2 ] && ok "golfi -t: one timing line per entry" || no "w11-4c golfi -t ($w114ct)"
# REFERENCE.md's REPL examples print what the doc says.
w114cbad=""
while IFS= read -r w114cl; do
  w114cp=${w114cl%%  ->*}; w114cp=${w114cp%"${w114cp##*[! ]}"}; w114cw=${w114cl##*->  }
  [ "$(printf '%s' "$w114cp" | gc 2>&1)" = "$w114cw" ] || w114cbad="$w114cbad [$w114cp]"
done < <(sed -n '/^### REPL$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w114cbad" ] && [ "$(sed -n '/^### REPL$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 3 ] \
  && ok "REFERENCE.md's REPL examples print what they say" || no "REFERENCE REPL examples:$w114cbad"

# === W11-4D ===
echo "W11-4D: tools/golfgdb — gdb by word name (golf-break, golf-bt, golf-stack, golf-where)"
# REFERENCE.md's Debugging walkthrough: its program block (`# deb.golfj`) is
# compiled with golfc -g, its `(gdb) ` lines are the commands, and its golf-*
# output lines (golf:, #N, data stack, [k]) must come out of gdb -batch in the
# same order — with addresses masked, since they move with the prelude.
mkdir -p "$TMP/w114d"
sed -n '/^### Debugging$/,/^## /p' REFERENCE.md | awk -v d="$TMP/w114d" '
  /^```/ { if (inb) { inb = 0; f = "" } else { inb = 1; first = 1 } next }
  inb && first { first = 0; if ($0 == "# deb.golfj") f = d "/deb.golfj"; else if ($0 ~ /tools\/golfgdb/) f = d "/session" }
  inb && f != "" { print > f }'
grep '^(gdb) ' "$TMP/w114d/session" | sed 's/^(gdb) //' | grep -v '^continue$' > "$TMP/w114d/cmds"
w114dm(){ grep -E '^(golf:|#[0-9]|data stack|  \[)' | sed 's/0x[0-9a-f]*/0x…/g'; }
w114dg=$(cd "$TMP/w114d" && "$EXP/tools/golfc" -j -g deb.golfj deb 2>&1 && "$EXP/tools/golfgdb" --emit deb.gdb deb 2>&1)
"$EXP/tools/golfgdb" "$TMP/w114d/nomap" > /dev/null 2> "$TMP/w114d/nomap.err"; w114drc=$?
[ -z "$w114dg" ] && [ "$("$TMP/w114d/deb")" = 72 ] \
  && grep -q 'GOLF_WORDS = \[.*‹inner›' "$TMP/w114d/deb.gdb" \
  && [ "$(grep -c 'super().__init__("golf-\(break\|bt\|stack\|where\|words\)"' "$TMP/w114d/deb.gdb")" = 5 ] \
  && [ "$w114drc" = 1 ] && grep -q 'no .*nomap.map (compile with' "$TMP/w114d/nomap.err" \
  && ok "golfgdb --emit writes a gdb script holding the map and golf-break/bt/stack/where/words; no .map -> a clear error" \
  || no "golfgdb --emit: $w114dg $(cat "$TMP/w114d/nomap.err")"
if command -v gdb >/dev/null 2>&1 && [ "$(gdb -nx -batch -ex 'python print(4*4)' 2>/dev/null)" = 16 ]; then
  w114dgot=$(cd "$TMP/w114d" && "$EXP/tools/golfgdb" --batch-script cmds ./deb 2>&1)
  [ -s "$TMP/w114d/cmds" ] && [ "$(echo "$w114dgot" | w114dm)" = "$(w114dm < "$TMP/w114d/session")" ] \
    && [ "$(echo "$w114dgot" | grep -E '^#[0-9]' | sed 's/.* in //; s/+.*//' | tr '\n' ' ')" = "‹inner› ‹mid› ‹outer› (top level) " ] \
    && echo "$w114dgot" | grep -qx '  \[0\] 6' \
    && ok "gdb -batch: golf-break inner stops in ‹inner›; golf-bt ‹inner› ‹mid› ‹outer› (top level); golf-stack shows the 6 (= REFERENCE walkthrough)" \
    || no "golfgdb walkthrough: $w114dgot"
  # Stopped on the word's FIRST byte (inside the prologue, the return address
  # still on rsp) with plain `break *ADDR`; the caller is a ⊡ word whose local
  # shares the return stack; a list argument; the named break in a ⊡ word.
  printf ':‹inner›"*;\n⊡‹g›⇒a⇐a⇐a+‹inner›;\n:‹f›∑‹g›;\n5⍳‹f›Ṅ\n' > "$TMP/w114d/u.golfj"
  (cd "$TMP/w114d" && "$EXP/tools/golfc" -j -g u.golfj u) > /dev/null 2>&1
  printf '%s\n' 'golf-break f' run golf-stack delete "break *$(sed -n 's/^‹inner› //p' "$TMP/w114d/u.map")" continue \
    golf-bt golf-stack stepi stepi golf-where golf-bt golf-stack > "$TMP/w114d/ucmds"
  w114du=$(cd "$TMP/w114d" && "$EXP/tools/golfgdb" --batch-script ucmds ./u 2>&1)
  [ "$(echo "$w114du" | w114dm | tr '\n' '|')" = "golf: 0x… in ‹f›+7|data stack: depth 1|  [0] list @0x… len 5 [0 1 2 3 4]|golf: 0x… in ‹inner›+0|#0  0x… in ‹inner›+0|#1  0x… in ‹g›+73|#2  0x… in ‹f›+17|#3  0x… in (top level)|data stack: depth 1|  [0] 20|golf: 0x… in ‹inner›+4|golf: 0x… in ‹inner›+7|golf: 0x… in ‹inner›+7|#0  0x… in ‹inner›+7|#1  0x… in ‹g›+73|#2  0x… in ‹f›+17|#3  0x… in (top level)|data stack: depth 1|  [0] 20|" ] \
    && ok "inside a prologue (break *ADDR, stepi) golf-bt / golf-stack stay right; a ⊡ caller's local is skipped; a list shows its elements" \
    || no "golfgdb prologue/locals: $w114du"
  printf '%s\n' 'golf-break nosuch' > "$TMP/w114d/bad"; printf '%s\n' 'golf-break ‹inner›' run continue > "$TMP/w114d/cont"
  w114db=$(cd "$TMP/w114d" && "$EXP/tools/golfgdb" --batch-script bad ./deb 2>&1)
  w114dc=$(cd "$TMP/w114d" && "$EXP/tools/golfgdb" --batch-script cont ./deb 2>&1)
  echo "$w114db" | grep -q 'golf-break: no word nosuch in the map' \
    && echo "$w114dc" | grep -q '^72\[Inferior 1 (process [0-9]*) exited normally\]$' \
    && ok "golf-break ‹inner› (bracketed) then continue: the program finishes and prints 72; an unknown name is an error" \
    || no "golfgdb continue/unknown: $w114db | $w114dc"
else
  ok "golfgdb walkthrough: gdb (with Python) not installed, skipped"
  ok "golfgdb prologue/locals: gdb (with Python) not installed, skipped"
  ok "golfgdb continue/unknown name: gdb (with Python) not installed, skipped"
fi

# === W11-4E ===
echo "W11-4E: tools/golfdeps — golf.deps pins packages (name git-url tag sha256), fetched into vendor/"
# The package is a local git repo made here (no network): mathx.golfj defines
# ‹pkgcube›.  Each project is its own directory holding golf.deps + vendor/.
w114e="$TMP/deps"; w114gd="$EXP/tools/golfdeps"; w114n=11
w114z=0000000000000000000000000000000000000000000000000000000000000000
w114bad=1111111111111111111111111111111111111111111111111111111111111111
# w114 DIR ARGS... — run golfdeps in DIR; stdout+stderr to $w114e/out, status on stdout
w114(){ w114d=$1; shift; (cd "$w114d" && "$w114gd" "$@" > "$w114e/out" 2>&1; echo $?); }
mkdir -p "$w114e/src/sub" "$w114e/p1" "$w114e/p2" "$w114e/p3"
printf '%s\n' '# mathx: a test package' ':‹pkgcube›""**;' > "$w114e/src/mathx.golfj"
printf 'not golf\n' > "$w114e/src/sub/notes.txt"
if command -v git >/dev/null 2>&1 && (cd "$w114e/src" && git init -q && git add . \
     && git -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -qm pkg \
     && git -c tag.gpgsign=false tag v1.0) >/dev/null 2>&1; then
  w114h=$("$w114gd" hash "$w114e/src")
  # The definition, computed independently: sha256 over "<sha256> <path>\n", paths sorted, .git/ left out.
  w114py=$(python3 -c '
import hashlib, os, sys
r = sys.argv[1]; fs = []
for d, ds, ns in os.walk(r):
    if d == r and ".git" in ds: ds.remove(".git")
    fs += [os.path.relpath(os.path.join(d, n), r) for n in ns]
print(hashlib.sha256(b"".join(b"%s %s\n" % (hashlib.sha256(open(os.path.join(r, f), "rb").read()).hexdigest().encode(), f.encode())
      for f in sorted(fs, key=os.fsencode))).hexdigest())' "$w114e/src")
  echo "mathx  $w114e/src  v1.0  $w114z   # not pinned yet" > "$w114e/p1/golf.deps"
  [ "$(w114 "$w114e/p1" fetch)" = 1 ] && grep -q "has no sha256 pin yet" "$w114e/out" && grep -q "got  $w114h" "$w114e/out" \
    && [ ! -e "$w114e/p1/vendor/mathx" ] && [ -z "$(ls -A "$w114e/p1/vendor")" ] \
    && ok "an all-zero pin is refused (exit 1, nothing in vendor/), printing the hash the tag has" || no "zero pin: $(cat "$w114e/out")"
  [ -n "$w114h" ] && [ "$w114h" = "$w114py" ] \
    && ok "golfdeps hash = sha256 of sorted '<sha256> <path>' lines, .git/ excluded (as REFERENCE.md defines it)" || no "package hash '$w114h' vs '$w114py'"
  printf '# mathx, pinned\nmathx file://%s v1.0 %s  # the test package\n' "$w114e/src" "$w114h" > "$w114e/p1/golf.deps"
  [ "$(w114 "$w114e" fetch -f p1/golf.deps)" = 0 ] && grep -q "fetched into vendor/mathx" "$w114e/out" \
    && cmp -s "$w114e/src/mathx.golfj" "$w114e/p1/vendor/mathx/mathx.golfj" && [ ! -e "$w114e/p1/vendor/mathx/.git" ] \
    && [ "$(ls -A "$w114e/p1/vendor")" = mathx ] && [ ! -e "$w114e/vendor" ] \
    && ok "fetch clones the tag into vendor/mathx/ next to the manifest (-f), without .git/ or leftovers" || no "fetch: $(cat "$w114e/out")"
  printf '%s\n' '⎘“vendor/mathx/mathx.golfj“' '3‹pkgcube›Ṅ' > "$w114e/p1/main.golfj"
  (cd "$w114e/p1" && "$EXP/tools/golfc" -j main.golfj main > /dev/null 2>&1) && [ "$("$w114e/p1/main")" = 27 ] \
    && ok "a program includes the fetched package (⎘“vendor/mathx/mathx.golfj“) and uses its word: 27" || no "use a package"
  [ "$(w114 "$w114e/p1" fetch)" = 0 ] && [ "$(cat "$w114e/out")" = "golfdeps: mathx v1.0: up to date" ] \
    && [ "$(w114 "$w114e/p1" verify)" = 0 ] && [ "$(w114 "$w114e/p1" list)" = 0 ] && [ "$(cat "$w114e/out")" = "mathx v1.0 ok" ] \
    && ok "fetch again is a no-op (up to date); verify exits 0; list says 'mathx v1.0 ok'" || no "re-fetch: $(cat "$w114e/out")"
  printf 'tampered\n' >> "$w114e/p1/vendor/mathx/sub/notes.txt"
  [ "$(w114 "$w114e/p1" verify)" = 1 ] && grep -q "vendor/mathx does not match its sha256 pin" "$w114e/out" \
    && [ "$(w114 "$w114e/p1" list)" = 0 ] && [ "$(cat "$w114e/out")" = "mathx v1.0 modified" ] \
    && [ "$(w114 "$w114e/p1" fetch)" = 0 ] && [ "$(w114 "$w114e/p1" verify)" = 0 ] \
    && cmp -s "$w114e/src/sub/notes.txt" "$w114e/p1/vendor/mathx/sub/notes.txt" \
    && ok "verify catches a tampered vendor file (exit 1, list: modified); fetch restores it" || no "tamper: $(cat "$w114e/out")"
  cp -R "$w114e/p1/vendor" "$w114e/p2/"
  printf 'mathx %s v1.0 %s\n' "$w114e/src" "$w114bad" > "$w114e/p2/golf.deps"
  [ "$(w114 "$w114e/p2" fetch)" = 1 ] && grep -q "does not match the sha256 pinned in golf.deps; refusing it" "$w114e/out" \
    && grep -q "want $w114bad" "$w114e/out" && grep -q "got  $w114h" "$w114e/out" \
    && [ ! -e "$w114e/p2/vendor/mathx" ] && [ -z "$(ls -A "$w114e/p2/vendor")" ] \
    && ok "a wrong hash is refused: exit 1, want/got printed, vendor/mathx (even an old copy) removed" || no "wrong hash: $(cat "$w114e/out")"
  printf 'mathx %s v9.9 %s\n' "$w114e/src" "$w114h" > "$w114e/p3/golf.deps"
  [ "$(w114 "$w114e/p3" fetch)" = 1 ] && grep -q "mathx: cannot clone tag v9.9" "$w114e/out" && [ -z "$(ls -A "$w114e/p3/vendor")" ] \
    && [ "$(w114 "$w114e/p3" verify)" = 1 ] && grep -q "mathx v9.9: missing from vendor/" "$w114e/out" \
    && ok "a tag that does not exist: cannot clone, exit 1, nothing left; verify: missing, exit 1" || no "bad tag: $(cat "$w114e/out")"
  w114m=""
  for w114l in "mathx $w114e/src v1.0" "../up $w114e/src v1.0 $w114h" ".hid $w114e/src v1.0 $w114h" "m x v1.0 ABC" \
               "m x v1.0 $w114h|m y v1.0 $w114h"; do
    printf '# header\n\n%s\n' "$w114l" | tr '|' '\n' > "$w114e/p3/bad.deps"
    [ "$(w114 "$w114e/p3" list -f bad.deps)" = 2 ] && grep -q "^golfdeps: bad.deps line [34]: " "$w114e/out" || w114m="$w114m [$w114l]"
  done
  [ -z "$w114m" ] && [ "$(w114 "$w114e/p3" fetch -f none.deps)" = 2 ] && [ "$(w114 "$w114e/p3" frob)" = 2 ] \
    && ok "manifest errors exit 2 naming the line: 3 fields, ../ or . names, a short hash, a name twice; no manifest" || no "manifest errors:$w114m"
  sed -n '/^### Packages$/,/^### /p' REFERENCE.md | awk '/^```$/{n++; next} n==1' > "$w114e/p3/golf.deps"
  [ "$(w114 "$w114e/p3" list)" = 0 ] && [ "$(cat "$w114e/out")" = "$(printf 'mathx v1.2 missing\ntextx v0.3 missing')" ] \
    && ok "REFERENCE.md's golf.deps example parses (golfdeps list: two packages, missing)" || no "REFERENCE golf.deps example: $(cat "$w114e/out")"
  # The bare ⎘“<name>/<file>“ form goes through W11-4A's vendor/ search path
  # (merged in wave 4), so it must pass: no skip branch.
  sed -n '/^### Packages$/,/^### /p' REFERENCE.md | awk '/^```$/{n++; next} n==5' > "$w114e/p1/bare.golfj"
  (cd "$w114e/p1" && "$EXP/tools/golfc" -j bare.golfj bare > /dev/null 2>&1) && [ "$("$w114e/p1/bare")" = 27 ] \
    && grep -q '^⎘“mathx/mathx.golfj“' "$w114e/p1/bare.golfj" \
    && ok "REFERENCE.md's ⎘“mathx/mathx.golfj“ example finds the package through vendor/ and prints 27" || no "bare package include"
else
  for k in $(seq 1 "$w114n"); do ok "golfdeps: git not available, skipped"; done
fi

# === W11-4 integration ===
echo "W11-4 integration: one program over ⎘ + ⊜ + dict + ⊸ + ‹catch› + ‹fmt› + files + ‹expect›; golfi with records"
w114x="$TMP/w114x"; rm -rf "$w114x"; mkdir -p "$w114x"
cat > "$w114x/geom.golfj" <<'GOLF'
⊜‹point›‹x›‹y›;
:‹norm2›"‹point-x›²\\‹point-y›²+;
GOLF
cat > "$w114x/main_test.golfj" <<'GOLF'
⎘“geom.golfj“
⎘“geom.golfj“
3 4‹point›→p
←p‹norm2›→n
←n 25“norm2 via record“⊃‹expect›
←p 9‹set-point-x›‹point-x› 9“setter“⊃‹expect›
‹dict›“norm“⊃←n‹put›→d
←d“norm“⊃‹get› 25“dict get“⊃‹expect›
3⍳10′+⊸€→l
←l∑ 33“bound add“⊃‹expect›
:‹bad›←l9⊇;
′‹bad›‹catch›→e
←e“index out of range“⊃“caught“⊃‹expect›
←n‹fmt›“n.txt“⊃‹writefile›
“n.txt“⊃‹readfile›→r
←r“25“⊃“file round trip“⊃‹expect›
“caught: “⊃⊐←e⊐␤
“norm2 = “⊃⊐←r⊐␤
←l⍕␤
GOLF
sed 's/←l∑ 33/←l∑ 34/' "$w114x/main_test.golfj" > "$w114x/bad_test.golfj"
(cd "$w114x" && "$EXP/tools/golfc" -j main_test.golfj main > /dev/null 2>&1 && ./main > out 2>&1; echo $? > rc)
[ "$(cat "$w114x/rc")" = 0 ] && [ "$(cat "$w114x/out")" = "$(printf 'caught: index out of range\nnorm2 = 25\n10 11 12 ')" ] \
  && [ "$(cat "$w114x/n.txt")" = 25 ] \
  && ok "one program: ⎘ (twice, once), ⊜ record + setter, dict, ⊸, caught index error, ‹fmt› → ‹writefile›/‹readfile›, every ‹expect› passes" \
  || no "W11 smoke program: rc=$(cat "$w114x/rc") $(cat "$w114x/out")"
(cd "$w114x" && "$EXP/tools/golftest" . > gt 2>&1; echo $? > rc)
[ "$(cat "$w114x/rc")" = 1 ] && grep -q '^PASS ./main_test.golfj$\|^PASS main_test.golfj$' "$w114x/gt" \
  && grep -q '^  FAIL: bound add: expected 34 got 33$' "$w114x/gt" && grep -q '^1 passed, 1 failed$' "$w114x/gt" \
  && ok "golftest on it: the program PASSes, the one-check variant FAILs with expected/got, exit 1" \
  || no "golftest smoke: $(cat "$w114x/gt")"
[ "$(printf '%s\n' '⊜‹point›‹x›‹y›;' '3 4‹point›' '"‹point-y›' | (cd "$w114x" && "$EXP/tools/golfi" 2>&1) | tail -3)" = "$(printf '<0>\n<1> [3 4]\n<2> [3 4] 4')" ] \
  && ok "golfi keeps a ⊜ record across lines (constructor and accessor in later entries)" || no "golfi records"

# === W12-0 ===
echo "W12-0: € ⇤ ⌿ ⊞ call their function with the caller's stack underneath (the A1 contract)"
w120bad=""; w120n=0
while IFS= read -r w120l; do
  w120p=${w120l%%  ->*}; w120p=${w120p%"${w120p##*[! ]}"}; w120w=${w120l##*->  }
  w120n=$((w120n+1))
  [ "$(printf '%s' "$w120p" | gc | sed 's/ *$//')" = "$w120w" ] || w120bad="$w120bad [$w120p]"
  [ "$(printf '%s' "$w120p" | gref | sed 's/ *$//')" = "$w120w" ] || w120bad="$w120bad oracle[$w120p]"
done < <(sed -n '/^### Threading state through/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w120bad" ] && [ "$w120n" -ge 6 ] \
  && ok "REFERENCE.md's threading examples (running sum/max, counter, ⌿ ⇤ ⊞) print what they say, golf2 and oracle" \
  || no "REFERENCE threading examples:$w120bad"
w120reg=$(sed -n '/^### 1.4 W12 assignments/,/^## 2\./p' REGISTRY.md | grep -cE '\| (reserved|shipped) \|$')
[ "$w120reg" -ge 13 ] && ok "REGISTRY.md §1.4 reserves the W12 bytes ($w120reg rows)" || no "W12 byte reservations: $w120reg"

# === W12-P1 ===
echo "W12-P1: ‹ints› scans the stdin buffer directly; ‹readbytes›; ‹words› ‹num› ‹readall› rewritten"
# w12p1m FILE: the REFERENCE "Input" semantics of ‹ints› in Python (words split
# on 9-13 and 32, one optional sign, digits up to a non-digit, mod 2^64), printed
# the way ⍕ prints a flat list.
w12p1m(){ python3 - "$1" <<'PY'
import sys
out = []
for w in open(sys.argv[1], "rb").read().split():
    i, neg, acc = 0, w[:1] == b"-", 0
    if w[:1] in (b"-", b"+"): i = 1
    while i < len(w) and 48 <= w[i] <= 57: acc = acc * 10 + w[i] - 48; i += 1
    v = (-acc if neg else acc) % 2**64
    out.append(v - 2**64 if v >= 2**63 else v)
sys.stdout.write("".join("%d " % v for v in out))
PY
}
# the oracle on stdin: golfref compiles prelude + $1, the binary reads our stdin
w12p1o(){ printf '%s' "$1" | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | python3 boot/golfref.py > "$TMP/w12p1o" 2>/dev/null \
            && chmod +x "$TMP/w12p1o" && "$TMP/w12p1o"; }
[ "$(printf '' | gin '‹ints›"≢Ṅ⍕')" = "0" ] && [ "$(printf ' \t\n\r\n  \x0b\x0c ' | gin '‹ints›≢Ṅ')" = "0" ] \
  && ok "‹ints›: empty input and whitespace-only input give the empty list" || no "ints empty/blank"
[ "$(printf -- '-1 +2 -30 +0 -0 7 +12 -9x' | gin '‹ints›⍕')" = "-1 2 -30 0 0 7 12 -9 " ] \
  && ok "‹ints›: '-' negates, '+' is skipped, -0 is 0" || no "ints signs"
[ "$(printf -- '12ab x -7z +x - + 5-3 -+5 +-5 --1 1x2' | gin '‹ints›⍕')" = "12 0 -7 0 0 0 5 0 0 0 1 " ] \
  && ok "‹ints›: a word like 12ab is 12, x is 0; a lone sign, a second sign or a later '-' ends the number" || no "ints words"
[ "$(printf '1\r\n-2\r\n\r\n3\r\n' | gin '‹ints›⍕')" = "1 -2 3 " ] && [ "$(printf '4\t5\x0b6\x0c7' | gin '‹ints›⍕')" = "4 5 6 7 " ] \
  && ok "‹ints›: CRLF lines, and tab, \\v, \\f between numbers" || no "ints CRLF"
[ "$(printf '99999999999999999999 9223372036854775808 18446744073709551616 18446744073709551617 -18446744073709551615' | gin '‹ints›⍕')" \
     = "7766279631452241919 -9223372036854775808 0 1 1 " ] \
  && [ "$(printf '9223372036854775807 -9223372036854775808' | gin '‹ints›→l←l0⊇Ṅ␤←l1⊇Ṅ')" = "$(printf '9223372036854775807\n-9223372036854775808')" ] \
  && ok "‹ints›: overflow wraps mod 2^64 (INT64 max and min exactly, 2^64 is 0)" || no "ints wraparound"
# Numbers, signs and non-number words straddling every 8192-byte refill: token
# k starts j bytes before the boundary 8192k (j = 0..8), so its sign, its
# digits or its tail land in the next read.
python3 - > "$TMP/w12p1b.in" <<'PY'
import sys
toks = [b"-1234567", b"+987654", b"12ab34", b"x9", b"7", b"-", b"31415926535"]
out = bytearray(); k = 1
for j in range(9):
    for t in toks:
        pad = 8192 * k - j - len(out)
        out += b" " * max(pad, 1) + t; k += 1
out += b"\n"
sys.stdout.buffer.write(bytes(out))
PY
[ "$(wc -c < "$TMP/w12p1b.in")" -gt 500000 ] && [ "$(gin '‹ints›⍕' < "$TMP/w12p1b.in")" = "$(w12p1m "$TMP/w12p1b.in")" ] \
  && [ "$(gin '‹readall›‹words›′‹num›€⍕' < "$TMP/w12p1b.in")" = "$(w12p1m "$TMP/w12p1b.in")" ] \
  && ok "‹ints› (and ‹readall›‹words›′‹num›€) on tokens split across the 8 KB buffer boundary, 63 placements, match Python" \
  || no "ints across the buffer boundary"
python3 -c 'import random; r=random.Random(5); a=[b"0",b"1",b"9",b"-",b"+",b" ",b"\n",b"\r",b"\t",b"x",b"\x00",b"\xff",b"/",b":"]; open("'"$TMP"'/w12p1r.in","wb").write(b"".join(r.choice(a) for _ in range(60000)))'
[ "$(gin '‹ints›⍕' < "$TMP/w12p1r.in")" = "$(w12p1m "$TMP/w12p1r.in")" ] \
  && [ "$(gin '‹readall›‹words›′‹num›€⍕' < "$TMP/w12p1r.in")" = "$(w12p1m "$TMP/w12p1r.in")" ] \
  && ok "60 KB of random digits, signs, blanks, NUL and 0xFF: ‹ints› and the ‹words›/‹num› pipeline match Python" || no "ints random bytes"
[ "$(printf '12 34\n' | gin '‹getc›Ṅ␤‹ints›⍕')" = "$(printf '49\n2 34 ')" ] \
  && [ "$(printf 'n 2\n5 6\n' | gin '‹readline›_⊐␤‹ints›⍕‹getc›Ṅ')" = "$(printf 'n 2\n5 6 -1')" ] \
  && ok "‹ints› picks up where ‹getc› / ‹readline› left the shared buffer, and leaves it at end of input" || no "ints after getc"
# ‹ints› keeps ONE growing list: after it, the live heap holds that list and
# the 8 KB buffer, not a code list (8 bytes/byte) or 200000 small lists.
[ "$(gin '‹heapstats›→b_‹ints›≢Ṅ␤‹heapstats›←b-3145728<Ṅ_' < "$TMP/big.in")" = "$(printf '200000\n-1')" ] \
  && ok "‹ints› of 200000 numbers grows the live heap by under 3 MB (one doubled result list and the buffer)" || no "ints heap growth"
[ "$(printf '1 -2 x 3\r\n+4' | w12p1o '‹ints›⍕')" = "1 -2 0 3 4 " ] && [ "$(printf 'ab\ncd' | w12p1o '‹readbytes›"🗲⊃≢Ṅ')" = "$(printf 'ab\ncd5')" ] \
  && ok "oracle: ‹ints› and ‹readbytes› behave identically" || no "oracle ints/readbytes"
[ "$(printf 'hello\nworld\n' | gin '‹readbytes›🗲')" = "$(printf 'hello\nworld')" ] && [ "$(printf '' | gin '‹readbytes›"@Ṅ⊃≢Ṅ')" = "00" ] \
  && [ "$(printf 'ab cd' | gin '‹getc›Ṅ‹readbytes›"🗲⊃≢Ṅ‹getc›Ṅ')" = "97b cd4-1" ] \
  && ok "‹readbytes›: 🗲 prints it, ⊃ makes a code list, empty input is length 0; it takes the rest after ‹getc›, then end of input" \
  || no "readbytes basics"
python3 -c 'open("'"$TMP"'/w12p1y.in","wb").write(bytes(range(256))*300)'
gin '‹readbytes›🗲' < "$TMP/w12p1y.in" > "$TMP/w12p1y.out"; gin '‹readall›⊐' < "$TMP/w12p1y.in" > "$TMP/w12p1z.out"
cmp -s "$TMP/w12p1y.in" "$TMP/w12p1y.out" && cmp -s "$TMP/w12p1y.in" "$TMP/w12p1z.out" \
  && [ "$(gin '‹readbytes›⊃"≢Ṅ␤∑Ṅ' < "$TMP/big.in")" = "$(python3 -c 'd=open("'"$TMP"'/big.in","rb").read(); print(len(d)); print(sum(d))')" ] \
  && ok "‹readbytes›🗲 and ‹readall›⊐ copy 76800 bytes of every value 0-255 exactly; ‹readbytes›⊃ of the 1 MB input: length and byte sum" \
  || no "readbytes binary / big"
[ "$(printf 'abc' | gin '‹heapstats›_→n‹readbytes›⌫‹heapstats›_←n-Ṅ')" = "0" ] \
  && ok "‹readbytes› is an ordinary A block: ⌫ gives it back" || no "readbytes free"
# === W12-O1 ===
echo "W12-O1 (as changed by W13-C S5): ± ⊕ ⊖ ² ⊗ ⊘ map over a list (to any depth); on ints, and in bare programs, unchanged"
# The six templates test TOS's top byte (0x7F) and, only then, call the hook
# cell 5180864 the prelude fills with ‹_12o1_nan› (exact: tagged AND in the
# list heap).  W13-C turned its throw into the map.  w110 (W11-0, above)
# prints rc, the stdout byte count and stderr.
w12o1bad=""
while read -r w12o1a w12o1w; do
  [ "$(w110 "7Ṅ5⍳$w12o1a⍕")" = "rc=0 $((${#w12o1w} + 2)) " ] && [ "$(printf '%s' "7Ṅ5⍳$w12o1a⍕" | gc)" = "7$w12o1w " ] \
    || w12o1bad="$w12o1bad [$w12o1a: $(printf '%s' "7Ṅ5⍳$w12o1a⍕" | gc 2>&1)]"
  [ "$(w110 "0⍳$w12o1a≢Ṅ")" = "rc=0 1 " ] || w12o1bad="$w12o1bad [empty $w12o1a]"
  [ "$(printf '%s' ":‹f›3⍳$w12o1a;1 2′‹f›‹catch›Ṅ≢Ṅ␤Ṅ␤Ṅ" | gc)" = "$(printf '03\n2\n1')" ] || w12o1bad="$w12o1bad [catch $w12o1a]"
  [ "$(printf '%s' "7Ṅ5⍳$w12o1a⍕" | gref; echo " rc=$?")" = "7$w12o1w  rc=0" ] || w12o1bad="$w12o1bad [oracle $w12o1a]"
done <<'W12O1'
± 0 -1 -2 -3 -4
⊕ 1 2 3 4 5
⊖ -1 0 1 2 3
² 0 1 4 9 16
⊗ 0 2 4 6 8
⊘ 0 0 1 1 2
W12O1
[ -z "$w12o1bad" ] && ok "each of ± ⊕ ⊖ ² ⊗ ⊘ on a list (empty too) gives the elementwise list, exit 0; inside ′f‹catch› nothing is thrown and the stack under it is kept; the oracle agrees" \
  || no "W12-O1 atoms on lists:$w12o1bad"
[ "$(printf '%s' '2⍳′⍳€⊕⍕' | gc 2>&1)" = "[] [1] " ] && [ "$(printf '%s' '3⍳"⌫⊖' | gc 2>&1)" = "GOLF: use after free" ] \
  && [ "$(printf '%s' '3⍳′⊕€⍕␤3⍳′²€⍕␤3⍳′±€⍕' | gc)" = "$(printf '1 2 3 \n0 1 4 \n0 -1 -2 ')" ] \
  && ok "an inner list maps too ([] [0] ⊕ is [] [1]); a freed list is use after free; ′⊕ ′² ′± over a list of ints map as before" || no "W12-O1 inner/freed/map"
# Ints, edge values included: INT64_MAX and every int in [0x7F<<56, 2^63)
# reach the hook (top byte 0x7F) and must come back untouched, as must the old
# M-TAG band [2^48, 2^49), INT64_MIN, -1 and a tag-band int pointing below the
# heap.  Expected values from Python's 64-bit wrap; ⊘ is a LOGICAL shift.
python3 - "$TMP" <<'PYEOF'
import sys
T = sys.argv[1]
vals = [("9223372036854775807", 2**63 - 1), ("9223372036854775806", 2**63 - 2), ("1 63≪", -2**63),
        ("281474976710661", 2**48 + 5), ("562949953421311", 2**49 - 1), ("32767 48≪ 4096|", (32767 << 48) | 4096),
        ("35747322042253312", 0x7F << 48), ("1 63≪±⊖", 2**63 - 1), ("0", 0), ("7", 7), ("1\\neg", -1)]
ops = {"±": lambda v: -v, "⊕": lambda v: v + 1, "⊖": lambda v: v - 1, "²": lambda v: v * v,
       "⊗": lambda v: v * 2, "⊘": lambda v: (v % 2**64) >> 1}
# The raw spellings of the same six, for the bare (no-prelude) program, which cannot print.
raw = {"±": "~1﹢", "⊕": " 1﹢", "⊖": " 1﹣", "²": "\"﹡", "⊗": "\"﹢", "⊘": " 1>"}
s = lambda v: (v + 2**63) % 2**64 - 2**63
prog, want, bare = [], [], []
for src, v in vals:
    for g, f in ops.items():
        prog.append(f"{src}{g}Ṅ␤"); want.append(str(s(f(v))))
        bare.append(f"{src}{g} {src}{raw[g]}≡1+[89)]")
open(f"{T}/o1.prog", "w", encoding="utf-8").write("".join(prog))
open(f"{T}/o1.want", "w").write("\n".join(want) + "\n")
open(f"{T}/o1.bare", "w", encoding="utf-8").write("".join(bare))
open(f"{T}/o1.n", "w").write(str(len(bare)))
PYEOF
[ "$(gcp < "$TMP/o1.prog")" = "$(cat "$TMP/o1.want")" ] && [ "$(grefp < "$TMP/o1.prog")" = "$(cat "$TMP/o1.want")" ] \
  && ok "on $(cat "$TMP/o1.n") int cases (INT64_MAX/MIN, MAX-1, the old [2^48,2^49) band, 0x7F<<48, a tag-band int below the heap, -1 0 7) the six give Python's 64-bit result, golf2 and oracle" \
  || no "W12-O1 ints: $(diff <(gcp < "$TMP/o1.prog") "$TMP/o1.want" | head -5 | tr '\n' ' ')"
w12o1y=$(printf '%*s' "$(cat "$TMP/o1.n")" '' | tr ' ' Y)
mkdir -p "$TMP/o1"; cp "$TMP/o1.bare" "$TMP/o1/b.golfj"
(cd "$TMP/o1" && "$EXP/tools/golfc" -n -j b.golfj b > /dev/null 2>&1 && ./b > b.out 2>&1; echo $? > b.rc)
[ "$(cat "$TMP/o1/b.out")" = "$w12o1y" ] && [ "$(cat "$TMP/o1/b.rc")" = 0 ] \
  && [ "$(cd "$TMP/o1" && "$EXP/tools/golfc" -j b.golfj p > /dev/null 2>&1 && ./p)" = "$w12o1y" ] \
  && ok "golfc -n (no prelude, the hook cell stays 0): each atom equals its raw spelling on all $(cat "$TMP/o1.n") cases; with the prelude too" \
  || no "W12-O1 bare: $(cat "$TMP/o1/b.out") rc=$(cat "$TMP/o1/b.rc")"
w12o1t=$(python3 -c 'import sys; sys.path.insert(0,"tools"); import mkblob2 as m
print(all(m.OVERRIDES[b][:7] == [0x80,0x7C,0x24,0x07,0x7F,0x75,15] and m.OVERRIDES[b][22:] == m._ATOM_TPL[b] for b in m.NUMCHK_BYTES),
      m.NAN_HOOK == 5180864, all(b not in m.OVERRIDES for b in (0x7E,0x24,0x7C,0x3D,0x3E,0xA2,0xA3,0x91,0x92,0x93)))')
[ "$w12o1t" = "True True True" ] && grep -a -q '^:‹_12o1_init›\\ref‹_12o1_nan›5180864\\store;$' lib/prelude.golfj \
  && ok "templates: cmp byte [rsp+7],0x7F; jne over the 15-byte hook call; then the atom byte for byte; hook cell 5180864 (slot O1); ~ \$ | = > ≪ ≫ and the raw atoms stay unchecked" \
  || no "W12-O1 template shape: $w12o1t"
w12o1bad=""; w12o1n=0
while IFS= read -r w12o1l; do
  w12o1p=${w12o1l%%  ->*}; w12o1p=${w12o1p%"${w12o1p##*[! ]}"}; w12o1w=${w12o1l##*->  }; w12o1n=$((w12o1n+1))
  [ "$(printf '%s' "$w12o1p" | gc 2>&1 | sed 's/ *$//')" = "$w12o1w" ] || w12o1bad="$w12o1bad [$w12o1p]"
done < <(sed -n '/^The unary arithmetic atoms/,/^### Atoms$/p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w12o1bad" ] && [ "$w12o1n" -ge 4 ] && ok "REFERENCE.md §2's atoms-on-lists examples print what they say" || no "REFERENCE W12-O1 examples:$w12o1bad"
# === W12-Z3 ===
echo "W12-Z3: one-letter locals a–z inside a ⊡ word (M-FRAME2's slot table, still ≤ 16)"
# Inside ⊡ any lowercase letter takes the next slot at its first appearance,
# exactly as a..h and ‹long› names did; outside ⊡ only M-FRAME's fixed a..h
# slots exist, so ⇒q there is refused as before.
w12z3e(){ cat "$TMP/pre.gb" <(python3 tools/codepage.py encode) > "$TMP/z3.src"
          "$TMP/golf2" < "$TMP/z3.src" > /dev/null 2>"$TMP/z3.err"; w12z3g=$?
          python3 boot/golfref.py < "$TMP/z3.src" > /dev/null 2>"$TMP/z3.rerr"; w12z3r=$?
          echo "$w12z3g $w12z3r $(cat "$TMP/z3.err") | $(cat "$TMP/z3.rerr")"; }
w12z3p='⊡‹t›⇒r⇐r[0^]⇐r⇒s⇐s2*⇒a⇐a⇒‹acc›⇐r1-‹t›⇒z⇐z⇐‹acc›+⇐s-;20000‹t›Ṅ'
[ "$(printf '%s' "$w12z3p" | gc)" = "200010000" ] && [ "$(printf '%s' "$w12z3p" | gref)" = "200010000" ] \
  && ok "⇒r ⇒s ⇒z mixed with a and ‹acc›, 20,000 deep: each call keeps its own (golf2 and the oracle)" \
  || no "i–z locals in recursion: $(printf '%s' "$w12z3p" | gc)"
w94dbin "${w12z3p%%;*};"
[ "$(w94dhas 4881ed28000000)" = 1 ] && [ "$(w94dhas 4881c528000000)" = 2 ] \
  && ok "five locals r s a ‹acc› z: sub rbp,40 once, add rbp,40 at the ^ and at ;" \
  || no "i–z frame size: sub×$(w94dhas 4881ed28000000) add×$(w94dhas 4881c528000000)"
w94dbin '⊡f⇒z⇒a⇐a⇐z-;'
[ "$(w94dhas 5848894500)" = 1 ] && [ "$(w94dhas 5848894508)" = 1 ] && [ "$(printf '%s' '⊡f⇒z⇒a⇐a⇐z-;5 3fṄ' | gc)" = "2" ] \
  && ok "slots go by first appearance, not by letter: ⇒z is [rbp+0], ⇒a [rbp+8]" || no "z/a slot order"
w12z3k='⇒k⇒l⇒m⇒n⇒o⇒p⇒q⇒r⇒s⇒t⇒u⇒v⇒w⇒x⇒y⇒z'
[ "$(printf '%s' "⊡f$w12z3k⇐k⇐z-⇐q+;1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16fṄ" | gc)" = "25" ] \
  && ok "all 16 slots as one-letter locals k…z (⇐k⇐z-⇐q+ = 16-1+10)" || no "16 one-letter locals"
[ "$(printf '%s' "⊡f$w12z3k⇐k⇒j;" | w12z3e)" = "2 2 GOLF: too many locals j at line 1 | GOLF: too many locals j at line 1" ] \
  && ok "the 17th distinct one-letter name is GOLF: too many locals j, exit 2 (both)" || no "17th one-letter local: $(printf '%s' "⊡f$w12z3k⇐k⇒j;" | w12z3e)"
[ "$(printf '%s' "⊡f⇒a⇒b⇒c⇒d⇒e⇒f⇒g⇒h⇒i⇒‹v1›⇒‹v2›⇒‹v3›⇒‹v4›⇒‹v5›⇒‹v6›⇒‹v7›⇒‹v8›;" | w12z3e)" = "2 2 GOLF: too many locals ‹v8› at line 1 | GOLF: too many locals ‹v8› at line 1" ] \
  && ok "the cap counts one-letter and long names together: a…i + 7 long = 16, the 8th long is the 17th" || no "mixed 17th local"
[ "$(printf '%s' ':g⇒q;' | w12z3e)" = "2 2 GOLF: local out of range q at line 1 | GOLF: local out of range q at line 1" ] \
  && [ "$(printf '%s' ':g1⇐z;' | w12z3e)" = "2 2 GOLF: local out of range z at line 1 | GOLF: local out of range z at line 1" ] \
  && [ "$(printf '%s' '5⇒i' | w12z3e)" = "2 2 GOLF: local out of range i at line 1 | GOLF: local out of range i at line 1" ] \
  && ok "outside a ⊡ word ⇒q / ⇐z / top-level ⇒i are still local out of range (both)" || no "i–z outside ⊡: $(printf '%s' ':g⇒q;' | w12z3e)"
[ "$(printf '%s' '⊡f⇒A;' | w12z3e)" = "2 2 GOLF: local out of range A at line 1 | GOLF: local out of range A at line 1" ] \
  && [ "$(printf '%s' '⊡f⇒{;' | w12z3e)" = "2 2 GOLF: local out of range { at line 1 | GOLF: local out of range { at line 1" ] \
  && ok "inside ⊡ a one-letter local must still be lowercase: ⇒A and ⇒{ (just past z) are refused" || no "non-lowercase local in ⊡"
w94dbin '⊡f⇒h⇒a⇐h⇐a-;'
[ "$(w94dhas 5848894500)" = 1 ] && [ "$(w94dhas 5848894508)" = 1 ] && [ "$(w94dhas 4881ed10000000)" = 1 ] \
  && [ "$(printf '%s' '⊡f⇒h⇒a⇐h⇐a-;5 3fṄ' | gc)" = "-2" ] \
  && [ "$(printf '%s' ':g⇒a⇒h;' | w12z3e)" = "0 0  | " ] \
  && ok "a–h unchanged: same slots and frame inside ⊡, and outside ⊡ ⇒a…⇒h still compile" || no "a–h behaviour"
# === W12-P2 ===
echo "W12-P2: dicts that hash once — ‹getor› ‹bump› ‹upd›, the int-key probe, growth"
# One ‹_2b_find› per call.  An int key has its own hash (8 consecutive ints
# share a group of index slots) and is compared raw with ≡; a list key keeps
# ‹hash› and ≣.  ‹hash›'s own values are pinned by the W11-2B block above.
w12p2a='‹dict›"1 10‹put›_"1 0‹getor›Ṅ32)"2 7‹getor›Ṅ32)"“ab“⊃5‹put›_"“ab“⊃0‹getor›Ṅ32)"3⍳′⍳€9‹getor›Ṅ32)"1‹del›_"1 8‹getor›Ṅ32)‹keys›≢Ṅ'
[ "$(printf '%s' "$w12p2a" | gc)" = "10 7 5 9 8 1" ] \
  && ok "‹getor›: present / missing int keys, a list key, a missing nested key, after ‹del›; nothing is inserted" || no "w12-p2 getor"
w12p2b='‹dict›"5‹bump›_"5‹bump›_"6‹bump›_"5‹get›Ṅ32)"6‹get›Ṅ32)"5‹del›_"5‹bump›_"5‹get›Ṅ32)"‹keys›⍕"‹vals›⍕_'
[ "$(printf '%s' "$w12p2b" | gc)" = "2 1 1 6 5 1 1 " ] \
  && ok "‹bump›: a missing key starts at 1, a present one counts up; after ‹del› it restarts at 1 and goes last" || no "w12-p2 bump"
[ "$(printf '%s' '‹dict›"“ab“⊃‹bump›_"“ab“⊃‹bump›_"3⍳′⍳€‹bump›_"3⍳′⍳€‹bump›_"3⍳′⍳€‹bump›_"1⍳5+‹bump›_"5‹bump›_"0⍳‹bump›_"“ab“⊃‹get›Ṅ"3⍳′⍳€‹get›Ṅ"1⍳5+‹get›Ṅ"5‹get›Ṅ"0⍳‹get›Ṅ‹keys›⍕' | gc)" = "23111[97 98] [[] [0] [0 1]] [5] 5 [] " ] \
  && ok "‹bump› on list keys: code lists made apart, a nested key, [5] vs 5, the empty list" || no "w12-p2 bump list keys"
# Int keys of every shape: negative, >= 2^62, and 0 after a ‹del› (the deleted
# entry's key becomes the tagged null, so the raw ≡ can never match it).
[ "$(printf '%s' '‹dict›"0 1-‹bump›_"0 1-‹bump›_"1 62≪‹bump›_"0‹bump›_"0‹del›_"0 1-‹get›Ṅ"1 62≪‹get›Ṅ"0‹has›Ṅ"0 4‹getor›Ṅ‹keys›≢Ṅ' | gc)" = "21142" ] \
  && ok "int keys: -1, 2^62, and a deleted 0 is not found by the int probe" || no "w12-p2 int keys"
w12p2u='‹dict›"4′⊕‹upd›_"4′⊕‹upd›_"4‹get›Ṅ32)"9′⊗‹upd›_"9‹has›Ṅ"9‹get›Ṅ32)"3⍳′⍳€′⊕‹upd›_"3⍳′⍳€′⊕‹upd›_"3⍳′⍳€‹get›Ṅ32)"4‹del›_"4′⊕‹upd›_"‹keys›⍕‹vals›⍕'
[ "$(printf '%s' "$w12p2u" | gc)" = "2 00 2 9 [[] [0] [0 1]] 4 0 2 1 " ] \
  && ok "‹upd›: a missing key gets 0 first, then f; present keys, a nested list key, after ‹del›" || no "w12-p2 upd"
# f runs with the caller's stack under v, and may use the dict itself: bump
# another key (the entry stays put: written in place), grow the table past
# several doublings (the entry moved: a second probe stores it), or delete
# k (stored again).  An f that throws leaves k at 0 and unwinds to ‹catch›.
[ "$(printf '%s' ':f&+;‹dict›→d 7←d 3′f‹upd›_←d 3′f‹upd›_←d 3‹get›ṄṄ' | gc)" = "147" ] \
  && [ "$(printf '%s' ':g←d 1‹bump›_10+;‹dict›→d ←d 2′g‹upd›_←d 2′g‹upd›_←d‹keys›⍕←d‹vals›⍕' | gc)" = "2 1 20 2 " ] \
  && ok "‹upd› threads the caller's stack to f; f may ‹bump› the same dict" || no "w12-p2 upd threading"
w12p2g=':h0→i{←d←i1000+‹bump›_←i⊕"→i100≡}5+;‹dict›→d ←d 7′h‹upd›_←d 7‹get›Ṅ32)←d‹keys›≢Ṅ32)←d1⊇Ṅ32)←d‹keys›0⊇Ṅ'
[ "$(printf '%s' "$w12p2g" | gc)" = "5 101 256 7" ] \
  && [ "$(printf '%s' ':q←d 7‹del›_1+;‹dict›→d ←d 7 5‹put›_←d 7′q‹upd›_←d 7‹get›Ṅ←d‹keys›≢Ṅ' | gc)" = "61" ] \
  && [ "$(printf '%s' ':t“boom“⊃‹throw›;:u←d 3′t‹upd›;‹dict›→d ′u‹catch›⊐32)←d 3‹get›Ṅ' | gc)" = "boom 0" ] \
  && ok "‹upd›: f that grows the table (8 -> 256) or deletes k still lands; a throwing f is caught" || no "w12-p2 upd reentry"
# Growth: 100,000 keys on a power-of-two stride (the shape a plain
# multiplicative hash piles up on), bumped twice each: cap 8 doubles to
# 65536, then quadruples to 262144; keys stay in order.
w12p2s='‹dict›→‹d›0→‹i›{←‹d›←‹i›65536*‹bump›_←‹i›⊕"→‹i›100000≡}0→‹i›{←‹d›←‹i›65536*‹bump›_←‹i›⊕"→‹i›100000≡}←‹d›‹vals›∑Ṅ32)←‹d›‹keys›≢Ṅ32)←‹d›‹keys›100000⍳65536*≣Ṅ32)←‹d›1⊇Ṅ'
printf '%s' "$w12p2s" | gc > /dev/null; cp "$TMP/p" "$TMP/w12p2s"
w12p2t0=$(date +%s%N); w12p2so=$("$TMP/w12p2s"); w12p2t1=$(date +%s%N); w12p2ms=$(( (w12p2t1 - w12p2t0) / 1000000 ))
[ "$w12p2so" = "200000 100000 -1 262144" ] && [ "$w12p2ms" -lt 1000 ] \
  && ok "growth: 100k stride-65536 keys bumped twice, cap 262144, order and counts intact, ${w12p2ms} ms (< 1000)" || no "w12-p2 growth ($w12p2so, ${w12p2ms} ms)"
# A million ‹bump›s (500,000 distinct keys): about 0.1 s here, the bound is
# generous for slow machines.
printf '%s' ':f2/←d\\‹bump›_0;‹dict›→d 1000000⍳′f€_ ←d‹keys›≢Ṅ32)←d‹vals›∑Ṅ' | gc > /dev/null; cp "$TMP/p" "$TMP/w12p2m"
w12p2t0=$(date +%s%N); w12p2mo=$("$TMP/w12p2m"); w12p2t1=$(date +%s%N); w12p2ms=$(( (w12p2t1 - w12p2t0) / 1000000 ))
[ "$w12p2mo" = "500000 1000000" ] && [ "$w12p2ms" -lt 1000 ] \
  && ok "1M ‹bump› (500k distinct): right counts, ${w12p2ms} ms (< 1000)" || no "w12-p2 1M bump ($w12p2mo, ${w12p2ms} ms)"
# The word count again, with ‹bump›: the same output as W11-2B's.
printf '%s' ':‹tally›←‹d›\\‹bump›;:‹show›→‹k›←‹d›←‹k›‹get›Ṅ“ “🗲←‹k›⊐␤0;‹dict›→‹d›‹readall›‹words›′‹tally›€_←‹d›‹keys›′‹show›€_' | gc > /dev/null
"$TMP/p" < "$TMP/w112b.in" > "$TMP/w12p2wc.got"
[ -s "$TMP/w12p2wc.got" ] && cmp -s "$TMP/w12p2wc.got" <("$TMP/w112bwc" < "$TMP/w112b.in") \
  && ok "word count with ‹bump› prints exactly what the W11-2B has/get/put version does" || no "w12-p2 word count"
# The oracle runs the new words identically.
w12p2bad=""
for w12p2p in "$w12p2a" "$w12p2b" "$w12p2u" "$w12p2g"; do
  [ "$(printf '%s' "$w12p2p" | gref)" = "$(printf '%s' "$w12p2p" | gc)" ] || w12p2bad="$w12p2bad [$w12p2p]"
done
[ -z "$w12p2bad" ] && ok "oracle: boot/golfref.py runs ‹getor› ‹bump› ‹upd› (and a grow inside f) identically" || no "w12-p2 oracle:$w12p2bad"
# REFERENCE.md's examples of the three words print what they say, golf2 and
# oracle (the W11-2B block checks the whole section on golf2 too).
w12p2bad=""; w12p2n=0
while IFS= read -r w12p2l; do
  w12p2p=${w12p2l%%  ->*}; w12p2p=${w12p2p%"${w12p2p##*[! ]}"}; w12p2w=${w12p2l##*->  }
  w12p2n=$((w12p2n+1))
  [ "$(printf '%s' "$w12p2p" | gc | sed 's/ *$//')" = "$w12p2w" ] || w12p2bad="$w12p2bad [$w12p2p]"
  [ "$(printf '%s' "$w12p2p" | gref | sed 's/ *$//')" = "$w12p2w" ] || w12p2bad="$w12p2bad oracle[$w12p2p]"
done < <(sed -n '/^### Dicts and sets$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ' | grep -- '‹getor›\|‹bump›\|‹upd›')
[ -z "$w12p2bad" ] && [ "$w12p2n" -ge 6 ] \
  && ok "REFERENCE.md's ‹getor› ‹bump› ‹upd› examples ($w12p2n) print what they say, golf2 and oracle" || no "REFERENCE W12-P2 examples:$w12p2bad"

# === W12-Z4 ===
echo "W12-Z4: ⍈ store-at, the growable vector (⍆ ⍅ ‹vec› ‹last› ‹first›) and the deque (‹deque› ‹pushf› ‹popf›)"
# ⍈ is ⊇'s twin; a vector is a list whose spare capacity (A's header cell)
# ⍆ fills before it doubles into a new block; a deque is a ring in one block
# tagged 0x7FFD.  w110 (W11-0, above) prints rc, the stdout byte count and stderr.
[ "$(printf '%s' '5⍳2 9⍈⍕␤5⍳"2 9⍈﹣1﹤Ṅ␤5⍳→l ←l4 0 9-⍈_ ←l∑Ṅ␤3⍳′⍳€1 5⍳⍈⍕␤5⍳0 7⍈4 8⍈⍕' | gc)" \
    = "$(printf '0 1 9 3 4 \n-1\n-3\n[] [0 1 2 3 4] [0 1] \n7 1 2 3 8 ')" ] \
  && ok "⍈ stores in place and leaves the same l (﹣1﹤ -1: the same cell), negative values and list values too" || no "⍈ basics: $(printf '%s' '5⍳2 9⍈⍕' | gc)"
w12z4bad=""
for w12z4a in '5⍳5 9⍈' '5⍳0 1-9⍈' '0⍳0 9⍈' '5⍳9 1 63≪|9⍈' '‹vec›‹last›' '‹vec›‹first›' '‹deque›‹first›' '‹deque›‹last›'; do
  [ "$(w110 "$w12z4a")" = "rc=1 0 GOLF: index out of range" ] || w12z4bad="$w12z4bad [$w12z4a: $(w110 "$w12z4a")]"
done
[ "$(w110 '7Ṅ‹vec›⍅')" = "rc=1 1 GOLF: pop from empty" ] || w12z4bad="$w12z4bad [vec pop]"
[ "$(w110 '‹vec›1⍆⍅_⍅')" = "rc=1 0 GOLF: pop from empty" ] || w12z4bad="$w12z4bad [vec pop 2]"
[ "$(w110 '‹deque›⍅')" = "rc=1 0 GOLF: pop from empty" ] || w12z4bad="$w12z4bad [deque pop]"
[ "$(w110 '‹deque›1‹pushf›‹popf›_‹popf›')" = "rc=1 0 GOLF: pop from empty" ] || w12z4bad="$w12z4bad [deque popf]"
[ "$(w110 '5⍳1‹pushf›')" = "rc=1 0 GOLF: not a deque" ] && [ "$(w110 '‹vec›‹popf›')" = "rc=1 0 GOLF: not a deque" ] || w12z4bad="$w12z4bad [not a deque]"
[ -z "$w12z4bad" ] && ok "errors through ‹throw›: index out of range (⍈ past the end, negative, on empty; ‹first›/‹last› of an empty vector or deque), pop from empty (both ends), not a deque; earlier output flushed" \
  || no "W12-Z4 errors:$w12z4bad"
w12z4bad=""
for w12z4a in '0 9⍈' '1⍆' '⍅' '‹first›' '‹last›'; do
  [ "$(w110 "5⍳\"⌫$w12z4a")" = "rc=1 0 GOLF: use after free" ] || w12z4bad="$w12z4bad [list $w12z4a]"
  [ "$(w110 "300⍳\"⌫$w12z4a")" = "rc=1 0 GOLF: use after free" ] || w12z4bad="$w12z4bad [class-7 list $w12z4a]"
done
for w12z4a in '1⍆' '⍅' '1‹pushf›' '‹popf›' '‹first›' '‹last›' '≢'; do
  [ "$(w110 "‹deque›1⍆\"⌫$w12z4a")" = "rc=1 0 GOLF: use after free" ] || w12z4bad="$w12z4bad [deque $w12z4a]"
done
[ "$(w110 '‹vec›→v←v1⍆2⍆3⍆_←v≢Ṅ←v4⍆_←v≢')" = "rc=1 1 GOLF: use after free" ] && [ "$(w110 '‹vec›→v←v1⍆2⍆3⍆4⍆_←v≢')" = "rc=1 0 GOLF: use after free" ] || w12z4bad="$w12z4bad [stale after growth]"
[ "$(w110 '‹vec›→v←v1⍆2⍆3⍆4⍆_ ←v⌫')" = "rc=1 0 GOLF: double free" ] || w12z4bad="$w12z4bad [stale ⌫]"
[ -z "$w12z4bad" ] && ok "use after free: ⍈ ⍆ ⍅ ‹first› ‹last› on a freed list (small and class 7), every deque word on a freed deque, and the value a growth left behind (⌫ of it: double free)" \
  || no "W12-Z4 use after free:$w12z4bad"
[ "$(printf '%s' ':‹f›‹vec›⍅;1 2′‹f›‹catch›⊐␤Ṅ␤Ṅ␤:‹g›5⍳7 0⍈;′‹g›‹catch›⊐␤:‹h›‹deque›‹popf›;′‹h›‹catch›⊐' | gc)" \
    = "$(printf 'pop from empty\n2\n1\nindex out of range\npop from empty')" ] \
  && ok "′f‹catch› gets pop from empty / index out of range, with the caller's stack restored" || no "W12-Z4 catch"
# Capacity: ‹vec› is A(1) = class 4, (4+1)*8 = 40 bytes; each growth doubles
# the block (past 256 cells class 7 gives exactly the request) and gives the
# old one back, so the live block count stays +1 and the bytes are (cap+1)*8.
python3 - "$TMP" <<'PYEOF'
import sys
T = sys.argv[1]
marks = [0, 3, 4, 7, 8, 15, 16, 100, 255, 256, 511, 512, 1023, 1024, 5000]
prog = [":‹p›←‹v›\\\\⍆→‹v›0;‹heapstats›→b→n‹vec›→‹v›"]
want, done, model = [], 0, []
for m in marks:
    if m > done:
        prog.append(f"{m - done}⍳\"′‹p›€⌫⌫")
        model += range(m - done)
        done = m
    prog.append("‹heapstats›←b-Ṅ“ “🗲←n-Ṅ“ “🗲←‹v›≢Ṅ“ “🗲←‹v›∑Ṅ␤")
    cap = 4
    while m + 1 > cap:
        cap *= 2
    want.append(f"{(cap + 1) * 8} 1 {m} {sum(model)}")
prog.append("←‹v›⌫‹heapstats›←b-Ṅ“ “🗲←n-Ṅ␤")
want.append("0 0")
open(f"{T}/z4cap.prog", "w", encoding="utf-8").write("".join(prog))
open(f"{T}/z4cap.want", "w").write("\n".join(want) + "\n")
PYEOF
[ "$(gcp < "$TMP/z4cap.prog")" = "$(cat "$TMP/z4cap.want")" ] \
  && ok "‹heapstats› through 11 doublings (3 → 8191 elements): one live block of (cap+1)*8 bytes, ≢ and ∑ right at every step; ⌫ of the grown vector gives back exactly that block" \
  || no "W12-Z4 capacity: $(diff <(gcp < "$TMP/z4cap.prog") "$TMP/z4cap.want" | head -4 | tr '\n' ' ')"
[ "$(printf '%s' '5⍳→l ←l7⍆_ ←l≢Ṅ␤←l8⍆_ ←l"≢Ṅ⍕␤←l9⍆﹣1﹤Ṅ␤3‹vecn›→v‹heapstats›_→n←v1⍆2⍆3⍆_‹heapstats›_←n-Ṅ' | gc)" \
    = "$(printf '6\n70 1 2 3 4 7 8 \n0\n0')" ] \
  && ok "⍆ on a ⍳ list appends in place into its spare room (5⍳ holds 7, so the 8th push moves it: ﹣1﹤ 0); 3‹vecn› takes 3 pushes without a growth" || no "W12-Z4 in-place / vecn"
# Random workloads against a Python model, through golf2 AND the oracle: a
# vector (⍆ ⍅ ⍈ ⊇ ‹first› ‹last› ≢ ∑) and a deque (both ends, peeks, ≢),
# with push-heavy and pop-heavy phases so the deque's ring wraps and doubles
# several times.
python3 - "$TMP" <<'PYEOF'
import random, sys
from collections import deque
T = sys.argv[1]
r = random.Random(1204)
p, w, v = ["‹vec›→v"], [], []
for step in range(900):
    bias = 0.8 if (step // 150) % 2 == 0 else 0.3
    x = r.randrange(0, 10**6)
    op = r.random()
    if op < bias or not v:
        p.append(f"←v{x}⍆→v"); v.append(x)
    else:
        k = r.randrange(6)
        if k == 0:
            p.append("←v⍅Ṅ␤_"); w.append(v.pop())
        elif k == 1:
            i = r.randrange(len(v)); p.append(f"←v{i} {x}⍈_"); v[i] = x
        elif k == 2:
            i = r.randrange(len(v)); p.append(f"←v{i}⊇Ṅ␤"); w.append(v[i])
        elif k == 3:
            p.append("←v‹first›Ṅ␤←v‹last›Ṅ␤"); w += [v[0], v[-1]]
        else:
            p.append("←v≢Ṅ␤←v∑Ṅ␤"); w += [len(v), sum(v)]
open(f"{T}/z4vec.prog", "w", encoding="utf-8").write("".join(p))
open(f"{T}/z4vec.want", "w").write("".join(f"{a}\n" for a in w))
p, w, d = ["‹deque›→d"], [], deque()
for step in range(1500):
    bias = 0.75 if (step // 250) % 2 == 0 else 0.35
    x = r.randrange(0, 10**6)
    if r.random() < bias or not d:
        if r.random() < 0.5:
            p.append(f"←d{x}⍆→d"); d.append(x)
        else:
            p.append(f"←d{x}‹pushf›→d"); d.appendleft(x)
    else:
        k = r.randrange(5)
        if k == 0:
            p.append("←d⍅Ṅ␤_"); w.append(d.pop())
        elif k == 1:
            p.append("←d‹popf›Ṅ␤_"); w.append(d.popleft())
        elif k == 2:
            p.append("←d‹first›Ṅ␤"); w.append(d[0])
        elif k == 3:
            p.append("←d‹last›Ṅ␤"); w.append(d[-1])
        else:
            p.append("←d≢Ṅ␤"); w.append(len(d))
p.append("←d≢Ṅ␤")
w.append(len(d))
open(f"{T}/z4deq.prog", "w", encoding="utf-8").write("".join(p))
open(f"{T}/z4deq.want", "w").write("".join(f"{a}\n" for a in w))
PYEOF
[ "$(gcp < "$TMP/z4vec.prog")" = "$(cat "$TMP/z4vec.want")" ] && [ "$(grefp < "$TMP/z4vec.prog")" = "$(cat "$TMP/z4vec.want")" ] \
  && ok "900 random vector ops (⍆ ⍅ ⍈ ⊇ ‹first› ‹last› ≢ ∑) match a Python list, golf2 and oracle" \
  || no "W12-Z4 vector model: $(diff <(gcp < "$TMP/z4vec.prog") "$TMP/z4vec.want" | head -4 | tr '\n' ' ')"
[ "$(gcp < "$TMP/z4deq.prog")" = "$(cat "$TMP/z4deq.want")" ] && [ "$(grefp < "$TMP/z4deq.prog")" = "$(cat "$TMP/z4deq.want")" ] \
  && ok "1500 random deque ops at both ends (wrapping, growing) match collections.deque, golf2 and oracle" \
  || no "W12-Z4 deque model: $(diff <(gcp < "$TMP/z4deq.prog") "$TMP/z4deq.want" | head -4 | tr '\n' ' ')"
[ "$(printf '%s' '‹heapstats›→b→n‹deque›→d 1000→i{←d←i‹pushf›→d←i⊖"→i0≡}‹heapstats›←b-Ṅ“ “🗲←n-Ṅ“ “🗲←d≢Ṅ“ “🗲←d‹first›Ṅ“ “🗲←d‹last›Ṅ␤←d⌫‹heapstats›←b-Ṅ“ “🗲←n-Ṅ␤‹deque›"T Ṅ"16≪16>"⊙Ṅ8﹢⊙Ṅ_' | gc)" \
    = "$(printf '8200 1 1000 1 1000\n0 0\n100')" ] \
  && ok "a deque grown to 1000 by ‹pushf› is one live block (cap 1024: 8200 bytes) and ⌫ gives it back; T calls a deque an int; a new one is [n=0, h=0, …]" \
  || no "W12-Z4 deque heap: $(printf '%s' '‹heapstats›→b→n‹deque›→d 1000→i{←d←i‹pushf›→d←i⊖"→i0≡}‹heapstats›←b-Ṅ“ “🗲←n-Ṅ' | gc)"
[ "$(printf '%s' '⍈⍆⍅\putat\push\pop' | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = "d5d6d7d5d6d7" ] \
  && grep -qE '^\| `0xD5` \| `\\putat` \| `⍈` .*\| Z4 \| shipped \|$' REGISTRY.md \
  && grep -qE '^\| `0xD6` \| `\\push` \| `⍆` .*\| Z4 \| shipped \|$' REGISTRY.md \
  && grep -qE '^\| `0xD7` \| `\\pop` \| `⍅` .*\| Z4 \| shipped \|$' REGISTRY.md \
  && ok "⍈ ⍆ ⍅ and \\putat \\push \\pop encode to 0xD5–0xD7; REGISTRY §1.4 marks the three shipped" || no "W12-Z4 codepage / registry rows"
# The three LeetCode rewrites (bench/leetcode/golf) use the new words and no
# raw-memory stack any more; small inputs, answers from the Python solutions.
w12z4bad=""
mkdir -p "$TMP/z4lc"
for w12z4a in parens islands slidemax; do
  "$EXP/tools/golfc" -j "$EXP/bench/leetcode/golf/$w12z4a.golfj" "$TMP/z4lc/$w12z4a" > /dev/null 2>&1 || w12z4bad="$w12z4bad [compile $w12z4a]"
done
grep -q '⊛' bench/leetcode/golf/parens.golfj bench/leetcode/golf/islands.golfj bench/leetcode/golf/slidemax.golfj && w12z4bad="$w12z4bad [raw ⊛ left]"
# (W13-F: parens kept its stack on the data stack under €, islands is ʘ7 ‹gcomps›.
# W15: parens is the stack-cancel adverb ⍙; W16: the balanced-brackets
# digraph ʘ(.)
grep -q 'ʘ(' bench/leetcode/golf/parens.golfj && grep -q 'ʘ7' bench/leetcode/golf/islands.golfj && grep -q '⊟' bench/leetcode/golf/slidemax.golfj || w12z4bad="$w12z4bad [new words missing]"
for w12z4a in '([]{})' '([)]' '((' '())' '}' '{[()()]}'; do
  [ "$(printf '%s\n' "$w12z4a" | "$TMP/z4lc/parens")" = "$(printf '%s\n' "$w12z4a" | python3 bench/leetcode/py/parens.py)" ] || w12z4bad="$w12z4bad [parens $w12z4a]"
done
for w12z4a in '11000 11000 00100 00011' '1 0 1' '111 101 111' '0000 0000' '10101 01010 10101'; do
  [ "$(printf '%s\n' $w12z4a | "$TMP/z4lc/islands")" = "$(printf '%s\n' $w12z4a | python3 bench/leetcode/py/islands.py)" ] || w12z4bad="$w12z4bad [islands $w12z4a]"
done
for w12z4a in '3 1 3 -1 -3 5 3 6 7' '1 4 2 9' '2 9 8 7 6 5' '4 1 2 3 4 5 6' '3 5 5 5 5'; do
  [ "$(printf '%s\n' "$w12z4a" | "$TMP/z4lc/slidemax" | sed 's/ *$//')" = "$(printf '%s\n' "$w12z4a" | python3 bench/leetcode/py/slidemax.py)" ] || w12z4bad="$w12z4bad [slidemax $w12z4a]"
done
[ -z "$w12z4bad" ] && ok "LeetCode parens (since W15 the stack-cancel adverb ⍙), islands (since W13-F ʘ7 ‹gcomps›) and slidemax (deque, since W12-A5 one ⊟) lost their raw stacks and still answer like the Python solutions" \
  || no "W12-Z4 LeetCode rewrites:$w12z4bad"
w12z4bad=""; w12z4n=0
while IFS= read -r w12z4l; do
  w12z4p=${w12z4l%%  ->*}; w12z4p=${w12z4p%"${w12z4p##*[! ]}"}; w12z4w=${w12z4l##*->  }; w12z4n=$((w12z4n+1))
  [ "$(printf '%s' "$w12z4p" | gc 2>&1 | sed 's/ *$//')" = "$w12z4w" ] || w12z4bad="$w12z4bad [$w12z4p]"
  case "$w12z4w" in GOLF:*) ;; *) [ "$(printf '%s' "$w12z4p" | gref | sed 's/ *$//')" = "$w12z4w" ] || w12z4bad="$w12z4bad oracle[$w12z4p]";; esac
done < <(sed -n '/^### Vectors and deques$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w12z4bad" ] && [ "$w12z4n" -ge 8 ] && ok "REFERENCE.md's Vectors and deques examples print what they say (golf2; the oracle too, but for the stderr ones)" \
  || no "REFERENCE W12-Z4 examples:$w12z4bad"

# === W12-P3 ===
echo "W12-P3: tight loops in ⍳ ∑ ∏ ⌽ € ⇤ ⌿ ⊞ and the elementwise + - * ⌈ ⌊"
# ⍳ ∑ ∏ run a one-at-a-time head loop until the rest is a multiple of four,
# then a four-wide body, so every length 0..9 takes a different split; the
# other words walk one pointer against an end.  Checked against Python.
w12p3a=""
for n in 0 1 2 3 4 5 6 7 8 9; do
  w12p3p=":f2∣;$n⍳⍕␤$n⍳∑Ṅ␤$n⍳1+∏Ṅ␤$n⍳⌽⍕␤$n⍳′²€⍕␤$n⍳7′+⇤Ṅ␤$n⍳′f⌿⍕␤$n⍳$n 2+⍳′*⊞⍕␤$n⍳\"+⍕␤$n⍳3-⍕␤10 $n⍳-⍕␤$n⍳4⍳+⍕␤$n⍳2⌈⍕␤$n⍳0 2-⌊⍕"
  w12p3w=$(python3 - "$n" <<'PY'
import sys, math
n = int(sys.argv[1]); l = list(range(n)); j = lambda v: " ".join(map(str, v))
print("\n".join([j(l), str(sum(l)), str(math.factorial(n)), j(l[::-1]), j(x*x for x in l),
                 str(7 + sum(l)), j(x for x in l if x % 2 == 0), j(x*x for x in l), j(2*x for x in l),
                 j(x-3 for x in l), j(10-x for x in l), j(2*x for x in l[:4]), j(max(x, 2) for x in l),
                 j(min(x, -2) for x in l)]))
PY
)
  [ "$(printf '%s' "$w12p3p" | gc | sed 's/ *$//')" = "$w12p3w" ] || w12p3a="$w12p3a $n"
done
[ -z "$w12p3a" ] && ok "lengths 0..9: ⍳ ∑ ∏ ⌽ € ⇤ ⌿ ⊞ and list+list, list-scalar, scalar-list, ⌈ ⌊ match Python" \
  || no "W12-P3 lengths:$w12p3a"
# Nesting: a map inside a map inside a map, ∑ of each inner list, and the
# elementwise ops on a list that mixes ints and lists (each int element takes
# the inline op, each list element recurses).
w12p3n=':m′²€;:s⍳′⍳€;:n′m€;:u′∑€;4⍳′⍳€′m€⍕␤4⍳′s€′n€⍕␤4⍳′s€′u€⍕␤4⍳′s€′u€′∑€⍕'
[ "$(printf '%s' "$w12p3n" | gc | sed 's/ *$//')" = "$(printf '[] [0] [0 1] [0 1 4]\n[] [[]] [[] [0]] [[] [0] [0 1]]\n[] [0] [0 0] [0 0 1]\n0 0 0 1')" ] \
  && [ "$(printf '%s' "$w12p3n" | gref)" = "$(printf '%s' "$w12p3n" | gc)" ] \
  && ok "map inside map inside map, ∑ inside two maps (golf2 and the oracle)" || no "W12-P3 nesting: $(printf '%s' "$w12p3n" | gc)"
w12p3m='3⍳2⍳′⍳€⧺"10+⍕␤"10\\-⍕␤""+⍕␤"∑⍕␤""*⍕␤"3⌈⍕␤"1⌊⍕␤∏⍕'
[ "$(printf '%s' "$w12p3m" | gc | sed 's/ *$//')" = "$(printf '10 11 12 [] [10]\n10 9 8 [] [10]\n0 2 4 [] [0]\n\n0 1 4 [] [0]\n3 3 3 [] [3]\n0 1 1 [] [0]\n')" ] \
  && ok "0 1 2 [] [0] with + - * ⌈ ⌊ ∑ ∏: ints inline, lists recurse, ∑ through a list accumulator" || no "W12-P3 mixed: $(printf '%s' "$w12p3m" | gc)"
# A throw from inside the user's function mid-loop is caught; the spill
# stack is back to 0 and the same word works again (its loop cells are
# re-initialised on entry).  Then a use-after-free met mid-loop inside the
# elementwise recursion and inside ∑'s accumulator +.
[ "$(w113 ':t"2≡1+[“two“⊃‹throw›];:g5⍳′t€;′g‹catch›⊐␤7⍳′²€⍕␤:h9⍳′g€;′h‹catch›⊐␤3⍳′⍳€′∑€⍕␤5177392@Ṅ')" \
    = "$(printf 'two\n0 1 4 9 16 25 36 \ntwo\n0 0 1 \n0 rc=0')" ] \
  && [ "$(w113 ':t"2≡1+[“two“⊃‹throw›]+;:g5⍳0′t⇤;′g‹catch›⊐␤7⍳0′+⇤Ṅ␤5177392@Ṅ')" = "$(printf 'two\n21\n0 rc=0')" ] \
  && [ "$(w113 ':t"2≡1+[“two“⊃‹throw›]2∣;:g5⍳′t⌿;′g‹catch›⊐␤:f2∣;7⍳′f⌿⍕␤5177392@Ṅ')" = "$(printf 'two\n0 2 4 6 \n0 rc=0')" ] \
  && [ "$(w113 ':t"2≡1+[“two“⊃‹throw›]+;:g5⍳5⍳′t⊞;′g‹catch›⊐␤7⍳5⍳′+⊞⍕␤5177392@Ṅ')" = "$(printf 'two\n0 2 4 6 8 \n0 rc=0')" ] \
  && ok "a throw from € (also nested in €), ⇤, ⌿, ⊞ mid-loop is caught, then the word runs again; spill stack back to 0" \
  || no "W12-P3 throw mid-loop"
[ "$(w113 ':g9⍳′⍳€"4⊇⌫"+;′g‹catch›⊐␤9⍳′⍳€"+⍕␤:h9⍳′⍳€"4⊇⌫∑;′h‹catch›⊐␤5⍳∑Ṅ␤5177392@Ṅ')" \
    = "$(printf 'use after free\n[] [0] [0 2] [0 2 4] [0 2 4 6] [0 2 4 6 8] [0 2 4 6 8 10] [0 2 4 6 8 10 12] [0 2 4 6 8 10 12 14] \nuse after free\n10\n0 rc=0')" ] \
  && ok "use after free met mid-loop inside + and inside ∑'s accumulator: caught, then + and ∑ work again" || no "W12-P3 uaf mid-loop"
# ⍳ ∑ ∏ ⌽ take no spill frame and never touch s0..s7: their state is the
# data stack plus slot P3's cells (REGISTRY §3.2), which nothing they call
# re-enters.  The elementwise path takes one frame per nesting level (it was
# two, D and Z/K/G), so + now goes 3000 deep, and past the 4096 frames it
# still stops with the W10-C message, catchable as W11-3A made it.
[ "$(printf '%s' '12345 5177440⊛ 9⍳∑_ 9⍳1+∏_ 9⍳⌽_ 9⍳"+_ 5177440⊙Ṅ' | gc)" = "12345" ] \
  && [ "$(sed -n '/^:[RSPV]/,/;$/p' lib/prelude.golfj | grep -a -oE '51[0-9]{5}' | sort -u | tr '\n' ' ')" = "5180800 5180808 5180816 " ] \
  && ok "⍳ ∑ ∏ ⌽ leave s0..s7 alone and name only P3's cells 5180800 5180808 5180816" || no "W12-P3 cells"
[ "$( { printf '%s' "$W10CW"; w10cn 3000 3; printf '"+⍤N E'; } | gc)" = "3001" ] \
  && ok "+ of a list nested 3000 deep with itself (one spill frame per level)" || no "W12-P3 + 3000 deep"
w12p3x=$( { printf '%s' "$W10CW"; w10cn 100000 3; printf '"+⍤N E'; } | cat "$TMP/pre.gb" <(python3 tools/codepage.py encode) | "$TMP/golf2" > "$TMP/p" 2>/dev/null \
           && chmod +x "$TMP/p" && { "$TMP/p" > "$TMP/w12p3.out" 2>&1; echo "rc=$?"; } 2>/dev/null)
[ "$w12p3x" = "rc=1" ] && [ "$(cat "$TMP/w12p3.out")" = "GOLF: spill stack exhausted" ] \
  && [ "$( { printf '%s:‹d›"+⍤;' "$W10CW"; w10cn 100000 3; printf '′‹d›‹catch›⊐␤5⍳"+⍕_'; } | gc)" = "$(printf 'spill stack exhausted\n0 2 4 6 8 ')" ] \
  && ok "+ 100,000 deep: GOLF: spill stack exhausted, exit 1; under ‹catch› the message, then + works" || no "W12-P3 + spill exhaustion: $w12p3x"

# === W12-A2 ===
echo "W12-A2: ⍀ inclusive scan and ⍁ seedless reduce"
# REFERENCE.md's examples for ⍀ ⍁ ⍸ (A2 and A3 share the section), on golf2
# and, for those that print on stdout, the oracle.
w12a2bad=""; w12a2n=0
while IFS= read -r w12a2l; do
  w12a2p=${w12a2l%%  ->*}; w12a2p=${w12a2p%"${w12a2p##*[! ]}"}; w12a2w=${w12a2l##*->  }
  w12a2n=$((w12a2n+1))
  [ "$(printf '%s' "$w12a2p" | gc 2>&1 | sed 's/ *$//')" = "$w12a2w" ] || w12a2bad="$w12a2bad [$w12a2p]"
  case "$w12a2w" in GOLF:*) ;; *) [ "$(printf '%s' "$w12a2p" | gref | sed 's/ *$//')" = "$w12a2w" ] || w12a2bad="$w12a2bad oracle[$w12a2p]";; esac
done < <(sed -n '/^### Scan, reduce and each-indexed/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w12a2bad" ] && [ "$w12a2n" -ge 15 ] \
  && ok "REFERENCE.md's ⍀ ⍁ ⍸ examples ($w12a2n) print what they say, golf2 and oracle" || no "W12-A2 REFERENCE examples:$w12a2bad"
# Every length 0..9 (and 100000), scan of + and of ⌈ over a shuffled list,
# reduce of + and ⌊, checked against Python.
w12a2a=""
for n in 0 1 2 3 4 5 6 7 8 9; do
  w12a2p=":g7*11∣3-;$n⍳′g€\"′+⍀⍕␤\"′⌈⍀⍕␤\"≢0≡[\"′+⍁Ṅ␤\"′⌊⍁Ṅ]␤_"
  w12a2w=$(python3 - "$n" <<'PY'
import sys, itertools
n = int(sys.argv[1]); l = [(x*7) % 11 - 3 for x in range(n)]; j = lambda v: " ".join(map(str, v))
out = [j(itertools.accumulate(l)), j(itertools.accumulate(l, max))]
if n: out += [str(sum(l)), str(min(l))]
print("\n".join(out + [""]))
PY
)
  [ "$(printf '%s' "$w12a2p" | gc | sed 's/ *$//')" = "$w12a2w" ] || w12a2a="$w12a2a $n"
done
[ -z "$w12a2a" ] && [ "$(printf '%s' '100000⍳"′+⍀"≢Ṅ␤99999⊇Ṅ␤"′+⍁Ṅ␤∑Ṅ' | gc)" = "$(printf '100000\n4999950000\n4999950000\n4999950000')" ] \
  && ok "lengths 0..9 and 100000: ⍀ (+, ⌈) and ⍁ (+, ⌊) match Python's accumulate / sum / min" || no "W12-A2 lengths:$w12a2a"
# A scan inside a scan's function inside a reduce's, a reduce inside a
# reduce's, and the input is never written; the result is a new tagged list,
# the empty one too.
[ "$(printf '%s' ':a⍳′+⍀∑;:b⍳′a€′+⍀∑+;:r⍳1+′*⍁+;6⍳′b⍀⍕␤4⍳1+′r⍁Ṅ␤5⍳"′+⍀_⍕␤5⍳′+⍀48>Ṅ␤0⍳′+⍀48>Ṅ␤3⍳′⍳€′⧺⍁⍤Ṅ' | gc)" \
    = "$(printf '0 0 0 1 7 28 \n33\n0 1 2 3 4 \n32767\n32767\n1')" ] \
  && [ "$(printf '%s' ':a⍳′+⍀∑;:b⍳′a€′+⍀∑+;6⍳′b⍀⍕' | gref)" = "0 0 0 1 7 28 " ] \
  && ok "⍀ inside ⍀ inside € inside ⍀, ⍁ inside ⍁ (and the oracle); input unchanged; results tagged" || no "W12-A2 nesting: $(printf '%s' ':a⍳′+⍀∑;:b⍳′a€′+⍀∑+;6⍳′b⍀⍕' | gc)"
# A throw from f mid-scan / mid-reduce is caught, the word runs again and the
# spill stack is back to 0; empty reduce is catchable; errors exit 1 with the
# output so far flushed.
[ "$(w113 ':t"2≡1+[“two“⊃‹throw›]+;:g5⍳′t⍀;′g‹catch›⊐␤7⍳′+⍀⍕␤:h5⍳′t⍁;′h‹catch›⊐␤7⍳′+⍁Ṅ␤:e0⍳′+⍁;′e‹catch›⊐␤:k3⍳′g€;′k‹catch›⊐␤5177392@Ṅ')" \
    = "$(printf 'two\n0 1 3 6 10 15 21 \ntwo\n21\nempty reduce\ntwo\n0 rc=0')" ] \
  && [ "$(w110 '7Ṅ0⍳′+⍁')" = "rc=1 1 GOLF: empty reduce" ] && [ "$(w110 '5⍳"⌫′+⍀')" = "rc=1 0 GOLF: use after free" ] \
  && [ "$(w110 '5⍳"⌫′+⍁')" = "rc=1 0 GOLF: use after free" ] \
  && ok "a throw mid-⍀ / mid-⍁ (also under €) is caught and the word works again; empty reduce, use after free" || no "W12-A2 errors: $(w110 '7Ṅ0⍳′+⍁')"
[ "$(sed -n '/^# === W12-A2 scan and reduce ===/,$p' lib/prelude.golfj | sed '1!{/^# === /,$d}' | grep -a -v '^#' | grep -a -oE '51[0-9]{5}' | sort -u | tr '\n' ' ')" = "5177440 5177448 5177456 5177464 5177472 " ] \
  && ok "⍀ ⍁ keep their state in s0..s4 under one spill frame (A2's slot 5180992… stays free)" || no "W12-A2 cells"

# === W12-A3 ===
echo "W12-A3: ⍸ each-indexed (f gets x i)"
w12a3a=""
for n in 0 1 2 3 4 5 6 7 8 9; do
  w12a3w=$(python3 -c "import sys; n=int(sys.argv[1]); print(' '.join(str((x+5)*i-(x+5)) for i,x in enumerate(range(n))))" "$n")
  [ "$(printf '%s' ":f&*\\\\-;$n⍳5+′f⍸⍕" | gc | sed 's/ *$//')" = "$w12a3w" ] || w12a3a="$w12a3a $n"
done
[ -z "$w12a3a" ] && [ "$(printf '%s' ':f\\_;100000⍳′f⍸"99999⊇Ṅ∑Ṅ' | gc)" = "999994999950000" ] \
  && ok "lengths 0..9 and 100000: ⍸ calls f with x i, i from 0 (f = x*i - x)" || no "W12-A3 lengths:$w12a3a"
# ⍸ inside €, € inside ⍸, ⍸ inside ⍸ (and the oracle); threading; tagged.
w12a3n=':h′+⍸;:m⍳′²€∑+;:q⍳′+⍸∑+;3⍳′⍳€′h€⍕␤4⍳′m⍸⍕␤5⍳′q⍸⍕␤5⍳′+⍸48>Ṅ␤0⍳′+⍸"48>Ṅ≢Ṅ'
[ "$(printf '%s' "$w12a3n" | gc | sed 's/ *$//')" = "$(printf '[] [0] [0 2]\n0 1 3 8\n0 1 4 9 16\n32767\n327670')" ] \
  && [ "$(printf '%s' "$w12a3n" | gref)" = "$(printf '%s' "$w12a3n" | gc)" ] \
  && ok "⍸ inside €, € inside ⍸, ⍸ inside ⍸ (golf2 and the oracle); results tagged, empty too" || no "W12-A3 nesting: $(printf '%s' "$w12a3n" | gc)"
[ "$(w113 ':t"2≡1+[“two“⊃‹throw›]+;:k5⍳′t⍸;′k‹catch›⊐␤4⍳′+⍸⍕␤:j3⍳′k€;′j‹catch›⊐␤5177392@Ṅ')" = "$(printf 'two\n0 2 4 6 \ntwo\n0 rc=0')" ] \
  && [ "$(w110 '5⍳"⌫′+⍸')" = "rc=1 0 GOLF: use after free" ] \
  && ok "a throw mid-⍸ (also under €) is caught and ⍸ works again; use after free" || no "W12-A3 errors"
[ "$(sed -n '/^# === W12-A3 each-indexed ===/,$p' lib/prelude.golfj | sed '1!{/^# === /,$d}' | grep -a -v '^#' | grep -a -oE '51[0-9]{5}' | sort -u | tr '\n' ' ')" = "5177440 5177448 5177456 5177464 5177472 5177488 " ] \
  && ok "⍸ keeps its state in s0..s4 and s6 under one spill frame (A3's slot 5181056… stays free)" || no "W12-A3 cells"
# === W12-A4 ===
echo "W12-A4: ⍒ sort by key and ‹grade› (the sorting permutation)"
# ⍒ is € for the keys, then ‹grade› of them, then a gather in place; ‹grade›
# is ⍋'s merge sort on indices, comparing K[a] >s K[b].  Checked against
# Python's sorted (stable) and the oracle.
w12a4p=':f7919*1000%;:g10%;:h500-;37⍳′f€"′g⍒⍕␤′h€"‹grade›⍕␤′±⍒⍕␤:q7%3-;12⍳′q⍒⍕'
w12a4w=$(python3 -c '
l=[i*7919%1000 for i in range(37)]; m=[x-500 for x in l]; j=lambda v:" ".join(map(str,v))
print(j(sorted(l,key=lambda x:x%10))); print(j(sorted(range(37),key=lambda i:m[i])))
print(j(sorted(m,key=lambda x:-x))); print(j(sorted(range(12),key=lambda i:i%7-3)))')
[ "$(printf '%s' "$w12a4p" | gc | sed 's/ *$//')" = "$w12a4w" ] \
  && [ "$(printf '%s' "$w12a4p" | gref)" = "$(printf '%s' "$w12a4p" | gc)" ] \
  && ok "⍒ is stable (keys with duplicates), descending by ′±, negative keys; ‹grade› gives the sorting permutation: Python's sorted, and the oracle agrees" \
  || no "W12-A4 basics: $(printf '%s' "$w12a4p" | gc | head -2 | tr '\n' '|')"
[ "$(printf '%s' '0⍳′±⍒≢Ṅ0⍳‹grade›≢Ṅ␤1⍳5+′±⍒⍕1⍳5+‹grade›⍕␤5⍳′±⍒TṄ5⍳‹grade›TṄ0⍳′±⍒TṄ0⍳‹grade›TṄ␤5⍳→a ←a′±⍒_ ←a‹grade›_ ←a⍕' | gc)" \
    = "$(printf '00\n5 0 \n0000\n0 1 2 3 4 ')" ] \
  && ok "⍒ and ‹grade› on empty and one-element lists; tagged results (T 0); the input is never written" || no "W12-A4 edges"
[ "$(printf '%s' ':k←t\\⊇;1⍳32767 48≪1\rsub+ 1⍳1 63≪+⧺ 1⍳0 1-+⧺ 1⍳5+⧺→t 4⍳′k⍒⍕␤←t‹grade›⍕␤←t′±⍒⍕' | gc)" \
    = "$(printf '1 2 3 0 \n1 2 3 0 \n-9223372036854775808 9223090561878065151 5 -1 ')" ] \
  && ok "keys over the full signed range -2^63 .. 0x7FFF<<48 - 1 compare signed, as ⍋ (± of -2^63 is itself)" || no "W12-A4 extremes"
# The A1 contract: k is called once per element, in order, with the caller's
# stack under x.  A counter below the list ends at 5; a printing key prints
# each element once.  k may run ⍒ itself (nested frames).
[ "$(printf '%s' ':k\\⊕\\±;0 5⍳′k⍒⍕Ṅ␤:p"Ṅ;5⍳⌽′p⍒⍕␤:i±;:m′i⍒0⊇;3⍳1+′⍳€⌽"′m⍒⍕␤⍕␤:n5⍳′±⍒≢;3⍳′n⍒⍕' | gc)" \
    = "$(printf '4 3 2 1 0 5\n432100 1 2 3 4 \n[0] [0 1] [0 1 2] \n[0 1 2] [0 1] [0] \n0 1 2 ')" ] \
  && ok "k is called exactly n times, in order, with the caller's stack under x (A1); ⍒ nested inside k" || no "W12-A4 threading"
[ "$(w113 ':k“bad“⊃‹throw›;:f5⍳′k⍒;1 2′f‹catch›⊐␤Ṅ␤Ṅ␤:j"3-[“three“⊃‹throw›];:g9⍳′j⍒;′g‹catch›⊐␤5⍳′±⍒⍕␤5177392@Ṅ')" \
    = "$(printf 'bad\n2\n1\nthree\n4 3 2 1 0 \n0 rc=0')" ] \
  && ok "a throw inside k (first call, and mid-way) is caught with the caller's stack restored; ⍒ works again; spill stack back to 0" || no "W12-A4 catch"
w12a4bad=""
for w12a4a in '5⍳"⌫′±⍒' '5⍳"⌫‹grade›' '300⍳"⌫′±⍒' '300⍳"⌫‹grade›'; do
  [ "$(w110 "$w12a4a")" = "rc=1 0 GOLF: use after free" ] || w12a4bad="$w12a4bad [$w12a4a: $(w110 "$w12a4a")]"
done
[ -z "$w12a4bad" ] && ok "⍒ and ‹grade› on a freed list (small and class 7): use after free" || no "W12-A4 use after free:$w12a4bad"
[ "$(printf '%s' '1000⍳→l ‹heapstats›→b→n ←l′±⍒⌫ ←l‹grade›⌫ :k5⍳"′±⍒⌫⌫;←l′k⍒⌫ ‹heapstats›←b-Ṅ“ “🗲←n-Ṅ' | gc)" = "0 0" ] \
  && ok "⍒ and ‹grade› give their scratch blocks (keys, the other merge buffer) back: ‹heapstats› unchanged" || no "W12-A4 heap"
# 1M elements, 1000 distinct keys (so stability matters everywhere): output
# against Python, and the cost against ⍋ on the same list (reported, not
# asserted: the machine is shared).
printf '%s' ':f7919*1000003%;:k1000%±;1000000⍳′f€′k⍒⍕' > "$TMP/a4big.golfj"
printf '%s' ':f7919*1000003%;1000000⍳′f€⍋_' > "$TMP/a4sort.golfj"
printf '%s' ':f7919*1000003%;:k;1000000⍳′f€′k⍒_' > "$TMP/a4ks.golfj"
for w12a4f in a4big a4sort a4ks; do python3 tools/codepage.py encode < "$TMP/$w12a4f.golfj" | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$TMP/$w12a4f" 2>/dev/null; chmod +x "$TMP/$w12a4f"; done
w12a4t0=$(date +%s%N); "$TMP/a4sort"; w12a4t1=$(date +%s%N); "$TMP/a4ks"; w12a4t2=$(date +%s%N)
[ "$("$TMP/a4big" | md5sum)" = "$(python3 -c '
l=[i*7919%1000003 for i in range(1000000)]
print(" ".join(map(str,sorted(l,key=lambda x:-(x%1000)))),end=" ")' | md5sum)" ] \
  && ok "1M elements by a key with 1000 values match Python's sorted; ⍋ $(( (w12a4t1-w12a4t0)/1000000 )) ns/element, ⍒ $(( (w12a4t2-w12a4t1)/1000000 )) ns/element" \
  || no "W12-A4 1M"
# === W12-A7 ===
echo "W12-A7: ⋄ — if-else c[a⋄b] and the top-tested while {c⋄body} (compiler syntax)"
# Zero is true, as for [ and }: c[a⋄b] runs a when c is 0, b otherwise;
# {c⋄body} computes c before every pass and runs body while c is 0.  Both are
# the jumps [ ] { } already emit (one more jmp each), so no run-time machinery.
w12a7b(){ [ "$(printf '%s' "$1" | gc)" = "$2" ] && [ "$(printf '%s' "$1" | gref)" = "$2" ]; }
w12a7b '0[1Ṅ⋄2Ṅ]5[1Ṅ⋄2Ṅ]' "12" \
  && ok "0[1Ṅ⋄2Ṅ] prints 1, 5[1Ṅ⋄2Ṅ] prints 2 (golf2 and the oracle)" || no "if-else basic: $(printf '%s' '0[1Ṅ⋄2Ṅ]5[1Ṅ⋄2Ṅ]' | gc)"
w12a7b ':s"[_“zero“⋄0≺1+[“neg“⋄“pos“]]🗲;0s 7s 0 3-s' "zeroposneg" \
  && ok "nested if-else in a word: zero / pos / neg" || no "nested if-else"
w12a7b '0→i{←i5<1+⋄←iṄ←i1+→i}␤0→j{1⋄99Ṅ}←jṄ␤{1}7Ṅ' "$(printf '01234\n0\n7')" \
  && ok "{←i5<1+⋄…} runs 5 passes; {1⋄99Ṅ} runs none; a plain { } is unchanged" || no "while basic"
w12a7b '0→i{←i6<1+⋄←i[0Ṅ⋄←i2%[“e“🗲⋄“o“🗲]]←i1+→i}␤0→i{←i2<1+⋄0→k{←k3<1+⋄←i←k+Ṅ←k1+→k}←i1+→i}' "$(printf '0oeoeo\n012123')" \
  && ok "if-else nested in a while, and a while nested in a while" || no "while nesting"
w12a7b '0→i{←i3<1+"[_0⋄_1]⋄←iṄ←i1+→i}␤0[{1⋄}7Ṅ⋄8Ṅ]␤1[{1}9Ṅ⋄{1⋄}8Ṅ]' "$(printf '012\n7\n8')" \
  && ok "a whole [a⋄b] inside a while's condition; a while inside each branch of an if-else" || no "mixed nesting"
w12a7b ':g0{"10<1+⋄"7-[^⋄1+]}99;gṄ' "7" \
  && ok "^ from inside a while's body returns from the word" || no "^ in while"
w12a7d=$(python3 -c 'print("0[" * 40 + "7Ṅ" + "⋄9Ṅ]" * 40 + "␤" + "1[" + "0[" * 39 + "7Ṅ" + "⋄9Ṅ]" * 40)')
w12a7b "$w12a7d" "$(printf '7\n9')" && ok "if-else nested 40 deep" || no "40-deep if-else"
w12a7b '“a⋄b“🗲 # ⋄ in a comment
' "a⋄b" && ok "⋄ inside “…“ and in a comment is left alone" || no "⋄ in string/comment"
w94dbin '0[1⋄2]'
[ "$(w94dhas 6800000000584885c00f850a0000006801000000e9050000006802000000)" = 1 ] \
  && ok "0[1⋄2] is push 0; pop/test/jnz +10; push 1; jmp +5; push 2" || no "if-else bytes"
w94dbin '{0⋄}'
[ "$(w94dhas 6800000000584885c00f8505000000e9ecffffff)" = 1 ] \
  && ok "{0⋄} is push 0; pop/test/jnz +5 (out); jmp -20 (to the test)" || no "while bytes"
w12a7e(){ cat "$TMP/pre.gb" <(python3 tools/codepage.py encode) > "$TMP/a7.src"
          "$TMP/golf2" < "$TMP/a7.src" > "$TMP/a7.bin" 2>"$TMP/a7.err"; w12a7g=$?
          python3 boot/golfref.py < "$TMP/a7.src" > /dev/null 2>"$TMP/a7.rerr"; w12a7r=$?
          "$TMP/seed" < "$TMP/a7.src" > "$TMP/a7.sbin" 2>/dev/null; w12a7s=$?
          [ -s "$TMP/a7.bin" ] || [ -s "$TMP/a7.sbin" ] && w12a7s="$w12a7s+binary"
          echo "$w12a7g $w12a7r $w12a7s $(cat "$TMP/a7.err") | $(cat "$TMP/a7.rerr")"; }
w12a7bad=""
for w12a7c in '1⋄|GOLF: ⋄ outside [ ] or { } at line 1' \
              '1Ṅ\n:f⋄;|GOLF: ⋄ outside [ ] or { } at line 2' \
              '0[1⋄]⋄|GOLF: ⋄ outside [ ] or { } at line 1' \
              '0[1⋄2⋄3]|GOLF: ⋄ twice in one block at line 1' \
              '\n\n{0⋄1⋄}|GOLF: ⋄ twice in one block at line 3'; do
  w12a7o=$(printf "${w12a7c%%|*}" | w12a7e)
  [ "$w12a7o" = "2 2 2 ${w12a7c#*|} | ${w12a7c#*|}" ] || w12a7bad="$w12a7bad [$w12a7o]"
done
[ -z "$w12a7bad" ] \
  && ok "⋄ outside [ ] / { } (top level, in a bare word, after the ]) or twice in one block: GOLF: … at line N, exit 2, no binary (golf2, golfref; the seed exits 2)" \
  || no "⋄ errors:$w12a7bad"
w12a7p='0→i{←i4<1+⋄←i2%[“e“⋄“o“]🗲←i1+→i}:s"[_0⋄0≺1+[1⋄2]]Ṅ;0s3s0 3-s'
printf '%s' "$w12a7p" | cat "$TMP/pre.gb" <(python3 tools/codepage.py encode) > "$TMP/a7.src"
"$TMP/seed" < "$TMP/a7.src" > "$TMP/a7.sbin" 2>/dev/null; "$TMP/golf2" < "$TMP/a7.src" > "$TMP/a7.bin" 2>/dev/null
"$TMP/golf2n" < "$TMP/a7.src" > "$TMP/a7.nbin" 2>/dev/null
python3 boot/golfref.py < "$TMP/a7.src" > "$TMP/a7.rbin" 2>/dev/null
cmp -s "$TMP/a7.sbin" "$TMP/a7.nbin" && cmp -s "$TMP/a7.rbin" "$TMP/a7.bin" && [ "$(printf '%s' "$w12a7p" | gc)" = "eoeo021" ] \
  && ok "seed, golf2 and golfref emit the same bytes for an if-else / while program" || no "⋄ three-way byte parity"
[ "$(python3 tools/codepage.py decode < <(printf '%s' '\else' | python3 tools/codepage.py encode))" = "⋄" ] \
  && ok "\\else encodes to 0xB8 and decodes as ⋄" || no "⋄ code page"
# bench/leetcode/golf/queens.golfj's column loop is a {c⋄body} since W12-A7.
# (W16 rewrote the bench solution with ⍥; its W15 bitmask form is, since W20,
# the problem's fast form, bench/leetcode/golf/fast/queens.golfj.)
cp bench/leetcode/golf/fast/queens.golfj "$TMP/a7q.golfj"
w12a7q=""; grep -q '⋄' "$TMP/a7q.golfj" || w12a7q=" [no ⋄]"
"$EXP/tools/golfc" -j "$TMP/a7q.golfj" "$TMP/a7q" > /dev/null 2>&1 || w12a7q="$w12a7q [compile]"
for w12a7n in 1 2 3 4 5 6 7 8; do
  [ "$(echo $w12a7n | "$TMP/a7q")" = "$(echo $w12a7n | python3 bench/leetcode/py/queens.py)" ] || w12a7q="$w12a7q [n=$w12a7n]"
done
[ -z "$w12a7q" ] && ok "the queens solution on {⇐v0≡⋄…} agrees with Python for n = 1…8" || no "queens with ⋄:$w12a7q"
# === W12-A5 ===
echo "W12-A5: ⊟ window reduce (a monotonic deque for ⌈ ⌊, f-reduce of each window otherwise)"
w12a5bad=""; w12a5n=0
while IFS= read -r w12a5l; do
  w12a5p=${w12a5l%%  ->*}; w12a5p=${w12a5p%"${w12a5p##*[! ]}"}; w12a5w=${w12a5l##*->  }
  w12a5n=$((w12a5n+1))
  [ "$(printf '%s' "$w12a5p" | gc | sed 's/ *$//')" = "$w12a5w" ] || w12a5bad="$w12a5bad [$w12a5p]"
  [ "$(printf '%s' "$w12a5p" | gref | sed 's/ *$//')" = "$w12a5w" ] || w12a5bad="$w12a5bad oracle[$w12a5p]"
done < <(sed -n '/^### Windows and fixpoints/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w12a5bad" ] && [ "$w12a5n" -ge 11 ] \
  && ok "REFERENCE.md's ⊟ / ⍣ examples ($w12a5n) print what they say, golf2 and oracle" \
  || no "W12-A5/A6 REFERENCE examples:$w12a5bad"
# Every window size 0..len+1 over lengths 0..9 of signed data, for ⌈ ⌊ (the
# deque), ⩌ and :m⌈; (recognised as max), + and - (- is not associative, so
# it checks the fold order f(f(a,b),c)), against Python.
python3 - "$TMP" <<'PYEOF'
import sys, random
T = sys.argv[1]; random.seed(125)
prog, want = [":m⌈;:k⌊;"], []
ops = [("′⌈", max), ("′⌊", min), ("′⩌", max), ("′m", max), ("′k", min), ("′+", lambda a, b: a + b), ("′-", lambda a, b: a - b)]
for L in range(10):
    a = [random.randint(-9, 9) for _ in range(L)]
    lit = "".join(f"{v}⍆" if v >= 0 else f"0 {-v}-⍆" for v in a)
    for n in range(1, L + 2):
        for g, f in ops:
            prog.append(f"0⍳{lit}{n}{g}⊟⍕␤")
            out = []
            for i in range(L - n + 1):
                acc = a[i]
                for x in a[i + 1:i + n]:
                    acc = f(acc, x)
                out.append(acc)
            want.append(" ".join(map(str, out)))
open(f"{T}/a5win.prog", "w", encoding="utf-8").write("".join(prog))
open(f"{T}/a5win.want", "w").write("\n".join(want) + "\n")
PYEOF
# One program again since W13-I (W13-E split it in two to fit the 192 KB
# image next to the whole prelude); gcp/grefp compile the prelude it reaches.
[ "$(gcp < "$TMP/a5win.prog" | sed 's/ *$//')" = "$(cat "$TMP/a5win.want")" ] \
  && [ "$(grefp < "$TMP/a5win.prog" | sed 's/ *$//')" = "$(cat "$TMP/a5win.want")" ] \
  && ok "lengths 0..9, every n 1..len+1, ⌈ ⌊ ⩌ :m⌈; :k⌊; + - match Python (golf2 and the oracle)" \
  || no "W12-A5 vs Python: $(diff <(gcp < "$TMP/a5win.prog" | sed 's/ *$//') "$TMP/a5win.want" | head -4 | tr '\n' ' ')"
# The deque is O(len): a window of 100,000 over a million elements would be
# 10^11 calls of f on the general path.  Here it is two passes.
printf '%s' ':m⌈;1000000⍳100000′⌈⊟∑Ṅ␤1000000⍳100000′⌊⊟∑Ṅ␤1000000⍳⌽100000′m⊟∑Ṅ␤1000000⍳100000′⩍⊟≢Ṅ' \
  | cat "$TMP/pre.gb" <(python3 tools/codepage.py encode) | "$TMP/golf2" > "$TMP/a5big" 2>/dev/null && chmod +x "$TMP/a5big"
[ "$(timeout 20 "$TMP/a5big")" \
    = "$(python3 -c 'print(sum(range(99999,10**6)));print(sum(range(10**6-99999)));print(sum(range(99999,10**6)));print(10**6-99999)')" ] \
  && ok "⌈ ⌊ :m⌈; ⩍ with n = 100,000 over 10^6 elements: the O(n) deque (the general path would never finish)" || no "W12-A5 deque speed"
[ "$(printf '%s' '5⍳3′⌈⊟48>Ṅ␤5⍳3′+⊟48>Ṅ␤0⍳3′+⊟48>Ṅ␤5⍳"3′⌈⊟⌫∑Ṅ' | gc)" = "$(printf '32767\n32767\n32767\n10')" ] \
  && ok "the result is a new tagged list (⌫ of it leaves l alone), on both paths and when empty" || no "W12-A5 tagged result"
[ "$(w110 '7Ṅ5⍳0′+⊟')" = "rc=1 1 GOLF: window size < 1" ] && [ "$(w110 '5⍳0 4-′⌈⊟')" = "rc=1 0 GOLF: window size < 1" ] \
  && [ "$(w110 '5⍳"⌫2′⌈⊟')" = "rc=1 0 GOLF: use after free" ] && [ "$(w110 '5⍳"⌫2′+⊟')" = "rc=1 0 GOLF: use after free" ] \
  && [ "$(w110 '0⍳"⌫9′+⊟')" = "rc=1 0 GOLF: use after free" ] \
  && ok "errors through ‹throw›: window size < 1 (n = 0 and n < 0; earlier output flushed), use after free (deque path, general path, empty list)" || no "W12-A5 errors"
[ "$(w113 ':t"3≡1+[“three“⊃‹throw›]⌈;:g5⍳2′t⊟;′g‹catch›⊐␤5⍳2′⌈⊟⍕␤:h3⍳′⍳€2′⌈⊟⍕;′h‹catch›_␤5177392@Ṅ')" \
    = "$(printf 'three\n1 2 3 4 \n[] [0] \n0 rc=0')" ] \
  && ok "a throw from f mid-window is caught, ⊟ runs again; spill stack back to 0; ⌈ on lists takes the general path (elementwise)" \
  || no "W12-A5 catch: $(w113 ':t"3≡1+[“three“⊃‹throw›]⌈;:g5⍳2′t⊟;′g‹catch›⊐␤5177392@Ṅ')"
# Re-entrancy: ⊟ inside ⊟'s f (on lists of lists), ⊟ inside € inside ⊟,
# ⍣ inside ⊟'s f; and the A1 contract under nesting (the counter).
w12a5r=':v3′⌈⊟∑;:w"≢1≻[^]2′+⊟;:c⧺\\⊕\\′w⍣;4⍳5+′⍳€2′⧺⊟′v€⍕␤3⍳4+′⍳€2′⧺⊟⍕␤0 3⍳3+′⍳€2′c⊟′∑€⍕Ṅ'
[ "$(printf '%s' "$w12a5r" | gc | sed 's/ *$//')" = "$(printf '31 44 59\n[0 1 2 3 0 1 2 3 4] [0 1 2 3 4 0 1 2 3 4 5]\n66 372 2')" ] \
  && [ "$(printf '%s' "$w12a5r" | gref)" = "$(printf '%s' "$w12a5r" | gc)" ] \
  && ok "re-entrant: ⊟ in € after ⊟, ⍣ of ⊟ inside ⊟'s f, with a counter threaded under it (golf2 and the oracle)" || no "W12-A5 nesting: $(printf '%s' "$w12a5r" | gc)"
[ "$(printf '%s' '‹heapstats›→b→n 1000⍳"10′⌈⊟⌫"10′⌊⊟⌫"10′+⊟⌫"1′+⊟⌫"2000′+⊟⌫‹heapstats›←b-Ṅ“ “🗲←n-Ṅ␤"10′⌈⊟‹heapstats›←b-Ṅ“ “🗲←n-Ṅ' | gc)" \
    = "$(printf '8200 1\n16400 2')" ] \
  && ok "‹heapstats›: ⊟ keeps only its result (the deque's block is given back), on both paths and when empty" || no "W12-A5 heapstats"
# The leetcode rewrite: sliding-window maximum is one ⊟, checked against the
# Python solution on a small random input.
python3 -c 'import random;random.seed(7);print(5);print(*[random.randint(-99,99) for _ in range(300)])' > "$TMP/a5sm.in"
cat "$TMP/pre.gb" <(python3 tools/codepage.py encode < bench/leetcode/golf/slidemax.golfj) | "$TMP/golf2" > "$TMP/a5sm" 2>/dev/null && chmod +x "$TMP/a5sm"
[ "$("$TMP/a5sm" < "$TMP/a5sm.in" | sed 's/ *$//')" = "$(python3 bench/leetcode/py/slidemax.py < "$TMP/a5sm.in")" ] \
  && ok "bench/leetcode/golf/slidemax.golfj (ℤ\"1↓\\\\0⊇′⌈⊟⍕) agrees with py/slidemax.py" || no "W12-A5 slidemax"

# === W12-A6 ===
echo "W12-A6: ⍣ fixpoint (apply f until the result ≣ the previous one)"
[ "$(printf '%s' ':d2/;100′d⍣Ṅ␤:i;5⍳"′i⍣﹣1﹤Ṅ␤:h"≢1≻[^]1↓;5⍳′h⍣⍕␤:u"≢1≻[^]1↓"⌽⌽\\⌫;9⍳′u⍣⍕␤:s_“ab“⊃;0′s⍣⊐␤:z_0;7′z⍣Ṅ' | gc)" \
    = "$(printf '0\n-1\n4 \n8 \nab\n0')" ] \
  && ok "ints, f returning its own input (same block back), shrinking lists, a fresh copy per step, a constant f (two calls)" || no "W12-A6 basics: $(printf '%s' ':d2/;100′d⍣Ṅ' | gc)"
# (W17: a 1000-cell list's block is now 1024 cells, a power-of-two class,
# hence 8200 bytes and not 8016.)
# Freeing.  1000⍳′h⍣ makes 999 intermediates and keeps only x and the
# result; an f that returns a list HOLDING its argument keeps the argument
# (the result's element is still readable); x itself is never freed.
w12a6f=':h"≢1≻[^]1↓;:w"48>32767≡[⍳^]"0⊇48>32767≡1+[^]‹vec›\\⍆;‹heapstats›→b→n 1000⍳′h⍣⍕‹heapstats›←b-Ṅ“ “🗲←n-Ṅ␤3′w⍣⍕␤5⍳"′w⍣_⍕␤‹heapstats›→b→n 3′w⍣_‹heapstats›_←n-Ṅ'
[ "$(printf '%s' "$w12a6f" | gc | sed 's/ *$//')" = "$(printf '999 8240 2\n[0 1 2]\n0 1 2 3 4\n2')" ] \
  && [ "$(printf '%s' "$w12a6f" | gref)" = "$(printf '%s' "$w12a6f" | gc)" ] \
  && ok "‹heapstats›: 999 intermediates freed (x and the result stay), an argument nested in the result is kept, x is never freed (golf2 and the oracle)" \
  || no "W12-A6 freeing: $(printf '%s' "$w12a6f" | gc)"
[ "$(w113 ':t"3≡1+[“three“⊃‹throw›]2/;:g7′t⍣;′g‹catch›⊐␤9′t⍣Ṅ␤:h"≢1≻[^]1↓;:k′h⍣;4⍳′⍳€1+′k€⍕␤5177392@Ṅ')" \
    = "$(printf 'three\n0\n[] [1] [2] [3] \n0 rc=0')" ] \
  && ok "a throw from f under ‹catch›, then ⍣ again; ⍣ nested in € nested in ⍣-free code; spill stack back to 0" || no "W12-A6 catch"
[ "$(w110 ':h"≢1≻[^]1↓;5⍳"⌫′h⍣')" = "rc=1 0 GOLF: use after free" ] && [ "$(w110 ':u"⌫;5⍳′u⍣')" = "rc=1 0 GOLF: use after free" ] \
  && [ "$(printf '%s' ':h"≢1≻[^]1↓;5⍳′h⍣48>Ṅ␤:g;5⍳′g⍣48>Ṅ' | gc)" = "$(printf '32767\n32767')" ] \
  && ok "use after free: a freed x, and an f that frees its argument (≣ finds it); the result keeps its tag" || no "W12-A6 uaf / tag"
# Nested ⍣: f itself runs ⍣ (and ⊟), with a call counter threaded under it.
w12a6n=':d2/;:e_3′d⍣⊕;:f\\⊕\\′e⍣;0 5⍳′⍳€′∑€′f€⍕Ṅ␤:r"≢1≻[^]2′+⊟;6⍳′r⍣⍕'
[ "$(printf '%s' "$w12a6n" | gc | sed 's/ *$//')" = "$(printf '1 1 1 1 1 5\n80')" ] \
  && [ "$(printf '%s' "$w12a6n" | gref)" = "$(printf '%s' "$w12a6n" | gc)" ] \
  && ok "re-entrant: ⍣ inside ⍣'s f (counted under it), ⍣ of a ⊟ (golf2 and the oracle)" || no "W12-A6 nesting: $(printf '%s' "$w12a6n" | gc)"

# === W12-Z2 ===
echo "W12-Z2: ⇡x / ⇣x — increment / decrement a variable in place (compiler ops)"
# ⇡x is ←x⊕→x and ⇣x is ←x⊖→x, as one inc/dec qword on the variable's cell:
# 2 bytes of source instead of 5, 8 bytes of code instead of 20, and the data
# stack is never touched.  Inside a ⊡ word, a local the word has already named
# is the one bumped.  No not-a-number check: a variable holding a list is
# bumped as a raw cell, like ⇒/⇐ copy one.
w12z2b(){ [ "$(printf '%s' "$1" | gc)" = "$2" ] && [ "$(printf '%s' "$1" | gref)" = "$2" ]; }
w12z2b '5→x⇡x⇡x←xṄ⇣x⇣x⇣x←xṄ' "74" \
  && ok "5→x⇡x⇡x is 7, then ⇣x⇣x⇣x is 4 (golf2 and the oracle)" || no "⇡⇣ basic: $(printf '%s' '5→x⇡x⇡x←xṄ⇣x⇣x⇣x←xṄ' | gc)"
w12z2b '⇡q←qṄ 0→z⇣z←zṄ 0 1-→m⇡m←mṄ 1 63≪1-→w⇡w←w1 63≪≡Ṅ' "1-10-1" \
  && ok "an unset variable starts at 0; 0 decrements to -1; -1 to 0; 2^63-1 wraps to -2^63" || no "⇡⇣ edges"
w12z2b '0→‹count›⇡‹count›⇡‹count›⇡‹count›⇣‹count›←‹count›Ṅ' "2" \
  && ok "⇡‹count› / ⇣‹count› on a long-name variable" || no "⇡ long name"
w12z2b '0→i{←i5<1+⋄←iṄ⇡i}␤3→n{⇣n←n1<}←nṄ' "$(printf '01234\n0')" \
  && ok "⇡i counts a while loop up, ⇣n counts a } loop down" || no "⇡⇣ loops"
w12z2b '⊡f⇒a⇡a⇡a⇐a;10fṄ 50→a⇡a←aṄ' "1251" \
  && ok "in a ⊡ word, ⇡a after ⇒a bumps the local; the variable a is untouched" || no "⇡ local"
w12z2b '⊡g⇡a←aṄ⇒a⇡a⇐aṄ;100→a 7g←aṄ' "1018101" \
  && ok "in a ⊡ word, ⇡a before any ⇒a/⇐a is the variable; after ⇒a, the local" || no "⇡ local vs variable"
w12z2b '⊡h⇒‹acc›⇒b⇣b⇡‹acc›⇡‹acc›⇐‹acc›⇐b;1 9hṄṄ' "011" \
  && ok "long-name and second-slot locals: ⇣b ⇡‹acc›" || no "⇡ long local"
w12z2b ':k⇡x⇡x;0→x kk←xṄ' "4" \
  && ok "⇡x in a plain : word is the variable (no frame)" || no "⇡ in : word"
w12z2b '3→x⇡x“x⇡x“🗲 # ⇡x in a comment
←xṄ' "x⇡x4" && ok "⇡ inside “…“ and in a comment is left alone" || no "⇡ in string/comment"
w94dbin '⇡x⇣x'
[ "$(w94dhas 48ff0425c0034e0048ff0c25c0034e00)" = 1 ] \
  && ok "⇡x⇣x is inc qword [0x4E03C0]; dec qword [0x4E03C0] (48 FF 04/0C 25 imm32)" || no "⇡⇣ variable bytes"
w94dbin '⇡‹n›'
[ "$(w94dhas 48ff042500084e00)" = 1 ] \
  && ok "⇡‹n› is inc qword [0x4E0800], the first long name's cell" || no "⇡ long-name bytes"
w94dbin '⊡f⇒a⇒b⇡a⇣b⇡c;'
[ "$(w94dhas 48ff450048ff4d0848ff042518034e00)" = 1 ] \
  && ok "⊡f⇒a⇒b⇡a⇣b⇡c: inc [rbp+0]; dec [rbp+8]; inc qword [c] (48 FF 45/4D disp8)" || no "⇡⇣ local bytes"
w12z2bad=""
for w12z2c in '⇡1|GOLF: ⇡ needs a variable at line 1' \
              '1Ṅ\n⇣ x|GOLF: ⇣ needs a variable at line 2' \
              '1⇡|GOLF: ⇡ needs a variable at line 1' \
              ':f⇡“a“;|GOLF: ⇡ needs a variable at line 1' \
              '\n⇡⇣x|GOLF: ⇡ needs a variable at line 2' \
              '⇣‹a b›|GOLF: bad long name ‹a› at line 1'; do
  w12z2o=$(printf "${w12z2c%%|*}" | w12a7e)
  [ "$w12z2o" = "2 2 2 ${w12z2c#*|} | ${w12z2c#*|}" ] || w12z2bad="$w12z2bad [$w12z2o]"
done
[ -z "$w12z2bad" ] \
  && ok "⇡ / ⇣ not followed by a letter or ‹long name› (a digit, a space, end of input, a string, another ⇡): GOLF: … at line N, exit 2, no binary (golf2, golfref; the seed exits 2)" \
  || no "⇡⇣ errors:$w12z2bad"
w12z2p='5→x⇡x⇡x⇣x←xṄ0→‹n›⇡‹n›←‹n›Ṅ⊡f⇒a⇡a⇣‹n›⇐a⇡a;3fṄ←‹n›Ṅ⊡g⇡a←aṄ;9→a g'
printf '%s' "$w12z2p" | cat "$TMP/pre.gb" <(python3 tools/codepage.py encode) > "$TMP/z2.src"
"$TMP/seed" < "$TMP/z2.src" > "$TMP/z2.sbin" 2>/dev/null; "$TMP/golf2" < "$TMP/z2.src" > "$TMP/z2.bin" 2>/dev/null
"$TMP/golf2n" < "$TMP/z2.src" > "$TMP/z2.nbin" 2>/dev/null
python3 boot/golfref.py < "$TMP/z2.src" > "$TMP/z2.rbin" 2>/dev/null
cmp -s "$TMP/z2.sbin" "$TMP/z2.nbin" && cmp -s "$TMP/z2.rbin" "$TMP/z2.bin" && [ "$(printf '%s' "$w12z2p" | gc)" = "614010" ] \
  && ok "seed, golf2 and golfref emit the same bytes for a ⇡ / ⇣ program" || no "⇡⇣ three-way byte parity"
[ "$(python3 tools/codepage.py decode < <(printf '%s' '\vinc\vdec' | python3 tools/codepage.py encode))" = "⇡⇣" ] \
  && [ "$(printf '%s' '⇡⇣' | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = "b9ba" ] \
  && ok "\\vinc / \\vdec encode to 0xB9 / 0xBA and decode as ⇡ / ⇣" || no "⇡⇣ code page"
# === W12-O2 ===
echo "W12-O2: freeable thunks — ∘ and ⊸ allocate from the (RWX) heap; ⌫ releases them; no cap"
# Each thunk is a `5A` block (class 1, 72 bytes with its header), so ⌫ takes it
# like any raw block and ‹heapstats› counts it.  1M composes and 1M binds, each
# freed at once, leave ‹heapstats› exactly where it was (golf2 and the oracle).
w12o2p='‹heapstats›→b→n 0→j{′⊗′⊕∘⌫ 5′+⊸⌫ ←j1+"→j1000000<1+}‹heapstats›←b-Ṅ32)←n-Ṅ'
printf '%s' "$w12o2p" | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$TMP/o2loop" 2>/dev/null; chmod +x "$TMP/o2loop"
w12o2t0=$(date +%s%N); w12o2o=$("$TMP/o2loop"); w12o2t1=$(date +%s%N)
[ "$w12o2o" = "0 0" ] && [ "$(printf '%s' "$w12o2p" | gref)" = "0 0" ] \
  && ok "1M ∘ and 1M ⊸ thunks made and freed in a loop: ‹heapstats› flat (oracle too); $(( (w12o2t1-w12o2t0)/2000000 )) ns per make+free" \
  || no "W12-O2 1M loop: $w12o2o"
[ "$(printf '%s' '‹heapstats›→b→n ′⊗′⊕∘‹heapstats›←b-Ṅ32)←n-Ṅ32)"TṄ32)⌫‹heapstats›←b-Ṅ32)←n-Ṅ' | gc)" = "40 1 1 0 0" ] \
  && ok "one ∘ closure is one live 40-byte block (W13-H record), an int to T; ⌫ gives it back" || no "W12-O2 one thunk"
# A freed thunk's block is the next one A hands out, and the new thunk works.
[ "$(printf '%s' ':d⊗;:i⊕;′d′i∘"→f⌫ ′i′d∘→g ←g←f-Ṅ32)5←g⍎Ṅ' | gc)" = "0 12" ] \
  && ok "the freed block is reused by the next ∘, which runs correctly" || no "W12-O2 reuse"
# Nested: compose of a composed, bind of a bound, binds made inside € and
# freed through ⇤, a compose over one of them; all freed, ‹heapstats› flat.
w12o2n=':d⊗;:i⊕;:m′+⊸;‹heapstats›→b→n ′d′i∘→a ←a′d∘→c 5←c⍎Ṅ32) 4′+⊸→p 3←p⊸→e ←e⍎Ṅ32) 10⍳"′m€→l⌫ 7←l3⊇⍎Ṅ32) ←l3⊇′d∘→k 5←k⍎Ṅ32) ←k⌫ ←l0′⌫⇤_ ←l⌫ ←c⌫←a⌫ ←e⌫←p⌫ ‹heapstats›←b-Ṅ32)←n-Ṅ'
[ "$(printf '%s' "$w12o2n" | gc)" = "22 7 10 16 0 0" ] && [ "$(printf '%s' "$w12o2n" | gref)" = "22 7 10 16 0 0" ] \
  && ok "nested ∘/⊸ (compose of compose, bind of bind, binds from €, freed via ⇤): right answers, ‹heapstats› flat (oracle too)" \
  || no "W12-O2 nested: $(printf '%s' "$w12o2n" | gc)"
[ "$(w110 '′⊕′⊖∘"⌫⌫')" = "rc=1 0 GOLF: double free" ] && [ "$(w110 '5′+⊸"⌫⌫')" = "rc=1 0 GOLF: double free" ] \
  && [ "$(printf '%s' ':f′⊕′⊖∘"⌫⌫;′f‹catch›⊐ 5′⊕′⊗∘⍎Ṅ' | gc)" = "double free12" ] \
  && ok "freeing a ∘ or ⊸ thunk twice: GOLF: double free (catchable, and ∘ works after)" || no "W12-O2 double free"
# Calling a freed thunk died of a signal through W13-G (⍎ was a bare call
# into the poison).  Since W13-H the closure's kind word sees ⌫'s poison in
# cell 0 and throws: GOLF: use after free.
[ "$(w110 ':d⊗;:i⊕;′d′i∘"⌫5\\⍎Ṅ')" = "rc=1 0 GOLF: use after free" ] \
  && ok "calling a freed closure: GOLF: use after free (W13-H; a signal before)" || no "W12-O2 call after free"
# Old behaviour: ∘ ⊸ ⇉ ⑂ results unchanged; a thunk in a ‹catch› that throws.
[ "$(printf '%s' ':d⊗;:i⊕;5′d′i∘⍎Ṅ32)5⍳′d′i∘€⍕10→n ←n′+⊸→k 99→n 3⍳←k€⍕:t′d′i∘_“x“⊃‹throw›;′t‹catch›⊐' | gc)" = "11 1 3 5 7 9 10 11 12 x" ] \
  && ok "∘ and ⊸ results unchanged (map, closures, a thunk made inside a caught throw)" || no "W12-O2 old behaviour"
# The mprotect cost is paid on growth only: a 3M-cell list then a thunk in the
# grown heap, and 100000 binds live at once.
[ "$(printf '%s' ':d⊗;:i⊕;3000000⍳_ 5′d′i∘⍎Ṅ32)0→j 0→s{←j′+⊸→f ←s←f⍎→s ←j1+"→j100000<1+}←sṄ' | gc)" = "11 4999950000" ] \
  && ok "thunks in memory the heap grew into; 100000 live binds" || no "W12-O2 growth"
grep -q 'Since W12-O2 there is no' REFERENCE.md && grep -q 'W12-O2' DESIGN.md && ! grep -q 'compose arena exhausted' REFERENCE.md \
  && ok "REFERENCE.md and DESIGN.md describe freeable thunks" || no "W12-O2 docs"
# === W12-O3 ===
echo "W12-O3: priority queue — ‹pq› ‹pqpush› ‹pqpop› ‹pqtop›, a binary min-heap over a ‹vec›"
# Random op sequences (pushes of small duplicates, ±2^62 values and packed
# priority<<32|payload values; pops ~45% of the time; then drain) against
# Python's heapq, on golf2 and the oracle.
w12o3bad=""
for w12o3s in 1 2 3; do
  python3 -c '
import heapq, random, sys
r = random.Random(int(sys.argv[1])); h, prog, out = [], ["‹pq›"], []
lit = lambda v: str(v) if v >= 0 else str(-v) + "±"
for _ in range(2000):   # 1200 from W13 wave 1 until W13-I pruned the prelude (gcp)
    if h and r.random() < 0.45:
        out.append(heapq.heappop(h)); prog.append("‹pqpop›Ṅ32)")
    else:
        k = r.random()
        v = (r.randint(-20, 20) if k < 0.5 else r.randint(-2**62, 2**62) if k < 0.7
             else (r.randint(-1000, 1000) << 32) | r.randint(0, 2**32 - 1))
        heapq.heappush(h, v); prog.append(lit(v) + "‹pqpush›")
while h:
    out.append(heapq.heappop(h)); prog.append("‹pqpop›Ṅ32)")
print("".join(prog) + "≢Ṅ"); print(" ".join(map(str, out)) + " 0")' "$w12o3s" > "$TMP/o3r.txt"
  w12o3e=$(sed -n 2p "$TMP/o3r.txt")
  [ "$(sed -n 1p "$TMP/o3r.txt" | gcp)" = "$w12o3e" ] || w12o3bad="$w12o3bad [seed $w12o3s golf2]"
  [ "$(sed -n 1p "$TMP/o3r.txt" | grefp)" = "$w12o3e" ] || w12o3bad="$w12o3bad [seed $w12o3s oracle]"
done
[ -z "$w12o3bad" ] && ok "3 random sequences of 2000 ops match Python heapq (golf2 and the oracle)" || no "W12-O3 random:$w12o3bad"
[ "$(printf '%s' '‹pq›5‹pqpush›1‹pqpush›4‹pqpush›"‹pqtop›Ṅ‹pqpop›Ṅ‹pqpop›Ṅ‹pqpop›Ṅ≢Ṅ32)‹pq›3±‹pqpush›2‹pqpush›7±‹pqpush›"TṄ32)⍕' | gc)" = "11450 0 -7 2 -3 " ] \
  && ok "push/top/pop/size; a queue is a tagged list (T 0) shown in heap order" || no "W12-O3 basics"
[ "$(printf '%s' '‹pq›2 32≪9|‹pqpush›1±32≪5|‹pqpush›0 32≪7|‹pqpush›{‹pqpop›"32≫Ṅ32)4294967295$Ṅ32)"≢0≡}_' | gc)" = "-1 5 0 7 2 9 " ] \
  && ok "the priority<<32|payload idiom orders by signed priority and unpacks" || no "W12-O3 packing"
[ "$(w110 '‹pq›‹pqpop›')" = "rc=1 0 GOLF: pop from empty" ] && [ "$(w110 '‹pq›3‹pqpush›‹pqpop›_‹pqpop›')" = "rc=1 0 GOLF: pop from empty" ] \
  && [ "$(w110 '‹pq›‹pqtop›')" = "rc=1 0 GOLF: index out of range" ] \
  && [ "$(printf '%s' ':‹f›‹pq›‹pqpop›;′‹f›‹catch›⊐7Ṅ' | gc)" = "pop from empty7" ] \
  && ok "pop from empty (fresh and drained) through ‹throw›, catchable; ‹pqtop› on empty: index out of range" || no "W12-O3 empty"
[ "$(w110 '‹pq›"⌫‹pqpop›')" = "rc=1 0 GOLF: use after free" ] && [ "$(w110 '‹pq›5‹pqpush›"⌫3‹pqpush›')" = "rc=1 0 GOLF: use after free" ] \
  && [ "$(w110 '‹pq›5‹pqpush›"⌫‹pqtop›')" = "rc=1 0 GOLF: use after free" ] \
  && ok "a freed queue: ‹pqpop› ‹pqpush› ‹pqtop› say use after free" || no "W12-O3 use after free"
[ "$(printf '%s' '‹heapstats›→b→n‹pq›0→i{←i37*101%‹pqpush›←i1+"→i1000<1+}{‹pqpop›_"≢0≡}⌫‹heapstats›←b-Ṅ32)←n-Ṅ' | gc)" = "0 0" ] \
  && ok "1000 pushes (eight growths), drained and freed: ‹heapstats› flat" || no "W12-O3 heapstats"
# The A1 contract: a queue word inside € / ⇤ sees the caller's stack (no user
# data-stack state), and runs inside a word another queue word's caller uses.
[ "$(printf '%s' ':p←q\\‹pqpush›→q0;‹pq›→q 9 8⍳⌽′p€_ Ṅ ←q≢Ṅ32)←q0′+⇤Ṅ32)←q‹pqpop›Ṅ_' | gc)" = "98 28 0" ] \
  && ok "‹pqpush› inside €, with the caller's 9 under it untouched; the queue sums and pops" || no "W12-O3 threading"
# 1M pushes then 1M pops: sorted output (checked by a running signed compare),
# timed; Python's C heapq on the same data for reference (reported only).
printf '%s' '‹pq›0→i{←i7919*1000003%‹pqpush›←i1+"→i1000000<1+}1 63≪→p0→v{‹pqpop›"←p≺←v+→v→p"≢0≡}←vṄ32)←pṄ' \
  | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$TMP/o3big" 2>/dev/null; chmod +x "$TMP/o3big"
printf '%s' '‹pq›0→i{←i7919*1000003%‹pqpush›←i1+"→i1000000<1+}' \
  | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$TMP/o3push" 2>/dev/null; chmod +x "$TMP/o3push"
w12o3t0=$(date +%s%N); w12o3o=$("$TMP/o3big"); w12o3t1=$(date +%s%N); "$TMP/o3push"; w12o3t2=$(date +%s%N)
w12o3pu=$(( (w12o3t2-w12o3t1)/1000000 )); w12o3po=$(( (w12o3t1-w12o3t0-(w12o3t2-w12o3t1))/1000000 ))
[ "$w12o3o" = "0 $(python3 -c 'print(max(i*7919%1000003 for i in range(1000000)))')" ] \
  && ok "1M pushes then 1M pops come out in order; push ≈ $w12o3pu ns, pop ≈ $w12o3po ns" || no "W12-O3 1M: $w12o3o"
w12o3bad=""
while IFS= read -r w12o3l; do
  w12o3p=${w12o3l%%  ->*}; w12o3p=${w12o3p%"${w12o3p##*[! ]}"}; w12o3w=${w12o3l##*->  }
  [ "$(printf '%s' "$w12o3p" | gc 2>&1 | sed 's/ *$//')" = "$w12o3w" ] || w12o3bad="$w12o3bad [$w12o3p]"
done < <(sed -n '/^### Priority queues$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w12o3bad" ] && [ "$(sed -n '/^### Priority queues$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 6 ] \
  && ok "REFERENCE.md's Priority queues examples print what they say" || no "REFERENCE Priority queues examples:$w12o3bad"
# === W12-A8 ===
echo "W12-A8: streams — ⍞ (0xDA) and the ‹s…› sources, transformers and sinks"
# REFERENCE.md's Streams examples (no stdin), on golf2 and, for those that
# print on stdout, the oracle.
w12a8bad=""; w12a8n=0
while IFS= read -r w12a8l; do
  w12a8p=${w12a8l%%  ->*}; w12a8p=${w12a8p%"${w12a8p##*[! ]}"}; w12a8w=${w12a8l##*->  }
  w12a8n=$((w12a8n+1))
  [ "$(printf '%s' "$w12a8p" | gc 2>&1 | sed 's/ *$//')" = "$w12a8w" ] || w12a8bad="$w12a8bad [$w12a8p]"
  case "$w12a8w" in GOLF:*) ;; *) [ "$(printf '%s' "$w12a8p" | gref | sed 's/ *$//')" = "$w12a8w" ] || w12a8bad="$w12a8bad oracle[$w12a8p]";; esac
done < <(sed -n '/^### Streams/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w12a8bad" ] && [ "$w12a8n" -ge 18 ] \
  && ok "REFERENCE.md's stream examples ($w12a8n) print what they say, golf2 and oracle" || no "W12-A8 REFERENCE examples:$w12a8bad"
# ‹sints› reads exactly what ‹ints› reads: the P1 block's inputs (tokens split
# across every 8 KB refill, random bytes, 200000 numbers), the edge cases, and
# the oracle on stdin.
w12a8i=""
for w12a8f in "$TMP/w12p1b.in" "$TMP/w12p1r.in" "$TMP/big.in"; do
  [ "$(gin '‹sints›‹sshow›' < "$w12a8f")" = "$(gin '‹ints›⍕' < "$w12a8f")" ] || w12a8i="$w12a8i [$w12a8f]"
done
[ -z "$w12a8i" ] && [ "$(gin '‹sints›‹collect›≢Ṅ' < "$TMP/big.in")" = "200000" ] \
  && ok "‹sints› matches ‹ints› on numbers split across the buffer refills, 60 KB of random bytes and 200000 numbers" || no "W12-A8 sints parity:$w12a8i"
[ "$(printf '' | gin '‹sints›⍞Ṅ⍞Ṅ‹sfree›')" = "11" ] && [ "$(printf ' \t\n\r\n  \x0b\x0c ' | gin '‹sints›‹collect›≢Ṅ')" = "0" ] \
  && [ "$(printf -- '-1 +2 -30 +0 -0 12ab x - --1 +-5 1x2\r\n-9223372036854775808 18446744073709551617' | gin '‹sints›‹sshow›')" \
       = "-1 2 -30 0 0 12 0 0 0 0 1 -9223372036854775808 1 " ] \
  && [ "$(printf '9223372036854775807 9223372036854775808' | gin '‹sints›⍞_Ṅ␤⍞_Ṅ␤⍞Ṅ_')" = "$(printf '9223372036854775807\n-9223372036854775808\n1')" ] \
  && [ "$(printf '1 -2 x 3\r\n+4' | w12p1o '‹sints›‹sshow›')" = "1 -2 0 3 4 " ] \
  && ok "‹sints›: empty and blank input end at once (and stay ended); signs, words, CRLF and wraparound as ‹ints›; the oracle agrees" || no "W12-A8 sints edges"
# The buffer is left just past the last number pulled: ‹readline› / ‹ints›
# carry on from there, and a sink that stops early reads nothing more — on an
# endless pipe too.
gin '‹sints›′⊕‹smap›3‹stake›‹sshow›' < /dev/null > /dev/null; w12a8y=$(yes 5 | timeout 10 "$TMP/pin")
gin ':p7≡1+;‹sints›′p‹sfind›ṄṄ' < /dev/null > /dev/null; w12a8z=$(yes 7 | timeout 10 "$TMP/pin")
[ "$(printf '1 2 3\nrest\n' | gin '‹sints›3‹stake›‹sshow›‹readline›_≢Ṅ‹readline›_⊐')" = "1 2 3 0rest" ] \
  && [ "$(printf '1 2 7 8 9' | gin ':p7≡1+;‹sints›′p‹sfind›ṄṄ␤‹ints›⍕')" = "$(printf '07\n8 9 ')" ] \
  && [ "$w12a8y" = "6 6 6 " ] && [ "$w12a8z" = "07" ] \
  && ok "‹sints› stops right after the number it returns: ‹readline› and ‹ints› see the rest, ‹sfind› / ‹stake› end on an endless pipe" || no "W12-A8 sints laziness"
[ "$(printf 'ab\ncde\n\nf' | gin '‹slines›′≢‹smap›‹sshow›')" = "2 3 0 1 " ] && [ "$(printf 'ab\ncd' | gin '‹slines›‹sshow›')" = "[97 98] [99 100] " ] \
  && [ "$(printf 'a\nb\n' | gin '‹sbytes›‹collect›⍕')" = "97 10 98 10 " ] && [ "$(printf '' | gin '‹sbytes›⍞Ṅ‹sfree›‹slines›⍞Ṅ‹sfree›')" = "11" ] \
  && python3 -c 'open("'"$TMP"'/w12a8y.in","wb").write(bytes(range(256))*40)' && [ "$(gin '‹sbytes›‹collect›∑Ṅ' < "$TMP/w12a8y.in")" = "1305600" ] \
  && ok "‹slines› (each line a code list, empty lines too, a last line without \\n) and ‹sbytes› (0-255); empty input ends both" || no "W12-A8 slines/sbytes"
# Every transformer against Python, lengths 0..6, from ‹upto› and from ‹stream›.
w12a8t=""
for n in 0 1 2 3 4 5 6; do
  w12a8p=":f7*11∣3-;:p2∣;:q4≺1+;$n‹upto›′f‹smap›‹sshow›␤$n⍳‹stream›′p‹sfilter›‹sshow›␤$n‹upto›′f‹smap›′+‹sscan›‹sshow›␤$n‹upto›2‹stake›‹sshow›␤$n‹upto›2‹sdrop›‹sshow›␤$n‹upto›′q‹swhile›‹sshow›␤$n‹upto›′f‹smap›′*‹senum›‹sshow›␤$n‹upto›‹nat›′f‹smap›′-‹szip›‹sshow›␤$n‹upto›3‹swin›′∑‹smap›‹sshow›␤$n‹upto›′f‹smap›0′+‹sfold›Ṅ␤$n‹upto›‹collect›≢Ṅ"
  w12a8w=$(python3 - "$n" <<'PY'
import sys, itertools
n = int(sys.argv[1]); r = list(range(n)); f = lambda x: (x*7) % 11 - 3; j = lambda v: "".join("%d " % x for x in v)
m = [f(x) for x in r]
print("\n".join([j(m), j(x for x in r if x % 2 == 0), j(itertools.accumulate(m)), j(r[:2]), j(r[2:]),
  j(itertools.takewhile(lambda x: x < 4, r)), j(x*i for i, x in enumerate(m)), j(i - f(i) for i in r),
  j(sum(r[i:i+3]) for i in range(n - 2)), str(sum(m)), str(n)]))
PY
)
  [ "$(printf '%s' "$w12a8p" | gc)" = "$w12a8w" ] || w12a8t="$w12a8t $n"
done
[ -z "$w12a8t" ] && ok "‹smap› ‹sfilter› ‹sscan› ‹stake› ‹sdrop› ‹swhile› ‹senum› ‹szip› ‹swin› ‹sfold› ‹collect› on lengths 0..6 match Python" || no "W12-A8 transformers:$w12a8t"
w12a8o=':f7*11∣3-;:p2∣;9‹upto›′f‹smap›′p‹sfilter›′+‹sscan›‹sshow›␤‹nat›5‹sdrop›′f‹smap›4‹swin›′∑‹smap›6‹stake›‹sshow›␤“hello“⊃‹stream›′+‹senum›‹nat›′*‹szip›0′+‹sfold›Ṅ'
[ "$(printf '%s' "$w12a8o" | gref)" = "$(printf '%s' "$w12a8o" | gc)" ] && [ -n "$(printf '%s' "$w12a8o" | gc)" ] \
  && ok "oracle: a pipeline through every transformer prints what golf2 prints" || no "W12-A8 oracle pipeline"
# ‹stake› on ‹nat› ends (and never pulls past n); ‹swhile› / ‹sfind› stop at the
# first miss / hit; an ended stream keeps answering 1.
[ "$(printf '%s' ':c\\⊕\\;0‹nat›′c‹smap›3‹stake›‹sshow›Ṅ␤0‹nat›′c‹smap›0‹stake›‹sshow›Ṅ␤:p3≺1+;0‹nat›′c‹smap›′p‹swhile›‹sshow›Ṅ␤:q3≡1+;0‹nat›′c‹smap›′q‹sfind›ṄṄṄ␤2‹upto›⍞_Ṅ⍞_Ṅ⍞Ṅ⍞Ṅ⍞Ṅ‹sfree›' | gc)" \
    = "$(printf '0 1 2 3\n0\n0 1 2 4\n034\n01111')" ] \
  && ok "‹stake› on ‹nat› ends after exactly n pulls (0 too); ‹swhile› and ‹sfind› pull one past / up to the hit; an ended stream stays ended" || no "W12-A8 laziness"
# The A1 contract: every function sees the caller's stack under its
# arguments (a counter below the pipeline), streams nest inside a stream's
# function, inside €, and € inside them.
[ "$(printf '%s' ':c\\⊕\\;:p\\⊕\\2∣;:s+\\⊕\\;:z+\\⊕\\;0 5‹upto›′c‹smap›′p‹sfilter›′s‹sscan›‹sshow›Ṅ␤0 3‹upto›4‹upto›′z‹szip›‹sshow›Ṅ␤:e+\\⊕\\;0 3‹upto›′e‹senum›‹sshow›Ṅ' | gc)" \
    = "$(printf '0 2 6 12\n0 2 4 3\n0 2 4 3')" ] \
  && [ "$(printf '%s' ':m⊕‹upto›′²‹smap›0′+‹sfold›;:n‹stream›‹collect›∑;4‹upto›′m‹smap›‹sshow›␤3⍳′⍳€′n€⍕␤:k4⍳′m€∑;3‹upto›′k‹smap›‹sshow›' | gc)" \
    = "$(printf '0 1 5 14 \n0 0 1 \n20 20 20 ')" ] \
  && ok "functions see the caller's stack under x (counters under ‹smap› ‹sfilter› ‹sscan› ‹szip› ‹senum›); streams inside a stream's function, inside € and around €" || no "W12-A8 threading"
# Errors: a throw inside f (‹smap› ‹sfilter› ‹sfold› ‹szip›, also under €) is
# caught, the spill stack is back to 0 and streams work again; a freed stream
# is use after free for ⍞, ‹sfree›, the sinks, and for a transformer whose
# upstream went with it.
w12a8c=':t"2≡1+[“two“⊃‹throw›];:u"2≡1+[“two“⊃‹throw›]+;:a5‹upto›′t‹smap›‹collect›;′a‹catch›⊐␤:b5‹upto›′t‹sfilter›‹sshow›;′b‹catch›⊐␤:c5‹upto›0′u‹sfold›;′c‹catch›⊐␤:d5‹upto›‹nat›′u‹szip›‹sshow›;′d‹catch›⊐␤:e3⍳′a€;′e‹catch›⊐␤:f5‹upto›′u‹sscan›‹sshow›;′f‹catch›⊐␤4‹upto›‹sshow›5177392@Ṅ'
[ "$(w113 "$w12a8c")" = "$(printf 'two\n0 two\ntwo\n0 2 two\ntwo\n0 1 two\n0 1 2 3 0 rc=0')" ] \
  && ok "a throw inside a stream's function is caught (‹smap› ‹sfilter› ‹sfold› ‹szip› ‹sscan›, under €); the spill stack is back to 0" || no "W12-A8 catch: $(w113 "$w12a8c" | tr '\n' '|')"
w12a8u=""
for w12a8a in '5‹upto›"‹sfree›⍞' '5‹upto›"‹sfree›‹sfree›' '5‹upto›"‹sfree›‹collect›' '5‹upto›"‹sfree›0′+‹sfold›' '5‹upto›"⌫‹sshow›' \
              '5‹upto›"′⊕‹smap›‹sfree›⍞' '3‹upto›4‹upto›"→a′+‹szip›‹sfree›←a⍞' '5‹upto›"‹collect›_⍞' '5⍳"‹stream›\\⌫⍞'; do
  [ "$(w110 "$w12a8a")" = "rc=1 0 GOLF: use after free" ] || w12a8u="$w12a8u [$w12a8a: $(w110 "$w12a8a")]"
done
[ -z "$w12a8u" ] && [ "$(w110 '3‹upto›0‹swin›')" = "rc=1 0 GOLF: window size" ] \
  && ok "use after free: ⍞ / ‹sfree› / a sink on a freed stream, an upstream freed by its transformer or its sink, a freed ‹stream› list; ‹swin› 0 is window size" || no "W12-A8 use after free:$w12a8u"
# Ownership: ‹sfree› of a transformer gives back the whole chain (‹szip›'s two
# upstreams, ‹swin›'s window), and so does every sink.
[ "$(printf '%s' '‹heapstats›→b→n 5‹upto›′⊕‹smap›3‹swin›′∑‹smap›‹nat›2‹sdrop›′+‹szip›"⍞__⍞__‹sfree› 9‹upto›‹collect›⌫ 9‹upto›‹sshow› 9‹upto›0′+‹sfold›_ :p5≡1+;‹nat›′p‹sfind›__ 7⍳"‹stream›‹sfree›⌫ ‹heapstats›←b-Ṅ“ “🗲←n-Ṅ' | gc)" \
    = "0 1 2 3 4 5 6 7 8 0 0" ] \
  && ok "‹sfree› frees a transformer chain (‹szip›'s two upstreams, ‹swin›'s window); the four sinks free what they consume: ‹heapstats› unchanged" || no "W12-A8 ownership"
# Constant memory and speed: Stock as a stream over 2M ints from a pipe keeps
# ‹heapstats› within 64 KB of the start (the sampled peak); 1M ints through
# ‹sints›…‹sfold› timed (reported, not asserted: the machine is shared).
printf '%s' ':h‹heapstats›→z_←z←m⌈→m;‹heapstats›→b_←b→m‹sints›′h‹smap›′⌊‹sscan›0′﹢‹sfold›Ṅ␤←m←b-65536<Ṅ' | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$TMP/a8flat" 2>/dev/null; chmod +x "$TMP/a8flat"
gin '‹heapstats›→b_‹sints›‹collect›≢Ṅ␤‹heapstats›←b-65536<Ṅ_' < /dev/null > /dev/null
[ "$(seq 2000000 | "$TMP/a8flat")" = "$(printf '2000000\n-1')" ] && [ "$(seq 2000000 | "$TMP/pin")" = "$(printf '2000000\n0')" ] \
  && ok "‹sints›′⌊‹sscan›0′﹢‹sfold› over 2M piped ints keeps ‹heapstats› within 64 KB of the start (‹collect› of them does not, for contrast)" || no "W12-A8 constant memory"
"$EXP/tools/golfc" -j "$EXP/bench/leetcode/golf/stock_stream.golfj" "$TMP/a8ss" > /dev/null 2>&1
python3 -c 'import random; r=random.Random(3); print(" ".join(str(r.randint(0, 10**4)) for _ in range(1000000)))' > "$TMP/a8stock.in"
printf '%s' '‹sints›0′+‹sfold›Ṅ' | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$TMP/a8sum" 2>/dev/null; chmod +x "$TMP/a8sum"
w12a8t0=$(date +%s%N); w12a8s=$("$TMP/a8sum" < "$TMP/a8stock.in"); w12a8t1=$(date +%s%N)
[ "$w12a8s" = "$(python3 -c 'import sys; print(sum(map(int, open(sys.argv[1]).read().split())))' "$TMP/a8stock.in")" ] \
  && [ "$("$TMP/a8ss" < "$TMP/a8stock.in")" = "$(python3 bench/leetcode/py/stock.py < "$TMP/a8stock.in")" ] \
  && [ "$(printf '7 1 5 3 6 4' | "$TMP/a8ss")" = "5" ] && [ "$(printf '7 6 4 3 1' | "$TMP/a8ss")" = "0" ] \
  && ok "1M ints: ‹sints›0′+‹sfold› sums them in $(( (w12a8t1-w12a8t0)/1000000 )) ms; bench/leetcode/golf/stock_stream.golfj agrees with py/stock.py" || no "W12-A8 1M ints / stock_stream"
# Code page, cells, no swap byte.
[ "$(python3 tools/codepage.py decode < <(printf '%s' '\next' | python3 tools/codepage.py encode))" = "⍞" ] \
  && [ "$(printf '%s' '\next' | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = "da" ] \
  && ok "\\next encodes to 0xDA and decodes as ⍞" || no "⍞ code page"
[ "$(sed -n '/^# === W12-A8 streams ===/,$p' lib/prelude.golfj | sed '1!{/^# === /,$d}' | grep -a -v '^#' | grep -a -oE '51[0-9]{5}' | sort -u | tr '\n' ' ')" = "5177392 5177424 5181312 5181320 5181336 5181344 5181352 5181360 5181368 " ] \
  && ! sed -n '/^# === W12-A8 streams ===/,$p' lib/prelude.golfj | sed '1!{/^# === /,$d}' | grep -a -v '^#' | grep -a -q '\\\\' \
  && ok "the streams use only A8's cells (5181312…5181368), the spill pointer and the input buffer cell — no s0..s7, no swap byte" || no "W12-A8 cells"
# === W12-O6 ===
echo "W12-O6: booleans for output — ‹tf› (0 -> “true“, else “false“, as a code list)"
w12o6p='0‹tf›⊐32)1‹tf›⊐32)5±‹tf›⊐32)3 3≡‹tf›⊐32)3 3≡1+‹tf›⊐32)3 4≡1+‹tf›⊐32)0‹tf›"TṄ32)≢Ṅ32)1‹tf›≢Ṅ'
[ "$(printf '%s' "$w12o6p" | gc)" = "true false false false true false 0 4 5" ] \
  && [ "$(printf '%s' "$w12o6p" | gref)" = "true false false false true false 0 4 5" ] \
  && ok "‹tf›: 0 true, 1 / -5 / -1 false, a tagged list of 4 or 5 codes; 1+ flips a ≡ result (oracle too)" \
  || no "W12-O6 ‹tf›: $(printf '%s' "$w12o6p" | gc)"
# Fresh list each call, freeable; and it leaves the caller's stack alone.
[ "$(printf '%s' '‹heapstats›→b→n 0→j{←j2%‹tf›⌫←j1+"→j1000<1+}‹heapstats›←b-Ṅ32)←n-Ṅ32)9 0‹tf›⌫Ṅ' | gc)" = "0 0 9" ] \
  && ok "1000 ‹tf› lists made and freed: ‹heapstats› flat; the stack under f is untouched" || no "W12-O6 heapstats"
w12o6bad=""
while IFS= read -r w12o6l; do
  w12o6x=${w12o6l%%  ->*}; w12o6x=${w12o6x%"${w12o6x##*[! ]}"}; w12o6w=${w12o6l##*->  }
  [ "$(printf '%s' "$w12o6x" | gc 2>&1 | sed 's/ *$//')" = "$w12o6w" ] || w12o6bad="$w12o6bad [$w12o6x]"
done < <(sed -n '/^\*\*Booleans (W12-O6)/,/^Output still pending/p' REFERENCE.md | grep -- '  ->  ')
[ -z "$w12o6bad" ] && [ "$(sed -n '/^\*\*Booleans (W12-O6)/,/^Output still pending/p' REFERENCE.md | grep -c -- '  ->  ')" -ge 5 ] \
  && grep -q 'ṭ' bench/leetcode/golf/parens.golfj \
  && ok "REFERENCE.md's ‹tf› examples print what they say; Valid Parentheses prints through ṭ (‹tf›)" || no "W12-O6 examples:$w12o6bad"
# === W12-O4 ===
echo "W12-O4: bench/leetcode/golf/* — answers match Python on gen.py 0.001 inputs; bytes never grow past README.md"
# The hundred problems (the W12 ten, W13-F's ten and P100's eighty, whose
# inputs come from gen/<name>.py) and their ceilings are
# bench/leetcode/README.md's "Byte ceilings" table; bytes are counted as
# bytes.sh counts them (code-page bytes, newlines dropped).  gen.py seeds
# random.Random(42), so its inputs are the same every run; it also writes
# small edge cases name2.txt, name3.txt … for the W13-F ten, and parens gets
# two extra unbalanced inputs here (gen.py's are all balanced).  Python's own
# solution (bench/leetcode/py/) is the reference.
w12o4L=bench/leetcode; w12o4D="$TMP/lc"; w12o4bad=""; w12o4n=0
python3 "$w12o4L/gen.py" 0.001 "$w12o4D"
printf '([)]\n' > "$w12o4D/parens2.txt"; printf '((\n' > "$w12o4D/parens3.txt"
while read -r w12o4p w12o4c; do
  w12o4n=$((w12o4n+1))
  python3 tools/codepage.py encode < "$w12o4L/golf/$w12o4p.golfj" > "$TMP/lc.gb"
  w12o4b=$(tr -d '\n' < "$TMP/lc.gb" | wc -c)
  [ "$w12o4b" -le "$w12o4c" ] || w12o4bad="$w12o4bad [$w12o4p: $w12o4b bytes > $w12o4c]"
  cat "$TMP/pre.gb" "$TMP/lc.gb" | "$TMP/golf2" > "$TMP/lcbin" 2>/dev/null; chmod +x "$TMP/lcbin"
  for w12o4i in "$w12o4D/$w12o4p".txt "$w12o4D/$w12o4p"[0-9].txt "$w12o4D/$w12o4p"[0-9][0-9].txt; do
    [ -f "$w12o4i" ] || continue
    [ "$("$TMP/lcbin" < "$w12o4i" 2>&1 | tr -s ' \n' '  ' | sed 's/ *$//')" \
      = "$(python3 "$w12o4L/py/$w12o4p.py" < "$w12o4i" | tr -s ' \n' '  ' | sed 's/ *$//')" ] \
      || w12o4bad="$w12o4bad [$w12o4p: wrong answer on $(basename "$w12o4i")]"
  done
done < <(sed -n '/^### Byte ceilings$/,/^### /p' "$w12o4L/README.md" | sed -n 's/^| \([a-z]*\) | \([0-9]*\) |$/\1 \2/p')
[ "$w12o4n" = 100 ] && [ -z "$w12o4bad" ] \
  && ok "the 100 LeetCode solutions give Python's answers on tiny inputs, each within its README byte ceiling" \
  || no "W12-O4 leetcode ($w12o4n problems):$w12o4bad"
# W20: a problem whose shortest solution uses a slower algorithm keeps a fast
# form beside it, golf/fast/<name>.golfj (no byte ceiling); each one is a
# README problem, is listed in README's "Shortest and fastest" table, and gives
# Python's answers on the same inputs.
w12o4bad=""; w12o4n=0
for w12o4f in "$w12o4L"/golf/fast/*.golfj; do
  w12o4p=$(basename "$w12o4f" .golfj); w12o4n=$((w12o4n+1))
  sed -n '/^### Byte ceilings$/,/^### /p' "$w12o4L/README.md" | grep -q "^| $w12o4p | [0-9]* |$" || w12o4bad="$w12o4bad [$w12o4p: not a problem]"
  grep -q "^| \`$w12o4p\` | [0-9]* | [0-9]* |" "$w12o4L/README.md" || w12o4bad="$w12o4bad [$w12o4p: not in the table]"
  python3 tools/codepage.py encode < "$w12o4f" > "$TMP/lc.gb"
  cat "$TMP/pre.gb" "$TMP/lc.gb" | "$TMP/golf2" > "$TMP/lcbin" 2>/dev/null; chmod +x "$TMP/lcbin"
  for w12o4i in "$w12o4D/$w12o4p".txt "$w12o4D/$w12o4p"[0-9].txt "$w12o4D/$w12o4p"[0-9][0-9].txt; do
    [ -f "$w12o4i" ] || continue
    [ "$("$TMP/lcbin" < "$w12o4i" 2>&1 | tr -s ' \n' '  ' | sed 's/ *$//')" \
      = "$(python3 "$w12o4L/py/$w12o4p.py" < "$w12o4i" | tr -s ' \n' '  ' | sed 's/ *$//')" ] \
      || w12o4bad="$w12o4bad [$w12o4p fast: wrong answer on $(basename "$w12o4i")]"
  done
done
[ "$w12o4n" -ge 1 ] && [ -z "$w12o4bad" ] \
  && ok "the $w12o4n fast forms (golf/fast/) give Python's answers and are listed in README" \
  || no "W12-O4 fast forms ($w12o4n):$w12o4bad"
# === W12-Z1 ===
echo "W12-Z1: one-byte aliases ℤ ⎕ ⏎ Ḋ Ġ Ṗ Ḳ Ḃ Ṿ (0xDB-0xE3) of the hottest long names"
# Each alias is a prelude word whose whole body is a call of its long name.
w12z1bad=""
while read -r w12z1m w12z1h w12z1g w12z1n; do
  [ "$(printf '%s' "\\$w12z1m" | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = "$w12z1h" ] \
    && [ "$(printf '%s' "$w12z1g" | python3 tools/codepage.py encode | python3 tools/codepage.py decode)" = "$w12z1g" ] \
    && [ "$(printf '%s' "$w12z1g" | python3 tools/codepage.py encode | python3 tools/codepage.py decode -m)" = "\\$w12z1m" ] \
    || w12z1bad="$w12z1bad [code page \\$w12z1m]"
  grep -a -qxF ":\\$w12z1m‹$w12z1n›;" lib/prelude.golfj || w12z1bad="$w12z1bad [prelude \\$w12z1m]"
  grep -qF "| \`0x$(printf '%s' "$w12z1h" | tr a-f A-F)\` | \`\\$w12z1m\` | \`$w12z1g\` | prelude: one-byte alias of \`‹$w12z1n›\`" REGISTRY.md \
    && sed -n '/^### 1.4 W12 assignments/,/^## 2\./p' REGISTRY.md | grep -F "\`\\$w12z1m\`" | grep -q '| shipped |$' \
    || w12z1bad="$w12z1bad [REGISTRY \\$w12z1m]"
done <<'W12Z1'
ints db ℤ ints
readall dc ⎕ readall
readline dd ⏎ readline
dict de Ḋ dict
dget df Ġ get
dput e0 Ṗ put
keys e1 Ḳ keys
bump e2 Ḃ bump
vec e3 Ṿ vec
W12Z1
[ -z "$w12z1bad" ] && ! sed -n '/^### 1.4 W12 assignments/,/^## 2\./p' REGISTRY.md | grep -q '| reserved |$' \
  && ok "\\ints \\readall \\readline \\dict \\dget \\dput \\keys \\bump \\vec: 0xDB-0xE3 round-trip through the code page; each prelude body is just its long name; REGISTRY §1.4 shipped, nothing left reserved" \
  || no "W12-Z1 code page / prelude / REGISTRY:$w12z1bad"
# Same results as the long names, on stdin and off it (golf2; the oracle too).
[ "$(printf '3 -4\n 5x 6' | gin 'ℤ⍕')" = "$(printf '3 -4\n 5x 6' | gin '‹ints›⍕')" ] && [ "$(printf '3 -4\n 5x 6' | gin 'ℤ⍕')" = "3 -4 5 6 " ] \
  && [ "$(printf 'ab\ncd\nxyz' | gin '⏎_⊐␤⎕⊐⏎Ṅ≢Ṅ')" = "$(printf 'ab\ncd\nxyz10')" ] \
  && [ "$(printf 'ab\ncd\nxyz' | gin '‹readline›_⊐␤‹readall›⊐‹readline›Ṅ≢Ṅ')" = "$(printf 'ab\ncd\nxyz10')" ] \
  && [ "$(printf '' | gin 'ℤ≢Ṅ⎕≢Ṅ⏎Ṅ≢Ṅ')" = "0010" ] \
  && ok "ℤ ⎕ ⏎ read stdin exactly as ‹ints› ‹readall› ‹readline› do (mixed in one program, and at end of input)" || no "W12-Z1 input aliases"
w12z1p='Ḋ"1 10Ṗ"2 20Ṗ"1ĠṄ"7Ḃ"7Ḃ"7ĠṄ"1 5Ṗ_Ḳ⍕"‹vals›⍕␤Ṿ3⍆1⍆4⍆⍕Ṿ"≢Ṅ⌫␤5⍳"⧺Ḋ′Ḃ⇤‹vals›⍕'
w12z1q='‹dict›"1 10‹put›"2 20‹put›"1‹get›Ṅ"7‹bump›"7‹bump›"7‹get›Ṅ"1 5‹put›_‹keys›⍕"‹vals›⍕␤‹vec›3⍆1⍆4⍆⍕‹vec›"≢Ṅ⌫␤5⍳"⧺‹dict›′‹bump›⇤‹vals›⍕'
w12z1w=$(printf '1021 2 7 5 20 2 \n3 1 4 0\n2 2 2 2 2 ')
[ "$(printf '%s' "$w12z1p" | gc)" = "$w12z1w" ] && [ "$(printf '%s' "$w12z1q" | gc)" = "$w12z1w" ] \
  && [ "$(printf '%s' "$w12z1p" | gref)" = "$w12z1w" ] && [ "$(printf '%s' 'ℤ≢Ṅ⎕≢Ṅ⏎Ṅ≢Ṅ' | gref)" = "0010" ] \
  && ok "Ḋ Ġ Ṗ Ḳ Ḃ Ṿ give what ‹dict› ‹get› ‹put› ‹keys› ‹bump› ‹vec› give (Ḃ as a ⇤ step); the oracle agrees, input aliases included" \
  || no "W12-Z1 dict/vec aliases: $(printf '%s' "$w12z1p" | gc | tr '\n' '|')"
[ "$(w110 'Ḋ9Ġ')" = "rc=1 0 GOLF: key not found" ] && [ "$(printf '%s' ':‹f›Ḋ9Ġ;′‹f›‹catch›⊐' | gc)" = "key not found" ] \
  && [ "$(printf '%s' '1 2Ḋ3ḂḲ⍕ṄṄ' | gc)" = "3 21" ] && [ "$(printf '%s' ':‹f›Ṿ⍅;′‹f›‹catch›⊐' | gc)" = "pop from empty" ] \
  && ok "errors come from the long name (key not found, through ‹catch› too); the stack under an alias is untouched" || no "W12-Z1 errors"
w12z1bad=""
while IFS= read -r w12z1l; do
  w12z1x=${w12z1l%%  ->*}; w12z1x=${w12z1x%"${w12z1x##*[! ]}"}; w12z1e=${w12z1l##*->  }
  [ "$(printf '%s' "$w12z1x" | gc 2>&1 | sed 's/ *$//')" = "$w12z1e" ] || w12z1bad="$w12z1bad [$w12z1x]"
done < <(sed -n '/^### One-byte aliases$/,/^### /p' REFERENCE.md | grep -- '  ->  ')
[ -z "$w12z1bad" ] && [ "$(sed -n '/^### One-byte aliases$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 5 ] \
  && [ "$(printf '1 2 3' | gin 'ℤ∑Ṅ')" = 6 ] && [ "$(printf 'ab\n' | gin '⎕≢Ṅ')" = 3 ] && [ "$(printf 'a\nbc\n' | gin '{⏎"[_⊐␤0]}')" = "$(printf 'a\nbc')" ] \
  && ok "REFERENCE.md's One-byte aliases examples print what they say (the three stdin ones too)" || no "W12-Z1 examples:$w12z1bad"
# === W12-O5 ===
echo "W12-O5: REFERENCE.md §4 \"LeetCode in Golf\" — Stock, Trap, Sliding Window as the benchmark runs them"
# Each **…, `name.golfj`, N bytes.** paragraph is followed by its ```golfj
# program, a ```stdin sample and the ```text output: the program must be the
# file's text, N its code-page size, and the output golf2's and Python's.
rm -rf "$TMP/w12o5"; mkdir -p "$TMP/w12o5"
w12o5n=$(python3 - "$TMP/w12o5" <<'PY'
import re, sys
t = open("REFERENCE.md", encoding="utf-8").read()
a, z = t.find("<!-- LEETCODE BEGIN -->"), t.find("<!-- LEETCODE END -->")
ex = re.findall(r"`(\w+)\.golfj`, (\d+) bytes\.\*\*.*?```golfj\n(.*?)```\s*```stdin\n(.*?)```\s*```text\n(.*?)```", t[a:z], re.S) if 0 <= a < z else []
for name, n, src, inp, out in ex:
    for ext, s in (("golfj", src), ("in", inp), ("out", out), ("n", n)):
        open(f"{sys.argv[1]}/{name}.{ext}", "w", encoding="utf-8").write(s)
print(" ".join(e[0] for e in ex))
PY
)
w12o5bad=""
for w12o5p in $w12o5n; do
  w12o5f="$TMP/w12o5/$w12o5p"
  [ "$(cat "$w12o5f.golfj")" = "$(cat "bench/leetcode/golf/$w12o5p.golfj")" ] || w12o5bad="$w12o5bad [$w12o5p: not the file's text]"
  [ "$(python3 tools/codepage.py encode < "$w12o5f.golfj" | tr -d '\n' | wc -c)" = "$(cat "$w12o5f.n")" ] || w12o5bad="$w12o5bad [$w12o5p: byte count]"
  w12o5g=$(gin "$(cat "$w12o5f.golfj")" < "$w12o5f.in" | sed 's/[[:space:]]*$//')
  [ "$w12o5g" = "$(sed 's/[[:space:]]*$//' "$w12o5f.out")" ] || w12o5bad="$w12o5bad [$w12o5p: prints '$w12o5g']"
  [ "$(python3 "bench/leetcode/py/$w12o5p.py" < "$w12o5f.in" | tr -s ' \n' '  ' | sed 's/ *$//')" = "$(tr -s ' \n' '  ' < "$w12o5f.out" | sed 's/ *$//')" ] \
    || w12o5bad="$w12o5bad [$w12o5p: Python disagrees]"
done
[ "$w12o5n" = "stock trap slidemax" ] && [ -z "$w12o5bad" ] \
  && ok "the LeetCode tutorial's Stock, Trap and Sliding Window are bench/leetcode/golf/'s text, their stated sizes, and print their documented (and Python's) output" \
  || no "W12-O5 LeetCode tutorial ($w12o5n):$w12o5bad"

# === W13-A ===
echo "W13-A: S1 adverbs quote the token before them, S2 ⟦ … ⟧ inline blocks, S4 bare locals"
# w13ac SRC OUT: compile glyph source with the prelude (golf2), no run.  w13ar
# RAWBYTES OUT: the same from raw code-page bytes (for bytes the encoder has no
# glyph for yet).  w13ae SRC: golf2's and golfref's "rc stderr" for a compile.
w13ac(){ printf '%s' "$1" | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$2" 2>/dev/null; }
w13ar(){ printf "$1" | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$2" 2>/dev/null; }
w13ae(){ printf '%s' "$1" | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - > "$TMP/w13a.src"
         "$TMP/golf2" < "$TMP/w13a.src" > /dev/null 2> "$TMP/w13a.e1"; w13a1=$?
         python3 boot/golfref.py < "$TMP/w13a.src" > /dev/null 2> "$TMP/w13a.e2"; w13a2=$?
         echo "$w13a1 $(cat "$TMP/w13a.e1") | $w13a2 $(cat "$TMP/w13a.e2")"; }
w13asame(){ w13ac "$1" "$TMP/w13a.x" && w13ac "$2" "$TMP/w13a.y" && cmp -s "$TMP/w13a.x" "$TMP/w13a.y"; }
# S1 is exactly ′: for every adverb that exists today, `f<adv>` compiles to the
# bytes of `′f<adv>` — after a one-byte word, a long name, an atom and a v1 op.
w13abad=""
for w13aa in € ⇤ ⌿ ⊞ ⍀ ⍁ ⍸ ⍒ ⊟ ⍣; do
  w13asame ":f+;:‹g›+;f$w13aa ‹g›$w13aa ⌈$w13aa +$w13aa" ":f+;:‹g›+;′f$w13aa ′‹g›$w13aa ′⌈$w13aa ′+$w13aa" || w13abad="$w13abad $w13aa"
done
[ -z "$w13abad" ] && ok "f€ is ′f€, byte for byte, for € ⇤ ⌿ ⊞ ⍀ ⍁ ⍸ ⍒ ⊟ ⍣ after a word, a long name, an atom and a v1 op" \
  || no "S1 bytes differ for:$w13abad"
# The four W13 adverb bytes (0xE7 ⍂, 0xE8 ⍃, 0xEA ⍖, 0xEC ⍷, prelude words of
# another W13 task) are in the set already: defined here as stand-in words.
w13abad=""
for w13ab in E7 E8 EA EC; do
  w13ar ":\\x${w13ab}_;:f+;f\\x$w13ab" "$TMP/w13a.x"; w13ar ":\\x${w13ab}_;:f+;\\x8Cf\\x$w13ab" "$TMP/w13a.y"
  w13ar ":\\x${w13ab}_;:f+;f \\x$w13ab" "$TMP/w13a.z"
  cmp -s "$TMP/w13a.x" "$TMP/w13a.y" && ! cmp -s "$TMP/w13a.x" "$TMP/w13a.z" || w13abad="$w13abad $w13ab"
done
[ -z "$w13abad" ] && ok "the W13 adverb bytes 0xE7 0xE8 0xEA 0xEC quote too (f⍂ is ′f⍂; f ⍂ is not)" || no "W13 adverb bytes:$w13abad"
# ... and nothing else does: whitespace, the never-quote bytes, non-adverbs.
w13asame '5⍳²€⍕' '5⍳′²€⍕' && w13asame ':‹mk›′⊕;3⍳‹mk› €' ':‹mk›′⊕;3⍳‹mk›
€' && ! w13asame ':‹mk›′⊕;3⍳‹mk› €' ':‹mk›′⊕;3⍳‹mk›€' \
  && w13asame '3⍳5′-⊸€' '3⍳5′-⊸ €' && w13asame '′⊕3⍳\\€' '′⊕3⍳\\ €' && w13asame '3⍳"_€' '3⍳" _ €' \
  && w13asame '5⍳⊕⍕' '5⍳⊕ ⍕' && w13asame '5+⍀' '5′+⍀' \
  && ok "a space or newline keeps call-then-adverb; \\ _ \" ∘ ⊸ never quote; a number never does; ⍕ is no adverb" \
  || no "S1 boundaries"
[ "$(printf '%s' '5⍳²€⍕␤5⍳+⍀⍕␤5⍳⌈⍁Ṅ␤:‹sq›²;4⍳‹sq›€⍕␤4⍳‹z›€⍕:‹z›1+;␤3⍳5′-⊸€⍕␤′⊕3⍳\\€⍕␤4⍳4⍳*⊞⍕␤4⍳10+⇤Ṅ␤6⍳⊘⌿⍕' | gc)" \
  = "$(printf '0 1 4 9 16 \n0 1 3 6 10 \n4\n0 1 4 9 \n1 2 3 4 \n-5 -4 -3 \n1 2 3 \n0 1 4 9 \n16\n0 1 ')" ] \
  && [ "$(printf '%s' '5⍳²€⍕␤4⍳‹z›€⍕:‹z›1+;␤4⍳10+⇤Ṅ␤6⍳⊘⌿⍕' | gref)" = "$(printf '0 1 4 9 16 \n1 2 3 4 \n16\n0 1 ')" ] \
  && ok "S1 programs run (a forward long name quotes too); the oracle agrees" || no "S1 programs"
# The undefined-word line is the token's own, though S1 peeked past a newline.
[ "$(w13ae '1Ṅ
q
2Ṅ')" = "2 GOLF: undefined word q at line 2 | 2 GOLF: undefined word q at line 2" ] \
  && [ "$(w13ae '1Ṅ
‹qq›€
2Ṅ')" = "2 GOLF: undefined word ‹qq› at line 2 | 2 GOLF: undefined word ‹qq› at line 2" ] \
  && ok "S1's one-byte peek does not move an undefined word's line (golf2 and the oracle)" || no "S1 peek line: $(w13ae '1Ṅ
q
2Ṅ')"
# S2: a block is a :-word with no name — its bytes ARE `:x … ;′x`.
w13asame '5⍳⟦"*⟧€⍕' '5⍳:x"*;′x€⍕' && w13asame '⟦⟦1+⟧€⟧' ':x:y1+;′y€;′x' \
  && w13asame '5\blk"*\endblk' '5⟦"*⟧' \
  && ok "⟦ … ⟧ compiles to exactly :x … ;′x (nested too); \\blk / \\endblk spell it" || no "S2 bytes"
[ "$(printf '%s' '5⍳⟦"*⟧€⍕␤6⍳⟦2%⟧⌿⍕␤3⍳⟦⟦1+⟧€⟧⍎⍕␤⟦7Ṅ^8Ṅ⟧⍎9Ṅ␤⊡f⇒a 3⍳⟦^⟧€⍕ a;5fṄ␤:f ⟦⊡g⇒x x x*;⟧_ 5gṄ;f' | gc)" \
  = "$(printf '0 1 4 9 16 \n0 2 4 \n1 2 3 \n79\n0 1 2 5\n25')" ] \
  && [ "$(printf '%s' '5⍳⟦"*⟧€⍕␤3⍳⟦⟦1+⟧€⟧⍎⍕␤⟦7Ṅ^8Ṅ⟧⍎9Ṅ␤⊡f⇒a 3⍳⟦^⟧€⍕ a;5fṄ' | gref)" = "$(printf '0 1 4 9 16 \n1 2 3 \n79\n0 1 2 5')" ] \
  && ok "blocks run: as € ⌿ arguments, nested, ⍎, ^ returns from the block (also in a ⊡ word); the oracle agrees" || no "S2 programs"
w13abad=""
for w13ad in '⟧|⟧ outside a block' '[⟧]|⟧ outside a block' '{⟧}|⟧ outside a block' '⊚g ⟦1⟧;|⟦ inside a chain' \
             '⟦1⋄2⟧|⋄ outside [ ] or { }' '⊡f⇒a 3⍳⟦⇒a⟧€;|block uses local a' '⊡f⇒‹n› ⟦⟦⇒‹n›⟧⟧;|block uses local ‹n›' \
             '⊡f⟦⇒b⟧;|block uses local b' '⊡f⇒a ⟦⇡a⟧;|block uses local a' '⊡f⇒a ⟦⟦⇣a⟧⟧;|block uses local a' '⊡f⟦⇐z⟧⇒z;|block uses local z'; do
  [ "$(w13ae "${w13ad%%|*}")" = "2 GOLF: ${w13ad#*|} at line 1 | 2 GOLF: ${w13ad#*|} at line 1" ] || w13abad="$w13abad [${w13ad%%|*}: $(w13ae "${w13ad%%|*}")]"
done
[ -z "$w13abad" ] && [ "$(printf '%s' '⊡f⇒a ⟦⇡q←qṄ⟧⍎a;5fṄ' | gc)" = "15" ] \
  && ok "a stray ⟧, a ⟦ in a chain, ⋄ directly in a block, a write to a local (or a read of one not named yet) inside a ⟦ in a ⊡ word: exit 2, golf2 and the oracle alike (a variable is fine; W16-A: reads are)" \
  || no "S2 errors:$w13abad"
# S4: a bare local is ⇐x's bytes; it shadows a word only after it is named.
w13asame '⊡f⇒a⇒‹b›a ‹b›*a+;' '⊡f⇒a⇒‹b›⇐a⇐‹b›*⇐a+;' && ! w13asame ':a 1;⊡f a⇒a a;' ':a 1;⊡f⇐a⇒a a;' \
  && [ "$(printf '%s' '⊡f⇒n n"[_1^]1-f n*;5fṄ␤⊡‹g›⇒‹n›‹n›"[_0^]1-‹g›‹n›+;10‹g›Ṅ␤:a 100;⊡g a⇒a a+;7gṄ␤⊡h⇒c c 2*;21hṄ␤3⍳⟦1+⟧⊡k⇒f f€;k⍕' | gc)" \
     = "$(printf '120\n55\n107\n42\n1 2 3 ')" ] \
  && [ "$(printf '%s' '⊡f⇒n n"[_1^]1-f n*;5fṄ␤:a 100;⊡g a⇒a a+;7gṄ' | gref)" = "$(printf '120\n107')" ] \
  && ok "bare locals: ⇐x's bytes; a ⊡ word still recurses by name; a word named like a later local is called until ⇒ names it; the oracle agrees" \
  || no "S4"
# REFERENCE.md's "Adverbs, blocks and bare locals" examples print what they say.
w13abad=""; w13an=0
while IFS= read -r w13al; do
  w13ax=${w13al%%  ->*}; w13ax=${w13ax%"${w13ax##*[! ]}"}; w13aw=${w13al##*->  }; w13an=$((w13an+1))
  [ "$(printf '%s' "$w13ax" | gc 2>&1 | sed 's/ *$//')" = "$w13aw" ] || w13abad="$w13abad [$w13ax]"
done < <(sed -n '/^### Adverbs, blocks and bare locals$/,/^### /p' REFERENCE.md | grep -- '  ->  ')
[ -z "$w13abad" ] && [ "$w13an" -ge 13 ] && grep -q '^| `0xBB` | `⟦` | `\\blk` |' REFERENCE.md \
  && ok "REFERENCE.md's Adverbs, blocks and bare locals examples ($w13an) print what they say" || no "W13-A examples ($w13an):$w13abad"
# === W13-B ===
echo "W13-B: ʘ digraph prefix (‹_dgHH›), implicit output at the end of the program, bit atoms ♯ ⊣ ⊢ ⊥"
# S6: ʘB is the long name ‹_dgHH› everywhere a long name can stand.  ʘ+ ʘ-
# are W13-B's test digraphs (REGISTRY.md "Digraph page"), defined here only.
w13bd=':‹_dg2B›⊕;:‹_dg2D›⊖;'
[ "$(printf '%s' "$w13bd"'5ʘ+ʘ+ʘ-Ṅ ′ʘ+3\\⍎Ṅ ′ʘ+′‹_dg2B›≡Ṅ␤3⍳′ʘ+€⍕' | gc)" = "$(printf '64-1\n1 2 3 ')" ] \
  && ok "ʘ+ calls ‹_dg2B›: a call, ′ʘ+ quotes it (the long name's address), € takes it" || no "W13-B digraph call"
[ "$(printf '%s' "$w13bd"'⊚‹g›ʘ+ʘ+ʘ-ʘ-;5‹g›Ṅ_ ⊚ʘx ʘ+ʘ+;1ʘxṄ' | gc)" = "43" ] \
  && ok "ʘ in a chain: links (the fork for three), and ⊚ʘx names a chain" || no "W13-B digraph chain"
[ "$(printf '%s' 'ʘ+Ṅ:‹_dg2B›5;⊡ʘa⇒ʘb⇐ʘb⊗;4ʘaṄ 7→ʘv⇡ʘv←ʘvṄ←‹_dg76›Ṅ' | gc)" = "5888" ] \
  && ok "ʘ forward reference, ⊡ʘa header, ⇒ʘb/⇐ʘb locals, →ʘv ⇡ʘv ←ʘv the variable ‹_dg76›" || no "W13-B digraph prefixes"
w13bu=$(printf '1Ṅ\n2ʘ+' | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | "$TMP/golf2" 2>&1 >/dev/null; echo "rc=$?")
[ "$w13bu" = "$(printf 'GOLF: undefined word ‹_dg2B› at line 2\nrc=2')" ] \
  && [ "$(printf '%s' 'ʘ⍳' | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = "bd52" ] \
  && ok "an undefined ʘ+ is 'GOLF: undefined word ‹_dg2B› at line 2', exit 2; ʘ⍳ encodes to BD 52" || no "W13-B digraph undefined: $w13bu"
w13bo="$w13bd"'5ʘ+Ṅ⊚‹h›ʘ-ʘ-;9‹h›Ṅ ′ʘ-2\\⍎Ṅ ⊜ʘp‹x›;3ʘp‹_dg70-x›Ṅ'
[ "$(printf '%s' "$w13bo" | gref)" = "$(printf '%s' "$w13bo" | gc)" ] && [ "$(printf '%s' "$w13bo" | gc)" = "6713" ] \
  && ok "oracle: boot/golfref.py compiles ʘ the same (⊜ʘp too)" || no "W13-B digraph oracle"
[ "$(python3 tools/codepage.py reference | grep -c '^### Digraph page$')" = 1 ] \
  && python3 - <<'PY' && ok "codepage.py's Digraph page scans :‹_dgHH›… definitions (target, comment)" || no "W13-B digraph page"
import os, sys, tempfile; sys.path.insert(0, "tools"); import codepage
with tempfile.NamedTemporaryFile("w", suffix=".golfj", delete=False, encoding="utf-8") as f:
    f.write(":‹_dg2B›‹flush›;   # test plus\n:‹_dg2D›⊖;\n# :‹_dg41›‹no›;\n")
r = codepage.digraphs(f.name); os.unlink(f.name)
assert r == [(0x2B, "‹flush›", "test plus"), (0x2D, "(own body)", "")], r
assert codepage.digraph_glyph(0x2B) == "ʘ+" and codepage.digraph_glyph(0x52) == "ʘR"
PY
# S3: implicit output — exactly one value left at the end is printed; since
# W15 the top of two or more is printed too when nothing has been written.
[ "$(printf '%s' '5⍳' | gc)" = "0 1 2 3 4 " ] && [ "$(printf '%s' '2 3*' | gc)" = "6" ] \
  && [ "$(printf '%s' '1 2' | gc)" = 2 ] && [ "$(printf '%s' '' | gc | wc -c)" = 0 ] \
  && [ "$(printf '%s' '5 0.' | gc | wc -c)" = 0 ] && [ "$(printf '%s' '0 1-' | gc)" = "-1" ] \
  && [ "$(printf '%s' '7Ṅ“ “🗲8' | gc)" = "7 8" ] && [ "$(printf '%s' '3⍳′⍳€' | gc)" = "[] [0] [0 1] " ] \
  && [ "$(printf '%s' ':f5;f' | gc)" = "5" ] && [ "$(printf '%s' '1 2 9Ṅ' | gc)" = "9" ] \
  && ok "implicit output: one int via Ṅ, one list via ⍕ (nested too), the top of 2+ only when nothing was written, none for 0 values or after ." || no "W13-B implicit output"
[ "$(printf '%s' '7' | python3 tools/codepage.py encode | "$TMP/golf2" > "$TMP/p" 2>/dev/null && chmod +x "$TMP/p" && "$TMP/p" | wc -c)" = 0 ] \
  && [ "$(printf '%s' '5 0“m“⊃‹assert›' | gc 2>&1; echo " rc=$?")" = "$(printf 'FAIL: m\n5 rc=1')" ] \
  && ok "no prelude (bare golf2): nothing printed; after a failed ‹assert› the value prints, then exit 1" || no "W13-B implicit output bare/assert"
[ "$(printf '%s' '4⍳"+' | gref)" = "$(printf '%s' '4⍳"+' | gc)" ] && [ "$(printf '%s' '4⍳"+' | gc)" = "0 2 4 6 " ] \
  && [ "$(python3 -c 'import sys; sys.path.insert(0,"tools"); import mkblob2; print(hex(mkblob2.END_HOOK), mkblob2.AUTOEXIT2[:8].hex())')" = "0x4f09a0 488b0425a0094f00" ] \
  && ok "oracle agrees; the end hook is cell 0x4F09A0, called first by the end-of-program exit (record 5)" || no "W13-B implicit output oracle"
# Bit atoms on ints (W16: on a list they map, like ± ⊕; until W16 they were
# raw there, like ~ $ | = > ≪ ≫).
[ "$(printf '%s' '0♯Ṅ32)7♯Ṅ32)0 1-♯Ṅ32)1 63≪♯Ṅ␤0⊣Ṅ32)1⊣Ṅ32)40⊣Ṅ32)1 63≪⊣Ṅ␤0⊢Ṅ32)1⊢Ṅ32)0 1-⊢Ṅ32)255⊢Ṅ␤0⊥Ṅ32)12⊥Ṅ32)0 1-⊥Ṅ32)1 63≪⊥1 63≪≡Ṅ␤5⍳⊥⍕' | gc)" \
    = "$(printf '0 3 64 1\n64 0 3 63\n64 63 0 56\n0 4 1 -1\n0 1 2 1 4 ')" ] \
  && ok "♯ popcount, ⊣ trailing zeros (64 for 0), ⊢ leading zeros (64 for 0), ⊥ lowest set bit; on a list they map (W16)" || no "W13-B bit atoms"
w13bb='12345♯Ṅ12345⊣Ṅ12345⊢Ṅ12345⊥Ṅ'
[ "$(printf '%s' "$w13bb" | gref)" = "$(printf '%s' "$w13bb" | gc)" ] && [ "$(printf '%s' "$w13bb" | gc)" = "60501" ] \
  && [ "$(printf '%s' '\pcnt\ctz\clz\lsb\dig' | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = "aaabacadbd" ] \
  && ok "oracle: the bit atoms compile the same; \\pcnt \\ctz \\clz \\lsb \\dig encode to AA AB AC AD BD" || no "W13-B bit atoms oracle"

# === W14-A ===
# ⌁ is the six-argument syscall.  mmap(0, 4096, PROT_READ|WRITE, MAP_PRIVATE|
# ANONYMOUS, -1, 0) puts its flags in r10 and fd in r8, which ⎈ never sets, so
# a page that comes back writable proves all six registers arrive.
echo "W14-A: ⌁ six-argument syscall"
w14a='1“hi“4+2 0 0 0 1⌁_0 4096 3 34 0 1- 0 9⌁"42\\⊛⊙Ṅ'
[ "$(printf '%s' "$w14a" | gc)" = "hi42" ] && [ "$(printf '%s' "$w14a" | gref)" = "hi42" ] \
  && [ "$(printf '%s' '\scall' | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = "ae" ] \
  && ok "⌁: write(2) and an anonymous mmap(2) (flags in r10, fd in r8) through six registers; oracle agrees; \\scall encodes to AE" || no "W14-A ⌁ six-argument syscall"

# === W14-B ===
# Processes: ‹spawn› ‹wait› ‹waitr› ‹run› ‹capture› ‹capturet› ‹exec› ‹pipe›
# ‹kill› ‹signame›.  w14b compiles $1 (whole prelude) and runs it inside
# $TMP/w14b with the further arguments, printing `rc=N <stdout>|<stderr>`;
# w14bx runs the last one again, under a command prefix (env …).  Python's
# subprocess / signal modules are the oracle for statuses, signal names,
# captured bytes and errnos.
echo "W14-B: processes — ‹spawn› ‹wait› ‹waitr› ‹run› ‹capture› ‹capturet› ‹exec› ‹pipe› ‹kill› ‹signame›"
mkdir -p "$TMP/w14b"
w14b(){ printf '%s' "$1" | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$TMP/w14b/p" 2>/dev/null \
          && chmod +x "$TMP/w14b/p" && shift && (cd "$TMP/w14b" && ./p "$@" > p.out 2> p.err; echo "rc=$? $(cat p.out)|$(cat p.err)"); }
w14bx(){ (cd "$TMP/w14b" && "$@" ./p > p.out 2> p.err; echo "rc=$? $(cat p.out)|$(cat p.err)"); }
w14bl=':‹l2›2⍳\\1\\⍈\\0\\⍈;:‹l3›3⍳\\2\\⍈\\1\\⍈\\0\\⍈;:‹sh›“sh“⊃\\“-c“⊃\\‹l3›;'
# ‹run›: exit codes, and minus the signal for a killed child.
[ "$(w14b "$w14bl"':‹r›‹sh›‹run›Ṅ␤;“exit 0“⊃‹r›“exit 7“⊃‹r›“exit 255“⊃‹r›“kill -SEGV $$“⊃‹r›“kill -KILL $$“⊃‹r›“kill -TERM $$“⊃‹r›“true“⊃1⍳\\0\\⍈‹run›Ṅ')" \
    = "rc=0 $(python3 -c '
import subprocess
for c in ["exit 0", "exit 7", "exit 255", "kill -SEGV $$", "kill -KILL $$", "kill -TERM $$"]:
    print(subprocess.run(["sh", "-c", c]).returncode)
print(subprocess.run(["true"]).returncode, end="")')|" ] \
  && ok "‹run›: exit codes 0 7 255 and -11 -9 -15 for signals, as Python's subprocess; argv[0] found on \$PATH" || no "W14-B run statuses"
# ‹capture›: stdin in, stdout and stderr out, the status; 0 is /dev/null.
[ "$(w14b "$w14bl"'“echo out; echo err >&2; tr a-z A-Z; exit 3“⊃‹sh›“hello“⊃‹capture›Ṅ␤\\⊐“|“🗲⊐“|“🗲“cat; echo x“⊃‹sh›0‹capture›Ṅ\\⊐⊐')" \
    = "rc=0 $(python3 -c '
import subprocess
r = subprocess.run(["sh", "-c", "echo out; echo err >&2; tr a-z A-Z; exit 3"], input=b"hello", capture_output=True)
print(r.returncode); print(r.stdout.decode(), end="|"); print(r.stderr.decode(), end="|")
r = subprocess.run(["sh", "-c", "cat; echo x"], stdin=subprocess.DEVNULL, capture_output=True)
print(r.returncode, r.stdout.decode(), r.stderr.decode(), sep="", end="")')|" ] \
  && ok "‹capture›: input on stdin, stdout and stderr as code lists, the status; input 0 is /dev/null (Python oracle)" || no "W14-B capture"
# No deadlock at any size: 1 MB through cat both ways, 2 MB of stderr then
# 3 MB of stdout, and 1 MB offered to a child that never reads it (no SIGPIPE).
[ "$(w14b "$w14bl"':‹m›251%;“cat“⊃1⍳\\0\\⍈1000000⍳′‹m›€"→‹i›‹capture›Ṅ32)≢Ṅ32)"≢Ṅ32)←‹i›≣Ṅ␤“head -c 2000000 /dev/zero >&2; head -c 3000000 /dev/zero“⊃‹sh›0‹capture›Ṅ32)≢Ṅ32)"≢Ṅ32)∑Ṅ␤“true“⊃1⍳\\0\\⍈1000000⍳‹capture›Ṅ≢Ṅ≢Ṅ')" \
    = "rc=0 0 0 1000000 -1
0 2000000 3000000 0
000|" ] && ok "‹capture›: 1 MB in and out of cat byte for byte, 2 MB stderr + 3 MB stdout, 1 MB to a child that never reads" || no "W14-B capture sizes"
# ‹capturet›: SIGKILL at the limit, status -256, the output that came; a run
# that finishes in time is unchanged; a child that closes its pipes and
# lingers is killed too.
w14bt0=$(date +%s%N)
[ "$(w14b "$w14bl"'“echo before; sleep 5; echo after“⊃‹sh›0 300‹capturet›Ṅ32)≢Ṅ32)⊐“exec >&- 2>&-; sleep 5“⊃‹sh›0 300‹capturet›Ṅ32)≢Ṅ32)≢Ṅ␤“echo hi; exit 4“⊃‹sh›0 5000‹capturet›Ṅ32)≢Ṅ32)⊐')" = "rc=0 -256 0 before
-256 0 0
4 0 hi|" ] && [ $(( ($(date +%s%N) - w14bt0) / 1000000 )) -lt 4000 ] \
  && ok "‹capturet›: a 300 ms limit kills (status -256, output so far kept), also after the pipes close; in time, the plain status" || no "W14-B capturet"
# A program that cannot run is an error in the parent, with the errno the
# child's execve got (Python's OSError agrees), catchable; nothing leaks.
w14bpy='
import errno, os, subprocess
for a in ["nosuchprog_w14b", "/etc", "./noexec"]:
    try: subprocess.run([a])
    except OSError as e: print("cannot run %s (%s)" % (a, errno.errorcode[e.errno]))'
: > "$TMP/w14b/noexec"
[ "$(w14b ':‹t›1⍳\\0\\⍈′‹run›‹catch›⊐␤_;“nosuchprog_w14b“⊃‹t›“/etc“⊃‹t›“./noexec“⊃‹t›')" = "rc=0 $(cd "$TMP/w14b" && python3 -c "$w14bpy")|" ] && [ "$(w14b '“nosuchprog_w14b“⊃1⍳\\0\\⍈“in“⊃‹capture›')" = "rc=1 |GOLF: cannot run nosuchprog_w14b (ENOENT)" ] \
  && [ "$(w14b '0⍳0‹spawn›')" = "rc=1 |GOLF: cannot run an empty argv" ] \
  && [ "$(w14b '“true“⊃1⍳\\0\\⍈2⍳′‹spawn›‹catch›⊐__7Ṅ')" = "rc=0 io is not 0 or [in out err]7|" ] \
  && [ "$(w14b ':‹f›“nope“⊃1⍳\\0\\⍈“in“⊃‹capture›;0→‹k›{′‹f›‹catch›_⇡‹k›←‹k›400≡1﹢}‹pipe›ṄṄ')" = "rc=0 43|" ] \
  && ok "cannot run: ENOENT, EACCES (a directory, a file without x), an empty argv; ‹capture› closes its pipes on a failed spawn" || no "W14-B cannot run"
# The search on $PATH: like execvp, an empty entry is ".", EACCES wins over
# ENOENT unless a later entry runs; no PATH at all is /bin:/usr/bin.
mkdir -p "$TMP/w14b/d1"; cp /bin/echo "$TMP/w14b/d1/myecho"; : > "$TMP/w14b/myecho"
[ "$(w14b '“myecho“⊃“ran“⊃2⍳\\1\\⍈\\0\\⍈′‹run›‹catch›"[_Ṅ⋄⊐_]')" != "" ] \
  && [ "$(w14bx env PATH=/nonexist::d1)" = "rc=0 ran
0|" ] && [ "$(w14bx env PATH=.:d1)" = "rc=0 ran
0|" ] && [ "$(w14bx env PATH=.:/nonexist)" = "rc=0 cannot run myecho (EACCES)|" ] \
  && [ "$(w14bx env PATH=/nonexist)" = "rc=0 cannot run myecho (ENOENT)|" ] \
  && [ "$(w14b '“sh“⊃“-c“⊃“echo ok“⊃3⍳\\2\\⍈\\1\\⍈\\0\\⍈‹run›Ṅ'; w14bx env -i)" = "rc=0 ok
0|
rc=0 ok
0|" ] && ok "\$PATH: an empty entry is ., EACCES then a later hit runs, EACCES / ENOENT reported as execvp; no PATH: /bin:/usr/bin" || no "W14-B PATH search"
# ‹spawn› with io: a ‹pipe›, fds in any order, -1 inherits; a bad fd is the
# child's EBADF, reported by the parent.  ‹flush› before the fork: buffered
# output is neither lost nor doubled.
[ "$(w14b "$w14bl"'‹pipe›→‹w›→‹r›“echo“⊃“piped“⊃‹l2›0 1-←‹w›0 1-‹l3›‹spawn›‹wait›Ṅ←‹w›‹close›←‹r›100‹fread›⊐←‹r›‹close›“echo to1; echo to2 >&2“⊃‹sh›0 1- 2 1‹l3›‹spawn›‹wait›Ṅ␤5Ṅ“true“⊃1⍳\\0\\⍈99 0 1-"‹l3›‹spawn›')" = "rc=1 0piped
to2
0
5|to1
GOLF: cannot run true (EBADF)" ] \
  && [ "$(w14b "$w14bl"'5Ṅ“echo“⊃“x“⊃‹l2›‹run›_6Ṅ')" = "rc=0 5x
6|" ] && ok "‹spawn› io: a ‹pipe› as stdout, [-1 2 1] swaps stdout and stderr, fd 99 is EBADF; output flushed once before the fork" || no "W14-B spawn io"
# ‹kill› ‹wait› ‹waitr›: SIGTERM shows as -15; ESRCH and ECHILD throw;
# ‹waitr›'s peak RSS sees a 50 MB child.
[ "$(w14b '“sleep“⊃“10“⊃2⍳\\1\\⍈\\0\\⍈0‹spawn›"15‹kill›‹wait›Ṅ␤:‹k›99999999 9‹kill›;′‹k›‹catch›⊐␤:‹w›1‹wait›;′‹w›‹catch›⊐␤“python3“⊃“-c“⊃“x = bytearray(50000000)“⊃3⍳\\2\\⍈\\1\\⍈\\0\\⍈0‹spawn›‹waitr›50000≻1﹢Ṅ32)Ṅ')" = "rc=0 -15
cannot kill pid 99999999 (ESRCH)
cannot wait for pid 1 (ECHILD)
0 0|" ] && ok "‹kill› then ‹wait›: -15; ‹kill› ESRCH and ‹wait› ECHILD throw; ‹waitr› reports a 50 MB child's peak RSS (> 50000 KB)" || no "W14-B kill wait waitr"
# ‹exec›: replaces the process after flushing; a failure throws.
[ "$(w14b '5Ṅ“echo“⊃“x“⊃2⍳\\1\\⍈\\0\\⍈‹exec›6Ṅ')" = "rc=0 5x|" ] \
  && [ "$(w14b '7Ṅ“nosuchprog_w14b“⊃1⍳\\0\\⍈‹exec›')" = "rc=1 7|GOLF: cannot run nosuchprog_w14b (ENOENT)" ] \
  && ok "‹exec›: buffered output first, then the new program; a missing program throws" || no "W14-B exec"
# ‹signame›: Python's signal.Signals names for 1..31, “signal n“ otherwise.
[ "$(w14b '0 1-34⍳1-′‹signame›€′⊐€_')" = "rc=0 $(python3 -c '
import signal
def nm(n):
    try: return signal.Signals(n).name
    except ValueError: return "signal %d" % n
print("".join(nm(n) for n in range(-1, 33)), end="")')|" ] \
  && ok "‹signame›: SIGHUP … SIGSYS for 1..31 as Python's signal module; signal -1, 0, 32 otherwise" || no "W14-B signame"
# Oracle parity: boot/golfref.py compiles the process words the same.
w14bo="$w14bl"'“echo a; echo b >&2; exit 5“⊃‹sh›“z“⊃‹capture›Ṅ⊐⊐11‹signame›⊐'
[ "$(printf '%s' "$w14bo" | gref)" = "$(printf '%s' "$w14bo" | gc)" ] && [ "$(printf '%s' "$w14bo" | gc)" = "$(printf '5b\na\nSIGSEGV')" ] \
  && ok "oracle: golfref.py and golf2 agree on ‹capture› and ‹signame›" || no "W14-B oracle"
# The demo: bench/leetcode/rss.golfj is rss.py in Golf.  The child sees the
# input file on stdin (its stderr is inherited) and its peak RSS is printed.
# Python's RUSAGE_CHILDREN also counts the forked Python before the exec
# (about 13 MB), so the numbers are compared on a child bigger than that.
tools/golfc -j bench/leetcode/rss.golfj "$TMP/w14b/rss" 2>/dev/null
w14brg=$("$TMP/w14b/rss" bench/leetcode/rss.py sh -c 'wc -c >&2; echo dropped' 2>&1)
w14brp=$(python3 bench/leetcode/rss.py bench/leetcode/rss.py sh -c 'wc -c >&2; echo dropped' 2>&1)
w14bg=$("$TMP/w14b/rss" /dev/null python3 -c 'x = bytearray(80000000)')
w14bp=$(python3 bench/leetcode/rss.py /dev/null python3 -c 'x = bytearray(80000000)')
[ "$(printf '%s' "$w14brg" | head -1)" = "$(printf '%s' "$w14brp" | head -1)" ] && [ "$(printf '%s\n' "$w14brg" | wc -l)" = 2 ] \
  && [ "$w14bg" -gt 80000 ] && [ $(( (w14bg - w14bp) * (w14bg - w14bp) * 400 )) -lt $(( w14bp * w14bp )) ] \
  && ok "bench/leetcode/rss.golfj: same stdin and output as rss.py; an 80 MB child's peak RSS within 5% ($w14bg vs $w14bp KB)" || no "W14-B rss.golfj ($w14bg vs $w14bp)"

# REFERENCE.md's Processes examples print what the doc says (stderr merged).
w14bbad=""
while IFS= read -r w14bdl; do
  w14bdp=${w14bdl%%  ->*}; w14bdp=${w14bdp%"${w14bdp##*[! ]}"}; w14bdw=${w14bdl##*->  }
  [ "$(printf '%s' "$w14bdp" | gc 2>&1)" = "$w14bdw" ] || w14bbad="$w14bbad [$w14bdp]"
done < <(sed -n '/^### Processes (W14-B)$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w14bbad" ] && [ "$(sed -n '/^### Processes (W14-B)$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 8 ] \
  && ok "REFERENCE.md's Processes examples print what they say" || no "REFERENCE Processes examples:$w14bbad"
# === W14-D ===
echo "W14-D: ‹getenv› ‹environ› ‹isatty› ‹getpid› ‹exit› ‹eputs› ‹now› ‹walltime› ‹sleep› ‹rusage›; tools/golfrun"
# w14dc SRC: compile SRC (full prelude) to $TMP/w14d without running it, so a
# case can run it under env -i, in the background, under a pty or strace.
w14dc(){ printf '%s' "$1" | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$TMP/w14d" 2>/dev/null \
           && chmod +x "$TMP/w14d"; }
w14dc '“A“⊃‹getenv›Ṅ⊐␤“B“⊃‹getenv›Ṅ≢Ṅ␤“C“⊃‹getenv›Ṅ≢Ṅ␤“AB“⊃‹getenv›Ṅ⊐␤“A“⊃‹getenv›Ṅ⊐␤““⊃‹getenv›Ṅ≢Ṅ␤“ABC“⊃‹getenv›Ṅ≢Ṅ␤“X“⊃‹getenv›Ṅ⊐'
[ "$(env -i A=1 B= AB=x=y X=$'caf\xc3\xa9' "$TMP/w14d")" = "$(printf '01\n00\n10\n0x=y\n01\n10\n10\n0caf\xc3\xa9')" ] \
  && ok "‹getenv›: set (0 value), empty value (0, empty), unset/prefix/longer/empty name (1, empty), a value holding = and UTF-8 bytes" || no "W14-D getenv"
w14dc '‹args›0⊇‹getenv›Ṅ⊐'
[ "$("$TMP/w14d" HOME)" = "0$(python3 -c 'import os; print(os.environ["HOME"])')" ] \
  && [ "$(env -i "$TMP/w14d" PATH)" = 1 ] \
  && ok "‹getenv› HOME agrees with Python's os.environ; an empty environment has nothing" || no "W14-D getenv oracle"
w14dc ':‹l›⊐␤0;‹environ›"≢Ṅ␤′‹l›€_'
[ "$(env -i Z=1 A=2 EMPTY= "$TMP/w14d" | tr '\n' ' ')" = "3 Z=1 A=2 EMPTY= " ] && [ "$(env -i "$TMP/w14d")" = 0 ] \
  && ok "‹environ›: every entry as KEY=VALUE in envp order (not sorted); an empty environment gives the empty list" || no "W14-D environ"
w14dc ':‹l›⊐␤0;‹environ›′‹l›€_'
[ "$("$TMP/w14d" | grep -v '^_=' | sort)" = "$(env | grep -v '^_=' | sort)" ] \
  && ok "‹environ› holds what env(1) prints (the whole inherited environment)" || no "W14-D environ oracle"
w14dc '0‹isatty›Ṅ1‹isatty›Ṅ2‹isatty›Ṅ99‹isatty›Ṅ0 1-‹isatty›Ṅ'
[ "$("$TMP/w14d" < /dev/null 2>/dev/null | cat)" = "11111" ] \
  && [ "$(python3 -c 'import pty,sys; pty.spawn(sys.argv[1:])' "$TMP/w14d" < /dev/null 2>/dev/null | tr -d '\r')" = "00011" ] \
  && ok "‹isatty›: 1 for /dev/null and a pipe, 0 for a pty (python3 pty.spawn), 1 for a closed or negative fd" || no "W14-D isatty"
w14dc '‹getpid›Ṅ'
"$TMP/w14d" > "$TMP/w14dpid" & w14dp=$!; wait "$w14dp"
[ "$(cat "$TMP/w14dpid")" = "$w14dp" ] && ok "‹getpid› is the pid the shell started (\$!)" || no "W14-D getpid"
[ "$(printf '%s' '7Ṅ3‹exit›8Ṅ' | gc; echo " rc=$?")" = "7 rc=3" ] \
  && [ "$(printf '%s' '5 0‹exit›' | gc; echo "rc=$?")" = "rc=0" ] \
  && [ "$(printf '%s' ':‹q›9‹exit›;1 2‹q›' | gc; echo "rc=$?")" = "rc=9" ] \
  && [ "$(printf '%s' '1“m“⊃‹assert›0‹exit›' | gc; echo "rc=$?")" = "$(printf 'FAIL: m\nrc=1')" ] \
  && [ "$(printf '%s' '1“m“⊃‹assert›4‹exit›' | gc; echo "rc=$?")" = "$(printf 'FAIL: m\nrc=4')" ] \
  && ok "‹exit›: buffered output first, the status kept, no implicit output, from inside a word; a failed ‹assert› turns 0 into 1" || no "W14-D exit"
[ "$(printf '%s' '1Ṅ“err“⊃‹eputs›2Ṅ' | gc 2>&1)" = "1err2" ] && [ "$(printf '%s' '1Ṅ“err“⊃‹eputs›2Ṅ' | gc 2>/dev/null)" = "12" ] \
  && [ "$(printf '%s' '““⊃‹eputs›0⍳‹eputs›5Ṅ' | gc 2>&1)" = "5" ] \
  && ok "‹eputs›: the list goes to fd 2 only, after what stdout had buffered (order kept); an empty list writes nothing" || no "W14-D eputs"
w14dc '‹now›Ṅ␤‹walltime›Ṅ'
w14da=$(python3 -c 'import time; print(time.clock_gettime_ns(time.CLOCK_MONOTONIC), time.time_ns())')
w14do=$("$TMP/w14d" | tr '\n' ' ')
w14db=$(python3 -c 'import time; print(time.clock_gettime_ns(time.CLOCK_MONOTONIC), time.time_ns())')
python3 - "$w14da" "$w14do" "$w14db" <<'PY' && ok "‹now› and ‹walltime› fall between Python's CLOCK_MONOTONIC / time_ns read before and after the run" || no "W14-D now/walltime: $w14da | $w14do | $w14db"
import sys
a, o, b = (list(map(int, s.split())) for s in sys.argv[1:])
assert a[0] <= o[0] <= b[0] and a[1] <= o[1] <= b[1], (a, o, b)
PY
[ "$(printf '%s' '‹now›‹now›≻Ṅ‹now›‹now›-0≻Ṅ' | gc)" = "00" ] && ok "‹now› never goes backwards" || no "W14-D now monotonic"
w14dc '‹args›0⊇‹num›‹now›&‹sleep›‹now›\\-1000000/\\-Ṅ'
w14ds=$("$TMP/w14d" 250); w14dz=$("$TMP/w14d" 0); w14dn=$("$TMP/w14d" -40)
[ "$w14ds" -ge 0 ] && [ "$w14ds" -lt 2000 ] && [ "$w14dz" -ge 0 ] && [ "$w14dz" -lt 500 ] && [ "$w14dn" -ge 40 ] && [ "$w14dn" -lt 540 ] \
  && ok "‹sleep› 250 lasts at least 250 ms on ‹now› (and not seconds more); 0 and a negative ms return at once" || no "W14-D sleep: $w14ds $w14dz $w14dn"
if command -v strace > /dev/null && strace -o /dev/null true 2>/dev/null; then
  w14de=$(strace -o "$TMP/w14dst" -e trace=clock_nanosleep -e inject=clock_nanosleep:error=EINTR:when=1 "$TMP/w14d" 120)
  [ "$w14de" -ge 0 ] && [ "$(grep -c 'tv_sec=0, tv_nsec=120000000' "$TMP/w14dst")" = 2 ] && grep -q 'EINTR.*INJECTED' "$TMP/w14dst" \
    && ok "‹sleep› restarts after EINTR (strace injects one) with the time left" || no "W14-D sleep EINTR: $w14de $(cat "$TMP/w14dst")"
else
  ok "‹sleep› EINTR restart (skipped: strace cannot run here)"
fi
w14dc '0‹rusage›"≢Ṅ“ “🗲⍕0 1-‹rusage›⍕“/proc/self/status“⊃‹readfile›10‹split›′‹h›⌿0⊇6↓‹num›Ṅ:‹h›“VmHWM:“⊃‹startswith›;'
python3 - "$("$TMP/w14d")" <<'PY' && ok "‹rusage›: [user µs, system µs, maxrss KB] for self, maxrss at least /proc/self/status VmHWM, children all 0 before any child" || no "W14-D rusage: $("$TMP/w14d")"
import sys
v = list(map(int, sys.argv[1].split()))
assert v[0] == 3 and v[1] >= 0 and v[2] >= 0 and v[3] > 0 and v[4:7] == [0, 0, 0], v
assert v[3] >= v[7] > 0, v      # maxrss survives exec (the shell's RSS), so >= VmHWM, in KB
PY
[ "$(printf '%s' '0→‹i›{⇡‹i›←‹i›30000000≡}0‹rusage›0⊇0≻Ṅ1‹rusage›≢Ṅ' | gc)" = "-13" ] \
  && ok "‹rusage›: user time grows with a busy loop; who 1 (this thread) works too" || no "W14-D rusage busy"
[ "$(printf '%s' ':‹b›5‹rusage›;′‹b›‹catch›⊐“ “🗲5179712⊙Ṅ' | gc)" = "cannot getrusage (EINVAL) 22" ] \
  && [ "$(printf '%s' '7‹rusage›' | gc 2>&1; echo "rc=$?")" = "$(printf 'GOLF: cannot getrusage (EINVAL)\nrc=1')" ] \
  && ok "‹rusage› with a bad who: 'cannot getrusage (EINVAL)' (catchable; errno 22 in 5179712), exit 1 uncaught" || no "W14-D rusage EINVAL"
[ "$(printf '%s' '“HOME“⊃‹getenv›__‹now›_‹walltime›_‹getpid›_‹environ›_0‹isatty›_0‹rusage›_0‹sleep›““⊃‹eputs›“x“⊃⊐' | gcp)" = x ] \
  && [ "$(printf '%s' '“HOME“⊃‹getenv›__‹now›_‹walltime›_‹getpid›_‹environ›_0‹isatty›_0‹rusage›_0‹sleep›““⊃‹eputs›“x“⊃⊐' | grefp)" = x ] \
  && ok "pruned golfc keeps what the W14-D words reach; the oracle (boot/golfref.py) compiles them the same" || no "W14-D pruned / oracle"
# REFERENCE.md's "Environment and time (W14-D)" examples print what they say.
w14dbad=""
while IFS= read -r w14dl; do
  w14dp=${w14dl%%  ->*}; w14dp=${w14dp%"${w14dp##*[! ]}"}; w14dw=${w14dl##*->  }
  [ "$(printf '%s' "$w14dp" | gc 2>&1)" = "$w14dw" ] || w14dbad="$w14dbad [$w14dp]"
done < <(sed -n '/^### Environment and time (W14-D)$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w14dbad" ] && [ "$(sed -n '/^### Environment and time (W14-D)$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 10 ] \
  && ok "REFERENCE.md's Environment and time examples print what they say" || no "REFERENCE W14-D examples:$w14dbad"
# tools/golfrun: compile into build/golfrun/<key>, then exec with the args.
w14dg="$TMP/w14dg"; mkdir -p "$w14dg"
printf '#!%s\n⎘“%s/i1.golfj“ ‹args›′⊐€_ ‹readall›≢Ṅ 3‹f›Ṅ 5‹exit›\n' "$EXP/tools/golfrun" "$w14dg" > "$w14dg/s.golfj"
printf '\\import\\str%s/i2.golfj\\str :‹f›‹g›;\n' "$w14dg" > "$w14dg/i1.golfj"
printf ':‹g›10*;\n' > "$w14dg/i2.golfj"; chmod +x "$w14dg/s.golfj"
w14dn0=$(ls build/golfrun 2>/dev/null | wc -l)
w14d1=$(printf 'abc' | "$w14dg/s.golfj" x y; echo " rc=$?")
w14dn1=$(ls build/golfrun | wc -l)
w14d2=$(printf 'abc' | "$w14dg/s.golfj" x y; echo " rc=$?")
w14dn2=$(ls build/golfrun | wc -l)
[ "$w14d1" = "xy330 rc=5" ] && [ "$w14d2" = "$w14d1" ] && [ "$w14dn1" -le $((w14dn0+1)) ] && [ "$w14dn2" = "$w14dn1" ] \
  && ok "golfrun: a #! script runs with its args and stdin, keeps its exit status; the second run hits the cache" || no "W14-D golfrun: $w14d1 | $w14d2 | $w14dn0 $w14dn1 $w14dn2"
printf ':‹g›100*;\n' > "$w14dg/i2.golfj"
[ "$(tools/golfrun "$w14dg/s.golfj" < /dev/null; echo " rc=$?")" = "0300 rc=5" ] \
  && ok "golfrun: editing a nested include (\\import\\str…, recursively) recompiles" || no "W14-D golfrun include key"
printf '5N' > "$w14dg/r.g2"; printf '3‹nope›' > "$w14dg/bad.golfj"
[ "$(tools/golfrun "$w14dg/r.g2"; echo " rc=$?")" = "5 rc=0" ] \
  && [ "$(tools/golfrun "$w14dg/bad.golfj" 2>&1; echo "rc=$?")" = "$(printf 'GOLF: undefined word ‹nope› at line 1\nrc=2')" ] \
  && [ "$(tools/golfrun "$w14dg/none.golfj" 2>&1 >/dev/null | head -c 22; tools/golfrun "$w14dg/none.golfj" 2>/dev/null; echo " rc=$?")" = "golfrun: no such progr rc=2" ] \
  && [ -z "$(ls -A build/golfrun | grep '^\.tmp')" ] \
  && ok "golfrun: a raw program; a compile error is golfc's (exit 2, nothing cached); a missing file is exit 2" || no "W14-D golfrun raw/errors"
[ "$(env -i Z=1 A=2 PATH="$EXP/tools:/usr/bin:/bin" examples/scripts/printenv.golfj | grep -v '^_=\|^PWD=\|^SHLVL=' | tr '\n' ' ')" = "Z=1 A=2 PATH=$EXP/tools:/usr/bin:/bin " ] \
  && [ "$(env -i Z=1 PATH="$EXP/tools:/usr/bin:/bin" examples/scripts/printenv.golfj Z NO; echo "rc=$?")" = "$(printf '1\nrc=1')" ] \
  && [ "$(PATH="$EXP/tools:$PATH" examples/scripts/stopwatch.golfj 30 | sed 's/[0-9][0-9]*/N/g' | tr '\n' ' ')" = "slept N ms (asked N) user N us, system N us, maxrss N KB " ] \
  && [ "$(env -u HOME PATH="$EXP/tools:$PATH" examples/scripts/procinfo.golfj 2>&1 >/dev/null; echo "rc=$?")" = "$(printf 'procinfo: HOME is not set\nrc=1')" ] \
  && ok "examples/scripts: printenv (all, or named, status 1 if unset), stopwatch, procinfo run through #!/usr/bin/env golfrun" || no "W14-D example scripts"
# === W14-E ===
echo "W14-E: filesystem — ‹stat› ‹lstat› ‹exists› ‹isfile› ‹isdir› ‹samefile› ‹mkdir› ‹makedirs› ‹unlink› ‹rmdir› ‹rename› ‹listdir› ‹rmtree› ‹mkdtemp› ‹getcwd› ‹chdir› ‹pathjoin› ‹dirname› ‹basename›"
# w14e PROG [ARGS…] compiles PROG (whole prelude, golf2) and runs it inside
# $TMP/w14e/d with ARGS, printing `rc=<status> <stdout>|<stderr>`.  Python's
# os / os.path, run on the same paths, is the oracle throughout.
mkdir -p "$TMP/w14e/d"
w14e(){ printf '%s' "$1" | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$TMP/w14e/p" 2>/dev/null \
          && chmod +x "$TMP/w14e/p" && shift && (cd "$TMP/w14e/d" && "$TMP/w14e/p" "$@" > ../out 2> ../err; echo "rc=$? $(cat ../out)|$(cat ../err)"); }
# Path words on the awkward cases (trailing slashes, '/', '', '.', runs of '/').
w14ep=('' / . .. a a/ a/b a/b/ /a /a/ /a/b //a /// a//b a/b// a/./b .hidden ../x x/..)
w14epr=':‹l›"‹dirname›⊐“|“🗲‹basename›⊐␤0;‹args›′‹l›€_'
w14epw=$(python3 -c 'import os.path,sys
for p in sys.argv[1:]: print(os.path.dirname(p) + "|" + os.path.basename(p))' "${w14ep[@]}")
[ "$(w14e "$w14epr" "${w14ep[@]}")" = "rc=0 $w14epw|" ] \
  && [ "$(printf '%s' "$w14epr" | python3 tools/codepage.py encode | cat <(python3 tools/codepage.py encode < lib/prelude.golfj) - \
       | python3 boot/golfref.py > "$TMP/w14e/o" 2>/dev/null && chmod +x "$TMP/w14e/o" && "$TMP/w14e/o" "${w14ep[@]}")" = "$w14epw" ] \
  && ok "‹dirname› ‹basename› agree with os.path on ${#w14ep[@]} paths ('', '/', '.', trailing and doubled slashes); the oracle compiler agrees" \
  || no "W14-E dirname/basename: $(w14e "$w14epr" "${w14ep[@]}" | tr '\n' '~')"
w14ej=()
for a in '' / a a/ /a //a a/b .; do for b in '' / b b/ /b ./b ..; do w14ej+=("$a" "$b"); done; done
w14ejw=$(python3 -c 'import os.path,sys
a = sys.argv[1:]
for i in range(0, len(a), 2): print(os.path.join(a[i], a[i+1]))' "${w14ej[@]}")
[ "$(w14e '‹args›→‹v›0→‹i›{←‹i›←‹v›≢<1+⋄←‹v›←‹i›⊇←‹v›←‹i›1+⊇‹pathjoin›⊐␤←‹i›2+→‹i›}' "${w14ej[@]}")" = "rc=0 $w14ejw|" ] \
  && ok "‹pathjoin› agrees with os.path.join on $(( ${#w14ej[@]} / 2 )) pairs (absolute b replaces a, empty sides, one '/')" \
  || no "W14-E pathjoin"
# stat / lstat / exists / isfile / isdir against os.stat, os.lstat, os.path.*
# on a file, a hard link, a directory, symlinks to each, a dangling symlink, a
# missing path, a path through a file, and ''.
(cd "$TMP/w14e/d" && printf 'hello' > f && ln f h && mkdir -p sd && ln -s f lf && ln -s sd ld && ln -s nowhere dang \
   && touch -d '2001-02-03 04:05:06' f)
w14es=(f h sd lf ld dang)
w14esw=$(cd "$TMP/w14e/d" && python3 -c 'import os,sys
for p in sys.argv[1:]:
    for s in (os.stat(p) if os.path.exists(p) else None, os.lstat(p)):
        print("-" if s is None else " ".join(map(str, [s.st_size, s.st_mode, int(s.st_mtime), s.st_dev, s.st_ino, s.st_nlink])) + " ")' "${w14es[@]}")
[ "$(w14e ':‹l›""‹exists›[‹stat›⍕⋄_“-“🗲]␤‹lstat›⍕␤0;‹args›′‹l›€_' "${w14es[@]}")" = "rc=0 $w14esw|" ] \
  && ok "‹stat› ‹lstat› give [size mode mtime dev ino nlink] as os.stat / os.lstat do (file, hard link, dir, symlinks, a dangling one)" \
  || no "W14-E stat/lstat"
w14ex=(f h sd lf ld dang missing f/x '' . / sd/)
w14exw=$(cd "$TMP/w14e/d" && python3 -c 'import os.path,sys
print("".join("%d%d%d" % tuple(0 if t(p) else 1 for t in (os.path.exists, os.path.isfile, os.path.isdir)) for p in sys.argv[1:]))' "${w14ex[@]}")
[ "$(w14e ':‹l›"‹exists›Ṅ"‹isfile›Ṅ‹isdir›Ṅ0;‹args›′‹l›€_' "${w14ex[@]}")" = "rc=0 $w14exw|" ] \
  && ok "‹exists› ‹isfile› ‹isdir› (zero-is-true) agree with os.path on ${#w14ex[@]} paths, never throwing (missing, ENOTDIR, '', dangling)" \
  || no "W14-E exists/isfile/isdir"
[ "$(w14e '“f“⊃“h“⊃‹samefile›Ṅ“lf“⊃“f“⊃‹samefile›Ṅ“f“⊃“sd“⊃‹samefile›Ṅ“sd“⊃“ld/“⊃‹samefile›Ṅ“f“⊃“zz“⊃‹samefile›')" = "rc=1 0010|GOLF: cannot stat zz (ENOENT)" ] \
  && ok "‹samefile›: hard link and symlink 0, other file 1, dir through a symlink 0; a missing path throws" \
  || no "W14-E samefile"
# listdir: 1500 names (several getdents64 calls) with bytes 0x01-0xFF except
# '/' and '\n', sorted bytewise as Python sorts bytes; . and .. left out; an
# empty directory gives the empty list.
python3 -c 'import os,random
random.seed(14)
os.makedirs("'"$TMP"'/w14e/d/big/sub")
al = [b for b in range(1, 256) if b not in (10, 47)]
names = set()
while len(names) < 1500: names.add(bytes(random.choice(al) for _ in range(random.randint(1, 12))))
names -= {b".", b".."}
for n in names: open(os.path.join(b"'"$TMP"'/w14e/d/big", n), "wb").close()
os.makedirs("'"$TMP"'/w14e/d/empty")'
python3 -c 'import os,sys; sys.stdout.buffer.write(b"".join(n + b"\n" for n in sorted(os.listdir(b"'"$TMP"'/w14e/d/big"))))' > "$TMP/w14e/ld.exp"
w14e ':‹l›⊐␤0;“big“⊃‹listdir›′‹l›€_' > /dev/null
[ "$(cat "$TMP/w14e/err")" = "" ] && cmp -s "$TMP/w14e/out" "$TMP/w14e/ld.exp" \
  && [ "$(w14e '“empty“⊃‹listdir›"≢Ṅ T Ṅ“sd/“⊃‹listdir›≢Ṅ')" = "rc=0 000|" ] \
  && ok "‹listdir›: $(wc -l < "$TMP/w14e/ld.exp") entries with high and control bytes match sorted(os.listdir(bytes)); an empty dir is an empty list" \
  || no "W14-E listdir"
# Errors: verb, path, errno name, catchable, errno cell; errno names checked
# against Python's for the same operation.
w14eer=$(cd "$TMP/w14e/d" && python3 -c 'import os,errno
def e(f, *a):
    try: f(*a)
    except OSError as x: return errno.errorcode[x.errno]
print(" ".join([e(os.mkdir, "sd"), e(os.rmdir, "big"), e(os.unlink, "zz"), e(os.unlink, "sd"), e(os.listdir, "f"),
                e(os.stat, "zz"), e(os.lstat, "f/x"), e(os.chdir, "f"), e(os.rename, "zz", "y"), e(os.rmdir, "f")]))')
w14eeg=$(w14e ':‹t›‹catch›⊐“ “🗲;“sd“⊃′‹mkdir›‹t›“big“⊃′‹rmdir›‹t›“zz“⊃′‹unlink›‹t›“sd“⊃′‹unlink›‹t›“f“⊃′‹listdir›‹t›“zz“⊃′‹stat›‹t›“f/x“⊃′‹lstat›‹t›“f“⊃′‹chdir›‹t›“zz“⊃“y“⊃′‹rename›‹t›“f“⊃′‹rmdir›‹t›5179712⊙Ṅ')
[ "$w14eeg" = "rc=0 cannot mkdir sd (EEXIST) cannot rmdir big (ENOTEMPTY) cannot unlink zz (ENOENT) cannot unlink sd (EISDIR) cannot listdir f (ENOTDIR) cannot stat zz (ENOENT) cannot lstat f/x (ENOTDIR) cannot chdir f (ENOTDIR) cannot rename zz (ENOENT) cannot rmdir f (ENOTDIR) 20|" ] \
  && [ "$(printf '%s\n' "$w14eeg" | grep -o '([A-Z]*)' | tr -d '()' | tr '\n' ' ' | sed 's/ $//')" = "$w14eer" ] \
  && [ "$(w14e '“nope“⊃‹mkdir›')" = "rc=0 |" ] && [ "$(w14e '“nope“⊃‹mkdir›')" = "rc=1 |GOLF: cannot mkdir nope (EEXIST)" ] \
  && ok "failures throw 'cannot <verb> <path> (<ENAME>)' with Python's errno for each (EEXIST ENOTEMPTY ENOENT EISDIR ENOTDIR), catchable, errno in 5179712; uncaught: exit 1" \
  || no "W14-E errors: $w14eeg / $w14eer"
rmdir "$TMP/w14e/d/nope"
# mkdir / makedirs / rename / unlink / rmdir / chdir / getcwd, then the tree
# compared with what os would leave.
w14em=$(w14e '“m“⊃‹mkdir›“m/a/b/c/“⊃‹makedirs›“m/a/b“⊃‹makedirs›“m/a/b/c“⊃‹makedirs›“m/a/b/c“⊃‹chdir›‹getcwd›⊐␤
“../../x“⊃‹mkdir›“..“⊃‹chdir›“hi“⊃“c/f“⊃‹writefile›“c/f“⊃“c/g“⊃‹rename›“c/g“⊃‹readfile›⊐␤
“hj“⊃“c/k“⊃‹writefile›“c/k“⊃“c/g“⊃‹rename›“c/g“⊃‹readfile›⊐␤“c/g“⊃‹unlink›“c“⊃‹rmdir›“../../..“⊃‹chdir›‹getcwd›⊐
:‹t›‹catch›⊐;“f“⊃′‹makedirs›‹t›“f/x/y“⊃′‹makedirs›‹t›“f“⊃“sd“⊃′‹rename›‹t›')
w14emw=$(cd "$TMP/w14e/d" && python3 -c 'import os
print(os.path.realpath("m/a/b/c")); print("hi"); print("hj"); print(os.path.realpath("."), end="")')
[ "$w14em" = "rc=0 ${w14emw}cannot mkdir f (EEXIST)cannot mkdir f/x (ENOTDIR)cannot rename f (EISDIR)|" ] \
  && [ "$(cd "$TMP/w14e/d/m" && find . | sort | tr '\n' ' ')" = ". ./a ./a/b ./a/x " ] \
  && [ "$(stat -c %a "$TMP/w14e/d/m")" = "$(mkdir "$TMP/w14e/um" && stat -c %a "$TMP/w14e/um")" ] \
  && ok "mkdir, makedirs (trailing '/', existing dirs, exist_ok), chdir + getcwd = realpath, rename replaces atomically, unlink, rmdir; makedirs over a file is EEXIST / ENOTDIR as in os" \
  || no "W14-E mkdir/makedirs/rename/chdir: $(printf '%s' "$w14em" | tr '\n' '~')"
# rmtree: nested dirs and files, a symlink loop (loop -> .), a symlink to a
# directory outside the tree (left intact), a dangling link; a missing path is
# a no-op; a symlink given with a trailing '/' loses only the link; a file is
# just unlinked.
(cd "$TMP/w14e/d" && mkdir -p t/a/b/c out && echo keep > out/k && echo x > t/a/b/c/f && echo y > t/a/f \
   && ln -s . t/a/loop && ln -s ../../out t/a/b/o && ln -s nowhere t/dang && ln -s out lo && echo z > plain)
[ "$(w14e '“t“⊃‹rmtree›“t“⊃‹exists›Ṅ“t“⊃‹rmtree›“no/such“⊃‹rmtree›“plain/x“⊃‹rmtree›“lo/“⊃‹rmtree›“plain“⊃‹rmtree›“plain“⊃‹exists›Ṅ“lo“⊃‹lstat›')" = "rc=1 11|GOLF: cannot lstat lo (ENOENT)" ] \
  && [ "$(cat "$TMP/w14e/d/out/k")" = keep ] && [ ! -e "$TMP/w14e/d/t" ] && [ ! -L "$TMP/w14e/d/lo" ] \
  && ok "‹rmtree› deletes a tree with a symlink loop and an outward link without following either (out/k survives); missing is a no-op; 'link/' removes only the link" \
  || no "W14-E rmtree: $(ls "$TMP/w14e/d")"
# mkdtemp: under $TMPDIR (else /tmp), prefix + six of [a-z0-9_], mode 0700, a
# new name each call.
mkdir -p "$TMP/w14e/tmp"
printf '%s' '“w14etest-“⊃‹mkdtemp›⊐␤“w14etest-“⊃‹mkdtemp›⊐' | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$TMP/w14e/p" 2>/dev/null \
  && chmod +x "$TMP/w14e/p"
w14et=$(TMPDIR="$TMP/w14e/tmp" "$TMP/w14e/p")
w14et1=$(printf '%s\n' "$w14et" | head -1); w14et2=$(printf '%s\n' "$w14et" | tail -1)
w14eu=$(env -u TMPDIR "$TMP/w14e/p" | head -1); w14ev=$(TMPDIR= "$TMP/w14e/p" | head -1)
printf '%s\n' "$w14et1" | grep -qx "$TMP/w14e/tmp/w14etest-[a-z0-9_]\{6\}" && [ "$w14et1" != "$w14et2" ] && [ "$(stat -c %a "$w14et1")" = 700 ] \
  && [ -d "$w14et2" ] && [ "$(printf '%s\n' "$w14eu" "$w14ev" | grep -cx '/tmp/w14etest-[a-z0-9_]\{6\}')" = 2 ] &&[ -d "$w14eu" ] && [ -d "$w14ev" ] \
  && [ "$(ls "$TMP/w14e/tmp" | wc -l)" = 2 ] \
  && ok "‹mkdtemp›: \$TMPDIR/w14etest-XXXXXX (else /tmp, also for an empty \$TMPDIR), mode 0700, a fresh name each call" \
  || no "W14-E mkdtemp: $w14et / $w14eu / $w14ev"
rm -rf /tmp/w14etest-??????
# The words through tools/golfc (pruned prelude): a scratch dir round trip.
printf '%s' '“w14e“⊃‹mkdtemp›"→‹d›“x“⊃‹pathjoin›"→‹p›‹mkdir›“hi“⊃←‹p›“f“⊃‹pathjoin›‹writefile›←‹p›‹listdir›⍕←‹d›‹rmtree›←‹d›‹exists›Ṅ' > "$TMP/w14e/g.golfj"
tools/golfc -j "$TMP/w14e/g.golfj" "$TMP/w14e/g" 2>/dev/null && [ "$(TMPDIR="$TMP/w14e/tmp" "$TMP/w14e/g")" = "[102] 1" ] \
  && ok "golfc (pruned prelude): mkdtemp, mkdir, writefile, listdir, rmtree in one program" || no "W14-E golfc pruned"
# REFERENCE.md's Filesystem examples print (stdout + stderr) what they say,
# each in an empty directory (a mkdtemp path compares as JOB).
w14ebad=""; w14en=0
while IFS= read -r w14el; do
  w14en=$((w14en+1)); mkdir -p "$TMP/w14e/doc$w14en"
  w14ep=${w14el%%  ->*}; w14ep=${w14ep%"${w14ep##*[! ]}"}; w14ew=${w14el##*->  }
  printf '%s' "$w14ep" | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$TMP/w14e/p" 2>/dev/null && chmod +x "$TMP/w14e/p"
  w14eg=$(cd "$TMP/w14e/doc$w14en" && TMPDIR="$TMP/w14e/tmp" "$TMP/w14e/p" 2>&1); w14eg=${w14eg%"${w14eg##*[! ]}"}
  w14ej='s#[^ ]*/job-[a-z0-9_]\{6\}#JOB#'
  [ "$(printf '%s' "$w14eg" | sed "$w14ej")" = "$(printf '%s' "$w14ew" | sed "$w14ej")" ] || w14ebad="$w14ebad [$w14ep]"
done < <(sed -n '/^### Filesystem (W14-E)$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w14ebad" ] && [ "$w14en" -ge 12 ] \
  && ok "REFERENCE.md's Filesystem examples print what they say ($w14en)" || no "REFERENCE Filesystem examples:$w14ebad"
# === W14-J ===
# Seeded generators and SHA-256.  Python is the oracle: random.Random(seed)
# for every MT word (the same 32-bit outputs in the same order), a ten-line
# xoshiro256** / splitmix64 for ‹rng›, hashlib for the digests.
echo "W14-J: ‹rng› ‹mtrng› ‹rand› ‹randbits› ‹randbelow› ‹randint› ‹random53› ‹choice› ‹shuffle› ‹sample› ‹sha256› ‹sha256hex›"
rm -rf "$TMP/w14j"; mkdir -p "$TMP/w14j"
python3 - "$TMP/w14j" <<'PY'
import random, sys, hashlib
T = sys.argv[1]; R = random.Random(14); M = 2**64 - 1
def lit(v):   # any 64-bit int as golf source (a literal stays below 2^31)
    if 0 <= v < 2**31: return str(v)
    u = v & M
    return "%d 48≪%d 32≪|%d 16≪|%d|" % (u >> 48, (u >> 32) & 65535, (u >> 16) & 65535, u & 65535)
def s(v): return v - 2**64 if v >> 63 else v
def sh(l): return " ".join(map(str, l))
prog, want = [], []
# Fixed cases first: random.Random(42), the task's checks.
py = random.Random(42); prog.append("42‹mtrng›→r")
prog.append("←r1 6‹randint›Ṅ␤←r10⍳‹choice›Ṅ␤←r10⍳‹shuffle›⍕␤←r100⍳10‹sample›⍕␤←r1000⍳10‹sample›⍕␤")
want += [str(py.randint(1, 6)), str(py.choice(range(10)))]
l = list(range(10)); py.shuffle(l); want += [sh(l), sh(py.sample(range(100), 10)), sh(py.sample(range(1000), 10))]
prog.append("20⍳⟦_←r‹random53›1 52≪<1﹢⟧€⍕␤")      # random() < 0.5, twenty times
want.append(sh(0 if py.random() < 0.5 else 1 for _ in range(20)))
prog.append("←r1 62≪‹randbelow›Ṅ␤←r1 62≪1﹢‹randbelow›Ṅ␤←r1 62≪1 62≪3﹢‹randint›Ṅ␤←r0 1 62≪-1 62≪‹randint›Ṅ␤")
want += [str(py._randbelow(2**62)), str(py._randbelow(2**62 + 1)), str(py.randint(2**62, 2**62 + 3)), str(py.randint(-2**62, 2**62))]
prog.append("←r1 63≪1 63≪1﹣‹randint›Ṅ␤←r0‹randbits›Ṅ␤←r63‹randbits›Ṅ␤←r33‹randbits›Ṅ␤←r‹rand›Ṅ␤")
want += [str(py.randint(-2**63, 2**63 - 1)), "0", str(py.getrandbits(63)), str(py.getrandbits(33)), str(s(py.getrandbits(64)))]
# Random sessions: seeds of one and two 32-bit chunks (and negative ones, as
# |seed|), long runs that regenerate the 624 words many times, every word.
for t in range(24):
    seed = R.choice([0, 1, 2**32 - 1, 2**32, 2**63 - 1, -5, R.getrandbits(31), R.getrandbits(62)])
    py = random.Random(seed); prog.append("%s‹mtrng›→r" % lit(seed))
    for _ in range(R.randrange(5, 30)):
        op = R.randrange(7)
        if op == 0:
            k = R.randrange(0, 65); prog.append("←r%d‹randbits›Ṅ␤" % k); want.append(str(s(py.getrandbits(k))))
        elif op == 1:
            n = R.choice([1, 2, 7, 2**31 + 3, 2**63 - 1, R.getrandbits(R.randrange(1, 63)) + 1])
            prog.append("←r%s‹randbelow›Ṅ␤" % lit(n)); want.append(str(py._randbelow(n)))
        elif op == 2:
            lo = R.choice([0, -5, -2**62, -2**63]); hi = min(lo + R.choice([0, 1, 9, 2**62, 2**64 - 1]), 2**63 - 1)
            prog.append("←r%s %s‹randint›Ṅ␤" % (lit(lo), lit(hi))); want.append(str(py.randint(lo, hi)))
        elif op == 3:
            n = R.randrange(1, 50); prog.append("←r%d⍳‹choice›Ṅ␤" % n); want.append(str(py.choice(range(n))))
        elif op == 4:
            n = R.randrange(0, 40); l = list(range(n)); py.shuffle(l); prog.append("←r%d⍳‹shuffle›⍕␤" % n); want.append(sh(l))
        elif op == 5:   # n <= setsize: the pool branch; n > setsize: the set branch
            n = R.choice([R.randrange(0, 30), R.randrange(22, 3000)]); k = R.randrange(0, min(n, 60) + 1)
            prog.append("←r%d⍳%d‹sample›⍕␤" % (n, k)); want.append(sh(py.sample(range(n), k)))
        else:
            prog.append("←r‹random53›Ṅ␤"); a = py.getrandbits(32) >> 5; b = py.getrandbits(32) >> 6; want.append(str(a * 67108864 + b))
    prog.append("1500⍳0⟦_←r32‹randbits›﹢⟧⇤Ṅ␤"); want.append(str(sum(py.getrandbits(32) for _ in range(1500))))
# ‹rng›: xoshiro256** seeded by splitmix64.
def xo(seed, n):
    x = seed & M; st = []
    for _ in range(4):
        x = (x + 0x9e3779b97f4a7c15) & M; z = x
        z = ((z ^ (z >> 30)) * 0xbf58476d1ce4e5b9) & M; z = ((z ^ (z >> 27)) * 0x94d049bb133111eb) & M
        st.append(z ^ (z >> 31))
    rl = lambda v, k: ((v << k) | (v >> (64 - k))) & M; out = []
    for _ in range(n):
        out.append(rl(st[1] * 5 & M, 7) * 9 & M); t = st[1] << 17 & M
        st[2] ^= st[0]; st[3] ^= st[1]; st[1] ^= st[2]; st[0] ^= st[3]; st[2] ^= t; st[3] = rl(st[3], 45)
    return out
for seed in [0, 1, 12345, 2**63 - 1, -1]:
    v = xo(seed, 4); prog.append("%s‹rng›→x←x‹rand›Ṅ␤←x‹rand›Ṅ␤←x13‹randbits›Ṅ␤←x‹random53›Ṅ␤" % lit(seed))
    want += [str(s(v[0])), str(s(v[1])), str(v[2] >> 51), str(v[3] >> 11)]
# SHA-256: the empty list, 'abc', every length 0..130 (the 55/56 and 64-byte
# padding boundaries twice over), elements above 255 hashed by their low byte.
d = bytes(R.randrange(256) for _ in range(130)); open(f"{T}/d130", "wb").write(d)
prog.append("““⊃‹sha256hex›⊐␤“abc“⊃‹sha256hex›⊐␤“abc“⊃‹sha256›⍕␤")
want += [hashlib.sha256(b"").hexdigest(), hashlib.sha256(b"abc").hexdigest(), sh(hashlib.sha256(b"abc").digest())]
prog.append(r"‹args›0⊇‹readfile›→d 131⍳⟦←d\\↑‹sha256hex›⊐␤⟧€_ 300⍳256+‹sha256hex›⊐␤")
want += [hashlib.sha256(d[:i]).hexdigest() for i in range(131)] + [hashlib.sha256(bytes(i & 255 for i in range(300))).hexdigest()]
open(f"{T}/p.golfj", "w", encoding="utf-8").write("\n".join(prog) + "\n")
open(f"{T}/want", "w").write("\n".join(want) + "\n")
open(f"{T}/1m", "wb").write(bytes(R.randrange(256) for _ in range(1 << 20)))
open(f"{T}/1m.hex", "w").write(hashlib.sha256(open(f"{T}/1m", "rb").read()).hexdigest() + "\n")
PY
# (W15: compiled with the prelude it reaches, as golfc does — this program's
# ~20 KB no longer fit beside the WHOLE prelude under the 192 KB image cap.)
w14jgc=$(python3 tools/codepage.py encode < "$TMP/w14j/p.golfj" > "$TMP/w14j/p.gb" \
  && python3 tools/golfprune.py "$TMP/pre.gb" "$TMP/w14j/p.gb" | cat - "$TMP/w14j/p.gb" | "$TMP/golf2" > "$TMP/w14j/p" 2>/dev/null \
  && chmod +x "$TMP/w14j/p" && "$TMP/w14j/p" "$TMP/w14j/d130" | sed 's/ *$//')
[ "$w14jgc" = "$(cat "$TMP/w14j/want")" ] \
  && ok "MT words equal random.Random (Random(42): randint choice shuffle sample, random() < 0.5; 2^62 ranges; 24 random sessions incl. 2-chunk and negative seeds, both sample branches); ‹rng› equals xoshiro256**; ‹sha256› equals hashlib at every length 0..130 ($(grep -c '' "$TMP/w14j/want") results)" \
  || no "W14-J against Python: $(diff <(printf '%s\n' "$w14jgc") "$TMP/w14j/want" | head -4 | tr '\n' '|')"
gin '‹readall›‹sha256hex›⊐' < /dev/null > /dev/null; w14jt0=$(date +%s%N)
[ "$("$TMP/pin" < "$TMP/w14j/1m")" = "$(cat "$TMP/w14j/1m.hex")" ] \
  && w14jms=$((($(date +%s%N) - w14jt0) / 1000000)) && [ "$w14jms" -lt 1000 ] \
  && ok "‹sha256hex› of 1 MB of stdin equals hashlib, in ${w14jms} ms (under 1 s)" || no "W14-J sha256 1 MB (${w14jms:-?} ms)"
# Failures: each throws a catchable message; uncaught it is GOLF: …, exit 1.
w14je='1‹rng›→r ⟦←r0‹randbelow›⟧‹catch›⊐␤⟦←r0 1-‹randbits›⟧‹catch›⊐␤⟦←r65‹randbits›⟧‹catch›⊐␤⟦←r5 4‹randint›⟧‹catch›⊐␤⟦←r0⍳‹choice›⟧‹catch›⊐␤⟦←r3⍳4‹sample›⟧‹catch›⊐␤⟦←r3⍳0 1-‹sample›⟧‹catch›⊐␤⟦7‹rand›⟧‹catch›⊐␤⟦4⍳‹rand›⟧‹catch›⊐␤⟦“abc“‹sha256›⟧‹catch›⊐␤⟦←r⌫←r‹rand›⟧‹catch›⊐'
[ "$(printf '%s' "$w14je" | gc)" = "$(printf 'randbelow: empty range\nrandbits: k out of range\nrandbits: k out of range\nrandint: empty range\nchoice: empty list\nsample: k out of range\nsample: k out of range\nnot a random generator\nnot a random generator\nsha256: not a list\nuse after free')" ] \
  && [ "$(printf '%s' '5‹mtrng›9 8‹randint›Ṅ' | gc 2>&1; echo " rc=$?")" = "$(printf 'GOLF: randint: empty range\n rc=1')" ] \
  && ok "failures: empty ranges, k out of range, empty choice, sample k > n or < 0, not a generator (an int, a list of the wrong shape, a freed one), sha256 of a byte block; uncaught: GOLF: …, exit 1" \
  || no "W14-J failures: $(printf '%s' "$w14je" | gc 2>&1 | tr '\n' '|')"
# Edges: k = 0 bits draws nothing; a one-value range; sample 0 / all; shuffle
# of 0 and 1 elements; the words leave no blocks behind but their results;
# a generator used inside € (re-entrant ⊡ words, no fixed cells).
w14jx='7‹mtrng›→r←r0‹randbits›Ṅ←r5 5‹randint›Ṅ←r1‹randbelow›Ṅ←r9⍳0‹sample›≢Ṅ←r5⍳5‹sample›⍋⍕←r0⍳‹shuffle›≢Ṅ←r1⍳‹shuffle›⍕␤‹heapstats›_→n 100⍳"←r\\40‹sample›⌫"←r\\‹shuffle›⌫"‹sha256›⌫"‹sha256hex›⌫⌫ 3‹rng›⌫‹heapstats›_←n-Ṅ␤5⍳⟦←r\\1+‹randbelow›⟧€⍕'
[ "$(printf '%s' "$w14jx" | gc | sed 's/ *$//')" = "$(printf '05000 1 2 3 4 00\n0\n%s' "$(python3 -c 'import random; r=random.Random(7); [r.getrandbits(0), r.randint(5,5), r._randbelow(1), r.sample(range(9),0), r.sample(range(5),5), r.shuffle([]), r.shuffle([0]), r.sample(range(100),40), r.shuffle(list(range(100)))]; print(*[r._randbelow(i+1) for i in range(5)])')")" ] \
  && ok "edges: 0 bits, one-value ranges, sample of 0 and of all, shuffle of 0 and 1; no blocks leaked; inside € it keeps drawing as Python does" \
  || no "W14-J edges: $(printf '%s' "$w14jx" | gc 2>&1 | tr '\n' '|')"
# REFERENCE.md's "Random numbers and SHA-256" examples print what they say.
w14jbad=""; w14jn=0
while IFS= read -r w14jl; do
  w14jxx=${w14jl%%  ->*}; w14jxx=${w14jxx%"${w14jxx##*[! ]}"}; w14jw=${w14jl##*->  }; w14jn=$((w14jn+1))
  [ "$(printf '%s' "$w14jxx" | gc 2>&1 | sed 's/ *$//')" = "$w14jw" ] || w14jbad="$w14jbad [$w14jxx]"
done < <(sed -n '/^### Random numbers and SHA-256 (W14-J)$/,/^### /p' REFERENCE.md | grep -- '  ->  ')
[ -z "$w14jbad" ] && [ "$w14jn" -ge 8 ] && grep -a -q '^# ===== W14-J =====$' lib/prelude.golfj \
  && ok "REFERENCE.md's Random numbers and SHA-256 examples ($w14jn) print what they say" || no "W14-J examples ($w14jn):$w14jbad"
# === W14-G ===
# printf-style ‹format›, ‹fixed›, the str-method text words, little-endian
# packing, hex and UTF-8.  First fixed cases (the REFERENCE examples, the
# diagnostics, ‹catch›, no leak), then a Python oracle: one program a section,
# compiled pruned (gcp), each line checked against Python's % operator,
# Decimal ROUND_HALF_UP, str methods, struct and surrogateescape.
echo "W14-G: ‹format› ‹printf› ‹fixed›, text, bytes, little-endian and UTF-8 words"
w14gbad=""
while IFS=$'\t' read -r w14gx w14gw; do
  [ -z "$w14gx" ] && continue
  w14gg=$(printf '%s' "$w14gx" | gc 2>&1 | tr '\n' '/' | sed 's/ *\/*$//')
  [ "$w14gg" = "$w14gw" ] || w14gbad="$w14gbad [$w14gx => $w14gg]"
done <<'W14GCASES'
“%-6s|%05d|%x“⊃Ṿ“ab“⊃⍆42⍆255⍆‹format›⊐	ab    |00042|ff
“%+.2d %c%%“⊃Ṿ7⍆65⍆‹printf›	+07 A%
“[%5.2s] %X %o %b %u“⊃Ṿ“abc“⊃⍆255⍆8⍆5⍆0 1-⍆‹format›⊐	[   ab] FF 10 101 18446744073709551615
“%s=%d“⊃Ṿ“n“⊃⍆1 63≪⍆‹format›⊐“ %s“⊃Ṿ0 12-⍆‹format›⊐	n=-9223372036854775808 -12
1234567 1000000 3‹fixed›⊐	1.235
0 5-10 0‹fixed›⊐ 0 1-1000 2‹fixed›⊐ 1 63≪1 0‹fixed›⊐	-10.00-9223372036854775808
“ab“⊃6‹center›⊐“|“🗲“ab“⊃5‹ljust›⊐“|“🗲“ab“⊃1‹center›⊐	  ab  |ab   |ab
“a.b.c“⊃“.“⊃“::“⊃‹replace›⊐ “ab“⊃0⍳“-“⊃‹replace›⊐	a::b::c-a-b-
“a.b.c“⊃“.“⊃‹rfind›Ṅ“a.b.c“⊃“.“⊃‹count›Ṅ“a.b.c“⊃“.c“⊃‹endswith›Ṅ“abc“⊃0⍳‹count›Ṅ	3204
“k=v=w“⊃“=“⊃‹partition›Ṅ\\⊐“,“🗲⊐“ “🗲“k=v=w“⊃“=“⊃‹rpartition›Ṅ\\⊐“,“🗲⊐“ “🗲“kvw“⊃“=“⊃‹partition›Ṅ\\⊐“,“🗲⊐	0k,v=w 0k=v,w 1kvw,
“hello“⊃“el“⊃“ip“⊃‹translate›⊐ “hello“⊃“l“⊃0⍳‹translate›⊐ Ṿ0 1-⍆300⍆97⍆“a“⊃“b“⊃‹translate›⍕	hippoheo-1 300 98
“abcd“⊃0 4‹le›‹hex›⊐ 0 2-2‹tole›"⍕0 2‹les›Ṅ 4⍳1 258 2‹setle›⍕	64636261254 255 -20 2 1 3
“hi“⊃‹hexbytes›⊐ “68 69“⊃‹unhexbytes›⊐ “C3A9ff“⊃‹unhexbytes›‹utf8›⍕Ṿ8364⍆56575⍆‹unutf8›‹hexbytes›⊐	6869hi233 56575 e282acff
7→‹count›⇡‹count›←‹count›Ṅ“aaa“⊃“a“⊃‹count›Ṅ	83
“%d %d“⊃Ṿ1⍆‹format›	GOLF: format: not enough arguments
:‹f›“%d“⊃Ṿ1⍆2⍆‹format›;′‹f›‹catch›⊐	format: too many arguments
“%q“⊃Ṿ1⍆‹format›	GOLF: format: bad conversion %q
“abc%-5“⊃Ṿ‹format›	GOLF: format: incomplete conversion
“%x“⊃Ṿ“x“⊃⍆‹format›	GOLF: format: %x needs a number
“%d“⊃5‹format›	GOLF: format: args must be a list
“%d“Ṿ‹format›	GOLF: format: template must be a list
1 0 2‹fixed›	GOLF: divide by zero
“a“⊃0⍳‹partition›	GOLF: partition: empty separator
“a“⊃0⍳‹rpartition›	GOLF: rpartition: empty separator
“ab“⊃“a“⊃“xy“⊃‹translate›	GOLF: translate: from and to differ in length
“ab“⊃Ṿ300⍆0⍳‹translate›	GOLF: translate: not a byte
5 3‹tole›	GOLF: tole: width must be 1, 2, 4 or 8
3⍳2 9 2‹setle›	GOLF: setle: offset out of range
3⍳0 1-2‹les›	GOLF: le: offset out of range
“ab“⊃1 2‹le›	GOLF: le: offset out of range
“ff0“⊃‹unhexbytes›	GOLF: unhexbytes: odd number of hex digits
“f f“⊃‹unhexbytes›	GOLF: unhexbytes: bad hex digit
Ṿ55296⍆‹unutf8›	GOLF: unutf8: invalid code point 55296
Ṿ0 1-⍆‹unutf8›	GOLF: unutf8: invalid code point -1
Ṿ1114112⍆‹unutf8›	GOLF: unutf8: invalid code point 1114112
“%5d %s %.1s %c %x %-4s|“⊃→t Ṿ3⍆“ab“⊃⍆“xy“⊃⍆65⍆255⍆7⍆→a ‹heapstats›_→n ←t←a‹format›⌫ 0 1-1000 5‹fixed›⌫ ‹heapstats›_←n-Ṅ	0
W14GCASES
[ -z "$w14gbad" ] && ok "W14-G fixed cases: format/printf conversions and flags, fixed, center/ljust, replace/rfind/count/endswith, partition/rpartition, translate, le/les/tole/setle, hex, UTF-8; every diagnostic; catchable; ‹format› and ‹fixed› free their temporaries; ‹count› as a variable still works" \
  || no "W14-G fixed cases:$w14gbad"
# REFERENCE.md's W14-G examples print (stdout + stderr) what the doc says.
while IFS= read -r w14gl; do
  w14gp=${w14gl%%  ->*}; w14gp=${w14gp%"${w14gp##*[! ]}"}; w14gw=${w14gl##*->  }
  [ "$(printf '%s' "$w14gp" | gc 2>&1)" = "$w14gw" ] || w14gbad="$w14gbad [$w14gp]"
done < <(sed -n '/^### Formatting, bytes and UTF-8 (W14-G)$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w14gbad" ] && [ "$(sed -n '/^### Formatting, bytes and UTF-8 (W14-G)$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 18 ] \
  && ok "REFERENCE.md's W14-G examples print what they say" || no "REFERENCE W14-G examples:$w14gbad"
# The Python reference compiler (boot/golfref.py) runs the W14-G words identically.
w14go='“%-4s|%+05d|%X|%.1s“⊃Ṿ“ab“⊃⍆7⍆255⍆“xy“⊃⍆‹format›⊐7 2 1‹fixed›⊐“a-b-c“⊃“-“⊃“+“⊃‹replace›⊐“c3a9ff“⊃‹unhexbytes›‹utf8›"⍕‹unutf8›‹hexbytes›⊐0 3-4‹tole›0 4‹les›Ṅ'
[ "$(printf '%s' "$w14go" | gref)" = "$(printf '%s' "$w14go" | gc)" ] && [ "$(printf '%s' "$w14go" | gc)" = "ab  |+0007|FF|x3.5a+b+c233 56575 c3a9ff-3" ] \
  && ok "oracle: boot/golfref.py runs the W14-G words identically" || no "w14-g oracle"
w14gsecs=$(python3 - "$TMP" <<'W14GPY'
import random, struct, string, sys
from decimal import Decimal, ROUND_HALF_UP, getcontext
getcontext().prec = 80
R = random.Random(1414)
out = sys.argv[1]
SAFE = string.ascii_letters + string.digits + " .,-=:;!?()[]<>@$&*_+|~^"
progs = {}
def emit(sec, code, want):
    p, w = progs.setdefault(sec, ([], []))
    p.append(code + '␤')
    w.append(want)
def gint(v):                       # any 64-bit int, no big literal in the source
    return '“%s%x“⊃‹parsehex›' % ('-' if v < 0 else '', abs(v))
def gn(v):                         # a small int
    return str(v) if v >= 0 else '0 %d-' % -v
def gs(s):
    return '“%s“⊃' % s
def rs(alpha, lo, hi):
    return ''.join(R.choice(alpha) for _ in range(R.randint(lo, hi)))
def ghex(b):
    return '“%s“⊃‹unhexbytes›' % b.hex()
# --- format vs Python's % (%b via the decimal digits of bin(v), %u as %d) ---
for _ in range(160):
    tpl = ''; py = ''; args = ''
    for _ in range(R.randint(1, 4)):
        lit = rs(SAFE, 0, 3)
        if R.random() < 0.15:
            lit += '%%'
        tpl += lit; py += lit.replace('%%', '%')
        conv = R.choice('duxXobcs')
        flags = ''.join(f for f in '-0+ ' if R.random() < 0.3)
        if conv != 'd':
            flags = flags.replace('+', '').replace(' ', '')
        width = str(R.randint(1, 12)) if R.random() < 0.6 else ''
        prec = '.%d' % R.randint(0, 6) if R.random() < 0.4 and conv != 'c' else ''
        spec = flags + width + prec
        tpl += '%' + spec + conv
        if conv == 'd':
            v = R.choice([R.randint(-99, 99), R.randint(-2**63, 2**63 - 1), R.randint(-10**6, 10**6), -2**63])
            args += gint(v) + '⍆'; py += ('%' + spec + 'd') % v
        elif conv in 'uxXob':
            v = R.choice([R.randint(0, 99), R.randint(0, 2**63 - 1), 0])
            args += gint(v) + '⍆'
            if conv == 'b':
                py += ('%' + spec + 'd') % int(format(v, 'b'))
            else:
                py += ('%' + spec + conv.replace('u', 'd')) % v
        elif conv == 'c':
            v = R.randint(33, 126); args += gn(v) + '⍆'; py += ('%' + spec + 'c') % v
        else:
            if R.random() < 0.2:
                v = R.randint(-10**9, 10**9); args += gn(v) + '⍆'
            else:
                v = rs(SAFE, 0, 8); args += gs(v) + '⍆'
            py += ('%' + spec + 's') % (v,)
    emit('fmt', gs(tpl) + 'Ṿ' + args + '‹format›⊐', py)
# unsigned views of negatives, and printf
for v in (-1, -255, -2**63, -2**40 - 7):
    u = v & (2**64 - 1)
    emit('fmt', gs('%x %X %o %u|%30b') + 'Ṿ' + gint(v) * 1 + '⍆' + (gint(v) + '⍆') * 4 + '‹format›⊐',
         '%x %X %o %d|%30s' % (u, u, u, u, format(u, 'b')))
emit('fmt', gs('<%5s|%-3d>') + 'Ṿ' + gs('ab') + '⍆7⍆‹printf›', '<   ab|7  >')
# --- fixed vs Decimal ROUND_HALF_UP (half away from zero), no "-0" ---
for _ in range(80):
    n = R.choice([R.randint(-10**4, 10**4), R.randint(-10**15, 10**15), R.randint(-2**63, 2**63 - 1)])
    d = R.choice([R.randint(1, 1000), 10**R.randint(0, 9), R.randint(1, 10**17)]) * R.choice([1, -1])
    k = R.randint(0, 9)
    q = (Decimal(n) / Decimal(d)).quantize(Decimal(1).scaleb(-k), rounding=ROUND_HALF_UP)
    s = '{:f}'.format(q)
    if q == 0:
        s = s.lstrip('-')
    emit('fixed', gint(n) + gint(d) + str(k) + '‹fixed›⊐', s)
for n, d, k in ((5, 10, 0), (-5, 10, 0), (15, 100, 1), (-15, 100, 1), (9995, 1000, 2), (-1, 1000, 2), (1234567, 1000000, 3), (7, 1, 0), (2, 3, 0)):
    q = (Decimal(n) / Decimal(d)).quantize(Decimal(1).scaleb(-k), rounding=ROUND_HALF_UP)
    s = '{:f}'.format(q)
    emit('fixed', gint(n) + gint(d) + str(k) + '‹fixed›⊐', s.lstrip('-') if q == 0 else s)
# --- text words vs str methods ---
for _ in range(60):
    s = rs(SAFE.replace(' ', ''), 0, 6); w = R.randint(-2, 12)
    emit('text', gs(s) + gn(w) + '‹center›⊐“|“🗲' + gs(s) + gn(w) + '‹ljust›⊐“|“🗲' + gs(s) + gn(w) + '‹pad›⊐',
         s.center(w) + '|' + s.ljust(w) + '|' + s.rjust(w))
for _ in range(80):
    h = rs('ab', 0, 9); n = rs('ab', 0, 3); r = rs('xy', 0, 2)
    want = '%d %d %d ' % (h.count(n), h.rfind(n), 0 if h.endswith(n) else 1) + h.replace(n, r)
    code = gs(h) + gs(n) + '‹count›Ṅ“ “🗲' + gs(h) + gs(n) + '‹rfind›Ṅ“ “🗲' + gs(h) + gs(n) + '‹endswith›Ṅ“ “🗲' + gs(h) + gs(n) + gs(r) + '‹replace›⊐'
    if n:
        a, sep, b = h.partition(n); f = 0 if sep else 1
        c, sep2, e = h.rpartition(n); g = 0 if sep2 else 1
        if g:
            c, e = h, ''
        want += '|%d:%s:%s|%d:%s:%s' % (f, a, b, g, c, e)
        code += '“|“🗲' + gs(h) + gs(n) + '‹partition›Ṅ\\\\“:“🗲⊐“:“🗲⊐“|“🗲' + gs(h) + gs(n) + '‹rpartition›Ṅ\\\\“:“🗲⊐“:“🗲⊐'
    emit('text', code, want)
for _ in range(40):
    s = rs('abcdef', 0, 10); fr = ''.join(R.sample('abcdef', R.randint(0, 4)))
    if R.random() < 0.3:
        to = ''; py = s.encode().translate(None, fr.encode()).decode()
    else:
        to = ''.join(R.choice('ABCDEF') for _ in fr); py = s.translate(str.maketrans(fr, to))
    emit('text', gs(s) + gs(fr) + gs(to) + '‹translate›⊐', py)
# --- bytes: little-endian vs struct, hex round trips ---
for _ in range(80):
    w = R.choice((1, 2, 4, 8)); v = R.randint(-2**63, 2**63 - 1)
    b = bytes(R.randrange(256) for _ in range(R.randint(w, 12))); o = R.randint(0, len(b) - w)
    fmt = {1: 'b', 2: 'h', 4: 'i', 8: 'q'}[w]
    tole = struct.pack('<' + fmt.upper(), v & ((1 << 8 * w) - 1)).hex()
    le = struct.unpack_from('<' + fmt.upper(), b, o)[0]; les = struct.unpack_from('<' + fmt, b, o)[0]
    nb = bytearray(b); nb[o:o + w] = bytes.fromhex(tole)
    emit('bytes', gint(v) + str(w) + '‹tole›‹hexbytes›⊐“ “🗲' + gs('%u') + 'Ṿ' + ghex(b) + str(o) + ' ' + str(w) + '‹le›⍆‹format›⊐“ “🗲'
         + ghex(b) + str(o) + ' ' + str(w) + '‹les›Ṅ“ “🗲' + ghex(b) + str(o) + gint(v) + str(w) + '‹setle›‹hexbytes›⊐',
         '%s %d %d %s' % (tole, le, les, nb.hex()))
for _ in range(30):
    b = bytes(R.randrange(256) for _ in range(R.randint(0, 20)))
    spaced = ' '.join(b[i:i + 1].hex().upper() if i % 2 else b[i:i + 1].hex() for i in range(len(b)))
    emit('bytes', gs(spaced) + '‹unhexbytes›‹hexbytes›⊐', b.hex())
# --- UTF-8 vs Python's surrogateescape ---
for x in range(256):
    emit('utf8', ghex(bytes([x])) + '‹utf8›"⍕‹unutf8›‹hexbytes›⊐',
         ''.join('%d ' % ord(c) for c in bytes([x]).decode('utf-8', 'surrogateescape')) + '%02x' % x)
def rbytes():
    parts = []
    for _ in range(R.randint(0, 6)):
        k = R.random()
        if k < 0.4:
            cp = R.choice([R.randint(0x20, 0x7E), R.randint(0x80, 0x7FF), R.randint(0x800, 0xD7FF),
                           R.randint(0xE000, 0xFFFF), R.randint(0x10000, 0x10FFFF)])
            parts.append(chr(cp).encode())
        elif k < 0.6:
            parts.append(chr(R.randint(0x80, 0x10FFFF) if R.random() < .5 else R.randint(0x800, 0xFFFF)).encode('utf-8', 'surrogatepass')[:-1])
        elif k < 0.8:
            parts.append(bytes([R.randrange(256)]))
        else:
            parts.append(R.choice([b'\xc0\xaf', b'\xe0\x80\xaf', b'\xed\xa0\x80', b'\xf4\x90\x80\x80', b'\xf8\x88\x80\x80\x80', b'\xc2', b'\xef\xbf\xbd']))
    return b''.join(parts)
for _ in range(150):
    b = rbytes()
    emit('utf8', ghex(b) + '‹utf8›"⍕‹unutf8›‹hexbytes›⊐',
         ''.join('%d ' % ord(c) for c in b.decode('utf-8', 'surrogateescape')) + b.hex())
for _ in range(40):
    cps = [R.choice([R.randint(0, 0x7F), R.randint(0x80, 0x7FF), R.randint(0x800, 0xD7FF), R.randint(0xDC80, 0xDCFF),
                     R.randint(0xE000, 0xFFFF), R.randint(0x10000, 0x10FFFF)]) for _ in range(R.randint(0, 5))]
    emit('utf8', 'Ṿ' + ''.join(gn(c) + '⍆' for c in cps) + '‹unutf8›‹hexbytes›⊐',
         ''.join(map(chr, cps)).encode('utf-8', 'surrogateescape').hex())
for sec, (p, w) in progs.items():
    open('%s/w14g_%s.golfj' % (out, sec), 'w', encoding='utf-8').write('\n'.join(p) + '\n')
    open('%s/w14g_%s.want' % (out, sec), 'w', encoding='utf-8').write('\n'.join(w) + '\n')
print(' '.join(progs))
W14GPY
)
w14gbad=""
for w14gs in $w14gsecs; do
  python3 tools/codepage.py encode < "$TMP/w14g_$w14gs.golfj" > "$TMP/w14g.gb" \
    && python3 tools/golfprune.py "$TMP/pre.gb" "$TMP/w14g.gb" > "$TMP/w14g.src" && cat "$TMP/w14g.gb" >> "$TMP/w14g.src" \
    && "$TMP/golf2" < "$TMP/w14g.src" > "$TMP/w14gp" 2>/dev/null && chmod +x "$TMP/w14gp" \
    && "$TMP/w14gp" > "$TMP/w14g_$w14gs.got" 2>&1 && cmp -s "$TMP/w14g_$w14gs.want" "$TMP/w14g_$w14gs.got" \
    || w14gbad="$w14gbad $w14gs($(diff "$TMP/w14g_$w14gs.want" "$TMP/w14g_$w14gs.got" 2>&1 | head -3 | tr '\n' ' '))"
done
[ "$w14gsecs" = "fmt fixed text bytes utf8" ] && [ -z "$w14gbad" ] \
  && ok "W14-G Python oracle: 165 ‹format›/‹printf› vs %, 89 ‹fixed› vs Decimal HALF_UP, 200 text-word lines vs str, 110 le/tole/setle/hex vs struct, every byte 0-255 + 190 UTF-8 decode/encode round trips vs surrogateescape" \
  || no "W14-G Python oracle:$w14gbad"

# === W13-C ===
echo "W13-C: ± ⊕ ⊖ ² ⊗ ⊘ map over lists; Ṁ Ṃ ⍘ ⍂ ⍃ Ċ ⍖ Ṕ ⍷ ℑ Ǧ ṭ (0xE4-0xEF); the A-Z digraph page"
# The code page: each mnemonic encodes to its byte, each glyph round-trips
# through decode and decode -m, and REGISTRY §1.5 has the row, shipped.
w13cbad=""
while read -r w13cm w13ch w13cg; do
  [ "$(printf '%s' "\\$w13cm" | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = "$w13ch" ] \
    && [ "$(printf '%s' "$w13cg" | python3 tools/codepage.py encode | python3 tools/codepage.py decode)" = "$w13cg" ] \
    && [ "$(printf '%s' "$w13cg" | python3 tools/codepage.py encode | python3 tools/codepage.py decode -m)" = "\\$w13cm" ] \
    || w13cbad="$w13cbad [code page \\$w13cm]"
  grep -a -q "^:\\\\$w13cm" lib/prelude.golfj || w13cbad="$w13cbad [prelude \\$w13cm]"
  sed -n '/^### 1.5 W13 assignments/,/^### 1.6/p' REGISTRY.md | grep -F "| \`0x$(printf '%s' "$w13ch" | tr a-f A-F)\` | \`\\$w13cm\` | \`$w13cg\` |" | grep -q '| W13-C | shipped |$' \
    || w13cbad="$w13cbad [REGISTRY \\$w13cm]"
done <<'W13C'
lmax e4 Ṁ
lmin e5 Ṃ
uncons e6 ⍘
rscan e7 ⍂
xscan e8 ⍃
counter e9 Ċ
dsort ea ⍖
prevocc eb Ṕ
findfirst ec ⍷
indices ed ℑ
lookup ee Ǧ
tfword ef ṭ
W13C
grep -a -qxF ':\lookup‹getor›;' lib/prelude.golfj && grep -a -qxF ':\tfword‹tf›;' lib/prelude.golfj || w13cbad="$w13cbad [aliases]"
[ -z "$w13cbad" ] && grep -a -q '^# ===== W13-C =====$' lib/prelude.golfj \
  && ok "\\lmax … \\tfword: 0xE4-0xEF round-trip through the code page, are defined in the prelude's W13-C section (Ǧ ṭ as one-call aliases), REGISTRY §1.5 shipped" \
  || no "W13-C code page / prelude / REGISTRY:$w13cbad"
# S5 depends on mkblob2._numchk's layout: the hook's return address is the
# first byte of the atom's scalar body, whose third byte and length the hook
# reads off a fixed table (F7/5 ± · 04/4 ⊕ · 0C/4 ⊖ · 0F/6 ² · 24/4 ⊗ · 2C/4 ⊘).
w13ct=$(python3 -c 'import sys; sys.path.insert(0,"tools"); import mkblob2 as m
want = {0x80: (0xF7, 5), 0x81: (0x04, 4), 0x82: (0x0C, 4), 0x83: (0x0F, 6), 0x84: (0x24, 4), 0x85: (0x2C, 4)}
print(all(m.OVERRIDES[b][20:22] == [0xFF, 0xD0] and (m.OVERRIDES[b][22 + 2], len(m.OVERRIDES[b]) - 22) == want[b] for b in m.NUMCHK_BYTES),
      len({v[0] for v in want.values()}) == 6)')
[ "$w13ct" = "True True" ] && grep -a -qF '5180888\fetch"247﹣[_‹_13c_neg›^]"4﹣[_‹_13c_inc›^]"12﹣[_‹_13c_dec›^]"15﹣[_‹_13c_sqr›^]36﹣[‹_13c_dbl›^]‹_13c_hlv›' lib/prelude.golfj \
  && ok "S5's hook matches the templates: call rax is the last thing before each scalar body, whose third byte (distinct for the six) and length are the ones the hook dispatches on" \
  || no "W13-C S5 template layout: $w13ct"
# Elementwise, to any depth, mixed ints and lists, the original untouched;
# inside € and ⍀ (a nested map parks the outer map's two cells); golf2 and
# the oracle agree.
w13cp='Ṿ1⍆Ṿ2⍆3⍆⍆4⍆ṾṾ5⍆⍆⍆6⍆"⊕⍕␤"±⍕␤"²⍕␤"⊗⍕␤"⊘⍕␤"⊖⍕␤⍕␤5⍳"⊕⍕⍕␤1000⍳′⍳€⊕′∑€∑Ṅ␤3⍳′⍳€′⊕€⍕␤:‹m›⊕∑;4⍳′⍳€′‹m›€⍕'
w13cw=$(printf '2 [3 4] 5 [[6]] 7 \n-1 [-2 -3] -4 [[-5]] -6 \n1 [4 9] 16 [[25]] 36 \n2 [4 6] 8 [[10]] 12 \n0 [1 1] 2 [[2]] 3 \n0 [1 2] 3 [[4]] 5 \n1 [2 3] 4 [[5]] 6 \n1 2 3 4 5 0 1 2 3 4 \n166666500\n[] [1] [1 2] \n0 1 3 6 ')
[ "$(printf '%s' "$w13cp" | gc)" = "$w13cw" ] && [ "$(printf '%s' "$w13cp" | gref)" = "$w13cw" ] \
  && [ "$(printf '%s' ':‹f›3⍳"⌫⊕;′‹f›‹catch›⊐' | gc)" = "use after free" ] \
  && ok "S5: ± ⊕ ⊖ ² ⊗ ⊘ map a mixed nested list to any depth, leave the original alone, nest inside € and ⍀ (1000 inner lists), a freed list is use after free; the oracle agrees" \
  || no "W13-C S5 lists: $(printf '%s' "$w13cp" | gc 2>&1 | tr '\n' '|')"
# Every word against Python on random lists (extremes and duplicates
# included), golf2 and the oracle.
rm -rf "$TMP/w13c"; mkdir -p "$TMP/w13c"
python3 - "$TMP/w13c" <<'PY'
import random, sys
T = sys.argv[1]; R = random.Random(13)
# ⍕ ≣ the dict and the bare - take an int in the tag band [0x7FFF<<48, 2^63)
# for a list, so the extreme lists only go through Ṁ Ṃ (exact on every int).
big = [[2**63 - 1, -2**63, 0, 2**63 - 1], [-2**63, 2**63 - 1], [2**62, -1, 1, 2**63 - 2]]
lists = [[], [7], [5, 5], [-3, 0, -3], [0, 0, 0, 1]]
lists += [[R.randint(-50, 50) for _ in range(R.randint(1, 20))] for _ in range(6)]
lists += [[R.randint(-2**40, 2**40) for _ in range(16)]]
def s(v): return (v + 2**63) % 2**64 - 2**63
prog, want = [], []
def mk(l):   # a list literal: a vector built with ⍆ (no int list syntax)
    return "Ṿ" + "".join(f"{x if x >= 0 else '0 ' + str(-x) + '-'}⍆" if x != -2**63 else "1 63≪⍆" for x in l)
for l in big:
    L = mk(l)
    prog.append(f"{L}ṀṄ␤{L}ṂṄ␤"); want += [str(max(l)), str(min(l))]
for l in lists:
    L = mk(l)
    if l:
        prog.append(f"{L}ṀṄ␤{L}ṂṄ␤"); want += [str(max(l)), str(min(l))]
        prog.append(f"{L}⍘Ṅ␤⍕␤"); want += [str(l[0]), " ".join(map(str, l[1:]))]
    acc, sc = None, []
    for x in reversed(l):
        acc = x if acc is None else s(acc - x); sc.append(acc)
    prog.append(f"{L}′-⍂⍕␤"); want.append(" ".join(map(str, reversed(sc))))
    prog.append(f"{L}\"⌽′-⍀⌽{L}′-⍂≣Ṅ␤"); want.append("-1")
    xs, a = [], 100
    for x in l:
        xs.append(a); a = s(a * 3 + x)
    prog.append(f"{L}100:‹g›&\"+++;′‹g›⍃⍕␤"); want.append(" ".join(map(str, xs)))
    c = {}
    for x in l: c[x] = c.get(x, 0) + 1
    prog.append(f"{L}Ċ\"Ḳ⍕␤‹vals›⍕␤"); want += [" ".join(map(str, c)), " ".join(map(str, c.values()))]
    prog.append(f"{L}′⊘⍖⍕␤"); want.append(" ".join(map(str, sorted(l, key=lambda x: -((x % 2**64) >> 1)))))
    last, po = {}, []
    for i, x in enumerate(l):
        po.append(last.get(x, -1)); last[x] = i
    prog.append(f"{L}Ṕ⍕␤"); want.append(" ".join(map(str, po)))
    t = l[len(l) // 2] if l else 0
    prog.append(f"{L}:‹p›{t if t >= 0 else '0 ' + str(-t) + '-'}≡1+;′‹p›⍷Ṅ␤")
    want.append(str(l.index(t) if t in l else -1))
    prog.append(f"{L}ℑ⍕␤⍕␤"); want += [" ".join(map(str, range(len(l)))), " ".join(map(str, l))]
open(f"{T}/p.golfj", "w", encoding="utf-8").write("".join(prog))
open(f"{T}/want", "w").write("\n".join(want) + "\n")
PY
w13cgc=$(gcp < "$TMP/w13c/p.golfj" | sed 's/ *$//'); w13cgr=$(grefp < "$TMP/w13c/p.golfj" | sed 's/ *$//')
[ "$w13cgc" = "$(cat "$TMP/w13c/want")" ] && [ "$w13cgr" = "$w13cgc" ] \
  && ok "Ṁ Ṃ ⍘ ⍂ (= ⌽ ′f⍀ ⌽) ⍃ Ċ ⍖ (stable, descending) Ṕ ⍷ ℑ equal Python on $(grep -c '' "$TMP/w13c/want") results over 15 lists (empty, duplicates, random; Ṁ Ṃ on INT64_MAX/MIN too); the oracle agrees" \
  || no "W13-C vs Python: $(diff <(printf '%s\n' "$w13cgc") "$TMP/w13c/want" | head -6 | tr '\n' ' ')"
# The threading contract: f / p / k see the caller's stack directly under
# their arguments, and the stack under the call is kept.  ⍷ stops at the hit
# (p counts its calls in a variable); ⍃ calls f n-1 times; nesting.
w13cp=':‹g›+&+;1000 3⍳⊕ 0′‹g›⍃⍕Ṅ␤1000 3⍳′‹g›⍂⍕Ṅ␤:‹q›⇡n&-;0→n 5 9⍳′‹q›⍷Ṅ←nṄṄ␤:‹k›&*;0 1- 5⍳′‹k›⍖⍕Ṅ␤:‹h›⇡n+;0→n 5⍳0′‹h›⍃_←nṄ␤:‹i›_ 3⍳1′+⍃∑+;4⍳0′‹i›⍃⍕␤:‹r›⊖;:‹z›′‹r›⍷⊖;4⍳′⍳€′‹z›⍷Ṅ'
w13cw=$(printf '0 1001 2003 1000\n2003 1003 2 1000\n565\n0 1 2 3 4 -1\n4\n0 4 8 12 \n2')
[ "$(printf '%s' "$w13cp" | gc)" = "$w13cw" ] && [ "$(printf '%s' "$w13cp" | gref)" = "$w13cw" ] \
  && ok "⍃ ⍂ ⍷ ⍖ thread the caller's stack to f/p/k and keep it; ⍷ calls p only up to its hit (6 calls), ⍃ n-1 times; ⍃ and ⍷ nest in their own f/p" \
  || no "W13-C threading: $(printf '%s' "$w13cp" | gc 2>&1 | tr '\n' '|')"
# Errors, through ‹catch› too, and an error inside f unwinds ⍃ / ⍷.
[ "$(w110 '7Ṅ0⍳Ṁ')" = "rc=1 1 GOLF: empty reduce" ] && [ "$(w110 '0⍳⍘')" = "rc=1 0 GOLF: empty list" ] \
  && [ "$(printf '%s' ':‹f›0⍳Ṃ;′‹f›‹catch›⊐:‹u›0⍳⍘;′‹u›‹catch›⊐' | gc)" = "empty reduceempty list" ] \
  && [ "$(printf '%s' ':‹e›_“boom“⊃‹throw›;:‹f›3⍳0′‹e›⍃;:‹g›3⍳′‹e›⍷;′‹f›‹catch›⊐′‹g›‹catch›⊐3⍳′⊕€⍕' | gc)" = "boomboom1 2 3 " ] \
  && [ "$(printf '%s' 'Ḋ"1 10Ṗ"1 5ǦṄ"2 5ǦṄ 0ṭ⊐1ṭ⊐' | gc)" = "105truefalse" ] \
  && ok "Ṁ Ṃ on empty: empty reduce, ⍘: empty list (exit 1, earlier output flushed; ‹catch› gets them); a throw inside ⍃'s f or ⍷'s p unwinds cleanly; Ǧ is ‹getor›, ṭ is ‹tf›" \
  || no "W13-C errors / aliases"
# The digraph page: each ‹_dgHH› (HH = A..Z in hex) is a one-call word of the
# long name REGISTRY §1.6 names, and behaves as it (‹catch›/‹throw› through
# the extra frame included).
w13cbad=""; w13cn=0
while read -r w13cl w13cn2; do
  w13ch=$(printf '%X' "'$w13cl")
  grep -a -qxF ":‹_dg$w13ch›‹$w13cn2›;" lib/prelude.golfj || w13cbad="$w13cbad [prelude $w13cl]"
  sed -n '/^### 1.6 Digraph page/,/^## 2\./p' REGISTRY.md | grep -qF "| \`ʘ$w13cl\` | \`‹_dg$w13ch›\` | \`‹$w13cn2›\` | W13-C | shipped |" || w13cbad="$w13cbad [REGISTRY $w13cl]"
  sed -n '/^### Digraph page$/,/^### /p' REFERENCE.md | grep -qF "| \`ʘ$w13cl\` | \`BD $w13ch\` | \`‹_dg$w13ch›\` | \`‹$w13cn2›\` |" || w13cbad="$w13cbad [REFERENCE $w13cl]"
  w13cn=$((w13cn+1))
done <<'W13CDG'
A assert
B startswith
C catch
D del
E expect
F flush
G getc
H heapstats
I sints
J args
K stack
L swin
M smap
N num
O sfold
P pqpop
Q pqpush
R readbytes
S sshow
T throw
U upto
V grade
W words
X sfree
Y has
Z hash
W13CDG
w13cp=':‹bad›3⍳9⊇;′‹bad›‹_dg43›⊐␤:‹f›1 2“no“⊃‹_dg54›;7′‹f›‹_dg43›⊐Ṅ␤Ḋ"3 4Ṗ"3‹_dg59›Ṅ"9‹_dg59›Ṅ"3‹_dg44›"3‹_dg59›Ṅ␤“ab“⊃‹_dg5A›“ab“⊃‹hash›-Ṅ“abc“⊃“ab“⊃‹_dg42›Ṅ␤6⍳′⊘€⌽‹_dg56›⍕␤“12“⊃‹_dg4E›Ṅ“a bb“⊃‹_dg57›≢Ṅ␤5‹_dg55›0′+‹_dg4F›Ṅ4‹_dg55›′²‹_dg4D›‹_dg53›␤‹pq›5‹_dg51›2‹_dg51›‹_dg50›Ṅ_0 1-“t“⊃‹_dg41›‹_dg46›'
w13cw=$(printf 'index out of range\nno7\n011\n00\n4 5 2 3 0 1 \n122\n100 1 4 9 \n2')
[ -z "$w13cbad" ] && [ "$w13cn" = 26 ] && [ "$(printf '%s' "$w13cp" | gc 2>&1)" = "$w13cw" ] && [ "$(printf '%s' '1 2‹_dg4B›' | gc)" = "<2> 1 2" ] \
  && ok "digraph page A-Z: 26 ‹_dgHH› one-call words of the 26 long names in REGISTRY §1.6 and REFERENCE; ‹catch› ‹throw› ‹has› ‹del› ‹hash› ‹startswith› ‹grade› ‹num› ‹words› ‹upto› ‹sfold› ‹smap› ‹sshow› ‹pqpush› ‹pqpop› ‹assert› ‹flush› ‹stack› behave through them" \
  || no "W13-C digraphs:$w13cbad $(printf '%s' "$w13cp" | gc 2>&1 | tr '\n' '|')"
# REFERENCE.md's "More one-byte words" examples print what they say.
w13cbad=""
while IFS= read -r w13cl; do
  w13cx=${w13cl%%  ->*}; w13cx=${w13cx%"${w13cx##*[! ]}"}; w13ce=${w13cl##*->  }
  [ "$(printf '%s' "$w13cx" | gc 2>&1 | sed 's/ *$//')" = "$w13ce" ] || w13cbad="$w13cbad [$w13cx]"
done < <(sed -n '/^### More one-byte words$/,/^### /p' REFERENCE.md | grep -- '  ->  ')
[ -z "$w13cbad" ] && [ "$(sed -n '/^### More one-byte words$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 12 ] \
  && ok "REFERENCE.md's More one-byte words examples print what they say" || no "W13-C examples:$w13cbad"

# === W13-D ===
echo "W13-D: the LeetCode library (search, counting, lists, math, text) and its digraph names"
# Every \`->\` example of REFERENCE.md's section prints what it says (errors on stderr).
w13dbad=""
while IFS= read -r w13dl; do
  w13dx=${w13dl%%  ->*}; w13dx=${w13dx%"${w13dx##*[! ]}"}; w13de=${w13dl##*->  }
  [ "$(printf '%s' "$w13dx" | gc 2>&1 | sed 's/ *$//')" = "$w13de" ] || w13dbad="$w13dbad [$w13dx]"
done < <(sed -n '/^### LeetCode library: search, counting, lists, math, text$/,/^### /p' REFERENCE.md | grep -- '  ->  ')
[ -z "$w13dbad" ] && [ "$(sed -n '/^### LeetCode library: search, counting, lists, math, text$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 30 ] \
  && ok "REFERENCE.md's LeetCode library examples print what they say" || no "W13-D examples:$w13dbad"
# Each digraph name is a one-call alias of its word, and the partition is a-m, 0-4.
w13dbad=""
while read -r w13dh w13dw; do
  grep -a -qxF ":‹_dg$w13dh›‹$w13dw›;" lib/prelude.golfj || w13dbad="$w13dbad [_dg$w13dh]"
  sed -n '/^### 1.6 Digraph page/,/^## 2\./p' REGISTRY.md | grep -F "\`‹_dg$w13dh›\` | \`‹$w13dw›\`" | grep -q '| W13-D | shipped |$' || w13dbad="$w13dbad [REGISTRY _dg$w13dh]"
done <<'W13D'
61 any
62 bisect
63 countif
64 divmod
65 all
66 find
67 gcd
68 bsearch
69 inter
6A groupby
6B mostcommon
6C lcm
6D argmax
30 argmin
31 abs
32 isdigit
33 union
34 ispal
W13D
[ -z "$w13dbad" ] && [ "$(grep -a -c '^:‹_dg[0-9A-F][0-9A-F]›' <(sed -n '/^# ===== W13-D =====/,/^# =====/p' lib/prelude.golfj))" = 18 ] \
  && [ "$(printf '%s' '12 18‹_dg67›Ṅ“a1“⊃′‹_dg32›‹_dg63›Ṅ0 7- 2‹_dg64›ṄṄ5⍳2-‹_dg31›⍕' | gc)" = "611-42 1 0 1 2 " ] \
  && ok "the 18 digraph names ‹_dg61›…‹_dg6D› ‹_dg30›…‹_dg34› are one-call aliases (REGISTRY's Digraph page agrees) and run as their words" \
  || no "W13-D digraph names:$w13dbad"
# Threading: the function sees the caller's stack and the early exits stop calling it.
[ "$(printf '%s' ':c\\⊕\\2∣;0 6⍳′c‹countif›ṄṄ 0 6⍳′c‹any›ṄṄ 0 6⍳′c‹all›ṄṄ' | gc)" = "360112" ] \
  && [ "$(printf '%s' ':c\\⊕\\3≺1﹢;0 6⍳′c‹takewhile›⍕Ṅ0 6⍳′c‹dropwhile›⍕Ṅ' | gc)" = "0 1 2 43 4 5 4" ] \
  && [ "$(printf '%s' ':c\\⊕\\²50≺±;0 0 100′c‹bsearch›ṄṄ:k\\⊕\\3∣;0 7⍳′k‹groupby›‹vals›⍕Ṅ' | gc)" = "87[0 3 6] [1 4] [2 5] 7" ] \
  && [ "$(printf '%s' ':g′‹isdigit›‹countif›;“a1“⊃“22“⊃“x“⊃Ṿ\\⍆\\⍆\\⍆′g€⍕:h3≺1﹢;:f′h‹any›;3⍳′⍳€′f‹countif›Ṅ' | gc)" = "0 2 1 2" ] \
  && ok "‹countif› ‹any› ‹all› ‹takewhile› ‹dropwhile› ‹bsearch› ‹groupby› thread the caller's stack, stop early, and nest (inside € and each other)" \
  || no "W13-D threading"
# Edge cases: empty lists, n=0/1/2 sieves, k past the distinct count, nested abs/isdigit.
[ "$(printf '%s' '0⍳3‹bisect›Ṅ0⍳‹argmin›Ṅ0⍳3‹chunk›≢Ṅ0⍳‹prefix›⍕0⍳‹ispal›Ṅ0⍳0⍳‹lexcmp›Ṅ0⍳0⍳‹find›Ṅ0⍳1⍳‹find›Ṅ0⍳9‹mostcommon›≢Ṅ0⍳"‹union›≢Ṅ' | gc)" = "0-100 000-100" ] \
  && [ "$(printf '%s' '0‹sieve›≢Ṅ2‹sieve›≢Ṅ3‹sieve›⍕5 0 1‹powmod›Ṅ5 0 7‹powmod›Ṅ0 3 7‹powmod›Ṅ1‹isqrt›Ṅ0‹isqrt›Ṅ0 0‹lcm›Ṅ0 5-0‹gcd›Ṅ' | gc)" = "002 0101005" ] \
  && [ "$(printf '%s' '3⍳′⍳€1-‹abs›⍕“ab“⊃“1“⊃Ṿ\\⍆\\⍆‹isdigit›⍕0‹_13d_a›Ṅ0 3-‹sign›Ṅ' | gc)" = "[] [1] [1 0] [0] [1 1] 0-1" ] \
  && [ "$(printf '%s' '5Ṿ‹diffapply›⍕0 1-Ṿ‹diffapply›≢Ṅ' | gc)" = "0 0 0 0 0 0" ] \
  && ok "empty lists, the smallest sieves and moduli, nested ‹abs›/‹isdigit›, an empty ‹diffapply›" || no "W13-D edge cases"
# Errors, through ‹catch› too.
[ "$(w110 '5⍳0‹chunk›')" = "rc=1 0 GOLF: chunk size < 1" ] && [ "$(w110 '0 1-‹isqrt›')" = "rc=1 0 GOLF: isqrt of negative" ] \
  && [ "$(w110 '5⍳"⌫3‹bisect›')" = "rc=1 0 GOLF: use after free" ] && [ "$(w110 '5⍳"⌫′⊕‹countif›')" = "rc=1 0 GOLF: use after free" ] \
  && [ "$(w110 '5 0‹divmod›')" = "rc=1 0 GOLF: divide by zero" ] && [ "$(w110 '2 3 0‹powmod›')" = "rc=1 0 GOLF: divide by zero" ] \
  && [ "$(printf '%s' ':f5⍳0‹chunk›;′f‹catch›⊐:g9 8 7 0 1-‹isqrt›;1 2′g‹catch›⊐ṄṄ' | gc)" = "chunk size < 1isqrt of negative21" ] \
  && ok "chunk size < 1, isqrt of negative, use after free, divide by zero exit 1 and are catchable (the stack below a catch survives)" || no "W13-D errors"
# Differential against Python on random inputs.
w13dpy=$(python3 - "$TMP" <<'PY'
import random, sys, bisect, math, collections
t = sys.argv[1]; R = random.Random(13)
def w(name, s): open(f"{t}/w13d_{name}", "w").write(s)
srt = sorted(R.randrange(-50, 50) for _ in range(300)); qs = [R.randrange(-60, 60) for _ in range(200)]
w("bis.in", " ".join(map(str, srt + qs)))
w("bis.out", " ".join(str(bisect.bisect_left(srt, q)) for q in qs) + " \n" + " ".join(str(bisect.bisect_right(srt, q)) for q in qs) + " ")
mc = [R.randrange(30) for _ in range(2000)]; c = collections.Counter(mc); first = {}
for i, x in enumerate(mc): first.setdefault(x, i)
w("mc.in", " ".join(map(str, mc)))
w("mc.out", " ".join(str(x) for x in sorted(c, key=lambda x: (-c[x], first[x]))[:7]) + " ")
a = [R.randrange(400) for _ in range(500)]; b = [R.randrange(400) for _ in range(500)]
def uniq(s):
    seen = set(); return [x for x in s if not (x in seen or seen.add(x))]
sb = set(b)
w("set.in", " ".join(map(str, a + b)))
w("set.out", "\n".join(" ".join(map(str, l)) + " " for l in (uniq(a + b), uniq([x for x in a if x in sb]), uniq([x for x in a if x not in sb]))))
lines, outs = [], []
for _ in range(60):
    h = "".join(R.choice("ab") for _ in range(R.randrange(0, 40))); n = "".join(R.choice("ab") for _ in range(R.randrange(0, 6)))
    lines += [h, n]; outs.append(str(h.find(n)))
w("find.in", "\n".join(lines) + "\n"); w("find.out", "\n".join(outs))
rows, outs = [], []
for _ in range(80):
    x = R.randrange(-10**6, 10**6); y = R.choice([1, -1]) * R.randrange(1, 10**4); m = R.choice([1, 2, 97, 10**9 + 7, 2**61 - 1, 2**62 + 135])
    q, r = divmod(x, y); rows += [x, y, m]
    outs.append(f"{math.gcd(x, y)} {abs(x * y) // math.gcd(x, y)} {q} {r} {pow(x, abs(y), m)} {math.isqrt(abs(x))}")
w("math.in", " ".join(map(str, rows))); w("math.out", "\n".join(outs))
big = [R.randrange(2**63) for _ in range(100)] + [k * k - d for k in (2**31, 3037000499) for d in (0, 1)]
w("isq.in", " ".join(map(str, big))); w("isq.out", " ".join(str(math.isqrt(v)) for v in big) + " ")
pr = [p for p in range(2, 5000) if all(p % d for d in range(2, int(p ** .5) + 1))]
w("sieve.out", " ".join(map(str, pr)) + " ")
lx, outs = [], []
for _ in range(100):
    u = [R.randrange(3) for _ in range(R.randrange(4))]; v = [R.randrange(3) for _ in range(R.randrange(4))]
    lx += [len(u)] + u + [len(v)] + v; outs.append(str((u > v) - (u < v)))
w("lex.in", " ".join(map(str, lx))); w("lex.out", "".join(outs))
print("ok")
PY
)
w13dbad=""
[ "$(gin ':q←s\\‹bisect›;:r←s\\‹bisectr›;ℤ"300↑→s300↓"′q€⍕␤′r€⍕' < "$TMP/w13d_bis.in")" = "$(cat "$TMP/w13d_bis.out")" ] || w13dbad="$w13dbad [bisect]"
[ "$(gin 'ℤ7‹mostcommon›⍕' < "$TMP/w13d_mc.in")" = "$(cat "$TMP/w13d_mc.out")" ] || w13dbad="$w13dbad [mostcommon]"
[ "$(gin 'ℤ"500↑→a500↓→b←a←b‹union›⍕␤←a←b‹inter›⍕␤←a←b‹diff›⍕' < "$TMP/w13d_set.in")" = "$(cat "$TMP/w13d_set.out")" ] || w13dbad="$w13dbad [sets]"
[ "$(gin '{⏎[→h⏎_←h\\‹find›Ṅ␤0⋄_1]}' < "$TMP/w13d_find.in")" = "$(cat "$TMP/w13d_find.out")" ] || w13dbad="$w13dbad [find]"
[ "$(gin '⊡t"0⊇⇒a"1⊇⇒b2⊇⇒m⇐a⇐b‹gcd›Ṅ“ “🗲⇐a⇐b‹lcm›Ṅ“ “🗲⇐a⇐b‹divmod›\\Ṅ“ “🗲Ṅ“ “🗲⇐a⇐b‹abs›⇐m‹powmod›Ṅ“ “🗲⇐a‹abs›‹isqrt›Ṅ␤0;ℤ3‹chunk›′t€_' < "$TMP/w13d_math.in")" = "$(cat "$TMP/w13d_math.out")" ] || w13dbad="$w13dbad [math]"
[ "$(gin 'ℤ′‹isqrt›€⍕' < "$TMP/w13d_isq.in")" = "$(cat "$TMP/w13d_isq.out")" ] || w13dbad="$w13dbad [isqrt]"
[ "$(gin '5000‹sieve›⍕' < /dev/null)" = "$(cat "$TMP/w13d_sieve.out")" ] || w13dbad="$w13dbad [sieve]"
[ "$(gin ':g‹_w›→u‹_w›←u\\‹lexcmp›Ṅ;⊡‹_w›←l"0⊇⇒c1↓"⇐c↑\\⇐c↓→l;ℤ→l100⍳′g€_' < "$TMP/w13d_lex.in")" = "$(cat "$TMP/w13d_lex.out")" ] || w13dbad="$w13dbad [lexcmp]"
[ "$w13dpy" = ok ] && [ -z "$w13dbad" ] \
  && ok "‹bisect› ‹bisectr› ‹mostcommon› ‹union› ‹inter› ‹diff› ‹find› ‹gcd› ‹lcm› ‹divmod› ‹powmod› ‹isqrt› ‹sieve› ‹lexcmp› agree with Python on random inputs (moduli up to 2^62)" \
  || no "W13-D differential:$w13dbad"
# The oracle compiles the same prelude to the same behaviour.
w13dp='5⍳2*3‹bisect›Ṅ“mississippi“⊃2‹mostcommon›⊐“abcab“⊃“bcd“⊃‹inter›⊐:e2∣;5⍳′e‹countif›Ṅ7⍳3‹chunk›⍕3 200 1000000007‹powmod›Ṅ30‹sieve›⍕“abababc“⊃“ababc“⊃‹find›Ṅ“Hi“⊃‹upper›⊐'
[ "$(printf '%s' "$w13dp" | gref)" = "$(printf '%s' "$w13dp" | gc)" ] && [ "$(printf '%s' "$w13dp" | gc)" = "2isbc3[0 1 2] [3 4 5] [6] 1363181652 3 5 7 11 13 17 19 23 29 2HI" ] \
  && ok "oracle: golfref runs the W13-D words identically" || no "W13-D oracle: $(printf '%s' "$w13dp" | gc)"

# === W13-E ===
echo "W13-E: the LeetCode library (graphs, grids, union-find, DP, heaps, monotonic stacks, combinatorics streams)"
# Helpers for the cases: k parses "1 2 3" into a list, l a string, m "1 2;3 4" into a list of lists.
w13ep=':k32‹split›′‹num›€;:l⊃k;:m⊃59‹split›′k€;:h⌫0;:z"′h€⌫⌫;:p1-;:f⌫;'
w13ebad=""
while IFS='|' read -r w13ex w13ew; do
  [ -z "$w13ex" ] && continue
  w13eg=$(printf '%s' "$w13ep$w13ex" | gc 2>&1 | tr '\n' '/' | sed 's/ *\/*$//')
  [ "$w13eg" = "$w13ew" ] || w13ebad="$w13ebad [$w13ex => $w13eg]"
done <<'W13ECASES'
5“0 1 1 2 0 2 3 4“l‹adj›⍕|[1 2] [0 2] [1 0] [4] [3]
5“0 1;1 2;0 2;3 4“m‹dadj›⍕|[1 2] [2] [] [4] []
3“0 1 5 1 2 7“l‹wadj›⍕|[1 5] [0 5 2 7] [1 7]
3“0 1 5;1 2 7“m‹dwadj›⍕|[1 5] [2 7] []
5“0 1 1 2 0 2 3 4“l‹adj›0‹bfs›⍕|0 1 1 -1 -1
6“0 1 1 2 0 2 3 4“l‹adj›‹comps›⍕|0 0 0 1 1 2
4“0 1;1 2;0 2;3 0“m‹dadj›‹toposort›[⍕]|3 0 1 2
3“0 1;1 2;2 0“m‹dadj›‹toposort›[⍕⋄“cycle“🗲]|cycle
4“0 1 5;1 2 1;0 2 9;2 3 1“m‹dwadj›0‹dijkstra›⍕|0 5 6 7
5“0 1 5;1 2 1;0 2 9;2 3 1“m‹wadj›3‹dijkstra›⍕|7 2 1 0 -1
4“0 7“l‹adj›|GOLF: vertex out of range
3 4⍳‹dadj›0‹bfs›⍕|GOLF: vertex out of range
“1 2 3;4 5 6“m"1 2‹gget›Ṅ"0 1 9‹gset›⍕_|6[1 9 3] [4 5 6]
“1 2 3;4 5 6“m"‹transpose›⍕␤"‹rot90›⍕␤"0 0‹nbrs4›⍕␤"1 1‹nbrs4›⍕␤"0 1‹nbrs8›⍕␤"1 2‹nbrs8›⍕_|[1 4] [2 5] [3 6] /[4 1] [5 2] [6 3] /[0 1] [1 0] /[0 1] [1 0] [1 2] /[0 0] [0 2] [1 0] [1 1] [1 2] /[0 1] [0 2] [1 1]
“1 1 0 0 0;1 1 0 0 0;0 0 1 0 0;0 0 0 1 1“m′p‹gcomps›Ṅ|3
“1 0 1;0 1 0;1 0 1“m′p‹gcomps›Ṅ “1 1 1;1 0 1;1 1 1“m′p‹gcomps›Ṅ “1;1 1 1“m′p‹gcomps›Ṅ|511
:c\\⊕\\1-;0“1 0 1;0 1 0;1 0 1“m′c‹gcomps›ṄṄ|59
5‹uf›"‹ucount›Ṅ0 1‹uunion›Ṅ3 4‹uunion›Ṅ1 0‹uunion›Ṅ"‹ucount›Ṅ"1‹ufind›Ṅ"0‹ufind›Ṅ"4‹ufind›Ṅ1 4‹uunion›Ṅ"‹ucount›Ṅ"3‹ufind›Ṅ⍕|50013003020-4 0 -1 0 3 2
3‹uf›1±‹ufind›|GOLF: vertex out of range
:c\\⊕\\;0 ′c‹memo›→‹F› 7←‹F›⍎Ṅ 7←‹F›⍎Ṅ 8←‹F›⍎Ṅ Ṅ|7782
:g"0⊇\\1⊇+;′g‹memo›→‹G›1 2‹_13e_pair›←‹G›⍎Ṅ1 2‹_13e_pair›←‹G›⍎Ṅ|33
⊡s⇒j⇒i⇐i[_1^]⇐j[_1^]"⇐i1-⊇⇐j⊇\\⇐i⊇⇐j1-⊇+;5 5′s‹table2›⍕|[1 1 1 1 1] [1 2 3 4 5] [1 3 6 10 15] [1 4 10 20 35] [1 5 15 35 70]
:c\\⊕\\;0 1 4′c‹times›ṄṄ 5 0′⊕‹times›Ṅ|145
⊡c⇒j⇒i_⊕0;0 3 4′c‹table2›≢Ṅ Ṅ|312
⊡c⇒i⇒t⊕0;0 5′c‹table1›≢ṄṄ|55
“5 3 8 1 9 2 7“l"‹heapify›"⍕␤‹pqpop›Ṅ‹pqpop›Ṅ‹pqpop›Ṅ_␤"3‹nsmallest›⍕␤"3‹nlargest›⍕␤"99‹nlargest›⍕␤0‹nsmallest›≢Ṅ|1 3 2 5 9 8 7 /123/1 2 3 /9 8 7 /9 8 7 5 3 2 1 /0
‹pq›5“e“‹pq2push›1“a“‹pq2push›3“c“‹pq2push›"≢Ṅ‹pq2pop›🗲Ṅ‹pq2pop›🗲Ṅ‹pq2pop›🗲Ṅ‹pq2pop›|6a1c3e5GOLF: pop from empty
‹pq›0→i{←i7*11%"‹pq2push›←i1+"→i20≡}{‹pq2pop›Ṅ32)Ṅ32)"≢0≡}⌫|0 0 0 0 1 1 1 1 2 2 2 2 3 3 3 3 4 4 5 5 5 5 6 6 6 6 7 7 7 7 8 8 9 9 9 9 10 10 10 10
:‹g›‹pq›‹pq2pop›;′‹g›‹catch›⊐|pop from empty
“3 1 2“l"‹nextgreater›⍕"‹nextsmaller›⍕"‹prevgreater›⍕‹prevsmaller›⍕|-1 2 -1 1 -1 -1 -1 0 0 -1 -1 1
“2 1 2 4 3“l‹nextgreater›⍕|3 2 3 -1 -1
“1 2 3“l"‹nextperm›Ṅ⍕"‹nextperm›Ṅ⍕"‹nextperm›Ṅ⍕"‹nextperm›Ṅ⍕"‹nextperm›Ṅ⍕"‹nextperm›Ṅ⍕_|01 3 2 02 1 3 02 3 1 03 1 2 03 2 1 11 2 3
“1 2 3“l‹perms›‹sshow›|[1 2 3] [1 3 2] [2 1 3] [2 3 1] [3 1 2] [3 2 1]
“1 2 3 4“l2‹combs›‹sshow›|[1 2] [1 3] [1 4] [2 3] [2 4] [3 4]
“1 2 3“l0‹combs›‹sshow›␤“1 2 3“l4‹combs›‹sshow›␤“1 2 3“l3‹combs›‹sshow›␤“1 2 3“l1±‹combs›‹sshow›|[] //[1 2 3]
0⍳‹perms›‹sshow›␤0⍳‹subsets›‹sshow›␤0⍳3⍳‹cartesian›‹sshow›␤3⍳0⍳‹cartesian›‹sshow›␤“1 2“l“7 8 9“l‹cartesian›‹sshow›|[] /[] ///[1 7] [1 8] [1 9] [2 7] [2 8] [2 9]
5⍳"⌫‹perms›|GOLF: use after free
63⍳‹subsets›|GOLF: too many subsets
‹heapstats›_→b 7⍳→l ←l‹perms›0′f‹sfold›_ ←l3‹combs›0′f‹sfold›_ ←l‹subsets›0′f‹sfold›_ ←l←l‹cartesian›0′f‹sfold›_ ←l⌫ 4⍳→l ←l‹perms›‹sfree› ←l‹perms›⍞_⌫‹sfree› ←l⌫‹heapstats›_←b-Ṅ|0
“0 1;1 2;2 0“m→e ‹heapstats›_→b 3←e‹dadj›"‹toposort›_z 5←e‹adj›z ‹heapstats›_←b-Ṅ|0
“0 1 5;1 2 1;0 2 9;2 3 1“m→e ‹heapstats›_→b 4←e‹dwadj›"0‹dijkstra›⌫z 4←e‹wadj›"2‹dijkstra›⌫"‹comps›⌫"0‹bfs›⌫z ‹heapstats›_←b-Ṅ|0
“1 0 1;0 1 1“m→g ‹heapstats›_→b ←g′p‹gcomps›_←g‹transpose›z←g‹rot90›z←g0 0‹nbrs4›z←g1 1‹nbrs8›z ‹heapstats›_←b-Ṅ|0
‹heapstats›_→b 9⍳"‹heapify›⌫"4‹nsmallest›⌫"4‹nlargest›⌫"‹nextgreater›⌫"‹prevsmaller›⌫⌫ 10‹uf›"1 2‹uunion›_⌫ 5 3′⊕‹times›_ ‹heapstats›_←b-Ṅ_|0
7 9 5“0 1 1 2 0 2 3 4“l‹_dg36›0‹_dg71›⍕ṄṄ|0 1 1 -1 -1 97
W13ECASES
[ -z "$w13ebad" ] && ok "W13-E words: results, errors, use after free, flat ‹heapstats›, threading counters, stack untouched" \
  || no "W13-E cases:$w13ebad"
# REFERENCE.md's examples print what they say.
w13ebad=""; w13en=0
while IFS= read -r w13el; do
  w13ex=${w13el%%  ->*}; w13ex=${w13ex%"${w13ex##*[! ]}"}; w13ew=${w13el##*->  }; w13en=$((w13en+1))
  [ "$(printf '%s' "$w13ex" | gc 2>&1 | sed 's/ *$//')" = "$w13ew" ] || w13ebad="$w13ebad [$w13ex]"
done < <(sed -n '/^### LeetCode library: graphs, grids, DP, heaps, combinatorics$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w13ebad" ] && [ "$w13en" -ge 25 ] && ok "REFERENCE.md's LeetCode-library examples ($w13en) print what they say" \
  || no "W13-E REFERENCE examples ($w13en):$w13ebad"
# Random graphs and grids against Python: bfs, comps, toposort, dijkstra,
# union-find, gcomps (the Islands rule), nsmallest, the monotonic stacks.
rm -rf "$TMP/w13e"; mkdir -p "$TMP/w13e"
python3 - "$TMP/w13e" <<'PYEOF'
import sys, random, heapq
from collections import deque
T = sys.argv[1]; R = random.Random(1313)
progs, want = [], []
for t in range(6):
    n = R.randint(1, 30); m = R.randint(0, 60)
    E = [(R.randrange(n), R.randrange(n), R.randint(1, 20)) for _ in range(m)]
    flat = "".join(f"{u}⍆{v}⍆" for u, v, w in E); wflat = "".join(f"{u}⍆{v}⍆{w}⍆" for u, v, w in E)
    adj = [[] for _ in range(n)]; dag = [[] for _ in range(n)]
    for u, v, w in E: adj[u].append((v, w)); adj[v].append((u, w))
    s = R.randrange(n)
    d = [-1] * n; d[s] = 0; q = deque([s])
    while q:
        u = q.popleft()
        for v, w in adj[u]:
            if d[v] < 0: d[v] = d[u] + 1; q.append(v)
    progs.append(f"{n}Ṿ{flat}‹adj›{s}‹bfs›⍕␤"); want.append(" ".join(map(str, d)))
    lab = [-1] * n; k = 0
    for i in range(n):
        if lab[i] < 0:
            lab[i] = k; st = [i]
            while st:
                u = st.pop()
                for v, w in adj[u]:
                    if lab[v] < 0: lab[v] = k; st.append(v)
            k += 1
    progs.append(f"{n}Ṿ{flat}‹adj›‹comps›⍕␤"); want.append(" ".join(map(str, lab)))
    D = [-1] * n; h = [(0, s)]
    while h:
        c, u = heapq.heappop(h)
        if D[u] >= 0: continue
        D[u] = c
        for v, w in adj[u]:
            if D[v] < 0: heapq.heappush(h, (c + w, v))
    progs.append(f"{n}Ṿ{wflat}‹wadj›{s}‹dijkstra›⍕␤"); want.append(" ".join(map(str, D)))
    p = list(range(n))
    def f(x):
        while p[x] != x: x = p[x]
        return x
    cnt = n
    for u, v, w in E:
        a, b = f(u), f(v)
        if a != b: p[a] = b; cnt -= 1
    progs.append(f"{n}‹uf›→u Ṿ{flat}→e 0→i{{←i←e≢≡⋄←u←e←i⊇←e←i1+⊇‹uunion›__⇡i⇡i}}←u‹ucount›Ṅ␤"); want.append(str(cnt))
    # a DAG: edges low -> high only, then Kahn in index order
    DE = [(min(u, v), max(u, v)) for u, v, w in E if u != v]
    for u, v in DE: dag[u].append(v)
    ind = [0] * n
    for u, v in DE: ind[v] += 1
    q = deque(i for i in range(n) if ind[i] == 0); order = []
    while q:
        u = q.popleft(); order.append(u)
        for v in dag[u]:
            ind[v] -= 1
            if ind[v] == 0: q.append(v)
    dflat = "".join(f"{u}⍆{v}⍆" for u, v in DE)
    progs.append(f"{n}Ṿ{dflat}‹dadj›‹toposort›[⍕]␤"); want.append(" ".join(map(str, order)))
    a = [R.randint(-9, 9) for _ in range(R.randint(0, 25))]
    lit = "Ṿ" + "".join(f"{v}⍆" if v >= 0 else f"{-v}±⍆" for v in a)
    def mono(a, rng, better):
        out = [-1] * len(a); st = []
        for i in rng:
            while st and not better(a[st[-1]], a[i]): st.pop()
            out[i] = st[-1] if st else -1; st.append(i)
        return out
    fw, bw = range(len(a)), range(len(a) - 1, -1, -1)
    for name, rng, b in (("nextgreater", bw, lambda x, y: x > y), ("nextsmaller", bw, lambda x, y: x < y),
                         ("prevgreater", fw, lambda x, y: x > y), ("prevsmaller", fw, lambda x, y: x < y)):
        progs.append(f"{lit}‹{name}›⍕␤"); want.append(" ".join(map(str, mono(a, rng, b))))
    kk = R.randint(0, len(a) + 1)
    progs.append(f"{lit}{kk}‹nsmallest›⍕␤{lit}{kk}‹nlargest›⍕␤")
    want.append(" ".join(map(str, sorted(a)[:kk]))); want.append(" ".join(map(str, sorted(a, reverse=True)[:kk])))
    rr, cc = R.randint(1, 12), R.randint(1, 12)
    g = [[R.choice("01") for _ in range(cc)] for _ in range(rr)]
    seen = [[0] * cc for _ in range(rr)]; isl = 0
    for i in range(rr):
        for j in range(cc):
            if g[i][j] == "1" and not seen[i][j]:
                isl += 1; seen[i][j] = 1; st = [(i, j)]
                while st:
                    y, x = st.pop()
                    for v, u in ((y+1, x), (y-1, x), (y, x+1), (y, x-1)):
                        if 0 <= v < rr and 0 <= u < cc and g[v][u] == "1" and not seen[v][u]:
                            seen[v][u] = 1; st.append((v, u))
    progs.append(":q49-;“" + ";".join("".join(r) for r in g) + "“⊃59‹split›′q‹gcomps›Ṅ␤"); want.append(str(isl))
open(f"{T}/p.golfj", "w", encoding="utf-8").write("".join(progs))
open(f"{T}/want", "w").write("\n".join(want) + "\n")
PYEOF
[ "$(gcp < "$TMP/w13e/p.golfj" | sed 's/ *$//')" = "$(cat "$TMP/w13e/want")" ] \
  && ok "random graphs, sequences and grids: bfs comps dijkstra uunion toposort, the four monotonic stacks, nsmallest/nlargest and gcomps match Python" \
  || no "W13-E vs Python: $(diff <(gcp < "$TMP/w13e/p.golfj" | sed 's/ *$//') "$TMP/w13e/want" | head -4 | tr '\n' ' ')"
# The oracle agrees on a mixed program; every digraph alias calls its word.
w13eo='5Ṿ0⍆1⍆1⍆2⍆3⍆4⍆‹adj›"0‹bfs›⍕‹comps›⍕:p49-;“110;010;001“⊃59‹split›′p‹gcomps›Ṅ3⍳‹perms›‹sshow›Ṿ2⍆1⍆5⍆3⍆‹nextgreater›⍕5‹uf›0 1‹uunion›_‹ucount›Ṅ'
[ "$(printf '%s' "$w13eo" | gref)" = "$(printf '%s' "$w13eo" | gc)" ] && [ -n "$(printf '%s' "$w13eo" | gc)" ] \
  && ok "golfref runs the W13-E words identically" || no "W13-E oracle"
w13ebad=""
for w13ed in 6E:nextgreater 6F:toposort 70:perms 71:bfs 72:rot90 73:subsets 74:table1 75:uunion 76:ufind 77:dijkstra 78:cartesian 79:memo 7A:transpose 35:nbrs4 36:adj 37:gcomps 38:nbrs8 39:combs; do
  grep -a -qF ":‹_dg${w13ed%%:*}›‹${w13ed#*:}›;" lib/prelude.golfj || w13ebad="$w13ebad ${w13ed}"
  grep -qF "‹_dg${w13ed%%:*}›" REGISTRY.md || w13ebad="$w13ebad registry:${w13ed}"
done
[ -z "$w13ebad" ] && [ "$(grep -a -c '^:‹_dg[3-7][0-9A-F]›' lib/prelude.golfj)" -ge 18 ] \
  && ok "the 18 W13-E digraphs (ʘn…ʘz, ʘ5…ʘ9) are defined as ‹_dgHH› aliases and listed in REGISTRY.md" || no "W13-E digraphs:$w13ebad"
# The prelude section stays free of the raw swap byte (gtools' decode round trip).
[ "$(sed -n '/^# ===== W13-E =====$/,/^# ===== W13-[A-DF-Z]/p' lib/prelude.golfj | grep -a -v '^ *#' | grep -a -c '\\\\')" = 0 ] \
  && ok "the W13-E prelude section has no swap byte" || no "W13-E section uses the swap byte"

# === W13-G ===
echo "W13-G: atoms as the function of € ⌿ ⇤ ⍁ ⍀ ⍸ ⊞ run inline (fast paths), with the general path's results and errors"
# Recognition: ‹_13g_kind› f -> f k (1..5 + - * ⌈ ⌊, 6..11 ⊕ ⊖ ± ² ⊗ ⊘, 0 any other f).
w13g=""; for w13ga in ′+ ′- ′* ′⌈ ′⌊ ′∔ ′∸ ′⨰ ′⩌ ′⩍ ′⊕ ′⊖ ′± ′² ′⊗ ′⊘ ':f+;′f' ':g1+;′g' ′+′⊕∘ ′≡; do w13g="$w13g$w13ga‹_13g_kind›Ṅ_32)"; done
[ "$(printf '%s' "$w13g" | gc)" = "1 2 3 4 5 1 2 3 4 5 6 7 8 9 10 11 1 0 0 0 " ] \
  && ok "‹_13g_kind› names the sixteen atoms and words (and a word whose body is ′+'s bytes), 0 for anything else" || no "W13-G kind"
# Every word with every atom, fast (′atom) against the general path (the same
# atom wrapped so that its bytes differ, `:s+0﹢;`), one program per list and
# side: flat lists with negatives (odd and even lengths: the single head
# element and the paired loop), lists of lists (each element then goes to ∔ …
# from inside the fast loop), and the empty list.  The unary atoms get the
# list + 50: ⊘ of a negative is in the tag band, and ⍕ would print it as a list.
# (W16: compiled pruned, gcp: with the whole prelude the biggest pass the
# 192 KB image cap.)
w13gbad=""
for w13gl in '41⍳17-' '40⍳9-' '7⍳′⍳€' '0⍳' '1⍳9+'; do
  w13gp=""; w13gs=""
  for w13ga in + - '*' ⌈ ⌊ ∔ ∸ ⨰ ⩌ ⩍; do
    w13gws="0′A⇤ ′A⍀ ′A⍸ \"′A⊞ 3⍳′A⊞"; case "$w13gl" in 0*) ;; *) w13gws="$w13gws ′A⍁";; esac
    for w13gw in $w13gws; do
      w13gp="$w13gp$w13gl${w13gw/A/$w13ga}\"T[⍕⋄Ṅ]␤"; w13gs="$w13gs:s${w13ga}0﹢;$w13gl${w13gw/A/s}\"T[⍕⋄Ṅ]␤"
    done
  done
  case "$w13gl" in 7*) ;; *) for w13ga in ⊕ ⊖ ± ² ⊗ ⊘; do for w13gw in ′A€ ′A⌿; do
    w13gp="$w13gp${w13gl}50+${w13gw/A/$w13ga}⍕␤"; w13gs="$w13gs:s${w13ga}0﹢;${w13gl}50+${w13gw/A/s}⍕␤"; done; done;; esac
  # pruned (gcp): with the whole prelude these programs pass the image cap

  w13go=$(printf '%s' "$w13gp" | gcp 2>&1)
  { [ -n "$w13go" ] && [ "$w13go" = "$(printf '%s' "$w13gs" | gcp 2>&1)" ]; } || w13gbad="$w13gbad [$w13gl]"
done
[ -z "$w13gbad" ] && ok "each fast path prints what the general path prints (10 binary atoms × ⇤ ⍀ ⍸ ⊞ ⍁, 6 unary × € ⌿; flat, nested and empty lists)" \
  || no "W13-G fast vs general, on the lists:$w13gbad"
[ "$(printf '%s' '“31415“⊃48-′⌈⍀⍕␤5⍳"′*⊞⍕␤40⍳0′+⇤Ṅ␤6⍳′⊖⌿⍕␤3⍳′⍳€"′+⊞⍕␤5⍳1+′*⍁Ṅ' | gc)" = "$(printf '3 3 4 4 5 \n0 1 4 9 16 \n780\n1 \n[] [0] [0 2] \n120')" ] \
  && ok "REFERENCE's W13-G examples" || no "W13-G examples"
# Errors, in the general path's order and wording, and ‹heapstats› unchanged.
w13gc(){ printf '%s' ":g$1;′g‹catch›⊐" | gc 2>&1; }
[ "$(w13gc '5⍳"⌫′⊕€')" = "use after free" ] && [ "$(w13gc '5⍳"⌫0′+⇤')" = "use after free" ] \
  && [ "$(w13gc '3⍳5⍳"⌫′+⊞')" = "use after free" ] && [ "$(w13gc '0⍳′+⍁')" = "empty reduce" ] \
  && [ "$(w13gc '0⍳"⌫′+⍁')" = "use after free" ] \
  && [ "$(printf '%s' '3⍳′⍳€′⊕€⍕' | gc)" = "$(printf '%s' ':s⊕;3⍳′⍳€′s€⍕' | gc)" ] && [ "$(printf '%s' '3⍳′⍳€′⊕€⍕' | gc)" = "[] [1] [1 2] " ] \
  && [ "$(printf '%s' '3⍳′⍳€′±⌿≢' | gc)" = "$(printf '%s' ':s±;3⍳′⍳€′s⌿≢' | gc)" ] \
  && ok "fast paths raise use after free and empty reduce as before (catchable); a nested list goes to S5's map, as on the general path" || no "W13-G errors"
w13gh(){ printf '%s' "$1‹heapstats›ṄṄ" | gc; }
[ "$(w13gh '40⍳′⊕€_')" = "$(w13gh ':s⊕0﹢;40⍳′s€_')" ] && [ "$(w13gh '40⍳′⊘⌿_')" = "$(w13gh ':s⊘0﹢;40⍳′s⌿_')" ] \
  && [ "$(w13gh '40⍳"′+⊞_')" = "$(w13gh ':s+0﹢;40⍳"′s⊞_')" ] && [ "$(w13gh '7⍳′⍳€′⌈⍀_')" = "$(w13gh ':s⌈0﹢;7⍳′⍳€′s⍀_')" ] \
  && [ "$(w13gh ':g5⍳"⌫′⊕€;′g‹catch›_40⍳′⊕€_')" = "$(w13gh ':s⊕0﹢;:g5⍳"⌫′s€;′g‹catch›_40⍳′s€_')" ] \
  && ok "‹heapstats› after a fast path (and after one that throws) is the general path's" || no "W13-G heapstats"
# The spill stack: n nested €s of a user word, then a fast € and ⇤ at the
# bottom.  The fast path reserves the frame the general path pushes, so the
# 4096-frame bound bites at the same depth.
w13gs(){ printf '%s' ":q_←‹n›⊖\"→‹n›0≡[1⍳′q€_⋄5⍳$2⍕6⍳0$3⇤Ṅ]0;$1→‹n›1⍳′q€_" | gc 2>&1; }
[ "$(w13gs 4095 ′⊕€ ′+)" = "1 2 3 4 5 15" ] && [ "$(w13gs 4095 ′⊕€ ′+)" = "$(w13gs 4095 ':s⊕0﹢;′s€' ′+)" ] \
  && [ "$(w13gs 4096 ′⊕€ ′+)" = "GOLF: spill stack exhausted" ] \
  && [ "$(printf '%s' ':h3⍳′⍳€"′+⊞≢;:q_←‹n›⊖"→‹n›0≡[1⍳′q€_⋄hṄ]0;4094→‹n›1⍳′q€_' | gc 2>&1)" = "3" ] \
  && [ "$(printf '%s' ':h3⍳′⍳€"′+⊞≢;:q_←‹n›⊖"→‹n›0≡[1⍳′q€_⋄hṄ]0;4095→‹n›1⍳′q€_' | gc 2>&1)" = "GOLF: spill stack exhausted" ] \
  && ok "fast paths keep the spill-stack bound: 4095 nested frames leave room for one, 4096 do not" || no "W13-G spill"
# Re-entrancy mark G (4423528): while it is at or below the spill offset a
# driver is "nested" and takes the general path (G stays: 64 inside t, which
# € runs with one frame pushed); a G above the offset is stale (a throw
# unwound past its loop) and the fast path runs and clears it.
[ "$(printf '%s' ':t5177392@4423528\store5⍳′⊕€_4423528\fetchṄ0;1⍳′t€__' | gc)" = "64" ] \
  && [ "$(printf '%s' ':t5177392@64\radd4423528\store5⍳′⊕€_4423528\fetchṄ0;1⍳′t€__' | gc)" = "0" ] \
  && [ "$(printf '%s' ':g5⍳"⌫′⊕€;′g‹catch›_4423528\fetch0≡Ṅ32)5⍳0′+⇤Ṅ32)4423528\fetchṄ' | gc)" = "0 10 0" ] \
  && ok "the re-entrancy mark sends a nested call to the general path and heals after a throw" || no "W13-G re-entrancy"

# === W13-INT ===
echo "W13-INT: the wave-1 features together (digraphs under S1, S3 output, blocks, ⍖ Ṁ, S5)"
# ʘ+€ quotes ‹_dg2B› (A's S1 on B's digraph; ʘ+ ʘ- are W13-B's test bytes),
# `ʘ- €` calls it first, and a prelude digraph (ʘ1, D's ‹abs›) quotes too.  The
# oracle agrees (selfcheck's W13-INT block checks seed == golf2).
w13ip=':‹_dg2B›⊕;:‹_dg2D›′⊖;3⍳ʘ+€⍕3⍳ʘ- €⍕3⍳3-ʘ1€⍕'
[ "$(printf '%s' "$w13ip" | gc)" = "1 2 3 -1 0 1 3 2 1 " ] && [ "$(printf '%s' "$w13ip" | gref)" = "1 2 3 -1 0 1 3 2 1 " ] \
  && ok "ʘ+€ quotes the digraph word (S1), ʘ- € calls it, ʘ1€ maps ‹abs›, golfref agrees" || no "W13-INT ʘ adverb: $(printf '%s' "$w13ip" | gc)"
# Cross-feature programs, each relying on S3 to print its one result:
# stock (S1 ⌊⍀ + Ṁ), slidemax (⍘ then S1 ⌈⊟), a ⟦⟧ key for ⍖, a digraph
# word (ʘg ‹gcd›) on S4 bare locals, S5 ⊕ on a nested list, ♯€.
w13ibad=""
while IFS='|' read -r w13ix w13ii w13iw; do
  w13ig=$(printf '%s' "$w13ii" | gin "$w13ix" 2>&1 | sed 's/ *$//')
  [ "$w13ig" = "$w13iw" ] || w13ibad="$w13ibad [$w13ix => '$w13ig']"
done <<'W13ICASES'
ℤ"⌊⍀-Ṁ|7 1 5 3 6 4|5
ℤ⍘⌈⊟|3 1 3 -1 -3 5 3 6 7|3 3 5 5 6 7
5⍳⟦3%⟧⍖||2 1 4 0 3
⊡f⇒a⇒b a b ʘg;12 18f||6
“1 2;3 4“⊃59‹split›⟦32‹split›‹num›€⟧€⊕⍕||[2 3] [4 5]
8⍳♯€||0 1 1 2 1 2 2 3
′⊕5177416⊛3⍳5177416⊙€||1 2 3
W13ICASES
[ -z "$w13ibad" ] && ok "W13 wave 1 together: stock ℤ\"⌊⍀-Ṁ, slidemax ℤ⍘⌈⊟, ⟦⟧ to ⍖, ʘg on bare locals, ⊕ on nested lists, ♯€, ⊙€ (⊙ never quotes)" \
  || no "W13-INT programs:$w13ibad"
w13io='ℤ"⌊⍀-Ṁ 5⍳⟦3%⟧⍖⍕⊡f⇒a⇒b a b ʘg;12 18fṄ“1 2;3 4“⊃59‹split›⟦32‹split›‹num›€⟧€⊕⍕'
[ "$(printf '7 1 5 3 6 4' | gin "$w13io")" = "2 1 4 0 3 6[2 3] [4 5] 5" ] \
  && [ "$(cat "$TMP/pre.gb" <(printf '%s' "$w13io" | python3 tools/codepage.py encode) | python3 boot/golfref.py | cmp -s - "$TMP/pin" && echo same)" = same ] \
  && ok "oracle: golfref emits the same binary for the cross-feature program" || no "W13-INT oracle"

# === W13-H ===
echo "W13-H: closures are data records (∘ ⊸), ⍎ dispatches on them, and the heap is not executable"
# The brk heap's mapping, read from /proc/self/maps by the program itself: at
# startup and after a 3M-cell list grew it, every [heap] line is rw-p (W12-O2
# had it rwxp).  The jump test (a `ret` byte on the heap made the flush hook)
# is in the M-CHAIN block above; its control here: the hook pointed at an
# image word returns normally, so the fault there is the heap's NX alone.
w13hm(){ printf '%s' "$1“/proc/self/maps“⊃‹readfile›⊐" | gc | grep '\[heap\]'; }
w13hm0=$(w13hm ''); w13hm1=$(w13hm '3000000⍳_ ')
[ -n "$w13hm0" ] && [ -n "$w13hm1" ] \
  && [ -z "$(printf '%s\n%s\n' "$w13hm0" "$w13hm1" | awk '$2 != "rw-p"')" ] \
  && ok "/proc/self/maps: the brk heap is rw-p (not executable), at startup and after growth" \
  || no "W13-H heap mapping: $w13hm0 / $w13hm1"
[ "$(printf '%s' ':r;7N‹flush› 1\alloc\seth 195\geth, \refr 5179792\store' | arena)" = 0 ] && [ "$(cat "$TMP/ar.out")" = 7 ] \
  && [ "$(printf '%s' '1\alloc\seth 195\geth, \geth 5179792\store 7N' | arena)" = 139 ] \
  && ok "a ret on the heap faults as a jump target; the same hook on an image word returns (the control)" \
  || no "W13-H heap jump"
# The record: [f, g, kind] for ∘ and [f, x, kind] for ⊸, kind a prelude word
# in the image (below 0x600000), the value the raw block address (an int).
w13hr=':d⊗;:i⊕;′d′i∘"⊙′d≡Ṅ"8+⊙′i≡Ṅ"16+⊙6291456<Ṅ"TṄ32)16+⊙5′i⊸"⊙′i≡Ṅ"8+⊙Ṅ32)16+⊙≡Ṅ'
[ "$(printf '%s' "$w13hr" | gc)" = "-1-1-11 -15 0" ] && [ "$(printf '%s' "$w13hr" | gref)" = "-1-1-11 -15 0" ] \
  && ok "∘ and ⊸ build records [f g kind] / [f x kind]: cells as documented, kind in the image, two kinds (golf2 and the oracle)" \
  || no "W13-H record: $(printf '%s' "$w13hr" | gc)"
# ⍎ on every kind of function value: a word, an atom thunk, a ⟦⟧ block, a
# long-named word, a compose, a bind, records of records, through €/⇤/⍀/⊞/⌿.
w13hx=':d⊗;:‹i›⊕;5′d⍎Ṅ32)5′⊕⍎Ṅ32)5⟦3*⟧⍎Ṅ32)5′‹i›⍎Ṅ32)5′d′‹i›∘⍎Ṅ32)5 2′+⊸⍎Ṅ32)5 2′+⊸′d∘⍎Ṅ32)1 2′+⊸′d∘⊸⍎Ṅ32)4⍳′+′⊕∘⍀⍕3⍳1′+⊸′d∘€⍕3⍳0′+′d∘⇤Ṅ32)3⍳"′+′d∘⊞⍕4⍳2′∣⊸⌿⍕'
w13hxw='10 6 15 6 11 7 14 6 0 2 5 9 2 4 6 8 0 4 8 0 2 '
[ "$(printf '%s' "$w13hx" | gc)" = "$w13hxw" ] && [ "$(printf '%s' "$w13hx" | gref)" = "$w13hxw" ] \
  && ok "⍎ runs words, atom thunks, ⟦⟧ blocks, long names, ∘, ⊸ and records of records; € ⍀ ⇤ ⊞ ⌿ take records (the W13-G atom paths never mistake one)" \
  || no "W13-H exec kinds: $(printf '%s' "$w13hx" | gc)"
# Threading contract: a record's function sees the caller's stack directly
# under its argument (here the 5 below the list), through ∘ and ⊸ alike.
[ "$(printf '%s' '5 3⍳⟦&+⟧′⊕∘€⍕Ṅ32)5 3⍳0⟦+&+⟧⊸€⍕Ṅ' | gc)" = "6 7 8 5 5 6 7 5" ] \
  && ok "threading contract through a compose and a bind (the caller's 5 under each element)" || no "W13-H threading"
# Use after free: ⌫ of a ∘ or ⊸ record, then ⍎ (directly, or as €'s function)
# is GOLF: use after free, catchable (`30⍳`, not `3⍳`: €'s 4-cell result block
# would reuse the freed record, the stale-copy case nothing catches); a record freed and handed out again to a
# new closure runs the new one; double free is unchanged.
[ "$(w110 '5′⊕⊸"⌫⍎')" = "rc=1 0 GOLF: use after free" ] && [ "$(w110 '30⍳′⊕′⊗∘"⌫ €')" = "rc=1 0 GOLF: use after free" ] \
  && [ "$(printf '%s' ':f5′⊕⊸"⌫⍎;′f‹catch›⊐ :g′⊕′⊗∘"⌫5\\⍎;′g‹catch›⊐ 9′⊕⊸"⌫_ 4′⊗′⊕∘⍎Ṅ' | gc)" = "use after freeuse after free9" ] \
  && [ "$(w110 '7′⊕⊸"⌫⌫')" = "rc=1 0 GOLF: double free" ] \
  && ok "⍎ of a freed ∘/⊸ record: GOLF: use after free (catchable); reuse by a new closure runs it; double free unchanged" \
  || no "W13-H use after free"
# Records nest deep: ∘ over ∘ 2000 times (each adds one), ⊸ over ⊸ 2000
# times (each pushes the one inside and ⍎s it), 3000-deep recursion through a bind.
w13hd='′⊕→f 0→i{←f′⊕∘→f ←i1+"→i2000<1+}0←f⍎Ṅ32)′⊕→g 0→i{←g′⍎⊸→g ←i1+"→i2000<1+}0←g⍎Ṅ32)'
w13hd="$w13hd"':‹r›"[⋄⊖←‹R›⍎];0⟦+‹r›⟧⊸→‹R›3000‹r›Ṅ'
[ "$(printf '%s' "$w13hd" | gc)" = "2001 1 0" ] \
  && ok "records nest: ∘ 2000 deep, ⊸ 2000 deep, 3000-deep recursion through a bind" || no "W13-H deep: $(printf '%s' "$w13hd" | gc)"
# ⍎'s template: one compare against the heap floor, a call on code, a call
# through cell 2 on a record.
python3 - <<'PY' && ok "mkblob2: ⍎ is pop / cmp rax,0x600000 / jb / push; call [rax+16] / call rax (17 bytes, heap floor = RSTACK_TOP)" || no "W13-H template"
import sys; sys.path.insert(0, "tools"); import mkblob2 as m
t = bytes(m.OVERRIDES[0x8D])
assert t == bytes.fromhex("58 48 3d 00 00 60 00 72 06 50 ff 50 10 eb 02 ff d0"), t.hex()
assert m.EXEC_FLOOR == m.RSTACK_TOP and m.EXEC_KIND == 16
PY
# Nothing in the prelude asks for PROT_EXEC any more (mprotect is syscall 10;
# the only mprotect left is STARTUP2's guard page, PROT_NONE).
! grep -a -v '^ *#' lib/prelude.golfj | grep -a -qF '10\sys' \
  && grep -a -q '===== W13-H =====' lib/prelude.golfj \
  && grep -q 'W13-H' REFERENCE.md && grep -q 'W13-H' DESIGN.md && grep -q 'W13-H' REGISTRY.md \
  && ok "no mprotect in the prelude; REFERENCE, DESIGN and REGISTRY describe W13-H" || no "W13-H docs / mprotect"
# golfgdb names the frames of a call through a record: the return address of
# ⍎'s `call [rax+16]` counts (golf-bt walks ‹inner› ‹outer› ‹_13h_cmp› (top level)).
if command -v gdb >/dev/null 2>&1 && [ "$(gdb -nx -batch -ex 'python print(4*4)' 2>/dev/null)" = 16 ]; then
  mkdir -p "$TMP/w13h"
  printf '%s' ':‹inner›6;:‹outer›‹inner›;′‹outer›′⊕∘⍎Ṅ' > "$TMP/w13h/c.golfj"
  printf '%s\n' 'golf-break inner' run golf-bt continue > "$TMP/w13h/cmds"
  w13hg=$(cd "$TMP/w13h" && "$EXP/tools/golfc" -j -g c.golfj c >/dev/null 2>&1 && "$EXP/tools/golfgdb" --batch-script cmds ./c 2>&1)
  [ "$(echo "$w13hg" | grep -E '^#[0-9]' | sed 's/.* in //; s/+.*//' | tr '\n' ' ')" = "‹inner› ‹outer› ‹_13h_cmp› (top level) " ] \
    && ok "golfgdb: golf-bt through a ∘ record (‹inner› ‹outer› ‹_13h_cmp› (top level))" || no "W13-H golfgdb: $w13hg"
else
  ok "golfgdb through a record (skipped: no gdb with Python)"
fi

# === W13-I ===
echo "W13-I: golfc compiles only the prelude a program reaches (tools/golfprune.py); -P keeps it all"
mkdir -p "$TMP/w13i/lib"
w13ic(){ printf '%s' "$2" > "$TMP/w13i/$1.golfj"; (cd "$TMP/w13i" && "$EXP/tools/golfc" ${3:-} -j "$1.golfj" "$1" 2>&1 && ./"$1"); }
w13isz(){ stat -c%s "$TMP/w13i/$1"; }
# The trivial program: the prelude's top-level code and what it reaches only.
w13ic one '1Ṅ' >/dev/null; w13ic onep '1Ṅ' -P >/dev/null
(cd "$TMP/w13i" && GOLFC_FULL=1 "$EXP/tools/golfc" -j one.golfj onee)
printf '%s' '1Ṅ' | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$TMP/w13i/onef"
[ "$("$TMP/w13i/one")" = 1 ] && [ "$(w13isz one)" -lt 34816 ] && cmp -s "$TMP/w13i/onep" "$TMP/w13i/onef" && cmp -s "$TMP/w13i/onee" "$TMP/w13i/onef" \
  && ok "1Ṅ is a $(w13isz one)-byte binary ($(w13isz onef) with the whole prelude); golfc -P and GOLFC_FULL=1 are the old binary byte for byte" \
  || no "W13-I trivial: $(w13isz one) / $(w13isz onef)"
# The split is exact: with every name reached, the pruned prelude IS the
# prelude; with few, the dropped definitions leave their newlines (prelude
# line numbers stay put) and every top-level byte stays.
python3 - "$TMP/pre.gb" "$EXP/tools" <<'PY' && ok "golfprune: all names reached = the encoded prelude byte for byte; for 1Ṅ the same newlines, every top-level byte, a quarter of the bytes at most" || no "W13-I golfprune split"
import sys
sys.path.insert(0, sys.argv[2]); import golfprune as g
pre = open(sys.argv[1], "rb").read()
items = g.split(pre)
assert b"".join(pre[it[1]:it[2]] for it in items) == pre
everything = set().union(*(it[3] for it in items if it[0] == "def"))
assert g.prune(pre, everything) == pre
small = g.prune(pre, g.refs(b"1\xc3"))
assert small.count(b"\n") == pre.count(b"\n") and len(small) < len(pre) // 4
assert all(pre[it[1]:it[2]] in small for it in items if it[0] == "top")
PY
# Reachability: each program reaches prelude words in a different way, and
# prints what it prints with the whole prelude, from a smaller binary.  ′ and
# S1 adverbs; a 3-link chain (forks through ⑂, which it never spells); a
# record header (calls ⍳ and I, unspelled); digraphs ʘg ʘl (‹_dg67› ->
# ‹gcd›); a one-byte alias (Ǧ -> ‹getor›); a long name used before the program
# defines it; an included .golfj (from lib/) and a raw .g2 include that call
# words the program never spells.
printf ':‹ig›12 18‹gcd›;' > "$TMP/w13i/lib/w13ia.golfj"
printf '\x3a\xb4il\xb5 4 6\xb4lcm\xb5;' > "$TMP/w13i/w13ib.g2"
w13ibad=""
while IFS='|' read -r w13ix w13iw; do
  w13ig=$(w13ic p "$w13ix" | sed 's/ *$//'); w13if=$(w13ic f "$w13ix" -P | sed 's/ *$//')
  { [ "$w13ig" = "$w13iw" ] && [ "$w13if" = "$w13iw" ] && [ "$(w13isz p)" -lt "$(w13isz f)" ]; } || w13ibad="$w13ibad [$w13ix => '$w13ig' / '$w13if']"
done <<'W13ICASES'
3⍳′⊕€⍕ 3⍳⊖€⍕|1 2 3 -1 0 1
⊚‹m›∑≢÷;9⍳‹m›Ṅ|4
⊜‹pt›‹x›‹y›;3 4‹pt›"‹pt-y›Ṅ‹pt-x›Ṅ|43
12 18ʘgṄ 4 6ʘlṄ|612
‹dict›"1 10‹put›"1 0ǦṄ"2 7ǦṄ|107
:f‹g›Ṅ;:‹g›5⍳"⊕‹unique›≢;f|50 1 2 3 4
⎘“w13ia.golfj“⎘“w13ib.g2“‹ig›Ṅ‹il›Ṅ|612
W13ICASES
[ -z "$w13ibad" ] && ok "quotes, adverbs, a ⊚ fork, a ⊜ record, ʘ digraphs, a one-byte alias, a forward use and both kinds of include reach their prelude words (same output as -P, smaller)" \
  || no "W13-I reachability:$w13ibad"
# The pruned source compiles to one binary in all three compilers, and
# golfc's binary is that one.
printf '%s' '5⍳⟦3%⟧⍖⍕ 12 18ʘgṄ' | python3 tools/codepage.py encode > "$TMP/w13i/x.gb"
python3 tools/golfprune.py "$TMP/pre.gb" "$TMP/w13i/x.gb" | cat - "$TMP/w13i/x.gb" > "$TMP/w13i/x.src"
"$TMP/golf2" < "$TMP/w13i/x.src" > "$TMP/w13i/x.g"; "$TMP/seed" < "$TMP/w13i/x.src" > "$TMP/w13i/x.s"
"$TMP/golf2n" < "$TMP/w13i/x.src" > "$TMP/w13i/x.n"
python3 boot/golfref.py < "$TMP/w13i/x.src" > "$TMP/w13i/x.r"
printf '%s' '5⍳⟦3%⟧⍖⍕ 12 18ʘgṄ' > "$TMP/w13i/x.golfj"; (cd "$TMP/w13i" && "$EXP/tools/golfc" -j x.golfj x)
cmp -s "$TMP/w13i/x.n" "$TMP/w13i/x.s" && cmp -s "$TMP/w13i/x.g" "$TMP/w13i/x.r" && cmp -s "$TMP/w13i/x.g" "$TMP/w13i/x" \
  && [ "$("$TMP/w13i/x")" = "2 1 4 0 3 6" ] \
  && ok "seed, golf2 and golfref emit the same binary for a pruned prelude, and it is golfc's" || no "W13-I three-way parity"
# -g maps the kept words only; a compile error still names the user's line.
(cd "$TMP/w13i" && "$EXP/tools/golfc" -g -j one.golfj one && "$EXP/tools/golfc" -P -g -j one.golfj onef)
printf '1Ṅ\n\n5qṄ\n' > "$TMP/w13i/bad.golfj"
[ "$(grep -c . "$TMP/w13i/one.map")" -lt "$(grep -c . "$TMP/w13i/onef.map")" ] && ! grep -q '^‹gcd› ' "$TMP/w13i/one.map" && grep -q '^‹gcd› ' "$TMP/w13i/onef.map" \
  && [ "$(cd "$TMP/w13i" && "$EXP/tools/golfc" -j bad.golfj bad 2>&1)" = "GOLF: undefined word q at line 3" ] \
  && ok "golfc -g maps the $(grep -c . "$TMP/w13i/one.map") kept words of 1Ṅ (-P: $(grep -c . "$TMP/w13i/onef.map")); errors keep the program's line numbers" || no "W13-I map/lines"
# The ten bench/leetcode programs: pruned and whole-prelude binaries agree on
# small generated inputs, and each is under 48 KB (125 KB before W13-I; 40 KB
# until W16 grew the prelude top level and the words queens/topk reach).
python3 bench/leetcode/gen.py 0.001 "$TMP/w13i/in" > /dev/null
w13ibad=""; w13isum=0
for w13ip in twosum parens stock longsub prodself topk islands trap slidemax queens; do
  tools/golfc -j "bench/leetcode/golf/$w13ip.golfj" "$TMP/w13i/b"; tools/golfc -P -j "bench/leetcode/golf/$w13ip.golfj" "$TMP/w13i/bf"
  w13isum=$((w13isum + $(w13isz b)))
  { [ "$("$TMP/w13i/b" < "$TMP/w13i/in/$w13ip.txt")" = "$("$TMP/w13i/bf" < "$TMP/w13i/in/$w13ip.txt")" ] && [ "$(w13isz b)" -lt 49152 ]; } \
    || w13ibad="$w13ibad $w13ip($(w13isz b))"
done
[ -z "$w13ibad" ] && ok "the ten bench/leetcode programs: the same answers pruned and whole, $((w13isum / 10)) bytes on average" || no "W13-I bench:$w13ibad"
# === W13-F ===
echo "W13-F: bench/leetcode has a hundred problems; ceilings are tight; pyg/ and the W13 forms agree with py/"
# W12-O4 (above) runs the golf solutions against README.md's ceilings.  Here:
# bench.sh and bytes.sh take their list from README.md's "Byte ceilings"
# table; each problem has golf/ py/ notes/ files, the first twenty pyg/ and
# cpp/ too, the eighty after them a gen/<name>.py; each ceiling is the
# solution's size exactly (so a shrink must lower it) and "Total N" is their sum.
w13fL=bench/leetcode; w13fbad=""; w13fsum=0; w13fk=0
w13fn=$(sed -n '/^### Byte ceilings$/,/^### /p' "$w13fL/README.md" | sed -n 's/^| \([a-z]*\) | \([0-9]*\) |$/\1 \2/p')
w13fnames=$(printf '%s\n' "$w13fn" | head -20 | cut -d' ' -f1 | tr '\n' ' ' | sed 's/ $//')   # the twenty with pyg/
for w13fs in bench.sh bytes.sh; do
  grep -q "sed -n '/^### Byte ceilings\$/,/^### /p' README.md" "$w13fL/$w13fs" || w13fbad="$w13fbad [$w13fs list]"
done
while read -r w13fp w13fc; do
  w13fk=$((w13fk + 1))
  w13ffs="golf/$w13fp.golfj py/$w13fp.py notes/$w13fp.md"
  [ $w13fk -le 20 ] && w13ffs="golf/$w13fp.golfj py/$w13fp.py pyg/$w13fp.py cpp/$w13fp.cpp" || w13ffs="$w13ffs gen/$w13fp.py"
  for w13ff in $w13ffs; do
    [ -f "$w13fL/$w13ff" ] || w13fbad="$w13fbad [missing $w13ff]"
  done
  [ "$(python3 tools/codepage.py encode < "$w13fL/golf/$w13fp.golfj" | tr -d '\n' | wc -c)" = "$w13fc" ] \
    || w13fbad="$w13fbad [$w13fp: ceiling $w13fc is not its size]"
  w13fsum=$((w13fsum + w13fc))
done <<< "$w13fn"
[ "$(printf '%s\n' "$w13fn" | wc -l)" = 100 ] && [ "$(printf '%s\n' "$w13fn" | cut -d' ' -f1 | sort -u | wc -l)" = 100 ] && [ -z "$w13fbad" ] \
  && sed -n '/^### Byte ceilings$/,/^### /p' "$w13fL/README.md" | grep -q "^Total $w13fsum:" \
  && ok "README's hundred ceilings are distinct problems with their files, each solution's exact size, total $w13fsum" \
  || no "W13-F ceilings / lists ($w13fsum):$w13fbad"
# Golfed Python gives py/'s answers on the gate's inputs (gen.py 0.001 and its edge cases).
rm -rf "$TMP/w13f"; python3 "$w13fL/gen.py" 0.001 "$TMP/w13f"; w13fbad=""
for w13fp in $w13fnames; do
  for w13fi in "$TMP/w13f/$w13fp".txt "$TMP/w13f/$w13fp"[0-9].txt; do
    [ -f "$w13fi" ] || continue
    [ "$(python3 "$w13fL/pyg/$w13fp.py" < "$w13fi" 2>&1 | tr -s ' \n' '  ' | sed 's/ *$//')" \
      = "$(python3 "$w13fL/py/$w13fp.py" < "$w13fi" | tr -s ' \n' '  ' | sed 's/ *$//')" ] \
      || w13fbad="$w13fbad [$w13fp: pyg on $(basename "$w13fi")]"
  done
done
[ -z "$w13fbad" ] && ok "pyg/ (golfed Python) gives py/'s answers for all twenty on the gate's inputs" || no "W13-F pyg:$w13fbad"
# The README notes' alternative forms give the benchmark's answers: topk's
# 12-byte ‹mostcommon› form (kept out for speed) and parens on deep and on
# closing-first inputs (its stack is the data stack).
w13fbad=""
for w13fi in "$TMP/w13f/topk.txt"; do
  [ "$(gin 'ℤ⍘\\"ĊḲ⍋\\⧺\\ʘk' < "$w13fi" | sed 's/ *$//')" = "$(python3 "$w13fL/py/topk.py" < "$w13fi")" ] || w13fbad="$w13fbad [topk ʘk form]"
done
w13fq=$(cat "$w13fL/golf/parens.golfj")
[ "$(python3 -c "print('('*100000+'[]'*7+')'*100000)" | gin "$w13fq")" = true ] || w13fbad="$w13fbad [parens deep]"
[ "$(printf ')(\n' | gin "$w13fq")$(printf '}\n' | gin "$w13fq")$(printf '\n' | gin "$w13fq")" = falsefalsetrue ] || w13fbad="$w13fbad [parens edge]"
[ -z "$w13fbad" ] && ok "topk's ‹mostcommon› form agrees; parens holds 100k open brackets and starts with a closer correctly" || no "W13-F forms:$w13fbad"

# === W15 ===
echo "W15: implicit input, the data stack's own mapping, the radix sort, the chunked line reader, structure adverbs ⋈ ⍙ ⥮ and ⊞ broadcast"
# Implicit input: a take from the empty stack is ‹ints› (first non-blank byte
# a digit or '-', or no input) or the next line, any number of times.
[ "$(printf '7 1 5 3 6 4' | gin '⌊⍀-Ṁ')" = 5 ] && [ "$(printf '1 2 3' | gin '+')" = "2 4 6 " ] \
  && [ "$(printf 'hello world\nx' | gin '≢')" = 11 ] && [ "$(printf '' | gin '≢')" = 0 ] \
  && [ "$(printf ' \n -5 2' | gin '∑')" = -3 ] && [ "$(printf '3 1 3 -1 -3 5 3 6 7' | gin '⍘⌈⊟')" = "3 3 5 5 6 7 " ] \
  && [ "$(printf 'ab\n' | gin '"⧺⊐')" = abab ] && [ "$(printf '4 5' | gin '_____+++')" = "16 20 " ] \
  && ok "implicit input: ints when stdin starts with a digit or '-' (or is empty), else the first line; every take is the same list" || no "W15 implicit input"
# It is a look-ahead: the explicit input words still read everything, and a
# word that underflows by accident (′Ṅ€ stores one result per element) loses nothing.
[ "$(printf 'ab\ncde\n' | gin '⏎_≢Ṅ≢Ṅ⏎_≢Ṅ⏎\\_Ṅ')" = 2331 ] && [ "$(printf '1 2 3' | gin '∑Ṅℤ∑Ṅ‹readall›≢Ṅ')" = 660 ] \
  && [ "$(printf 'abc' | gin '2⍳′Ṅ€_‹readall›≢Ṅ')" = 013 ] && [ "$(printf '5 6' | gin '∑Ṅ‹getc›Ṅ')" = 1153 ] \
  && ok "implicit input is a look-ahead: ⏎ ℤ ‹readall› ‹getc› still read from where the program was; an accidental underflow keeps stdin" || no "W15 look-ahead"
# Implicit output with it: input the program took is not a value left; results
# written back over it are; the top of 2+ prints only when nothing was written.
[ "$(printf '4 5 6' | gin '⍘')" = 4 ] && [ "$(printf '4 5 6' | gin '⍘Ṅ')" = "45 6 " ] && [ "$(printf '4 5 6' | gin '_' | wc -c)" = 0 ] \
  && [ "$(printf '4 5 6' | gin '"')" = "4 5 6 " ] && [ "$(printf '4 5 6' | gin '' | wc -c)" = 0 ] && [ "$(printf '4 5 6' | gin '∑‹stack›_')" = "<0>" ] \
  && [ "$(printf '%s' '1 2 3“x“🗲' | gc)" = x ] && [ "$(printf '%s' '8 9' | gc)" = 9 ] \
  && ok "implicit output: consumed input does not count, a result over it does; the top of two prints only if nothing was written" || no "W15 implicit output"
# The data stack is 256 MB of its own: overflow is a catchable GOLF: error;
# a wild read and a return-stack overflow still die of SIGSEGV; bare programs are untouched.
[ "$(printf '%s' '{1 0}' | gc 2>&1; echo " rc=$?")" = "$(printf 'GOLF: data stack overflow\n rc=1')" ] \
  && [ "$(printf '%s' '⟦{1 0}⟧‹catch›⊐␤7Ṅ⟦{1 0}⟧‹catch›≢Ṅ' | gc 2>&1)" = "$(printf 'data stack overflow\n719')" ] \
  && [ "$(printf '%s' '0→i{7⇡i←i1000000≡}‹stack›' | gc | cut -c1-13)" = "<1000000> 7 7" ] \
  && [ "$(printf '%s' '1Ṅ0⊙Ṅ' | gc >/dev/null 2>&1; echo $?)" = 139 ] && [ "$(printf '%s' ':f f;f' | gc >/dev/null 2>&1; echo $?)" = 139 ] \
  && [ "$(printf '%s' '7 48+)' | python3 tools/codepage.py encode | "$TMP/golf2" > "$TMP/w15b" && chmod +x "$TMP/w15b" && "$TMP/w15b")" = 7 ] \
  && ok "data stack overflow at 256 MB is 'GOLF: data stack overflow' (exit 1, catchable twice); 1M values deep is fine; other faults still SIGSEGV; a bare program runs" || no "W15 data stack"
# The radix sort behind ⍋ and ‹grade›: against Python's sort on every size
# class (insertion < 13, 8-bit digits, 16-bit digits from 32768) and key range.
python3 - "$TMP" <<'PY'
import random, sys
T = sys.argv[1]; R = random.Random(15); want = []; inp = []
for n in [0, 1, 2, 12, 13, 14, 255, 1000, 33000, 40000]:
    for lo, hi in [(0, 0), (0, 5), (-3, 250), (-70000, 70000), (-2**63, 2**62), (2**40, 2**40 + 300)]:   # (an int with 0x7FFF on top would read as a list)
        if n > 1000 and (lo, hi) in [(0, 0), (2**40, 2**40 + 300)]: continue
        a = [R.randint(lo, hi) for _ in range(n)]
        inp.append(" ".join(map(str, [n] + a)))
        want.append(" ".join(map(str, sorted(a))) + (" " if a else ""))
        want.append(" ".join(map(str, sorted(range(n), key=lambda i: a[i]))) + (" " if a else ""))
open(f"{T}/w15s.in", "w").write("\n".join(inp) + "\n")
open(f"{T}/w15s.want", "w").write("\n".join(want) + "\n")
PY
[ "$(gin 'ℤ→a 0→i{←a←i⊇→n ←a←i⊕↓←n↑"⍋⍕␤‹grade›⍕␤ ←i←n+⊕"→i ←a≢≡}' < "$TMP/w15s.in")" = "$(cat "$TMP/w15s.want")" ] \
  && [ "$(printf '%s' '5⍳"⍋﹣1﹤Ṅ 3⍳⌽"⍋_⍕ 6⍳⟦2%⟧⍒⍕ 6⍳⟦2%⟧⍖⍕' | gc)" = "02 1 0 0 2 4 1 3 5 1 3 5 0 2 4 " ] \
  && ok "⍋ and ‹grade› equal Python's sorted on $(grep -c '' "$TMP/w15s.in") lists (sizes 0..40000, ranges one value..-2^63..2^62); ⍋ returns a new list, ⍒ ⍖ stay stable" || no "W15 radix sort"
# ‹readline› a chunk at a time: lines that end on, before and after the 8192-byte buffer edge.
python3 -c "
import sys
L=[0,1,8191,8192,8193,0,20000,16384,5]
sys.stdout.write(''.join('x'*n+'\n' for n in L)+'tail')" > "$TMP/w15l.in"
[ "$(gin '{⏎"[_≢Ṅ32)0]}' < "$TMP/w15l.in")" = "0 1 8191 8192 8193 0 20000 16384 5 4 " ] \
  && [ "$(printf 'a\n\nb' | gin '⏎_⊐⏎Ṅ≢Ṅ⏎_⊐⏎Ṅ≢Ṅ')" = "a00b10" ] \
  && ok "⏎ reads lines across buffer refills (8191, 8192, 8193, 20000 bytes), an empty line, and a last line with no newline" || no "W15 readline"
# REFERENCE.md's "Structure adverbs (W15)" examples print what they say.
w15bad=""
while IFS= read -r w15l; do
  w15p=${w15l%%  ->*}; w15p=${w15p%"${w15p##*[! ]}"}; w15w=${w15l##*->  }
  [ "$(printf '%s' "$w15p" | gc 2>&1)" = "$w15w" ] || w15bad="$w15bad [$w15p]"
done < <(sed -n '/^### Structure adverbs (W15)$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w15bad" ] && [ "$(sed -n '/^### Structure adverbs (W15)$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 9 ] \
  && ok "REFERENCE.md's Structure adverbs examples print what they say" || no "REFERENCE W15 examples:$w15bad"
# Edges: nothing to join / cancel; ⊞ with two scalars, a scalar on either
# side and two lists (unchanged); ‹gdist› on a ragged grid; ‹bfsf› ignoring
# out-of-range neighbours; ‹uunion› with the pair as a list.
[ "$(printf '%s' '3⍳"10+⋈≢Ṅ 0⍳"⋈≢Ṅ 0⍳-⍙≢Ṅ 1⍳-⍙⍕ 3⍳"⧺-⍙⍕' | gc)" = "0000 0 1 2 0 1 2 " ] \
  && [ "$(printf '%s' '3 5≻⊞Ṅ 3⍳1+⊞⍕ 1 3⍳+⊞⍕ 3⍳"*⊞⍕ 0⍳5-⊞≢Ṅ' | gc)" = "01 2 3 1 2 3 0 1 4 0" ] \
  && [ "$(printf '%s' ':g“12 1“⊃ʘW50 48ʘ@;′g‹catch›⊐' | gc)" = "ragged grid" ] \
  && [ "$(printf '%s' '“/29“⊃48-4 1⟦&+⟧ʘ>⍕_' | gc)" = "1 0 2 1 " ] \
  && [ "$(printf '%s' '5ʘ=→u ←u 2⍳ʘuṄ←u 2⍳⌽ʘuṄ←u 3 4ʘuṄ_' | gc)" = "010" ] \
  && ok "⋈ ⍙ on empty and unmatched input; ⊞ scalar/list in both orders; ‹gdist› ragged grid error; ‹bfsf› ignores neighbours outside 0..n-1; ‹uunion› takes [a b]" || no "W15 edges"
# Byte rows, adverb quoting (⍙ ⥮ are in blob record 6), pruned build and the oracle.
[ "$(printf '%s' '\hjoin\cancel\both' | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = "98999a" ] \
  && [ "$(printf '%s' '⋈⍙⥮' | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = "98999a" ] \
  && grep -q '^rec 06 .* 99 9A\( \|$\)' data/templates.txt \
  && [ "$(printf '%s' '4⍳⊕⟦1*⍃⟧⥮*⍕“abbaca“⊃-⍙⊐“abcabc“⊃"⋈⍕' | gcp)" = "24 12 8 6 ca0 3 1 4 2 5 " ] \
  && [ "$(printf '%s' '4⍳⊕⟦1*⍃⟧⥮*⍕“abbaca“⊃-⍙⊐“abcabc“⊃"⋈⍕9⍳⌽⍋⍕' | gref)" = "$(printf '%s' '4⍳⊕⟦1*⍃⟧⥮*⍕“abbaca“⊃-⍙⊐“abcabc“⊃"⋈⍕9⍳⌽⍋⍕' | gc)" ] \
  && ok "⋈ ⍙ ⥮ are 0x98–0x9A; ⍙ ⥮ quote the token before them; the pruned build and the oracle (boot/golfref.py) agree" || no "W15 bytes / pruned / oracle"

# === W16-D ===
echo "W16-D: text-marked lists print as text in implicit output; ʀ inclusive range; ℓ (B) line; ʘ( balanced brackets"
# The text mark: ⊃ ṭ ⏎ ℓ ⎕ and text implicit input make text; ⌽ ↑ ↓ keep it,
# ⧺ keeps it only when both sides have it; other words (and ⍕) print numbers.
[ "$(printf '%s' '“ab“⊃' | gc)" = ab ] && [ "$(printf '%s' '“ab“⊃⍕' | gc)" = "97 98 " ] \
  && [ "$(printf '%s' '0ṭ' | gc)" = true ] && [ "$(printf '%s' '7ṭ' | gc)" = false ] && [ "$(printf '%s' '0‹tf›' | gc)" = true ] \
  && [ "$(printf '%s' '“abc“⊃⌽' | gc)" = cba ] && [ "$(printf '%s' '“abc“⊃2↑' | gc)" = ab ] && [ "$(printf '%s' '“abc“⊃1↓' | gc)" = bc ] \
  && [ "$(printf '%s' '“ab“⊃“c“⊃⧺' | gc)" = abc ] && [ "$(printf '%s' '“ab“⊃2⍳⧺' | gc)" = "97 98 0 1 " ] \
  && [ "$(printf '%s' '“ab“⊃1+' | gc)" = "98 99 " ] && [ "$(printf '%s' '3⍳' | gc)" = "0 1 2 " ] \
  && [ "$(printf '%s' '“ab“⊃99⍆100⍆101⍆' | gc)" = abcde ] && [ "$(printf '%s' '1 2“ab“⊃' | gc)" = ab ] \
  && [ "$(printf '%s' '“ab“⊃⊐“cd“⊃' | gc)" = abcd ] \
  && [ "$(printf 'hey\nyo\n' | gin '⏎_')" = hey ] && [ "$(printf 'hey\nyo\n' | gin '⎕')" = "$(printf 'hey\nyo')" ] \
  && [ "$(printf 'hello\n' | gin '⌽')" = olleh ] && [ "$(printf '1 2 3\n' | gin '⌽')" = "3 2 1 " ] \
  && ok "text mark: ⊃ ṭ ⏎ ⎕ and text implicit input print as text; ⌽ ↑ ↓ keep it, ⧺ of two texts, ⍆'s growth; ⍕ and arithmetic print numbers; the top of 2+ too" || no "W16-D text mark"
# The mark lives in the A header (bit 40): ⌫ and the free lists still work,
# a reused block starts unmarked, and ‹heapstats› balances.
[ "$(printf '%s' '“abcdef“⊃⌫5⍳' | gc)" = "0 1 2 3 4 " ] && [ "$(printf '%s' '“ab“⊃"⌫⌫' | gc 2>&1)" = "GOLF: double free" ] \
  && [ "$(printf '%s' '‹heapstats›→a→b“xy“⊃⌫“xy“⊃⌫‹heapstats›←a-Ṅ←b-Ṅ' | gc)" = 00 ] \
  && [ "$(printf '%s' '0→i{“abcdefghij“⊃⌽⌫⇡i←i5000≡}←iṄ' | gc)" = 5000 ] \
  && ok "a text list frees like any other (no double-free or class mix-up), a reused block is plain, ‹heapstats› balances" || no "W16-D text mark and the allocator"
# ʀ: the inclusive range.
[ "$(printf '%s' '3ʀ' | gc)" = "0 1 2 3 " ] && [ "$(printf '%s' '0ʀ≢Ṅ' | gc)" = 1 ] && [ "$(printf '%s' '100ʀ∑' | gc)" = 5050 ] \
  && [ "$(printf '%s' '\irange' | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = 9f ] \
  && [ "$(printf '5' | gin '∑ʀ♯€')" = "0 1 1 2 1 2 " ] \
  && ok "ʀ (0x9F) is [0..n]; Counting Bits is ∑ʀ♯€" || no "W16-D ʀ"
# ℓ: the next line without its newline, the empty list at end of input.
[ "$(printf 'ab\ncd\n' | gin 'ℓ')" = ab ] && [ "$(printf 'ab\ncd\n' | gin 'ℓ_ℓ')" = cd ] \
  && [ "$(printf 'ab\ncd' | gin 'ℓ_ℓ≢Ṅℓ≢Ṅ')" = 20 ] && [ "$(printf '' | gin 'ℓ≢')" = 0 ] && [ "$(printf '\n' | gin 'ℓ≢')" = 0 ] \
  && [ "$(printf '%s' '\lineℓB' | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = 424242 ] \
  && [ "$(printf 'abcabcbb\n' | gin 'ℓṔ⌈⍀ℑ\\-Ṁ')" = 3 ] \
  && ok "ℓ (B) reads a line without its newline, the empty list at end of input; Longest Substring is ℓṔ⌈⍀ℑ\\-Ṁ" || no "W16-D ℓ"
# ʘ(: balanced brackets, O(n) on a heap stack, any depth.
[ "$(printf '%s' '“(a[b]{c})“⊃ʘ(Ṅ“(]“⊃ʘ(Ṅ“((“⊃ʘ(Ṅ“))“⊃ʘ(Ṅ““⊃ʘ(Ṅ“([)]“⊃ʘ(Ṅ“{[]}“⊃ʘ(Ṅ“xyz“⊃ʘ(Ṅ' | gc)" = "0-1-1-10-100" ] \
  && [ "$(printf '()[]{}\n' | gin 'ʘ(ṭ')" = true ] && [ "$(printf '(]\n' | gin 'ʘ(ṭ')" = false ] && [ "$(printf '(\n' | gin 'ʘ(ṭ')" = false ] \
  && [ "$(python3 -c "print('('*300000+'[]'+')'*300000)" | gin 'ʘ(ṭ')" = true ] \
  && [ "$(python3 -c "print('{'*300000+')'*300000)" | gin 'ʘ(ṭ')" = false ] \
  && [ "$(printf '%s' '\dig(' | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = bd28 ] \
  && ok "ʘ( ‹balanced›: (), [], {} balanced and nested, others ignored; 300000 deep; Valid Parentheses is ʘ(ṭ" || no "W16-D ʘ("
# REFERENCE.md's W16 examples print what they say; course ends in ṭ with no ⊐;
# the pruned build and the oracle agree.
w16bad=""
while IFS= read -r w16l; do
  w16p=${w16l%%  ->*}; w16p=${w16p%"${w16p##*[! ]}"}; w16w=${w16l##*->  }
  [ "$(printf '%s' "$w16p" | gc 2>&1)" = "$w16w" ] || w16bad="$w16bad [$w16p]"
done < <(sed -n '/^### Text lists, `ʀ`, `ℓ` and `ʘ(` (W16)$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w16bad" ] && [ "$(sed -n '/^### Text lists, `ʀ`, `ℓ` and `ʘ(` (W16)$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 8 ] \
  && [ "$(printf '2\n1 0\n' | gin '⍘\\ʘ/ʘo\\_ṭ')" = true ] && [ "$(printf '2\n1 0 0 1\n' | gin '⍘\\ʘ/ʘo\\_ṭ')" = false ] \
  && [ "$(printf '%s' '“(x)“⊃ʘ(ṭ⊐3ʀ⍕“ab“⊃⌽' | gcp)" = "true0 1 2 3 ba" ] \
  && [ "$(printf '%s' '“(x)“⊃ʘ(ṭ⊐3ʀ⍕“ab“⊃⌽' | gref)" = "$(printf '%s' '“(x)“⊃ʘ(ṭ⊐3ʀ⍕“ab“⊃⌽' | gc)" ] \
  && ok "REFERENCE.md's W16 examples print what they say; Course Schedule ends in ṭ; pruned build and oracle agree" || no "W16-D docs / course / pruned / oracle:$w16bad"

# === W16-B ===
echo "W16-B: ≡ ≺ ≻ / % ÷ ∣ and ♯ ⊣ ⊢ ⊥ map over lists; ⌹ ceiling division; the prelude compares raw"
# ⌹ on ints, every sign combination against Python's -(-a//b), with the
# prelude (gc), the oracle (gref) and bare (atom: no prelude, the hook cells
# stay 0).  b = -1 takes divchk's no-idiv path: INT64_MIN -1⌹ is INT64_MIN.
python3 - "$TMP" > /dev/null <<'PYEOF'
import sys
T = sys.argv[1]
vals = [0, 1, 2, 3, 5, 6, 7, 10, 2**62, 2**63 - 1, -1, -2, -3, -6, -7, -10, -2**63]
lit = lambda v: f"{v} " if v >= 0 and v < 2**31 else (f"0 {-v}- " if -2**31 < v < 0 else {2**62: "1 62≪ ", 2**63 - 1: "1 63≪⊖ ", -2**63: "1 63≪ "}[v])
s = lambda v: (v + 2**63) % 2**64 - 2**63
prog, want = [], []
for a in vals:
    for b in vals:
        if b == 0: continue
        prog.append(f"{lit(a)}{lit(b)}⌹Ṅ␤"); want.append(str(s(-(-a // b)) if not (a == -2**63 and b == -1) else -2**63))
open(f"{T}/w16c.prog", "w", encoding="utf-8").write("".join(prog))
open(f"{T}/w16c.want", "w").write("\n".join(want) + "\n")
open(f"{T}/w16c.n", "w").write(str(len(want)))
PYEOF
[ "$(gcp < "$TMP/w16c.prog")" = "$(cat "$TMP/w16c.want")" ] && [ "$(grefp < "$TMP/w16c.prog")" = "$(cat "$TMP/w16c.want")" ] \
  && [ "$(printf '%s' '7 2\cdiv 48+) 0 7- 2⌹ 51+) 7 0 2-⌹ 51+) 0 7- 0 2-⌹ 48+)' | atom)" = "4004" ] \
  && ok "⌹ is ceil(a/b) on all $(cat "$TMP/w16c.n") sign/size pairs (INT64_MIN/MAX, 2^62, ±1..±10), golf2 and oracle (pruned: each ⌹ is 145 bytes of code); bare (no prelude) too" \
  || no "W16 ⌹ ints: $(diff <(gcp < "$TMP/w16c.prog") "$TMP/w16c.want" | head -4 | tr '\n' ' ')"
w16z(){ printf '%s' "$1" | gc > "$TMP/w16z.out" 2> "$TMP/w16z.err"; echo "$?"; }
[ "$(w16z '1Ṅ5 0⌹Ṅ')" = 1 ] && [ "$(cat "$TMP/w16z.err")" = "GOLF: divide by zero" ] && [ "$(cat "$TMP/w16z.out")" = "1" ] \
  && [ "$(w16z '3⍳0⌹⍕')" = 1 ] && [ "$(cat "$TMP/w16z.err")" = "GOLF: divide by zero" ] \
  && [ "$(w16z '5 3⍳%⍕')" = 1 ] && [ "$(w16z '5 3⍳∣⍕')" = 1 ] && [ "$(w16z '3⍳"÷⍕')" = 1 ] \
  && [ "$(printf '%s' ':‹f›3⍳0⌹;′‹f›‹catch›⊐' | gc)" = "divide by zero" ] \
  && ok "a zero divisor: ⌹ (int or element) prints GOLF: divide by zero after the flushed output, exit 1; % ∣ ÷ elements too; ‹catch› takes it" \
  || no "W16 divide by zero: $(cat "$TMP/w16z.err")"
# Every binary op in every shape: list op int, int op list, list op list (the
# shorter length), and nested lists (the element dispatches again).
[ "$(printf '%s' '5⍳3≡⍕␤3 5⍳≡⍕␤5⍳"⌽≡⍕␤3⍳′⍳€1≡⍕' | gc)" = "$(printf '0 0 0 -1 0 \n0 0 0 -1 0 \n0 0 -1 0 0 \n[] [0] [0 -1] ')" ] \
  && [ "$(printf '%s' '5⍳2≺⍕␤2 5⍳≺⍕␤5⍳2≻⍕␤2 5⍳≻⍕␤0 3-0 3-≺Ṅ 0 3- 3≺Ṅ' | gc)" = "$(printf -- '-1 -1 0 0 0 \n0 0 0 -1 -1 \n0 0 0 -1 -1 \n-1 -1 0 0 0 \n0-1')" ] \
  && [ "$(printf '%s' '7⍳3/⍕␤7⍳3%⍕␤10 5⍳⊕/⍕␤10 5⍳⊕%⍕␤0 7- 3÷Ṅ 0 7- 3∣Ṅ' | gc)" = "$(printf '0 0 0 1 1 1 2 \n0 1 2 0 1 2 0 \n10 5 3 2 2 \n0 0 1 2 0 \n-2-1')" ] \
  && [ "$(printf '%s' '5⍳2-3÷⍕␤5⍳2-3∣⍕␤5⍳2-3⌹⍕␤20 5⍳⊕⌹⍕␤7⍳"2+⌹⍕' | gc)" = "$(printf '0 0 0 0 0 \n-2 -1 0 1 2 \n0 0 0 1 1 \n20 10 7 5 4 \n0 1 1 1 1 1 1 ')" ] \
  && [ "$(printf '%s' '3⍳′⍳€2⌹⍕␤3⍳′⍳€3⍳≡⍕␤2 3⍳′⍳€≻⍕' | gc)" = "$(printf '[] [0] [0 1] \n[] [0] [0 0] \n[] [-1] [-1 -1] ')" ] \
  && ok "≡ ≺ ≻ / % ÷ ∣ ⌹ map in every shape (list·int, int·list, list·list to the shorter, nested), signed where they are signed" \
  || no "W16 binary shapes"
# The unary bit atoms map like ± ⊕, to any depth; an empty list maps to one.
[ "$(printf '%s' '8⍳♯⍕␤8⍳⊕⊣⍕␤8⍳⊕⊢⍕␤12 8⍳+⊥⍕␤3⍳′⍳€♯⍕␤0⍳♯≢Ṅ' | gc)" = "$(printf '0 1 1 2 1 2 2 3 \n0 1 0 2 0 1 0 3 \n63 62 62 61 61 61 61 60 \n4 1 2 1 16 1 2 1 \n[] [0] [0 1] \n0')" ] \
  && ok "♯ ⊣ ⊢ ⊥ map over a list, nested lists too; the empty list gives the empty list" || no "W16 unary bits"
# Ints stay ints: only a tagged value inside the list heap maps, so INT64_MAX
# and the other top-byte-0x7F ints (0x7F<<56, a tag-band int below the heap)
# go to the scalar body after the hook looks; and the hook skips exactly the
# scalar body (mkblob2.w16_body_len) that the prelude's ‹_w16_hBB› add.
[ "$(printf '%s' '1 63≪⊖"≡Ṅ 1 63≪⊖ 3/Ṅ 1 63≪⊖♯Ṅ 127 56≪"⊕≺Ṅ 127 56≪ 7÷Ṅ 32767 48≪4096﹢3%Ṅ' | gc)" = "-1307445734561825860263-113073306346881211242" ] \
  && [ "$(python3 -c 'import sys,re; sys.path.insert(0,"tools"); import mkblob2 as m
s=open("lib/prelude.golfj",encoding="utf-8").read()
h=dict((int(b,16),int(n)) for b,n in re.findall(r"^:‹_w16_h([0-9A-F]{2})›(?:′.‹_w16_[bu]›|&‹_w16_il›&‹_w16_il›\$)\[(?:‹_12p3_eq›)?(\d+)‹_w16_sk›\];$",s,re.M))
c=dict((int(b,16),int(a)) for b,a in re.findall(r"′‹_w16_h([0-9A-F]{2})›(\d+)⊛",s))
ok=sorted(h)==sorted(m.BPOLY_ATOMS+m.UPOLY_ATOMS+(0x2F,0x25)) and all(h[b]==m.w16_body_len(b) and c[b]==m.hook_addr(b) for b in h)
print(ok, len(h))')" = "True 12" ] \
  && ok "INT64_MAX, 0x7F<<56 and a tag-band int stay numbers; the twelve hooks skip mkblob2.w16_body_len bytes and sit in hook_addr(byte)" \
  || no "W16 ints / hook layout"
w16f(){ printf '%s' "$1" | gc > /dev/null 2> "$TMP/w16f.err"; [ "$(cat "$TMP/w16f.err")" = "GOLF: use after free" ]; }
w16f '5⍳"⌫3≡⍕' && w16f '5⍳"⌫♯⍕' && w16f '2 5⍳"⌫⌹⍕' \
  && ok "a freed list is GOLF: use after free, as for the list words" || no "W16 use after free"
# What changed: ≡ on two lists compares elements; the raw spellings keep the
# old cell compare (﹣1﹤, &&﹤==63≫), and ≣ is untouched.
[ "$(printf '%s' '3⍳→a←a←a≡⍕←a←a﹣1﹤Ṅ←a 3⍳﹣1﹤Ṅ←a 3⍳≣Ṅ 0 3- 2&&﹤==63≫Ṅ 2 0 3-&&﹤==63≫Ṅ 1 63≪ 1&&﹤==63≫Ṅ 1 1 63≪&&»==63≫Ṅ' | gc)" = "-1 -1 -1 -10-1-10-1-1" ] \
  && ok "two lists ≡ elementwise; ﹣1﹤ and &&﹤==63≫ are the raw (cell) compares; ≣ unchanged" || no "W16 raw spellings"
# The prelude spells every ≡ ≺ ≻ raw, so none of its words changes meaning on
# a list: its encoded code holds none of the three bytes (but the hooks'
# own ′≡ ′≺ ′≻ thunks).
# (W18: less the NATIVE block, whose blobs are machine code, not atoms.)
[ "$(sed '/^# === NATIVE/,/^# === END NATIVE/d' lib/prelude.golfj | grep -a -v '^ *#' | python3 tools/codepage.py encode | python3 -c 'import sys,re; d=sys.stdin.buffer.read(); print(len(re.findall(rb"(?<!\x8c)[\x87\xa0\xa1]", d)))')" = 0 ] \
  && [ "$(printf '%s' '3⍳′⍳€"1⊇‹indexof›Ṅ 3⍳′⍳€ 1⍳‹indexof›Ṅ' | gc)" = "1-1" ] \
  && ok "the prelude's code has no ≡ ≺ ≻ byte (raw spellings); ‹indexof› still finds an inner list only as that very cell" || no "W16 prelude raw"
# LeetCode: the three solutions W16 shortens (≡ maps in lcs, ♯ in bits, ⌹ in
# koko), against the Python answers.
[ "$(printf 'abcde\nace\n' | gin '⏎_"→b0*⟦&0⌈⍃\\←b≡-⌈⌈⍀⟧⇤Ṁ')" = "3" ] \
  && [ "$(printf 'abc\ndef\n' | gin '⏎_"→b0*⟦&0⌈⍃\\←b≡-⌈⌈⍀⟧⇤Ṁ')" = "0" ] \
  && [ "$(printf '5\n' | gin '∑⊕⍳♯')" = "0 1 1 2 1 2 " ] \
  && [ "$(printf '8\n3 6 7 11\n' | gin '⍘&Ṁ1\\⟦→k&←k⌹∑&≻⟧ʘh')" = "4" ] \
  && [ "$(printf '6\n30 11 23 4 20\n' | gin '⍘&Ṁ1\\⟦→k&←k⌹∑&≻⟧ʘh')" = "23" ] \
  && ok "lcs with a mapping ≡, bits with ♯ on a list, koko with ⌹ answer like the Python solutions" || no "W16 LeetCode"
# REFERENCE.md's W16 examples print what they say.
w16bad=""
while IFS= read -r w16l; do
  w16p=${w16l%%  ->*}; w16p=${w16p%"${w16p##*[! ]}"}; w16w=${w16l##*->  }
  [ "$(printf '%s' "$w16p" | gc 2>&1)" = "$w16w" ] || w16bad="$w16bad [$w16p]"
done < <(sed -n '/^### Comparisons, divisions and bit atoms on lists (W16)$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w16bad" ] && [ "$(sed -n '/^### Comparisons, divisions and bit atoms on lists (W16)$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 10 ] \
  && ok "REFERENCE.md's W16 examples print what they say" || no "REFERENCE W16 examples:$w16bad"
# Byte, mnemonic, the pruned build and the oracle.
[ "$(printf '%s' '\cdiv⌹' | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = "9797" ] \
  && [ "$(printf '%s' '5⍳3⌹⍕5⍳2≡⍕8⍳♯⍕7⍳3%⍕' | gcp)" = "0 1 1 1 2 0 0 -1 0 0 0 1 1 2 1 2 2 3 0 1 2 0 1 2 0 " ] \
  && [ "$(printf '%s' '5⍳3⌹⍕5⍳2≡⍕8⍳♯⍕7⍳3%⍕' | gref)" = "$(printf '%s' '5⍳3⌹⍕5⍳2≡⍕8⍳♯⍕7⍳3%⍕' | gc)" ] \
  && ok "⌹ is 0x97 (\\cdiv); the pruned build and the oracle (boot/golfref.py) agree" || no "W16 byte / pruned / oracle"

# === W16-A ===
echo "W16-A: input references ① ②, derived verbs (an adverb after an adverb), blocks that read their ⊡ word's locals"
# ① ② typed: one int, a list of ints, else the line as a code list (also an
# empty or a missing line); look-ahead (⏎ before and after still reads every
# line) and cached (the same list twice); with implicit input; in a ⊡ word, a
# block and a chain; the whole prelude and a bare program.
w16i(){ printf '%s' "$1" > "$TMP/w16i.golfj"; tools/golfc ${3:-} -j "$TMP/w16i.golfj" "$TMP/w16i" 2>&1 && printf "$2" | "$TMP/w16i" 2>&1; }
[ "$(w16i '①②‹stack›' '3 4 -5\nhello world\n')" = "<2> [3 4 -5] [104 101 108 108 111 32 119 111 114 108 100]" ] \
  && [ "$(w16i '①②‹stack›' '42\n7 x\n')" = "<2> 42 [55 32 120]" ] \
  && [ "$(w16i '①②‹stack›' '  -3  \n\n')" = "<2> -3 []" ] \
  && [ "$(w16i '①②‹stack›' '1 2a\n-\n')" = "<2> [49 32 50 97] [45]" ] \
  && [ "$(w16i '①②‹stack›' 'abc')" = "<2> [97 98 99] []" ] \
  && [ "$(w16i '①②‹stack›' '')" = "<2> [] []" ] \
  && [ "$(w16i '①②‹stack›' ' 12 \n 5 6 \n')" = "<2> 12 [5 6]" ] \
  && ok "① ② are typed: one int, a list of ints, else the line as a code list (an empty or missing line too)" || no "W16-A ① ② typing: $(w16i '①②‹stack›' '42\n7 x\n')"
[ "$(w16i '⏎_⊐⏎_⊐①⊐②⊐' 'a\nb\n')" = "abab" ] \
  && [ "$(w16i '①_⏎_⊐⏎_⊐' 'a\nb\n')" = "ab" ] \
  && [ "$(w16i 'ℤ∑Ṅ①∑Ṅ②∑Ṅ' '1 2\n3 4\n')" = "1037" ] \
  && [ "$(w16i '①①﹣1﹤Ṅ②"﹣1﹤Ṅ' '1 2\nxy\n')" = "-1-1" ] \
  && [ "$(w16i '①+⍕' '1 2\n3\n')" = "2 4 " ] \
  && [ "$(w16i '∑①*Ṅ' '10\n3\n')" = "130" ] \
  && ok "① ② look ahead (⏎ ℤ before or after still read every line) and are cached; implicit input in the same program" || no "W16-A ① ② look-ahead: $(w16i '⏎_⊐⏎_⊐①⊐②⊐' 'a\nb\n')"
[ "$(w16i '⊡‹f›⇒a①⇐a+;7‹f›Ṅ 3⍳⟦①+⟧€⍕⊚‹g›①+;4‹g›Ṅ⊚‹h›② ① +;‹h›Ṅ' '10\n5\n')" = "1710 11 12 1415" ] \
  && [ "$(w16i '①Ṅ' ' -12\n' -P)" = "-12" ] \
  && [ "$(w16i '①' '1\n' -n)" = "GOLF: undefined word ‹_in1› at line 1" ] \
  && [ "$(w16i '‹_inflag›Ṅ' '')" = "0" ] && [ "$(w16i '①_‹_inflag›Ṅ' '')" = "1" ] \
  && [ "$(printf '%s' '\inone\intwo' | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = "bebf" ] \
  && ok "① ② work in a ⊡ word, a block and a chain (a value, not a link), with the whole prelude; bare: undefined ‹_in1›; ‹_inflag› is set only by a program that uses them; \\inone \\intwo are 0xBE 0xBF" \
  || no "W16-A ① ② places: $(w16i '⊡‹f›⇒a①⇐a+;7‹f›Ṅ 3⍳⟦①+⟧€⍕⊚‹g›①+;4‹g›Ṅ⊚‹h›② ① +;‹h›Ṅ' '10\n5\n')"
# LeetCode 1143 (lcs) in 20 bytes, against Python's DP on random pairs, and
# golfc (pruned), the oracle and the seed-built compiler agree.
python3 - "$TMP" <<'PY'
import random, sys
T = sys.argv[1]; R = random.Random(16); ins = []; want = []
for n, m in [(1, 1), (1, 5), (7, 3), (20, 20), (40, 1), (60, 45)]:
    a = "".join(R.choice("abcd") for _ in range(n)); b = "".join(R.choice("abc") for _ in range(m))
    p = [0] * (m + 1)
    for ch in a:
        c = [0] * (m + 1)
        for j in range(1, m + 1):
            c[j] = p[j - 1] + 1 if ch == b[j - 1] else max(p[j], c[j - 1])
        p = c
    ins.append(a + "\n" + b + "\n"); want.append(str(p[m]))
for k, x in enumerate(ins):
    open(f"{T}/w16l{k}.in", "w").write(x)
open(f"{T}/w16l.want", "w").write(" ".join(want))
PY
printf '%s' '②①0*⟦&0⌈⍃\\①≡⊞-⌈⌈⍀⟧⇤Ṁ' > "$TMP/w16l.golfj"
tools/golfc -j "$TMP/w16l.golfj" "$TMP/w16l" 2>/dev/null
python3 tools/codepage.py encode < "$TMP/w16l.golfj" > "$TMP/w16l.gb"
python3 tools/golfprune.py "$TMP/pre.gb" "$TMP/w16l.gb" | cat - "$TMP/w16l.gb" | python3 boot/golfref.py > "$TMP/w16lr" 2>/dev/null; chmod +x "$TMP/w16lr"
w16lg=""; w16lr=""; for k in 0 1 2 3 4 5; do w16lg="$w16lg $("$TMP/w16l" < "$TMP/w16l$k.in")"; w16lr="$w16lr $("$TMP/w16lr" < "$TMP/w16l$k.in")"; done
[ "${w16lg# }" = "$(cat "$TMP/w16l.want")" ] && [ "$w16lr" = "$w16lg" ] && [ "$(wc -c < "$TMP/w16l.gb")" = 20 ] \
  && ok "② ① LCS (20 bytes) equals Python's DP on six random pairs; golfc's pruned prelude keeps ‹_in1› ‹_in2›; the oracle agrees" || no "W16-A LCS: ${w16lg# } / oracle${w16lr} / want $(cat "$TMP/w16l.want")"
# Derived verbs: x A B is exactly ⟦x A⟧B's bytes, and a chain x A B C means
# ⟦⟦x A⟧B⟧C (its blocks are built one after the other, not nested, so only
# the output is compared); whitespace keeps the old meaning.
w16abad=""
for w16ap in '⌈⍀⥮|⟦⌈⍀⟧⥮' ':f+;f⍀€|:f+;⟦f⍀⟧€' ':‹g›+;‹g›⍀€|:‹g›+;⟦‹g›⍀⟧€' '⌈⍀ ⥮|′⌈⍀ ⥮' '⌈ ⍀⥮|⌈ ′⍀⥮' '+⍀\\€|′+⍀\\€' '3⍀€|3′⍀€'; do
  w13asame "${w16ap%%|*}" "${w16ap#*|}" || w16abad="$w16abad [${w16ap%%|*}]"
done
[ -z "$w16abad" ] && [ "$(printf '%s' '“31415“⊃48-⌈⍀⥮⌊⍕␤3⍳⟦1+⍳⟧€+⍀€⟦⍕⟧€_␤4⍳⌈⍀⥮⍕⍕' | gc)" = "$(printf '3 3 4 4 5 \n0 0 1 0 1 3 \n3 3 3 3 0 1 2 3 ')" ] \
  && [ "$(printf '%s' '2⍳⟦_2⍳⟦_“3152“⊃48-⟧€⟧€⌈⍀€€‹flatten›⍕' | gc)" = "3 3 5 5 3 3 5 5 3 3 5 5 3 3 5 5 " ] \
  && [ "$(printf '%s' '2⍳⟦_2⍳⟦_“3152“⊃48-⟧€⟧€⌈⍀€€‹flatten›⍕' | gref)" = "3 3 5 5 3 3 5 5 3 3 5 5 3 3 5 5 " ] \
  && [ "$(printf '%s' '“31415“⊃48-⌈⍀⥮⌊⍕3⍳⟦1+⍳⟧€+⍀€⟦⍕⟧€_' | gref)" = "3 3 4 4 5 0 0 1 0 1 3 " ] \
  && ok "an adverb after an adverb takes the derived verb: x A B compiles to ⟦x A⟧B's bytes (chains, words, long names); a blank keeps the old meaning; the oracle agrees" \
  || no "W16-A derived verbs:$w16abad"
# Trapping Rain Water in 7 bytes, ⌈⍀⥮⌊\-∑, against Python on random heights
# (and the empty and one-element lists).
python3 - "$TMP" <<'PY'
import random, sys
T = sys.argv[1]; R = random.Random(42); ins = []; want = []
for n in [0, 1, 2, 3, 10, 100, 1000]:
    h = [R.randint(0, 50) for _ in range(n)]
    w = sum(min(max(h[:i + 1]), max(h[i:])) - h[i] for i in range(n))
    ins.append(" ".join(map(str, h)) + "\n"); want.append(str(w))
for k, x in enumerate(ins):
    open(f"{T}/w16t{k}.in", "w").write(x)
open(f"{T}/w16t.want", "w").write(" ".join(want))
PY
printf '%s' '⌈⍀⥮⌊\\-∑' > "$TMP/w16t.golfj"; tools/golfc -j "$TMP/w16t.golfj" "$TMP/w16t" 2>/dev/null
w16tg=""; for k in 0 1 2 3 4 5 6; do w16tg="$w16tg $("$TMP/w16t" < "$TMP/w16t$k.in" 2>&1)"; done
[ "${w16tg# }" = "$(cat "$TMP/w16t.want")" ] && [ "$(python3 tools/codepage.py encode < "$TMP/w16t.golfj" | wc -c)" = 7 ] \
  && ok "Trapping Rain Water is ⌈⍀⥮⌊\\-∑ (7 bytes) and equals Python on seven height lists" || no "W16-A trap: ${w16tg# } / want $(cat "$TMP/w16t.want")"
# Blocks read the word's locals: bitmask N-Queens recursing through a block
# (n = 1..8), ⇐x and bare x, nested blocks, ^ returns, a block of one word
# called from inside another link word, and a word with no such block costs
# nothing (the same bytes as before: its ⊡ prologue is still `sub rbp`).
w16q='⊡‹q›⇒r⇒l⇒c⇐c←F≡[⋄1^]←N⍳⟦1\\≪"cl|r|$["c|\\"l|1≪\\r|1≫‹q›⋄_0]⟧€∑;'
[ "$(printf '%s' "$w16q"'8⍳⟦1+"→N 1\\≪1-→F 0 0 0‹q›⟧€⍕' | gc)" = "1 0 0 2 10 4 40 92 " ] \
  && [ "$(printf '%s' "$w16q"'6→N 63→F 0 0 0‹q›Ṅ' | gref)" = "4" ] \
  && [ "$(printf '%s' '⊡‹p›⇒a⇒b 3⍳⟦⇐a+b*⟧€⍕⇐a 7≡[⋄99^]1;1 2‹p›Ṅ 3 7‹p›Ṅ⊡‹d›⇒a 2⍳⟦⟦a+⟧€⟧⍎⍕;5‹d›' | gc)" = "2 3 4 121 24 27 995 6 " ] \
  && [ "$(printf '%s' '⊡‹v›⇒k⇒f 2⍳⟦k+⟧€⇐f⍎;⊡‹w›⇒a ⟦a*⟧100‹v›;3‹w›⍕' | gc)" = "300 303 " ] \
  && [ "$(printf '%s' '⊡‹v›⇒k⇒f 2⍳⟦k+⟧€⇐f⍎;⊡‹w›⇒a ⟦a*⟧100‹v›;3‹w›⍕' | gref)" = "300 303 " ] \
  && printf '%s' '⊡f⇒a 3⟦1+⟧⍎ a;' | python3 tools/codepage.py encode | "$TMP/golf2" > "$TMP/w16c" 2>/dev/null \
  && od -An -tx1 "$TMP/w16c" | tr -d ' \n' | grep -q '4881ed08000000.*4881c508000000' \
  && ! od -An -tx1 "$TMP/w16c" | tr -d ' \n' | grep -q '00404300' \
  && printf '%s' '⊡f⇒a 3⟦a+⟧⍎ a;' | python3 tools/codepage.py encode | "$TMP/golf2" > "$TMP/w16c" 2>/dev/null \
  && od -An -tx1 "$TMP/w16c" | tr -d ' \n' | grep -q '4883ed088f4500e8........6690.*488b042530434300488b400050.*e8........ff75004883c508c34881ed10000000488b04253043430048894508' \
  && ok "a ⟦ in a ⊡ word reads the word's locals (⇐x, bare, nested, after ^, recursion: N-Queens 1..8; a block passed to another link word); a word without such a block is unchanged; the oracle agrees" \
  || no "W16-A block locals: $(printf '%s' "$w16q"'8⍳⟦1+"→N 1\\≪1-→F 0 0 0‹q›⟧€⍕' | gc)"
# REFERENCE.md's W16 examples print what they say.
w16bad=""; w16n=0
while IFS= read -r w16l; do
  w16p=${w16l%%  ->*}; w16p=${w16p%"${w16p##*[! ]}"}; w16w=${w16l##*->  }; w16n=$((w16n+1))
  [ "$(printf '%s' "$w16p" | gc 2>&1)" = "$w16w" ] || w16bad="$w16bad [$w16p]"
done < <(sed -n '/^### Input references, derived verbs and block locals (W16)$/,/^### /p' REFERENCE.md | sed -n '/^```golfj$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w16bad" ] && [ "$w16n" -ge 6 ] && [ "$(w16i '②①0*⟦&0⌈⍃\\①≡⊞-⌈⌈⍀⟧⇤Ṁ' 'abcde\nace\n')" = "3" ] \
  && ok "REFERENCE.md's W16 examples print what they say ($w16n, and the LCS row)" || no "REFERENCE W16 examples:$w16bad"


# === W16-C ===
echo "W16-C: ⍥ pruned permutations, Ḍ distinct, ⍭ first where, ⍜ except self (0x9B-0x9E)"
# Byte rows and adverb quoting (⍥ ⍭ ⍜ are in blob record 6, Ḍ is not).
[ "$(printf '%s' '\prune\distinct\firstwhere\exself' | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = "9b9c9d9e" ] \
  && [ "$(printf '%s' '⍥Ḍ⍭⍜' | python3 tools/codepage.py encode | od -An -tx1 | tr -d ' \n')" = "9b9c9d9e" ] \
  && grep -q '^rec 06 .* 9B 9D 9E$' data/templates.txt \
  && ! sed -n '/^# ===== W16-C =====$/,$p' lib/prelude.golfj | grep -a -q '\\\\' \
  && ok "⍥ Ḍ ⍭ ⍜ are 0x9B–0x9E; ⍥ ⍭ ⍜ quote the token before them; no swap byte in their prelude code" || no "W16-C bytes"
# N-Queens II in 14 bytes against Python for n = 0..9.
w16cq='∑⟦"+⍸Ḍ\\-⍸Ḍ|⟧⍥≢'; w16cbad=""
[ "$(printf '%s' "$w16cq" | python3 tools/codepage.py encode | wc -c)" = 14 ] || w16cbad="$w16cbad [not 14 bytes]"
for w16cn in 0 1 2 3 4 5 6 7 8 9; do
  [ "$(echo $w16cn | gin "$w16cq")" = "$(echo $w16cn | python3 bench/leetcode/py/queens.py)" ] || w16cbad="$w16cbad [queens $w16cn]"
done
[ -z "$w16cbad" ] && ok "⍥ N-Queens II, ∑⟦\"+⍸Ḍ\\\\-⍸Ḍ|⟧⍥≢ (14 bytes), equals py/queens.py for n = 0..9" || no "W16-C queens:$w16cbad"
# ⍥: lexicographic order and the call order (one call per candidate prefix,
# a failed prefix never extended), threading, n < 1, an ok that keeps a list
# on the stack (kept: that call gives nothing back), nested ⍥, and ok's
# temporary lists given back (‹heapstats› level after the results are freed).
[ "$(printf '%s' '3⟦"⍕“|“🗲_0⟧⍥≢Ṅ' | gc)" = "0 |0 1 |0 1 2 |0 2 |0 2 1 |1 |1 0 |1 0 2 |1 2 |1 2 0 |2 |2 0 |2 0 1 |2 1 |2 1 0 |6" ] \
  && [ "$(printf '%s' '3⟦0⊇1-⟧⍥⍕' | gc)" = "[1 0 2] [1 2 0] " ] \
  && [ "$(printf '%s' '0 4⟦_⊕1⟧⍥≢ṄṄ 0⟦_1⟧⍥⍕ 0 1-⟦_1⟧⍥≢Ṅ 2⟦_1⟧⍥≢Ṅ' | gc)" = "04[] 10" ] \
  && [ "$(printf '%s' '3⟦"≢⍳\\Ḍ⟧⍥≢Ṅ‹stack›' | gc)" = "6<15> [0] [0 1] [0 1 2] [0 1] [0 1 2] [0] [0 1] [0 1 2] [0 1] [0 1 2] [0] [0 1] [0 1 2] [0 1] [0 1 2]" ] \
  && [ "$(printf '%s' '4⟦≢⟦_0⟧⍥≢24≻⟧⍥≢Ṅ4⟦≢⟦_0⟧⍥≢23≻⟧⍥≢Ṅ' | gc)" = "240" ] \
  && [ "$(printf '%s' '‹heapstats›_→a 4⟦"+⍸Ḍ\\-⍸Ḍ|⟧⍥"0⊇⌫"1⊇⌫⌫‹heapstats›_←a-Ṅ' | gc)" = "0" ] \
  && ok "⍥: lexicographic, one ok call per candidate prefix, threading, n < 1, kept stack values, nesting, temporary lists given back" || no "W16-C ⍥"
# Ḍ against Python on random lists: every size class (n < 2, the bitmask
# window, values far apart, a huge range, ints near 2^62), with and without a
# repeat; then lists of lists (by ≣) and a list of one list.
python3 - "$TMP" <<'PY'
import random, sys
T = sys.argv[1]; R = random.Random(16); inp = []; want = []
for n in [0, 1, 2, 3, 12, 63, 64, 65, 200, 5000]:
    for lo, hi in [(0, 5), (-40, 40), (-1000, 1000), (-2**62, 2**62)]:
        for rep in (0, 1):
            a = [R.randint(lo, hi) for _ in range(n)]
            if hi - lo + 1 >= 4 * n: a = list(dict.fromkeys(a))
            if rep and len(a) >= 2: a[R.randrange(len(a))] = a[R.randrange(len(a))]
            inp.append(" ".join(map(str, [len(a)] + a)))
            want.append("0" if len(set(a)) == len(a) else "-1")
open(f"{T}/w16cd.in", "w").write("\n".join(inp) + "\n")
open(f"{T}/w16cd.want", "w").write("".join(want))
PY
[ "$(gin 'ℤ→a 0→i{←a←i⊇→n ←a←i⊕↓←n↑ḌṄ ←i←n+⊕"→i ←a≢≡}' < "$TMP/w16cd.in")" = "$(cat "$TMP/w16cd.want")" ] \
  && [ "$(printf '%s' '3⍳′⍳€ḌṄ 3⍳′⍳€"⧺ḌṄ 3⍳′⍳€3⍳′⍳€⌽⧺ḌṄ 1⍳1⍳′⍳€⧺ḌṄ 0⍳Ḍ Ṅ' | gc)" = "0-1-100" ] \
  && ok "Ḍ equals Python's len(set(a)) == len(a) on $(grep -c '' "$TMP/w16cd.in") lists (sizes 0..5000, ranges 6..2^63); lists compare by ≣" || no "W16-C Ḍ"
# ⍭: the first hit, none, empty, f not called after the hit (threading
# counts), a list element; ⍜ against Python for * and + (zeros, n = 2) and
# its threading count (3n - 6 calls), order kept with ⧺, and the error.
python3 - "$TMP" <<'PY'
import random, sys
T = sys.argv[1]; R = random.Random(160); inp = []; want = []
for n in [2, 3, 4, 7, 50, 1000]:
    for zeros in (0, 1, 2, 5):
        a = [R.choice([-3, -2, -1, 1, 2, 3]) for _ in range(n)]
        for _ in range(min(zeros, n)): a[R.randrange(n)] = 0
        inp.append(" ".join(map(str, [n] + a)))
        def ex(f, u):
            out = []
            for i in range(n):
                acc = u
                for j in range(n):
                    if j != i: acc = (f(acc, a[j]) + 2**63) % 2**64 - 2**63   # 64-bit, as Golf
                out.append(acc)
            return out
        want.append(" ".join(map(str, ex(lambda x, y: x * y, 1) + ex(lambda x, y: x + y, 0))) + " ")
open(f"{T}/w16cx.in", "w").write("\n".join(inp) + "\n")
open(f"{T}/w16cx.want", "w").write("\n".join(want) + "\n")
PY
[ "$(gin 'ℤ→a 0→i{←a←i⊇→n ←a←i⊕↓←n↑"*⍜⍕+⍜⍕␤ ←i←n+⊕"→i ←a≢≡}' < "$TMP/w16cx.in")" = "$(cat "$TMP/w16cx.want")" ] \
  && [ "$(printf '%s' '0 5⍳⟦+\\⊕\\⟧⍜⍕Ṅ 2⍳⊕*⍜⍕“abc“⊃⟦1⍳+⟧€⧺⍜⍕' | gc)" = "10 9 8 7 6 92 1 [98 99] [97 99] [97 98] " ] \
  && [ "$(printf '%s' '⟦1⍳*⍜⟧‹catch›⊐␤⟦0⍳+⍜⟧‹catch›⊐' | gc)" = "$(printf 'empty reduce\nempty reduce')" ] \
  && [ "$(printf '%s' '6⍳⟦3≻⟧⍭Ṅ 6⍳⟦9≻⟧⍭Ṅ 0⍳⊕⍭Ṅ 0 6⍳⟦\\⊕\\2≡⟧⍭ṄṄ 3⍳′⍳€≢⍭⍕ 4⍳⟦_7⟧⍭Ṅ' | gc)" = "4-1-1230 0" ] \
  && ok "⍜ equals Python on $(grep -c '' "$TMP/w16cx.in") lists for * and + (zeros, n = 2..1000), 3n-6 calls, order kept, empty reduce; ⍭ edges and early stop" || no "W16-C ⍜ ⍭"
# The LeetCode targets: Redundant Connection ⍘⊕ʘ=\2ʘ%ʘu⍭ (11 bytes) and
# Product of Array Except Self *⍜ (2 bytes) give py/'s answers on the gate's
# bench inputs (W12-O4's gen.py 0.001 files, edge cases included).
[ -f "$TMP/lc/redundant.txt" ] || python3 bench/leetcode/gen.py 0.001 "$TMP/lc"
w16cbad=""
while read -r w16cn w16cg w16cb; do
  [ "$(printf '%s' "$w16cg" | python3 tools/codepage.py encode | wc -c)" = "$w16cb" ] || w16cbad="$w16cbad [$w16cn not $w16cb bytes]"
  for w16ci in "$TMP/lc/$w16cn".txt "$TMP/lc/$w16cn"[0-9].txt; do
    [ -f "$w16ci" ] || continue
    [ "$(gin "$w16cg" < "$w16ci" | tr -s ' \n' '  ' | sed 's/ *$//')" = "$(python3 bench/leetcode/py/$w16cn.py < "$w16ci" | tr -s ' \n' '  ' | sed 's/ *$//')" ] \
      || w16cbad="$w16cbad [$w16cn $(basename "$w16ci")]"
  done
done <<'W16C'
redundant ⍘⊕ʘ=\\2ʘ%ʘu⍭ 11
prodself *⍜ 2
W16C
[ -z "$w16cbad" ] && ok "redundant ⍘⊕ʘ=\\\\2ʘ%ʘu⍭ (11 bytes) and prodself *⍜ (2 bytes) give Python's answers on the bench inputs" || no "W16-C LeetCode targets:$w16cbad"
# REFERENCE.md's W16 examples print what they say; the pruned build and the
# oracle (boot/golfref.py) agree.
w16cbad=""
while IFS= read -r w16cl; do
  w16cp=${w16cl%%  ->*}; w16cp=${w16cp%"${w16cp##*[! ]}"}; w16cw=${w16cl##*->  }
  [ "$(printf '%s' "$w16cp" | gc 2>&1)" = "$w16cw" ] || w16cbad="$w16cbad [$w16cp]"
done < <(sed -n '/^### Search and except-self adverbs (W16)$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
w16co='4⟦"+⍸Ḍ\\-⍸Ḍ|⟧⍥⍕5⍳⊕*⍜⍕3⍳′⍳€≢⍭⍕“abca“⊃ḌṄ3⍳′⍳€"⧺ḌṄ'
[ -z "$w16cbad" ] && [ "$(sed -n '/^### Search and except-self adverbs (W16)$/,/^### /p' REFERENCE.md | grep -c -- '  ->  ')" -ge 12 ] \
  && [ "$(printf '%s' "$w16co" | gcp)" = "[1 3 0 2] [2 0 3 1] 120 60 40 30 24 0 -1-1" ] \
  && [ "$(printf '%s' "$w16co" | gref)" = "$(printf '%s' "$w16co" | gc)" ] \
  && ok "REFERENCE.md's W16 examples print what they say; pruned build and oracle agree" || no "W16-C examples / pruned / oracle:$w16cbad"
# @@ W17 @@
echo "W17: gather, two accumulators and ⟲, O(k) ‹slice›, the collector, three crash fixes"
# The three P100 crash bugs.  A list word given an int is `GOLF: not a list`
# (it read the int as an address and segfaulted); an int that wraps into the
# tag band [0x7FFF<<48, 2^63) adds as an int (T is exact: the address must
# lie in the image, the BSS or the heap); ⎕ after ① on ~100 KB of input
# (the drain grew its block by one doubling only and copied past the brk).
w17a=$(printf '%s' '5≢Ṅ' | gc 2>&1; echo " $?")
w17b=$(printf '%s' '5 0⊇Ṅ' | gc 2>&1; echo " $?")
w17c=$(printf '%s' '⟦5⍕⟧‹catch›⊐' | gc 2>&1)
python3 -c "print('a'*100000)" > "$TMP/w17a.in"
w17d=$(gin '⎕≢Ṅ32)①≢Ṅ' < "$TMP/w17a.in" 2>&1; echo " $?")
[ "$w17a" = "$(printf 'GOLF: not a list\n 1')" ] && [ "$w17b" = "$(printf 'GOLF: not a list\n 1')" ] && [ "$w17c" = "not a list" ] \
  && [ "$(printf '%s' '9223090561878065152 1+Ṅ 9223090561878065152 2*Ṅ' | gc)" = "9223090561878065153-562949953421312" ] \
  && [ "$(printf '%s' '5⍳3+⍕“ab“⊃⊐3⍳′⍳€⍕' | gc)" = "3 4 5 6 7 ab[] [0] [0 1] " ] \
  && [ "$w17d" = "100001 100000 0" ] \
  && ok "5≢ and 5 0⊇ are 'not a list' (catchable), a wrapped int adds as an int, ⎕ with ① reads 100 KB" || no "W17 crash fixes: [$w17a] [$w17b] [$w17c] [$w17d]"
# Gather: ⊇ with a list of indices, to any depth, checked like one index.
[ "$(printf '%s' '10⍳2*3⍳3*⊇⍕ 10⍳0⍳⊇≢Ṅ 5⍳3⍳′⍳€⊇⍕“hello“⊃3⍳⌽⊇' | gc)" = "0 6 12 0[] [0] [0 1] leh" ] \
  && [ "$(printf '%s' '⟦5⍳3⍳7+⊇⟧‹catch›⊐' | gc)" = "index out of range" ] \
  && ok "⊇ gathers: a list of indices gives a list, nested lists gather again, text stays text, out of range is caught" || no "W17 gather"
# ⟲ rotate, ‹fold2› ʘ& and ‹scan2› ʘ^ (two accumulators a b; f: a b x -> a b).
[ "$(printf '%s' '1 2 3⟲‹stack›' | gc)" = "<3> 2 3 1" ] \
  && [ "$(printf '%s' '10⍳0 1⟦_\\&+⟧ʘ&ṄṄ 5⍳0 1⟦_\\&+⟧‹scan2›⍕ 5⍳1+0 0⟦⟲+&⌈⟧‹fold2›Ṅ_ 0⍳5 6⟦+⟧ʘ&ṄṄ 0⍳1 2⟦+⟧ʘ^≢Ṅ' | gc)" = "89551 2 3 5 8 9650" ] \
  && [ "$(printf '%s' '0 5⍳0 0⟦_⟲⊕⟲⟲⟧ʘ&__Ṅ' | gc)" = "5" ] \
  && ok "⟲ is a b c -> b c a; fold2/scan2 carry two values (Fibonacci, House Robber), f threads the caller's stack" || no "W17 fold2 scan2 rot"
# ‹slice› copies only its n cells: 20,000 one-cell slices of a 1M list took
# minutes when it was ↓ then ↑.
w17t0=$(date +%s%N)
w17s=$(printf '%s' '1000000⍳→l 20000⍳0⟦←l\\1‹slice›∑+⟧⇤Ṅ' | gcp)
w17t=$(( ($(date +%s%N) - w17t0) / 1000000 ))
[ "$w17s" = "199990000" ] && [ "$w17t" -lt 5000 ] \
  && [ "$(printf '%s' '10⍳2 3‹slice›⍕10⍳0 1- 5‹slice›⍕10⍳20 3‹slice›≢Ṅ10⍳3 0 1-‹slice›≢Ṅ“hello“⊃1 3‹slice›⊐' | gc)" = "2 3 4 9 00ell" ] \
  && ok "‹slice› is O(n): 20,000 slices of a 1M list in ${w17t} ms; clamping and the text mark as before" || no "W17 slice ($w17s, ${w17t} ms)"
# The collector.  A loop that drops 100,000 lists of 1,000 cells (800 MB
# allocated) stays small; ‹gc› frees what nothing references and keeps what
# the stack, a variable, a dict, a closure or a nested list holds; a list
# that lives in the implicit page (the stack popped past its base) survives.
w17m=$(printf '%s' '100000⍳0⟦_1000⍳∑+⟧⇤Ṅ' | python3 tools/codepage.py encode > "$TMP/w17m.gb" && python3 tools/golfprune.py "$TMP/pre.gb" "$TMP/w17m.gb" > "$TMP/w17m.src" && cat "$TMP/w17m.gb" >> "$TMP/w17m.src" && "$TMP/golf2" < "$TMP/w17m.src" > "$TMP/w17m" && chmod +x "$TMP/w17m" \
  && python3 -c 'import subprocess,resource,sys; o=subprocess.run([sys.argv[1]],capture_output=True,stdin=subprocess.DEVNULL).stdout.decode(); print(o.split()[0] if o.split() else "-", resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss//1024)' "$TMP/w17m")
w17mo=${w17m% *}; w17mr=${w17m##* }
w17g='‹heapstats›_→n 100⍳⟦1000⍳≢⟧€_ ‹gc›‹heapstats›_←n-3<Ṅ32)5⍳→v ‹dict›"7 8⍳‹put›_→d 3⍳′+⊸→f 3⍳′⍳€ 300⍳⌫ ‹gc› ⍕ ←v⍕ ←d7‹get›⍕ 4←f⍎⍕ 5177344⊙→h 400⍳_ 5177344⊙←h-Ṅ'
[ "$w17mo" = "49950000000" ] && [ "$w17mr" -lt 100 ] \
  && [ "$(printf '%s' "$w17g" | gc)" = "-1 [] [0] [0 1] 0 1 2 3 4 0 1 2 3 4 5 6 7 4 5 6 0" ] \
  && [ "$(printf '3000 4\n' | gin '⍘⍳\\∑⍳⟦_‹gc›+⍀⟧⇤∑Ṅ')" = "$(printf '3000 4\n' | gin '⍘⍳\\∑⍳⟦_+⍀⟧⇤∑Ṅ')" ] \
  && ok "the collector: 800 MB of dropped lists in ${w17mr} MB; ‹gc› keeps stack, variable, dict, closure and nested data, frees the rest; a freed 300-cell block is reused for 400" || no "W17 collector: [$w17m] [$(printf '%s' "$w17g" | gc 2>&1)]"
# REFERENCE.md's W17 examples print what they say.
w17bad=""; w17n=0
while IFS= read -r w17l; do
  w17p=${w17l%%  ->*}; w17p=${w17p%"${w17p##*[! ]}"}; w17w=${w17l##*->  }
  [ "$(printf '%s' "$w17p" | gcp 2>&1 | sed 's/ *$//')" = "$(printf '%s' "$w17w" | sed 's/ *$//')" ] || w17bad="$w17bad [$w17p]"
  w17n=$((w17n+1))
done < <(sed -n '/^### \(Two accumulators and `⟲`\|The collector\) (W17)$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w17bad" ] && [ "$w17n" -ge 6 ] && ok "REFERENCE.md's W17 examples print what they say ($w17n)" || no "W17 examples:$w17bad"
# @@ W18 @@
echo "W18: native kernels behind the hot prelude loops, ‹spiral› ʘ⟲"
# ‹spiral›: square, wide, one column, one row per element, empty.
[ "$(printf '%s' '3 3*⍳3ʘ%ʘ⟲⍕ 6⍳3ʘ%ʘ⟲⍕ 3⍳1ʘ%ʘ⟲⍕ 0⍳1ʘ%ʘ⟲≢Ṅ' | gc)" = "0 1 2 5 8 7 6 3 4 0 1 2 5 4 3 0 1 2 0" ] \
  && ok "‹spiral› ʘ⟲ walks a grid clockwise from the top-left (square, wide, one column, empty)" || no "W18 spiral"
# ‹_nelt› (one native loop for + - * ⌈ ⌊ ≡ on lists, any shape, nested
# elements back to Golf), ‹_ndiff› (≣'s raw-equal prefix), ‹_nA› (A's pop or
# bump for small blocks).
[ "$(printf '%s' '5⍳5⍳1+≡⍕5⍳3≡⍕1000⍳1000⍳²≡∑Ṅ' | gc)" = "0 0 0 0 0 0 0 0 -1 0 -2" ] \
  && [ "$(printf '%s' '3⍳′⍳€3⍳′⍳€≡⍕3⍳′⍳€1+⍕5⍳2⌈⍕5⍳2⌊⍕' | gc)" = "[] [-1] [-1 -1] [] [1] [1 2] 2 2 2 3 4 0 1 2 2 2 " ] \
  && [ "$(printf '%s' '1000⍳1000⍳1+1-≣Ṅ1000⍳1000⍳²≣Ṅ300⍳⟦⍳≢⟧€∑Ṅ' | gc)" = "-1044850" ] \
  && ok "native ≡ ⌈ ⌊ + on lists (ll, li, nested), ≣ on long lists, 300 allocations of every small size" || no "W18 kernels"
# The NATIVE block in the prelude is what tools/mknative.py makes of lib/native.asm.
if command -v nasm >/dev/null; then
  python3 tools/mknative.py --check >/dev/null && ok "the prelude's NATIVE block matches lib/native.asm" || no "W18 NATIVE block is stale: run tools/mknative.py"
else
  ok "the NATIVE block check needs nasm (not installed): skipped"
fi
# REFERENCE.md's W18 example prints what it says.
w18bad=""; w18n=0
while IFS= read -r w18l; do
  w18p=${w18l%%  ->*}; w18p=${w18p%"${w18p##*[! ]}"}; w18w=${w18l##*->  }
  [ "$(printf '%s' "$w18p" | gcp 2>&1 | sed 's/ *$//')" = "$(printf '%s' "$w18w" | sed 's/ *$//')" ] || w18bad="$w18bad [$w18p]"
  w18n=$((w18n+1))
done < <(sed -n '/^### `‹spiral›` and the native kernels (W18)$/,/^### /p' REFERENCE.md | sed -n '/^```$/,/^```$/p' | grep -- '  ->  ')
[ -z "$w18bad" ] && [ "$w18n" -ge 1 ] && ok "REFERENCE.md's W18 example prints what it says ($w18n)" || no "W18 examples:$w18bad"
echo "W19: the optimizer — stack caching at emit time, in golf2 and golfref alike"
# golf2 defers pushes it can name (constants, locals, variables, a result in
# rax) and feeds them to the next template's pops; `-n` turns that off.  The
# ladder above already requires golf2 -n == the seed on golf2.golf, and the
# parity checks compare the seed with golf2n throughout.
python3 - <<'PY' && ok "golf2's ‹pushkeys› table is mkblob2.PUSH_RAX_KEYS" || no "W19 push-rax key lists differ"
import re, sys
sys.path.insert(0, "tools"); import mkblob2
src = open("self/golf2.golfj", encoding="utf-8").read()
blk = src[src.index(":‹pushkeys›"):]; blk = blk[:blk.index("\n;")]
keys = tuple(int(a) - 0x411100 for a in re.findall(r"^(\d+)!", blk, flags=re.M))
assert keys == tuple(sorted(mkblob2.PUSH_RAX_KEYS)), (keys, mkblob2.PUSH_RAX_KEYS)
PY
if command -v objdump >/dev/null; then
python3 - "$TMP" <<'PY' && ok "every push-rax template ends in push rax, holds no call and jumps nowhere past it" || no "W19 a PUSH_RAX_KEYS template is unsafe"
import re, subprocess, sys
sys.path.insert(0, "boot"); sys.path.insert(0, "tools"); import golfref, mkblob2
for k in mkblob2.PUSH_RAX_KEYS:
    t = bytes(golfref.TEMPLATES[chr(k)]); f = sys.argv[1] + "/w19.t"
    open(f, "wb").write(t)
    d = subprocess.run(["objdump", "-D", "-b", "binary", "-mi386:x86-64", f], capture_output=True, text=True).stdout
    ins = [l for l in d.splitlines() if re.match(r"\s+[0-9a-f]+:\t", l)]
    assert ins[-1].split("\t")[-1].strip() == "push   %rax" and int(ins[-1].split(":")[0], 16) == len(t) - 1, (hex(k), ins[-1])
    assert not any(l.split("\t")[-1].split()[0] in ("call", "callq", "ret", "retq") for l in ins), hex(k)   # syscall is fine
    for l in ins:
        m = re.search(r"\tj\w+\s+0x([0-9a-f]+)", l)
        assert not m or int(m.group(1), 16) < len(t) - 1 or int(m.group(1), 16) == len(t) - 1, (hex(k), l)
        assert not m or int(m.group(1), 16) != len(t), (hex(k), l)
PY
else
  ok "the push-rax template check needs objdump (not installed): skipped"
fi
w19enc(){ printf '%s' "$2" | python3 tools/codepage.py encode | "$1" 2>/dev/null | od -An -tx1 -v | tr -d ' \n'; }
case "$(w19enc "$TMP/golf2" '5→x←x→y')" in
  *48c7c00500000048890425c0034e00488b0425c0034e0048890425c8034e00*) ok "5→x←x→y: mov rax,5; mov [x],rax; mov rax,[x]; mov [y],rax — no push, no pop";;
  *) no "W19 →/← through registers";; esac
case "$(w19enc "$TMP/golf2" '⊡t⇒a⇐a⇐a﹢;')" in
  *488b4500488b4d004801c8*) ok "⇐a⇐a﹢ is mov rax,[rbp]; mov rcx,[rbp]; add rax,rcx";;
  *) no "W19 two locals into a binop: $(w19enc "$TMP/golf2" '⊡t⇒a⇐a⇐a﹢;')";; esac
case "$(w19enc "$TMP/golf2" '⊡t⇒a⇐a3≪1﹢⇒a;')" in
  *488b450048c1e0034881c00100000048894500*) ok "⇐a3≪1﹢⇒a is mov rax,[rbp]; shl rax,3; add rax,1; mov [rbp],rax";;
  *) no "W19 immediates: $(w19enc "$TMP/golf2" '⊡t⇒a⇐a3≪1﹢⇒a;')";; esac
case "$(w19enc "$TMP/golf2n" '5→x←x→y')" in
  *68050000005848890425c0034e00488b0425c0034e00505848890425c8034e00*) ok "golf2 -n: 5→x←x→y keeps its pushes and pops";;
  *) no "W19 -n bytes";; esac
# The Golf kernels: `mknative.py --golf` writes a prelude with no machine code
# at all (every ‹_nX› an alias of its Golf twin ‹_gX›).  It must compute what
# the shipped prelude computes: the kernels' list words, input words, sort,
# gather, hash, and the collector (walk, scan, sweep) on 800 MB of garbage.
python3 tools/mknative.py --golf --out "$TMP/preg.golfj"
python3 tools/codepage.py encode < "$TMP/preg.golfj" > "$TMP/preg.gb"; printf '\f' >> "$TMP/preg.gb"
w19k(){ # w19k PRELUDE.gb INPUT PROG -> the program's output, compiled pruned with that prelude
  printf '%s' "$3" | python3 tools/codepage.py encode > "$TMP/w19k.gb" \
    && python3 tools/golfprune.py "$1" "$TMP/w19k.gb" > "$TMP/w19k.src" && cat "$TMP/w19k.gb" >> "$TMP/w19k.src" \
    && "$TMP/golf2" < "$TMP/w19k.src" > "$TMP/w19k" 2>/dev/null && chmod +x "$TMP/w19k" && printf "$2" | "$TMP/w19k" 2>&1; }
w19kbad=""; w19kn=0
while IFS='|' read -r w19ki w19kp; do
  w19ka=$(w19k "$TMP/pre.gb" "$w19ki" "$w19kp"); w19kg=$(w19k "$TMP/preg.gb" "$w19ki" "$w19kp")
  [ -n "$w19ka" ] && [ "$w19ka" = "$w19kg" ] || w19kbad="$w19kbad [$w19kp: $w19ka / $w19kg]"
  w19kn=$((w19kn+1))
done <<'W19K'
3 -1 4 1 -5 9 2 6 100000 -7\n|ℤ"⍋⍕"Ṁ Ṅ"Ṃ Ṅ"±⍕"²⍕"⊕⍕"⊖⍕"3≺ʘ?⍕"‹hash›Ṅ
hello big   world\nsecond line\n|ℓ"‹words›≢Ṅ"“hel“⊃‹startswith›Ṅ ℓ‹words›⍕
|5⍳5⍳1+≡⍕3⍳′⍳€3⍳′⍳€≡⍕3⍳′⍳€1+⍕5⍳2⌈⍕5⍳2⌊⍕3⍳3⍳-⍕3⍳3⍳*⍕
|1000⍳1000⍳1+1-≣Ṅ1000⍳1000⍳²≣Ṅ300⍳⟦⍳≢⟧€∑Ṅ10⍳2*3⍳3*⊇⍕5⍳3⍳′⍳€⊇⍕
|100000⍳0⟦_1000⍳∑+⟧⇤Ṅ
|‹heapstats›_→n 100⍳⟦1000⍳≢⟧€_ ‹gc›‹heapstats›_←n-3<Ṅ32)5⍳→v ‹dict›"7 8⍳‹put›_→d 3⍳′+⊸→f 3⍳′⍳€ 300⍳⌫ ‹gc› ⍕ ←v⍕ ←d7‹get›⍕ 4←f⍎⍕
W19K
! grep -a -q '^:‹_n[a-z0-9]*›`' "$TMP/preg.golfj" && [ -z "$w19kbad" ] && [ "$w19kn" = 6 ] \
  && ok "mknative.py --golf: a prelude with no machine code computes what the shipped one does ($w19kn programs, the collector included)" \
  || no "W19 Golf kernels:$w19kbad"
python3 boot/golfref.py < self/golf2.golf | cmp -s - "$TMP/golf2" \
  && ok "golfref compiles golf2.golf to exactly golf2' (the optimizer on the biggest program there is)" || no "W19 golfref != golf2 on golf2.golf"
python3 boot/golfref.py -n < self/golf2.golf | cmp -s - "$TMP/golf2s" \
  && ok "golfref -n compiles golf2.golf to exactly the seed's golf2" || no "W19 golfref -n != seed on golf2.golf"
# === W20 ===
echo "W20: no brute force — vector ‹bisect›, a one-pass ⧺⍁, ‹matches› ʘ*, ‹cover› ʘ~, the collector's misaligned pointer"
# ‹bisect› with a list of needles: lower bounds, merged while they ascend,
# binary-searched otherwise; empty on either side; the scalar form unchanged.
[ "$(gin '10⍳2* 7⍳3* ʘb⍕ 10⍳2* 7⍳3*⌽ ʘb⍕ 0⍳ 3⍳ʘb⍕ 3⍳ 0⍳ʘb⍕ 10⍳2* 9ʘb Ṅ' < /dev/null)" = "0 2 3 5 6 8 9 9 8 6 5 3 2 0 0 0 0 5" ] \
  && ok "‹bisect› ʘb with a list of needles: ascending, descending, empty list, empty needles; an int needle as before" || no "W20 vector bisect"
# Random lists against Python's bisect_left: sorted needles (the merge) and
# shuffled ones (the gallop restarts), with negatives and duplicates.
w20bad=""
for w20s in 1 2 3; do
  python3 - "$w20s" > "$TMP/w20b.txt" <<'PY'
import random, sys, bisect
R = random.Random(int(sys.argv[1])); n = R.randint(0, 3000); m = R.randint(0, 3000)
l = sorted(R.randint(-10**6, 10**6) for _ in range(n)); x = [R.randint(-1100000, 1100000) for _ in range(m)]
if sys.argv[1] == '2': x.sort()
print(' '.join(map(str, l))); print(' '.join(map(str, x)))
print(' '.join(str(bisect.bisect_left(l, v)) for v in x))
PY
  [ "$(head -2 "$TMP/w20b.txt" | gin '①②ʘb⍕' | sed 's/ *$//')" = "$(sed -n 3p "$TMP/w20b.txt")" ] || w20bad="$w20bad [seed $w20s]"
done
[ -z "$w20bad" ] && ok "vector ‹bisect› equals Python's bisect_left on random sorted and shuffled needles" || no "W20 bisect random:$w20bad"
# ⍁ with ⧺ joins in one pass: the same list as the fold (and the same
# error for a non-list), the text mark kept only when every row has it, and
# 3000 rows of 1000 in well under a second (the fold re-copied the prefix).
[ "$(gin '4⍳⟦⊕⍳⟧€⧺⍁⍕ 4⍳⟦⊕⍳⟧€⟦⧺⟧⍁⍕ 1⍳⟦⊕⍳⟧€⧺⍁⍕' < /dev/null)" = "0 0 1 0 1 2 0 1 2 3 0 0 1 0 1 2 0 1 2 3 0 " ] \
  && [ "$(printf 'ab\n' | gin 'ℓ"3⍳⟦_&⟧€⧺⍁')" = "ababab" ] \
  && [ "$(printf 'ab\n' | gin '1⍳⟦_ℓ⟧€ 1⍳⟦_2⍳⟧€⧺⧺⍁')" = "97 98 0 1 " ] \
  && [ "$(gin '3⍳⧺⍁' < /dev/null 2>&1)" = "$(gin '3⍳⟦⧺⟧⍁' < /dev/null 2>&1)" ] \
  && [ "$(printf '%s' '3000⍳⟦_1000⍳⟧€⧺⍁≢Ṅ' | python3 tools/codepage.py encode | cat "$TMP/pre.gb" - | "$TMP/golf2" > "$TMP/w20j" 2>/dev/null; chmod +x "$TMP/w20j"; timeout 5 "$TMP/w20j" < /dev/null)" = "3000000" ] \
  && ok "⧺⍁ joins in one pass: the fold's list, its text mark and its error; 3M cells at once" || no "W20 ⧺⍁ join"
# ‹matches›: for each position of s (and one past it), the lengths of the
# words found there, ascending; an empty word never matches; a code past 255
# in a word is an error.
[ "$(gin '“abcab“⊃ “ab b abc ca“⊃ʘW ʘ*⟦⍕“|“🗲⟧€_' < /dev/null)" = "2 3 |1 |2 |2 |1 ||" ] \
  && [ "$(gin '“ab“⊃ 1⍳⟦_0⍳⟧€ ʘ*⟦≢Ṅ⟧€_' < /dev/null)" = "000" ] \
  && [ "$(gin '“ab“⊃ 1⍳⟦_2⍳300+⟧€ ʘ*' < /dev/null 2>&1)" = "GOLF: matches: code out of range" ] \
  && ok "‹matches› ʘ*: every word at every position (≢s + 1 lists), the empty word, a code out of range" || no "W20 matches"
# ‹cover›: the largest start of a window ending at each r that holds t, or
# -1-≢s; an empty t gives r+1; a code out of range is an error.
[ "$(gin '“ADOBECODEBANC“⊃“ABC“⊃ʘ~⍕ “aa“⊃“aaa“⊃ʘ~⍕ “ab“⊃0⍳ʘ~⍕' < /dev/null)" = "-14 -14 -14 -14 -14 0 0 0 0 0 5 5 9 -3 -3 1 2 " ] \
  && [ "$(gin '“ab“⊃ 1⍳⟦_2⍳300+⟧€ ʘ~' < /dev/null 2>&1)" = "GOLF: cover: code out of range" ] \
  && ok "‹cover› ʘ~: the minimum-window starts, no window, an empty t, a code out of range" || no "W20 cover"
# The collector: an int that is a block's address plus 4 sits on the stack
# through a collection.  Before W20 ‹_17_find› took it for the block's start
# and the mark scan read a garbage capacity and ran off the heap (SIGSEGV).
[ "$(gin '100⍳"16≪16>4+‹gc›_≢Ṅ' < /dev/null 2>&1)" = "100" ] \
  && ok "a misaligned pointer into a list survives ‹gc› (it is an interior pointer, not a block start)" || no "W20 gc misaligned pointer"
echo "Resource registry (REGISTRY.md): op bytes, mnemonics and glyphs stay disjoint"
python3 tools/codepage.py check \
  && ok "codepage invariants (bytes/mnemonics/glyphs)" || no "codepage invariants (bytes/mnemonics/glyphs)"

echo
echo "v1 bootstrap seed: $(wc -c < self/seed.golf) bytes (self/seed.golf)"
echo "v2 compiler:       $(wc -c < self/golf2.golf) bytes (self/golf2.golf, from self/golf2.golfj)"
echo "Result: $pass passed, $fail failed"
[ "$fail" = 0 ]
