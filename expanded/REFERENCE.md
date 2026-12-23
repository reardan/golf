# GOLF language reference

Everything the expanded (v2) language has, in one place: how a program runs,
the core ops it inherited from the frozen v1 language, the v2 atoms, compiler
ops and library words, and a short tutorial.

How this file is kept true:

- The v2 tables (section 3) are **generated** by `python3 tools/codepage.py
  reference` and spliced in between two marker lines. `test/run2.sh` requires
  that block to equal the generator's current output, and requires every
  allocated op byte to appear in this file. After you change the code page, run
  `python3 tools/codepage.py reference --update REFERENCE.md`.
- The v1 core table (section 2) is written by hand. Every row was checked
  against the templates in `data/v1.hex` (read by `boot/v1.py`) and the special
  forms in `boot/golfref.py`, and by compiling small programs with `golf2`.
- Every tutorial example (section 4) is compiled and run by `test/run2.sh`, and
  its output must match the `text` block under it.

## 1. How a program runs

**The machine.** A GOLF program is a sequence of bytes, one operation per byte,
read once from left to right. It works on a **data stack** of 64-bit integers
(the hardware `rsp`). Calls use a separate **return stack** (`rbp`). There are
no types: a list, a string, a word address and a boolean are all just 64-bit
numbers on the stack. The compiler (`golf2`) copies a fixed piece of x86-64
machine code for each op, so the output is a standalone ELF64 Linux executable.
There is no libc and no runtime beyond what the program and the prelude contain.

**Stack effects** are written `( before -- after )`, with the top of stack
(TOS) on the right. `a b -` computes `a - b`.

**Truth: zero is true.** `[ … ]` runs its block when the value it pops is `0`.
`{ … }` jumps back to `{` while the value `}` pops is `0`. So `a b -` doubles as
an equality test: it is `0` exactly when `a == b`. The comparison atoms
(`<`, `≡`, `»`, `≺`, …) push `-1` (true) or `0` (false). That is the opposite
convention, so add `1` before `[`: `a b<1+[ … ]` runs the block when `a < b`.
`⋄` (W12-A7) splits either block in two, with the same convention:
`c[a⋄b]` runs `a` when `c` is `0` and `b` otherwise, and `{c⋄body}` computes
`c` before every pass and runs `body` while `c` is `0` (see "Special forms").

**Words.** `:x … ;` defines a word named `x`. The name is any single byte (a
letter, usually), or a **long name** written `‹name›` (see "Long names" at the
end of section 3). Writing `x` later calls it. A one-byte word must be
**defined before it is used**: the compiler makes one pass and looks a name up
when it meets it. A call to a name that was never defined stops the compile with
`GOLF: undefined word x at line 3` on stderr and exit status 2 (see "Compile
errors" at the end of section 3). A long name may be used
before its definition, which is how mutual recursion is written. A word may call
itself, because its name is bound when its body starts. `^` returns early from
the current word. `;` returns at the end.

**The prelude.** `tools/golfc` puts `lib/prelude.golfj` in front of your
program, so the library words in section 3 are already defined. The prelude
uses most **uppercase letters** as word names (the `word` column, plus internal
helpers such as `D` `G` `H` `K` `T` `X` `Y`), and the high bytes `0xC0`–`0xC7`.
Name your own words with lowercase letters. The prelude also runs a few
instructions first. They find the heap (`⌸ brk`) and switch on the list
dispatch of `+ - * ⌈ ⌊`. Without the prelude (`golfc -n`) those five ops work
on integers only. `golfc` compiles only the prelude words your program can
reach, so a program pays for what it uses (`1Ṅ` is 21 KB; see "Prelude
pruning" in section 3; `golfc -P` keeps the whole prelude).

**Ending.** Running off the end of the program calls `exit(0)`. `.` exits
earlier with the status it pops. With the prelude loaded, running off the end
first prints the result if exactly one value is left on the data stack (see
"Implicit output" under "Output" in section 3); `.` never does.

**Three spellings of one program.** The compiler reads **raw bytes**. Bytes
0–127 are ASCII ops and names. Bytes 0x80–0xFF are atoms, compiler ops and
library words, and each one has a **glyph** (for reading) and a
**`\mnemonic`** (for typing in ASCII). `tools/codepage.py encode` turns
glyph/mnemonic source (`.golfj`) into raw bytes (`.gb` / `.g2`). `decode`
turns raw bytes back into glyphs, and `decode -m` turns them into mnemonics.
These three are the same program, and all three sum the squares of `0..4`:

```
5⍳′²€∑Ṅ                       glyphs
5\range\ref\sqr\map\sum\num   mnemonics
5R<0x8C><0x83>MSN             raw bytes  (⍳ is the letter R, € is M, …)
```

A library word's glyph and mnemonic are only other ways to type its letter:
`⍳`, `\range` and `R` all compile to the byte `R`.

**Source rules in `.golfj`.** The encoder treats a few characters specially.
A `#` starts a comment to the end of the line wherever it appears. So `'#`
cannot be written, and you write the number `35` instead. A `\` starts a
mnemonic, so v1's swap op `\` is written `\\`, and `'\` cannot be written
(use `92`). Bytes 0–32 are whitespace. They matter only between two numbers:
`3 4+` is 7, and `34+` is 34 plus whatever is below it.

**Compiling.**

```sh
cd expanded
tools/golfc -j prog.golfj out && ./out   # glyph/mnemonic source, with prelude
tools/golfc prog.g2 out && ./out          # raw bytes, with prelude
tools/golfc -n -j prog.golfj out          # no prelude: the bare language
python3 tools/codepage.py table           # the code page as plain text
```

The first `golfc` run builds the compiler ladder into `build/`
(`v1c → seed → golf2`) and later runs reuse it.

## 2. The v1 core

These are the ops GOLF had before v2. They are inherited unchanged, except
that `+ - *` and (since W16) `/ %` now also act on lists (see the note below
the table). The cells
are 64-bit, so `+ - * / %` work on all 64 bits.

### Operators

| byte | op | stack effect | meaning |
|---|---|---|---|
| `0x22` | `"` | `( a -- a a )` | dup |
| `0x5F` | `_` | `( a -- )` | drop |
| `0x5C` | `\` | `( a b -- b a )` | swap. In `.golfj` source, write it as `\\` |
| `0x26` | `&` | `( a b -- a b a )` | over |
| `0x2B` | `+` | `( a b -- a+b )` | add, wrapping at 64 bits. On lists it works elementwise |
| `0x2D` | `-` | `( a b -- a-b )` | subtract. The result is `0` when `a == b`, so it also tests equality. On lists it works elementwise |
| `0x2A` | `*` | `( a b -- a*b )` | multiply (low 64 bits). On lists it works elementwise |
| `0x2F` | `/` | `( a b -- a/b )` | **unsigned** 64-bit divide (`0 1-2/` is 2^63-1). `÷` is the signed one. Dividing by 0 prints `GOLF: divide by zero` to fd 2 and exits 1. On lists it works elementwise (W16) |
| `0x25` | `%` | `( a b -- a%b )` | **unsigned** 64-bit remainder. `∣` is the signed one. Dividing by 0 prints `GOLF: divide by zero` to fd 2 and exits 1. On lists it works elementwise (W16) |
| `0x3C` | `<` | `( a b -- f )` | `-1` if `a < b` **unsigned**, else `0`. `≺` is the signed one |
| `0x40` | `@` | `( addr -- v )` | fetch a **32-bit** value, zero-extended. `⊙` fetches a full 64-bit cell |
| `0x21` | `!` | `( v addr -- )` | store the low **32 bits** of `v`. `⊛` stores a full 64-bit cell |
| `0x3F` | `?` | `( addr -- b )` | fetch a byte, zero-extended |
| `0x2C` | `,` | `( v addr -- )` | store the low byte of `v` |
| `0x28` | `(` | `( -- b )` | read one byte from stdin. Pushes `0` at end of file |
| `0x29` | `)` | `( b -- )` | write the low byte to stdout |
| `0x2E` | `.` | `( status -- )` | `exit(status)` |
| `0x5E` | `^` | `( -- )` | return from the current word now. Inside a `⊡` word, it also releases the frame. Use it only inside a word |

When the prelude is loaded, `+ - *` (and the atoms `⌈ ⌊`) first check the
**shape** of their two operands. Two integers get the plain machine
instruction. If either operand is a list, the op works elementwise and
broadcasts: `4⍳3+` is `3 4 5 6`, and `4⍳4⍳*` is `0 1 4 9`. The raw forms
`﹢ ﹣ ﹡ ⊓ ⊔` never dispatch. The dispatch decides by address: any integer
that falls inside the heap's address range is taken for a list. See
`DESIGN.md`, Known limits.

The unary arithmetic atoms `± ⊕ ⊖ ² ⊗ ⊘` work elementwise on a list
(W13-C). Given a list, they return a new list with the atom applied to every
element. An element that is itself a list is mapped the same way, to any
depth. The original list is not changed. W12-O1 made them raise
`GOLF: not a number` on a list; before W12 they computed on the list's tagged
address. A freed list is `GOLF: use after free`, as for the list words.

```
5⍳⊕⍕  ->  1 2 3 4 5
5⍳²⍕  ->  0 1 4 9 16
3⍳′⍳€±⍕  ->  [] [0] [0 -1]
5⍳"⊗⍕⍕  ->  0 2 4 6 8 0 1 2 3 4
9223372036854775807⊖Ṅ  ->  9223372036854775806
```

On integers they are unchanged. The cost is one compare and branch on the
value's top byte, about 0.1 to 0.2 ns per op. Only a value whose top byte
is `0x7F` reaches the prelude's check, which maps only a tagged value whose
address is in the list heap. So `INT64_MAX` and the other large integers
still work as numbers. Without the prelude (`golfc -n`, and the compiler
itself) the hook cell is zero, so nothing is ever called and the atoms
compute on the bits. On a list, `⊕` costs about 2.5 ns per element in one
pass, against about 4.5 for `′⊕€` (see `bench/RESULTS.md`, W13-C).

Since W16 the comparisons `≡ ≺ ≻`, the divisions `/ % ÷ ∣ ⌹` and the bit
atoms `♯ ⊣ ⊢ ⊥` map over lists too, with the same broadcast as `+ - *`
(see "Comparisons, divisions and bit atoms on lists (W16)"). The bitwise atoms
`~ $ | = > ≪ ≫` stay **raw** on purpose. They work on a list's bits with no
check, because building and stripping the tag (`32767 48≪|`, `16≪16>`) is
bit arithmetic on exactly those values. The same goes for the raw forms
`﹢ ﹣ ﹡ ⊓ ⊔ ﹤` and the unsigned comparisons `< »`. To compare two lists'
cells (their addresses) rather than their elements, spell it raw: `﹣1﹤` is
`≡`, and `&&﹤==63≫` is `≺` (`&&»==63≫` is `≻`).

### Special forms

| byte | syntax | meaning |
|---|---|---|
| `0x30`–`0x39` | `0`–`9`… | integer literal: reads every digit that follows, then pushes the number. The value is read into 64 bits. For a negative number, write `0 n-` |
| `0x27` | `'c` | character literal: pushes the next byte, whatever it is (`'A` pushes 65). After encoding, `'⍳` pushes `0x52` |
| `0x3A` | `:x … ;` | define word `x` (any single byte) |
| `0x3B` | `;` | end any definition (`:`, `⊚`, `⊡`) and return |
| `0x5B` | `[ … ]` | if: pop a value, and run the block when it is `0` |
| `0x5D` | `]` | end of an `if` block |
| `0x7B` | `{ … }` | loop: `{` emits nothing and marks the loop top |
| `0x7D` | `}` | pop a value, and jump back to `{` while it is `0`. The body therefore runs at least once |
| `0xB8` | `c[a⋄b]` | if-else (W12-A7): pop `c`, run `a` when it is `0`, `b` otherwise. `⋄` ends `a` with a jump past `]` |
| `0xB8` | `{c⋄body}` | top-tested while (W12-A7): run `c`, pop it, and leave the loop unless it is `0`; else run `body` and jump back to `{`. `body` may run zero times. `}` pops nothing here |
| `0x60` | `` `N bbb `` | raw blob: a decimal count `N`, one space, then `N` bytes that are copied into the program and jumped over. Pushes their address. In `.golfj` source the encoder still rewrites glyphs, `\` and `#` inside the blob, so keep those bytes plain ASCII there |
| `0x23` | `#` | comment to the end of the line |
| `0x00`–`0x20` | whitespace | ignored, except that it separates two numbers |
| any other | `x` | call the word named `x`, or compile its template if `x` is an atom |

**If-else and while: `⋄` (`\else`, W12-A7).** `⋄` belongs to the innermost
`[` or `{` that is still open, and may appear once in it.

- In `[ … ]` it is the else. `c[a⋄b]` compiles to `pop; test; jnz B`, then
  `a`, then `jmp END`, then `B: b`, then `END:`.
- In `{ … }` it ends the condition. `{c⋄body}` compiles to `TOP: c`, then
  `pop; test; jnz END`, then `body`, then `jmp TOP`, then `END:`. Unlike a plain
  `{ … }`, the body can run zero times, and the closing `}` pops nothing.
- Both use only the jumps `[ ] { }` already emit, plus one `jmp`, so there is
  no run-time cost. A `[a⋄b]` may sit inside the condition or the body of a
  while, and a while inside either branch of an if-else. A `⋄` inside `“…“`, in
  a `'⋄` literal or in a comment is not an operator.
- Truth is zero-is-true, as for `[` and `}`. Run the body while `i < n` with
  `{←i←n<1+⋄ … }`. Run it while `x` is non-zero with `{"[1⋄0]⋄ … }`, or test
  it the other way round with `≡`.
- `?` keeps its meaning (fetch a byte). PLAN_W12 wrote the loop `{?c⋄body}`,
  but the `?` there is only a marker: `{` followed by `?` already means "fetch
  a byte at the top of the loop", so the form is spelled `{c⋄body}`.
- A `⋄` with no open `[`/`{` (at top level, in the body of a word, after the
  `]`) is `GOLF: ⋄ outside [ ] or { }`, and a second one in the same block is
  `GOLF: ⋄ twice in one block` (see "Compile errors").

```golfj
0[1Ṅ⋄2Ṅ]  5[1Ṅ⋄2Ṅ]                      ->  12
:s"[_“zero“⋄0≺1+[“neg“⋄“pos“]]🗲;0s 7s 0 3-s ->  zeroposneg
0→i{←i5<1+⋄←iṄ←i1+→i}                   ->  01234
{1⋄99Ṅ}7Ṅ                               ->  7     (the body never runs)
0→i{←i4<1+⋄←i2%[“e“⋄“o“]🗲←i1+→i}        ->  eoeo
```

**Counters: `⇡x` and `⇣x` (`\vinc` / `\vdec`, W12-Z2).** Prefix ops, like
`→`/`←`: `⇡x` adds 1 to variable `x` and `⇣x` subtracts 1, in place.
`( -- )`: the data stack is not touched.

- `⇡x` means `←x⊕→x` and `⇣x` means `←x⊖→x`: 2 bytes of source instead of 5.
  Each compiles to one instruction, `inc qword [cell]` / `dec qword [cell]`
  (`48 FF 04 25 imm32` / `48 FF 0C 25 imm32`, 8 bytes instead of 20).
- `x` is a letter (`a`–`z`, `A`–`Z`) or a long name: `⇡‹count›` bumps the
  variable `‹count›`. In the examples, `⊡f` bumps its local `a` and leaves the
  variable alone; `⊡g` bumps the variable `a` until `⇒a` names the local.
- Inside a `⊡` word, a local the word has **already named** (with `⇒x` or
  `⇐x` earlier in its body) wins: `⇡a` then bumps that local,
  `inc qword [rbp+8k]` (`48 FF 45 disp8`; `⇣`: `48 FF 4D disp8`). `⇡` never
  claims a slot itself, so before the first `⇒a`/`⇐a`, and in a plain `:`
  word, `⇡a` is the variable `a`.
- There is no not-a-number check: `⇡` bumps the raw cell, whatever it holds
  (a variable holding a list gets a bad address, as `←x1﹢→x` would). Use it on
  counters.
- `⇡` followed by anything else (a digit, a space, a string, end of input) is
  `GOLF: ⇡ needs a variable` (`⇡1` gives `GOLF: ⇡ needs a variable at line 1`) (`⇣ needs a variable` for `⇣`). A `⇡` inside
  `“…“` or a comment is not an operator.

```golfj
5→x⇡x⇡x←xṄ⇣x⇣x⇣x←xṄ                  ->  74
0→i{←i5<1+⋄←iṄ⇡i}                    ->  01234
0→‹count›⇡‹count›⇡‹count›←‹count›Ṅ    ->  2
⊡f⇒a⇡a⇡a⇐a;10fṄ 50→a⇡a←aṄ             ->  1251
⊡g⇡a←aṄ⇒a⇡a⇐aṄ;100→a 7g               ->  1018
```

## 3. The v2 code page

The v2 language uses one byte for each operation, from the full 0–255 range.
`data/ops.tsv` (every byte's glyph, mnemonic and meaning) and
`data/templates.txt` (the atoms' machine code) are the source of truth, read by
`tools/mkblob2.py` and `tools/codepage.py`. `REGISTRY.md` records which bytes
are taken. The tables below are generated from those files. Do not edit them by
hand.

<!-- BEGIN GENERATED: python3 tools/codepage.py reference -->
### Atoms

Single-byte machine-code ops (`tools/mkblob2.py` `ATOMS`): the compiler copies each one's template inline.

| byte | glyph | mnemonic | meaning |
|---|---|---|---|
| `0x7E` | `~` | `\not` | bitwise NOT |
| `0x24` | `$` | `\and` | bitwise AND |
| `0x7C` | `\|` | `\or` | bitwise OR |
| `0x3D` | `=` | `\xor` | bitwise XOR |
| `0x3E` | `>` | `\shr` | shift right (by TOS) |
| `0x80` | `±` | `\neg` | negate TOS (a list: elementwise, any depth) |
| `0x81` | `⊕` | `\inc` | TOS + 1 (a list: elementwise, any depth) |
| `0x82` | `⊖` | `\dec` | TOS - 1 (a list: elementwise, any depth) |
| `0x83` | `²` | `\sqr` | TOS * TOS (a list: elementwise, any depth) |
| `0x84` | `⊗` | `\dbl` | TOS * 2 (a list: elementwise, any depth) |
| `0x85` | `⊘` | `\hlv` | TOS >> 1 (a list: elementwise, any depth) |
| `0x86` | `»` | `\gt` | a b -> (a>b unsigned ? -1 : 0) |
| `0x87` | `≡` | `\eq` | a b -> (a==b ? -1 : 0); lists: elementwise, broadcast |
| `0x88` | `⌈` | `\max` | a b -> max(a,b) signed |
| `0x89` | `⌊` | `\min` | a b -> min(a,b) signed |
| `0x8A` | `÷` | `\sdv` | a b -> a/b signed (b=0: error exit 1); lists: elementwise, broadcast |
| `0x8B` | `∣` | `\smd` | a b -> a%b signed (b=0: error exit 1); lists: elementwise, broadcast |
| `0x8D` | `⍎` | `\exec` | pop a function (a code address, or a ∘ ⊸ closure record), call it |
| `0x91` | `﹢` | `\radd` | raw add (never polymorphic) |
| `0x92` | `﹣` | `\rsub` | raw sub (never polymorphic) |
| `0x93` | `﹡` | `\rmul` | raw mul (never polymorphic) |
| `0x94` | `⊓` | `\rmin` | raw unsigned min (never polymorphic) |
| `0x95` | `⊔` | `\rmax` | raw unsigned max (never polymorphic) |
| `0x96` | `﹤` | `\rlt` | raw unsigned less -1/0 (never polymorphic) |
| `0x97` | `⌹` | `\cdiv` | a b -> ceil(a/b) signed (b=0: error exit 1); lists: elementwise, broadcast |
| `0xA0` | `≺` | `\slt` | a b -> (a<b signed ? -1 : 0); lists: elementwise, broadcast |
| `0xA1` | `≻` | `\sgt` | a b -> (a>b signed ? -1 : 0); lists: elementwise, broadcast |
| `0xA2` | `≪` | `\shl` | shift left (by TOS) |
| `0xA3` | `≫` | `\sar` | arithmetic shift right (by TOS) |
| `0xA4` | `⊙` | `\fetch` | addr -> v, full 64-bit cell |
| `0xA5` | `⊛` | `\store` | v addr -> ; full 64-bit cell |
| `0xA6` | `⌸` | `\brk` | addr -> break; brk(2) |
| `0xA7` | `⎈` | `\sys` | a1 a2 a3 num -> result: raw syscall |
| `0xA8` | `⊷` | `\spr` | -> sp bp: push rsp (as before the atom), then rbp |
| `0xA9` | `⊶` | `\spw` | sp bp ->: set rbp, then rsp (both stacks jump) |
| `0xAA` | `♯` | `\pcnt` | x -> number of 1 bits (popcount) (a list: elementwise, any depth) |
| `0xAB` | `⊣` | `\ctz` | x -> trailing zero bits (64 for 0) (a list: elementwise, any depth) |
| `0xAC` | `⊢` | `\clz` | x -> leading zero bits (64 for 0) (a list: elementwise, any depth) |
| `0xAD` | `⊥` | `\lsb` | x -> x & -x, the lowest set bit (0 for 0) (a list: elementwise, any depth) |
| `0xAE` | `⌁` | `\scall` | a1 a2 a3 a4 a5 a6 num -> result: raw six-argument syscall |
| `0xAF` | `⟲` | `\rot` | a b c -> b c a: rotate the third item to the top |

### Compiler ops

Single-byte tokens the compiler handles itself (prefixes, delimiters, definition headers) — there is no template behind them.

| byte | glyph | mnemonic | meaning |
|---|---|---|---|
| `0x8C` | `′` | `\ref` | prefix: ′name pushes that word's address |
| `0x8E` | `“` | `\str` | string literal delimiter: “text“ -> byte block |
| `0x8F` | `→` | `\set` | prefix: →x pops TOS into variable x |
| `0x90` | `←` | `\get` | prefix: ←x pushes variable x |
| `0xB0` | `⊚` | `\chain` | prefix: ⊚name f g h; defines a tacit chain (a train of links) |
| `0xB1` | `⊡` | `\dloc` | prefix: ⊡name ... ; defines a word with a frame of per-call locals, one cell each |
| `0xB2` | `⇒` | `\lset` | prefix: ⇒x pops TOS into local x (a..z or ‹name›) |
| `0xB3` | `⇐` | `\lget` | prefix: ⇐x pushes local x (a..z or ‹name›) |
| `0xB4` | `‹` | `\lname` | opens a long name: ‹name› stands wherever a one-byte name can |
| `0xB5` | `›` | `\rname` | closes a long name |
| `0xB6` | `⎘` | `\import` | prefix: ⎘“path“ compiles that file in place (once; searches . then lib/ then vendor/) |
| `0xB7` | `⊜` | `\rec` | prefix: ⊜‹point›‹x›‹y›; defines ‹point› (x y -> rec), ‹point-x› (rec -> x), ‹set-point-x› (rec v -> rec) |
| `0xB8` | `⋄` | `\else` | separator: c[a⋄b] runs a when c is 0, else b; {c⋄body} tests c before each pass, runs body while it is 0 |
| `0xB9` | `⇡` | `\vinc` | prefix: ⇡x adds 1 to variable x in place (←x⊕→x; in a ⊡ word, a local already named there) |
| `0xBA` | `⇣` | `\vdec` | prefix: ⇣x subtracts 1 from variable x in place (←x⊖→x; in a ⊡ word, a local already named there) |
| `0xBB` | `⟦` | `\blk` | opens an inline block: ⟦ … ⟧ is an anonymous word compiled in place; ⟧ pushes its address |
| `0xBC` | `⟧` | `\endblk` | closes an inline block and pushes its address |
| `0xBD` | `ʘ` | `\dig` | prefix: ʘB (any byte B) is the long name ‹_dgHH›, HH = B in upper-case hex (see Digraph page) |
| `0xBE` | `①` | `\inone` | line 1 of the input, typed: one int, a list of ints, or the line as a code list (look-ahead, cached) |
| `0xBF` | `②` | `\intwo` | line 2 of the input, typed like ① |

### Library words

Words defined by the prelude (`lib/prelude.golfj`). A letter word is called by its ASCII letter; its glyph and mnemonic are input aliases for that letter. A high-byte word has no letter.

| byte | glyph | mnemonic | word | meaning |
|---|---|---|---|---|
| `0x52` | `⍳` | `\range` | `R` | range(n) -> [0..n-1] |
| `0x53` | `∑` | `\sum` | `S` | sum(list) |
| `0x4C` | `≢` | `\len` | `L` | len(list) |
| `0x49` | `⊇` | `\index` | `I` | index(list, i); a list of indices gathers: l js -> [l[j] for j in js] (W17) |
| `0x41` | `⍶` | `\alloc` | `A` | alloc(cells) -> addr |
| `0x4E` | `Ṅ` | `\num` | `N` | print signed decimal |
| `0x45` | `␤` | `\nl` | `E` | print newline |
| `0x4D` | `€` | `\map` | `M` | map(list, fn) -> list |
| `0x46` | `⇤` | `\fold` | `F` | fold(list, init, fn) -> x |
| `0x51` | `⍕` | `\show` | `Q` | print a list, space-separated; inner lists as [a b] |
| `0x50` | `∏` | `\prod` | `P` | product(list) |
| `0x56` | `⌽` | `\rev` | `V` | reverse(list) -> list |
| `0x57` | `⌿` | `\filter` | `W` | filter(list, pred) -> list (keep where pred==0) |
| `0x4F` | `🗲` | `\puts` | `O` | print a “...” byte string |
| `0x55` | `⊃` | `\chars` | `U` | byte string -> list of char codes |
| `0x4A` | `⊐` | `\join` | `J` | print a code list as text (cell -> byte) |
| `0x5A` | `⊞` | `\zip` | `Z` | zip(l1, l2, fn) -> list (elementwise); a non-list operand pairs with every element (W15) |
| `0xC0` | `∔` | `\vadd` | — | polymorphic add (int/list, elementwise, broadcast) |
| `0xC1` | `∸` | `\vsub` | — | polymorphic sub (int/list, elementwise, broadcast) |
| `0xC2` | `⨰` | `\vmul` | — | polymorphic mul (int/list, elementwise, broadcast) |
| `0xC3` | `⩍` | `\vmin` | — | polymorphic signed min (int/list, elementwise, broadcast) |
| `0xC4` | `⩌` | `\vmax` | — | polymorphic signed max (int/list, elementwise, broadcast) |
| `0xC5` | `∘` | `\comp` | — | compose: ′f ′g -> ′(x -> g(f x)) |
| `0xC6` | `⇉` | `\pipe` | — | pipeline: x qlist -> y (apply each quotation in turn) |
| `0xC7` | `⑂` | `\fork` | — | fork: x ′f ′g ′h -> h(f x, g x) |
| `0xC8` | `≣` | `\match` | — | match: a b -> -1/0, structural equality into nested lists |
| `0xC9` | `⍤` | `\depth` | — | depth: int 0, flat list 1, list of lists 2, ... |
| `0xCB` | `⧺` | `\cat` | — | concatenate: l1 l2 -> new list (l1 then l2) |
| `0xCC` | `↑` | `\take` | — | take: list n -> first n (n<0: last \|n\|; clamped to len) |
| `0xCD` | `↓` | `\drop` | — | drop: list n -> all but first n (n<0: all but last \|n\|) |
| `0xCA` | `⌫` | `\free` | — | free(list\|block): release an A block to the free list |
| `0xCE` | `⍋` | `\sort` | — | sort: list -> new list, ascending signed (stable; an LSD radix sort since W15) |
| `0xCF` | `∊` | `\memb` | — | member: list x -> 0 if x is an element, else 1 |
| `0xD0` | `⊸` | `\bind` | — | bind: x ′f -> ′g; g pushes the captured x, then calls f |
| `0xD1` | `⍀` | `\scan` | — | scan: l ′f -> l'; inclusive, l'[0] = l[0], l'[i] = f(l'[i-1], l[i]) |
| `0xD2` | `⍁` | `\reduce` | — | reduce: l ′f -> x; fold seeded by l[0] (empty: empty reduce) |
| `0xD3` | `⍸` | `\eachi` | — | each-indexed: l ′f -> l'; l'[i] = f(l[i], i) |
| `0xD4` | `⍒` | `\ksort` | — | sort by key: l ′k -> l'; stable, ascending by k x (k once per element) |
| `0xD5` | `⍈` | `\putat` | — | store-at: list i v -> list; list[i] = v in place (bounds-checked) |
| `0xD6` | `⍆` | `\push` | — | push: v x -> v'; append x (vector or deque back); use the returned v' |
| `0xD7` | `⍅` | `\pop` | — | pop: v -> v x; remove the last element (empty: pop from empty) |
| `0xD8` | `⊟` | `\win` | — | window reduce: l n ′f -> f-reduce of every length-n window (deque for ⌈ ⌊) |
| `0xD9` | `⍣` | `\fix` | — | fixpoint: x ′f -> y; apply f until the result ≣ the previous one |
| `0xDA` | `⍞` | `\next` | — | stream next: s -> s x 0 \| s 1 (zero-is-true, like ‹readline›) |
| `0xDB` | `ℤ` | `\ints` | — | alias of ‹ints›: -> list, all of stdin as integers |
| `0xDC` | `⎕` | `\readall` | — | alias of ‹readall›: -> list, the rest of stdin as a code list |
| `0xDD` | `⏎` | `\readline` | — | alias of ‹readline›: -> list flag, the next line without its \n (flag 0), 1 at end |
| `0xDE` | `Ḋ` | `\dict` | — | alias of ‹dict›: -> d, a new empty dict |
| `0xDF` | `Ġ` | `\dget` | — | alias of ‹get›: d k -> v (missing: key not found) |
| `0xE0` | `Ṗ` | `\dput` | — | alias of ‹put›: d k v -> d |
| `0xE1` | `Ḳ` | `\keys` | — | alias of ‹keys›: d -> list, the keys in insertion order |
| `0xE2` | `Ḃ` | `\bump` | — | alias of ‹bump›: d k -> d, add 1 to k's value (missing: 1) |
| `0xE3` | `Ṿ` | `\vec` | — | alias of ‹vec›: -> v, a new empty vector |
| `0xE4` | `Ṁ` | `\lmax` | — | max of list: l -> x, signed (empty: empty reduce) |
| `0xE5` | `Ṃ` | `\lmin` | — | min of list: l -> x, signed (empty: empty reduce) |
| `0xE6` | `⍘` | `\uncons` | — | uncons: l -> tail head (empty: empty list) |
| `0xE7` | `⍂` | `\rscan` | — | right scan: l ′f -> l'; exactly ⌽ ′f⍀ ⌽ (f gets acc x) |
| `0xE8` | `⍃` | `\xscan` | — | exclusive scan: l s ′f -> l'; l'[0] = s, l'[i] = f(l'[i-1], l[i-1]), ≢l' = ≢l |
| `0xE9` | `Ċ` | `\counter` | — | counter: l -> d; element -> count, keys in first-seen order |
| `0xEA` | `⍖` | `\dsort` | — | sort by key, descending: l ′k -> l'; stable (ties keep input order) |
| `0xEB` | `Ṕ` | `\prevocc` | — | previous occurrence: l -> l'; l'[i] = last j < i with l[j] = l[i], else -1 |
| `0xEC` | `⍷` | `\findfirst` | — | find first: l ′p -> i; first i where p l[i] is 0 (stops there), else -1 |
| `0xED` | `ℑ` | `\indices` | — | indices: l -> l [0..n-1] (keeps l) |
| `0xEE` | `Ǧ` | `\lookup` | — | alias of ‹getor›: d k x -> v, k's value or x when absent |
| `0xEF` | `ṭ` | `\tfword` | — | alias of ‹tf›: f -> list, “true“ when f is 0, else “false“ |
| `0x98` | `⋈` | `\hjoin` | — | hash join: x y -> pairs; flat `j i` for each i whose y[i] equals an earlier x[j] (the latest j < i) |
| `0x99` | `⍙` | `\cancel` | — | stack cancel: l ′p -> l'; x cancels the stack top t when `t x p` is 0, else is pushed |
| `0x9A` | `⥮` | `\both` | — | both ways: l ′f -> a b; a = f l, b = f of l reversed, reversed back |
| `0x9F` | `ʀ` | `\irange` | — | inclusive range: n -> [0..n] (⍳ of n+1) |
| `0x42` | `ℓ` | `\line` | `B` | next line of stdin without its \n, text-marked (⏎ with the flag dropped; end of input: empty list) |
| `0x9B` | `⍥` | `\prune` | — | pruned permutations: n ′ok -> perms; the permutations of 0..n-1 (lexicographic) whose every prefix passes ok (ok leaves 0); a failing prefix is never extended |
| `0x9C` | `Ḍ` | `\distinct` | — | all distinct: l -> f; 0 when no two elements are equal (lists by ≣), else -1 |
| `0x9D` | `⍭` | `\firstwhere` | — | first where: l ′f -> x; the first element for which f leaves non-zero (f is not called after it), else -1 |
| `0x9E` | `⍜` | `\exself` | — | except self: l ′f -> l'; l'[i] = f folded over every element but l[i] (f associative; O(n)); fewer than 2 elements: empty reduce |

### Digraph page

Two-byte words: `ʘ` (`\dig`, `0xBD`) then any byte B compiles as a call to the long name `‹_dgHH›` (HH = B in upper-case hex). The prelude gives a word a digraph with `:‹_dgHH›‹name›;`. Generated from `lib/prelude.golfj`.

| digraph | bytes | long name | word | meaning |
|---|---|---|---|---|
| `ʘ$` | `BD 24` | `‹_dg24›` | `‹last›` |  |
| `ʘ%` | `BD 25` | `‹_dg25›` | `‹chunk›` |  |
| `ʘ&` | `BD 26` | `‹_dg26›` | `‹fold2›` |  |
| `ʘ(` | `BD 28` | `‹_dg28›` | `‹balanced›` |  |
| `ʘ*` | `BD 2A` | `‹_dg2A›` | `‹matches›` |  |
| `ʘ/` | `BD 2F` | `‹_dg2F›` | `‹dadj›` |  |
| `ʘ0` | `BD 30` | `‹_dg30›` | `‹argmin›` |  |
| `ʘ1` | `BD 31` | `‹_dg31›` | `‹abs›` |  |
| `ʘ2` | `BD 32` | `‹_dg32›` | `‹isdigit›` |  |
| `ʘ3` | `BD 33` | `‹_dg33›` | `‹union›` |  |
| `ʘ4` | `BD 34` | `‹_dg34›` | `‹ispal›` |  |
| `ʘ5` | `BD 35` | `‹_dg35›` | `‹nbrs4›` |  |
| `ʘ6` | `BD 36` | `‹_dg36›` | `‹adj›` |  |
| `ʘ7` | `BD 37` | `‹_dg37›` | `‹gcomps›` |  |
| `ʘ8` | `BD 38` | `‹_dg38›` | `‹nbrs8›` |  |
| `ʘ9` | `BD 39` | `‹_dg39›` | `‹combs›` |  |
| `ʘ=` | `BD 3D` | `‹_dg3D›` | `‹uf›` |  |
| `ʘ>` | `BD 3E` | `‹_dg3E›` | `‹bfsf›` |  |
| `ʘ?` | `BD 3F` | `‹_dg3F›` | `‹where›` |  |
| `ʘ@` | `BD 40` | `‹_dg40›` | `‹gdist›` |  |
| `ʘA` | `BD 41` | `‹_dg41›` | `‹assert›` |  |
| `ʘB` | `BD 42` | `‹_dg42›` | `‹startswith›` |  |
| `ʘC` | `BD 43` | `‹_dg43›` | `‹catch›` |  |
| `ʘD` | `BD 44` | `‹_dg44›` | `‹del›` |  |
| `ʘE` | `BD 45` | `‹_dg45›` | `‹expect›` |  |
| `ʘF` | `BD 46` | `‹_dg46›` | `‹flush›` |  |
| `ʘG` | `BD 47` | `‹_dg47›` | `‹getc›` |  |
| `ʘH` | `BD 48` | `‹_dg48›` | `‹heapstats›` |  |
| `ʘI` | `BD 49` | `‹_dg49›` | `‹sints›` |  |
| `ʘJ` | `BD 4A` | `‹_dg4A›` | `‹args›` |  |
| `ʘK` | `BD 4B` | `‹_dg4B›` | `‹stack›` |  |
| `ʘL` | `BD 4C` | `‹_dg4C›` | `‹swin›` |  |
| `ʘM` | `BD 4D` | `‹_dg4D›` | `‹smap›` |  |
| `ʘN` | `BD 4E` | `‹_dg4E›` | `‹num›` |  |
| `ʘO` | `BD 4F` | `‹_dg4F›` | `‹sfold›` |  |
| `ʘP` | `BD 50` | `‹_dg50›` | `‹pqpop›` |  |
| `ʘQ` | `BD 51` | `‹_dg51›` | `‹pqpush›` |  |
| `ʘR` | `BD 52` | `‹_dg52›` | `‹readbytes›` |  |
| `ʘS` | `BD 53` | `‹_dg53›` | `‹sshow›` |  |
| `ʘT` | `BD 54` | `‹_dg54›` | `‹throw›` |  |
| `ʘU` | `BD 55` | `‹_dg55›` | `‹upto›` |  |
| `ʘV` | `BD 56` | `‹_dg56›` | `‹grade›` |  |
| `ʘW` | `BD 57` | `‹_dg57›` | `‹words›` |  |
| `ʘX` | `BD 58` | `‹_dg58›` | `‹sfree›` |  |
| `ʘY` | `BD 59` | `‹_dg59›` | `‹has›` |  |
| `ʘZ` | `BD 5A` | `‹_dg5A›` | `‹hash›` |  |
| `ʘ^` | `BD 5E` | `‹_dg5E›` | `‹scan2›` |  |
| `ʘa` | `BD 61` | `‹_dg61›` | `‹any›` |  |
| `ʘb` | `BD 62` | `‹_dg62›` | `‹bisect›` |  |
| `ʘc` | `BD 63` | `‹_dg63›` | `‹countif›` |  |
| `ʘd` | `BD 64` | `‹_dg64›` | `‹divmod›` |  |
| `ʘe` | `BD 65` | `‹_dg65›` | `‹all›` |  |
| `ʘf` | `BD 66` | `‹_dg66›` | `‹find›` |  |
| `ʘg` | `BD 67` | `‹_dg67›` | `‹gcd›` |  |
| `ʘh` | `BD 68` | `‹_dg68›` | `‹bsearch›` |  |
| `ʘi` | `BD 69` | `‹_dg69›` | `‹inter›` |  |
| `ʘj` | `BD 6A` | `‹_dg6A›` | `‹groupby›` |  |
| `ʘk` | `BD 6B` | `‹_dg6B›` | `‹mostcommon›` |  |
| `ʘl` | `BD 6C` | `‹_dg6C›` | `‹lcm›` |  |
| `ʘm` | `BD 6D` | `‹_dg6D›` | `‹argmax›` |  |
| `ʘn` | `BD 6E` | `‹_dg6E›` | `‹nextgreater›` |  |
| `ʘo` | `BD 6F` | `‹_dg6F›` | `‹toposort›` |  |
| `ʘp` | `BD 70` | `‹_dg70›` | `‹perms›` |  |
| `ʘq` | `BD 71` | `‹_dg71›` | `‹bfs›` |  |
| `ʘr` | `BD 72` | `‹_dg72›` | `‹rot90›` |  |
| `ʘs` | `BD 73` | `‹_dg73›` | `‹subsets›` |  |
| `ʘt` | `BD 74` | `‹_dg74›` | `‹table1›` |  |
| `ʘu` | `BD 75` | `‹_dg75›` | `‹uunion›` |  |
| `ʘv` | `BD 76` | `‹_dg76›` | `‹ufind›` |  |
| `ʘw` | `BD 77` | `‹_dg77›` | `‹dijkstra›` |  |
| `ʘx` | `BD 78` | `‹_dg78›` | `‹cartesian›` |  |
| `ʘy` | `BD 79` | `‹_dg79›` | `‹memo›` |  |
| `ʘz` | `BD 7A` | `‹_dg7A›` | `‹transpose›` |  |
| `ʘ\|` | `BD 7C` | `‹_dg7C›` | `‹dwadj›` |  |
| `ʘ~` | `BD 7E` | `‹_dg7E›` | `‹cover›` |  |
| `ʘ⟲` | `BD AF` | `‹_dgAF›` | `‹spiral›` |  |
<!-- END GENERATED -->

A few notes on what the tables leave out:

- **Lists** are heap blocks `[len, e0, e1, …]` of 64-bit cells. A list value is
  the block's address. `⍳ ∑ ≢ ⊇ € ⇤ ⌿ ⌽ ∏ ⍕ ⊞` and the vectorized `+ - * ⌈ ⌊`
  all work on lists.
- **Nested lists** (W9-3B). A list may hold lists. `⍕` prints an inner list in
  brackets, so `3⍳′⍳€⍕` prints `[] [0] [0 1] `. The bare `+ - * ⌈ ⌊` recurse to
  any depth: `3⍳′⍳€ 10+⍕` prints `[] [10] [10 11] `. `≣` tests structural
  equality (`-1`/`0`, like `≡`) and `⍤` gives the nesting depth (an int is 0,
  a flat list 1).
- **Strings.** `“text“` pushes the address of a byte block
  `[len:u32][bytes]`. `🗲` prints one. `⊃` turns one into a list of codes, so
  list ops work on text, and `⊐` prints such a list back as text.
- **Quotations.** `′x` pushes the address of word `x`. For an atom, it pushes a
  small wrapper around the atom. `⍎` calls the function it pops: a code
  address, or a closure record that `∘` or `⊸` built (W13-H, see Closures). `€ ⇤ ⌿ ⊞` take
  such an address as their function argument. Since W13-A, `f€` quotes `f`
  by itself, and `⟦ … ⟧` is an anonymous word's address (see "Adverbs, blocks
  and bare locals"). `∘ ⇉ ⑂` combine them, and `⊸`
  binds a value into one (see Closures below).
- **Variables.** `→x` / `←x` store and load one global 64-bit cell per name
  byte. They are global, so a recursive word should use `⊡` locals instead:
  `⇒x` / `⇐x` reach local `x` in the current call's frame (see Locals below).
  `⇡x` / `⇣x` add / subtract 1 in place (W12-Z2; see "Counters" in section 2).
- **Chains.** `⊚name f g h;` defines a tacit train. One link is a call, two
  links are a composition, and three are a fork `h(f x, g x)`. A fourth or later
  link is an ordinary call made on the result.

### Long names

One-byte names run out: the prelude holds most uppercase letters, and a program
with a dozen helpers is out of readable lowercase ones. A **long name** is any
run of the bytes `0-9 A-Z a-z _ -` between `‹` (`0xB4`, `\lname`) and `›`
(`0xB5`, `\rname`). It works everywhere a one-byte name does:

| form | meaning |
|---|---|
| `:‹square›²;` | define a word (also `⊚‹mean›∑≢÷;` and `⊡‹fact›…;`) |
| `5‹square›Ṅ` | call it |
| `′‹square›` | quote it, for `€ ⇤ ⌿ ⊞ ⍎` and the combinators |
| `⊚‹avg›‹total›‹count›÷;` | use it as a chain link |
| `→‹count›` / `←‹count›` | store / load a variable |

Because `›` ends the name, `5‹sq›3` is the call followed by the number 3, and
the ASCII spelling `\lnamesq\rname` is the same token as `‹sq›`. `‹ab›` and
`‹abc›` are different names, and so are `‹a›` and `a`: a long-named variable has
its own cell, beyond the 256 one-byte ones.

**Locals.** Inside `⊡name … ;` the prefixes `⇒` (pop into) and `⇐` (push)
name per-call locals: any one lowercase letter `a`–`z` (W12-Z3; `a`–`h`
before) or any long name, mixed freely.
Since W13-A, a bare `x` after the word has named it reads it as `⇐x` does
(see "Adverbs, blocks and bare locals").
Each distinct name gets the next slot at its first appearance in the
definition, so a `⊡` word that names *k* locals reserves exactly *k* cells
(`⊡‹inc›1+;`, with none, costs what a `:` word does) and recurses that much
deeper. At most 16 locals per word: a 17th is `GOLF: too many locals ‹name›`,
exit 2. A one-letter local that is not a lowercase letter (`⇒A`, `⇒_`) is
`GOLF: local out of range A`. Outside a `⊡` word only M-FRAME's fixed `a`–`h`
slots exist: `⇒q` there is `GOLF: local out of range q`, and a long local is
`GOLF: local out of range ‹name›`.

```golfj
⊡‹sum›"[_0^]⇒‹n›⇐‹n›1-‹sum›⇐‹n›+;   # one cell a call
⊡‹hyp›⇒a⇒‹y›⇐a⇐a*⇐‹y›⇐‹y›*+;        # two: a, then ‹y›
100‹sum›Ṅ␤3 4‹hyp›Ṅ␤                # 5050, then 25
```

**Forward references.** Any word — a long name or, since W10-A, a one-byte
one — may be called, quoted with `′`, or used as a chain link before its
definition. That is all mutual recursion needs:

```
:‹even›"[_0^]⊖‹odd›;
:‹odd›"[_1^]⊖‹even›;
10‹even›Ṅ            # 0: zero is true, 10 is even
:a"0-[_0^]1-b;       # the same with one-byte names
:b"0-[_1^]1-a;
5aṄ                  # 1: 5 is not even
```

A name that is called but never defined stops the compile at end of input with
`GOLF: undefined word ‹name› at line N` (or `GOLF: undefined word q at line N`
for a one-byte name), N being the line of its first use, and exit status 2,
and no binary is written. Only a name not defined *yet*
goes forward: a byte that is an atom is always its template, and once a word
is defined a call binds to that definition, so redefining a word later
changes only the calls after the redefinition (the forward calls made before
the first definition bind to the first).

**Limits.** A program may have 1024 different long names (256 before W10-A) of
up to 60 bytes each; the prelude's own long names count against them.
Anything else between `‹` and `›` (a space, a glyph, an empty name, or a
missing `›`) stops the compile with `GOLF: bad long name ‹…›`, and a 1025th
name with `GOLF: too many long names ‹…›`, both exit status 2. Locals take long
names inside a `⊡` word (M-FRAME2), up to 16 per word.

**Digraphs: `ʘ` (`\dig`, `0xBD`, W13-B).** `ʘ` followed by any byte B is
the long name `‹_dgHH›`, HH being B in upper-case hex: `ʘ+` is `‹_dg2B›`,
2 bytes instead of 8. It is that name everywhere a long name can stand: a
call, `′ʘ+`, a chain link, the operand of `→ ← ⇒ ⇐ ⇡ ⇣` and of the headers
`: ⊡ ⊚ ⊜`, and a forward reference; and like any call token it is quoted
before an adverb (`ʘx€` is `′ʘx€`, W13-A's S1). A library gives a word a digraph by
defining `:‹_dgHH›‹realname›;`. Calling one that is not defined is
`GOLF: undefined word ‹_dgHH› at line N`. In `.golfj` source B is written as
its ordinary glyph or ASCII byte, so `ʘ⍳` is `BD 52`. The prelude's digraphs
are listed in the generated "Digraph page" table, after "Library words"
above; it is the one table of them, scanned from the prelude's
`:‹_dgHH›…;` definitions.

The second bytes are split between libraries (printable ASCII only; REGISTRY
"1.6 Digraph page"). `A`–`Z` (W13-C) are the 26 most used prelude long names
that have no byte of their own, counted over `examples/`, `lib/`, `gtools/`,
`bench/` and this reference (ties alphabetical), each given the letter of its
name where it could: `ʘC` is `‹catch›`, 5 bytes shorter, and `ʘH`
`‹heapstats›`, 9 shorter. Each is a one-call word, so it means exactly its
long name. `a`–`m` and `0`–`4` are W13-D's LeetCode library, `n`–`z` and
`5`–`9` W13-E's.

```
:‹_dg2B›⊕;:‹_dg2D›⊖;5ʘ+ʘ+ʘ-Ṅ             ->  6
:‹_dg2B›⊗;3⍳′ʘ+€⍕                       ->  0 2 4 
⊚‹_dg2D›⊕⊕;7ʘ-Ṅ                         ->  9
ʘ+:‹_dg2B›“late“🗲;                      ->  late
```

### One-byte aliases

W12-Z1 gives the nine most used prelude long names a byte each, `0xDB`–`0xE3`.
They were picked by counting uses in `examples/`, `bench/leetcode/golf/`,
`gtools/`, `lib/` and this reference. Each alias is a prelude word that calls
its long name, so the two spellings mean the same thing: same stack effect,
same errors, same speed apart from one extra call and return. The long names
stay, and the rest of this reference keeps using them. A long name costs its
length plus 2 bytes, so `ℤ` saves 5 bytes over `‹ints›` and `⏎` saves 9 over
`‹readline›`.

| glyph | mnemonic | long name | stack effect | meaning |
|---|---|---|---|---|
| `ℤ` | `\ints` | `‹ints›` | `-> list` | all of stdin as integers (see Input) |
| `⎕` | `\readall` | `‹readall›` | `-> list` | the rest of stdin as a code list |
| `⏎` | `\readline` | `‹readline›` | `-> list flag` | the next line without its `\n`; `flag` is `0`, or `1` at end of input |
| `Ḋ` | `\dict` | `‹dict›` | `-> d` | a new, empty dict (see Dicts and sets) |
| `Ġ` | `\dget` | `‹get›` | `d k -> v` | the value of `k`; a missing key is `GOLF: key not found` |
| `Ṗ` | `\dput` | `‹put›` | `d k v -> d` | set `k` to `v` |
| `Ḳ` | `\keys` | `‹keys›` | `d -> list` | the keys, in insertion order |
| `Ḃ` | `\bump` | `‹bump›` | `d k -> d` | add 1 to the value of `k` (a missing key gets 1) |
| `Ṿ` | `\vec` | `‹vec›` | `-> v` | a new, empty vector (see Vectors and deques) |

The dict mnemonics are `\dget` and `\dput` because `\get` is `←` and
`\puts` and `\putat` already exist: the encoder reads the longest mnemonic
that matches, so no mnemonic may be a prefix of another.

```
Ḋ"1 10Ṗ"2 20Ṗ"1ĠṄ                ->  10
Ḋ"7Ḃ"7Ḃ"9Ḃ‹vals›⍕                ->  2 1
Ḋ"5 1Ṗ"6 2Ṗ"5‹del›"5 3ṖḲ⍕        ->  6 5
Ṿ3⍆1⍆4⍆⍕                         ->  3 1 4
Ḋ9Ġ                              ->  GOLF: key not found
```

```
ℤ∑Ṅ                      # printf '1 2 3' | ./sum     prints 6
⎕≢Ṅ                      # printf 'ab\n' | ./len      prints 3
{⏎"[_⊐␤0]}               # echo stdin line by line, until end of input
```

The last `->` example prints on stderr and exits 1, as `‹get›` does.

### Adverbs, blocks and bare locals

W13-A adds three spellings that make programs shorter and compile to the same
code as the longer forms.

**Adverbs quote the token in front of them (S1).** These words take a
function: `€ ⇤ ⌿ ⊞ ⍀ ⍁ ⍸ ⍒ ⊟ ⍣`, W13's `⍂ ⍃ ⍖ ⍷`, W15's `⍙ ⥮`, and W16's `⍥ ⍭ ⍜`. When one of them comes
**immediately** after a call token, with no whitespace in between, the
compiler pushes that token's address instead of calling it, exactly as `′`
would. So `f€` means `′f€`. A call token is an atom (`² ⊕ ⌊ ≡ …`), a v1
arithmetic op (`+ - * / % <`), a one-byte word, a `‹long name›`, or a
digraph `ʘB` (it is the long name `‹_dgHH›`, so `ʘx€` is `′ʘx€`).

- `′f€` still works. A space (or a newline, or a comment) between the two
  gives back the old meaning, "call `f`, then run the adverb", for a word
  that *returns* a function: `‹mk› €`.
- These never quote, because their result is what you pass: the v1 stack,
  memory and I/O ops `" _ \ & @ ! ? , ( ) .` and the 64-bit fetch and store
  `⊙ ⊛` (so `\€`, "swap, then map", and `c⊙€`, "fetch, then map", keep
  their meaning), and the two words that build a function, `∘` and `⊸`
  (so `′-⊸€` still binds, then maps).
- Only call tokens quote. A number, a character literal, a string, a prefix
  op with its operand (`′x →x ←x ⇒x ⇐x ⇡x ⇣x`) and a closing `] } ⟧` never
  do: `5+⍀` is `5`, then `′+⍀`. A bare local (below) is a value, not a call,
  so it is never quoted either: `f€` with a local `f` maps with the function
  the local holds.
- Inside a `⊚` chain, a token is a link and is never quoted.
- The adverb bytes are `mkblob2.ADVERBS` and the never-quote bytes
  `mkblob2.UNQUOTED`, each listed once (REGISTRY.md §1.5). The compilers read
  them from the template blob, so a new adverb is one byte in that list.

```golfj
5⍳²€⍕                    ->  0 1 4 9 16
5⍳+⍀⍕                    ->  0 1 3 6 10
5⍳⌈⍁Ṅ                    ->  4
:‹sq›²;4⍳‹sq›€⍕          ->  0 1 4 9
:‹mk›′⊕;3⍳‹mk› €⍕        ->  1 2 3
3⍳5′-⊸€⍕                 ->  -5 -4 -3
```

**Inline blocks: `⟦ … ⟧` (S2; `\blk` / `\endblk`, `0xBB` / `0xBC`).** A block
is an anonymous word, compiled where it stands. The compiler jumps over its
body, and at run time `⟧` pushes the body's address, the value `′` would push
for a named word. Its body is a `:` word's: `^` returns from the block, and
blocks nest. It costs what a `:` word plus a `′` does: one `jmp` over the
body and one `push imm32`.

- In a `⊡` word, a block cannot write the word's locals. The block is called
  later, by whatever it is passed to (`€` and the rest call it under their own
  frames), so `rbp` is not the word's. Inside a block in a `⊡` word, `⇒x`,
  and `⇡x` or `⇣x` naming one of the word's locals, are `GOLF: block uses
  local x`, exit 2. Since W16 a block may **read** them (`⇐x`, bare `x`),
  through the word's link cell: see "Input references, derived verbs and
  block locals (W16)". A `^` in such a block is the plain return and releases
  no frame.
- A block in a `⊚` chain is `GOLF: ⟦ inside a chain`, and a `⟧` with no `⟦`
  open (inside the innermost `[`, `{` or `⟦`) is `GOLF: ⟧ outside a block`.
  A `⋄` belongs to the innermost `[` or `{`, so one directly inside a block is
  `GOLF: ⋄ outside [ ] or { }`. Both exit 2.

```golfj
5⍳⟦"*⟧€⍕                 ->  0 1 4 9 16
6⍳⟦2%⟧⌿⍕                 ->  0 2 4
3⍳⟦⟦1+⟧€⟧⍎⍕              ->  1 2 3
⟦7Ṅ^8Ṅ⟧⍎9Ṅ               ->  79
```

**Bare locals (S4).** Inside a `⊡` word, once `⇒x` or `⇐x` has named the local
`x` (a letter `a`–`z` or a `‹long name›`), a bare `x` compiles as `⇐x`, the
same five bytes.

- Shadowing: from the first `⇒x`/`⇐x` to the word's `;`, `x` is the local,
  even if a word `x` exists. Before it, and in a word that never names `x`,
  `x` is the call it always was. So a `⊡` word may still call itself by name,
  as long as it does not also name a local that way.
- `⇒x` is still the only way to store, and `⇐x` still works.

```golfj
⊡‹hyp›⇒a⇒b a a* b b*+;3 4‹hyp›Ṅ   ->  25
⊡f⇒n n"[_1^]1-f n*;5fṄ            ->  120
:a 100;⊡g a⇒a a+;7gṄ               ->  107
```

In the last line, the first `a` calls the word `a` (100), `⇒a` names the local,
and the second `a` is the local.

### Input references, derived verbs and block locals (W16)

W16-A adds three things that make short programs shorter: two bytes that name
the input's first two lines, an adverb that takes another adverb's result,
and blocks that can read the locals of the `⊡` word they are written in.

**Input references: `①` and `②` (`\inone` / `\intwo`, `0xBE` / `0xBF`).**
`①` pushes line 1 of the input and `②` line 2, **typed**: the line is split
on blanks, and

- one token that is an integer (an optional `-`, then digits) is that int;
- two or more tokens that are all integers are the list of them;
- anything else (a token that is not an integer, an empty or a missing line)
  is the line itself as a code list, without its newline.

| program | stdin | prints | how |
|---|---|---|---|
| `①②‹stack›` | `3 4 -5` `hello world` | `<2> [3 4 -5] [104 101 …]` | ints, then text |
| `①②‹stack›` | `42` `7 x` | `<2> 42 [55 32 120]` | one int; `x` makes line 2 text |
| `②①0*⟦&0⌈⍃\\①≡⊞-⌈⌈⍀⟧⇤Ṁ` | `abcde` `ace` | `3` | Longest Common Subsequence, 20 bytes |
| `⏎_⊐⏎_⊐①⊐②⊐` | `a` `b` | `abab` | `⏎` reads on; `①` `②` still see lines 1 and 2 |

- They are **look-ahead**, like implicit input (W15): nothing is consumed,
  so `⏎`, `ℤ`, `⎕` and implicit input read from where the program had got
  to, and `①` is the input's first line whatever the program has read. Using
  both `①` and implicit input in one program is fine.
- Each is made **once**: every `①` is the same value (`①①≡` is `-1` for a
  list). Do not free it or store into it.
- They work anywhere a literal does: at top level, in `:` and `⊡` words, in
  `⟦ … ⟧` blocks and in `⊚` chains, where `①` is a value, not a link. A call
  token is never quoted before them, and they are never quoted themselves.
- How: the compiler compiles `①` as a call to the prelude's `‹_in1›` (`②`:
  `‹_in2›`; `golfc`'s pruning keeps them) and sets the prelude's flag word
  `‹_inflag›`. At start-up, before the program runs, the prelude sees the
  flag, moves all of stdin into its input buffer (as implicit input does)
  and types the first two lines. So a program that uses `①` or `②` waits for
  the end of its input before it starts, and one that does not pays nothing.
  Without the prelude (`golfc -n`) `①` is `GOLF: undefined word ‹_in1›`.
  Names that start with `‹_in` are the prelude's input helpers.

**Derived verbs: an adverb after an adverb.** S1 quotes the call token in
front of an adverb: `⌈⍀` is `′⌈⍀`. When a **second** adverb follows the
first directly (`x A B`, no blanks), it takes the function `x A` made — the
derived verb — as if written `⟦x A⟧B`. More adverbs extend the chain:
`x A B C` is `⟦⟦x A⟧B⟧C`. For two adverbs the bytes are exactly those of
`⟦x A⟧B`; a longer chain builds each block after the one before it instead of
inside it, with the same meaning.

```golfj
“31415“⊃48-⌈⍀⥮⌊⍕                ->  3 3 4 4 5 
“010210132121“⊃48-"⌈⍀⥮⌊\\-∑Ṅ    ->  6
3⍳⟦1+⍳⟧€+⍀€⟦⍕⟧€_                ->  0 0 1 0 1 3 
```

- Line 1: `⌈⍀⥮` is "prefix maxima, both ways": `⥮` runs `⌈⍀` from the left
  and from the right. Line 2 is Trapping Rain Water: the lower of the two,
  minus the heights, summed (`⌈⍀⥮⌊\\-∑` reads its heights as implicit input
  in `bench/leetcode/golf/trap.golfj`). Line 3 maps the running sum over each
  of three lists: `+⍀€` is `⟦+⍀⟧€`.
- Whitespace still separates: in `⌈⍀ ⥮` the `⥮` quotes nothing new (it is a
  call of `⥮` on whatever is below), and `⌈ ⍀⥮` quotes `⍀` for `⥮`, as before
  W16. A token that is not a quoted call token (a number, a `⟧`, a local)
  starts no chain.

**Blocks read their word's locals.** In a `⊡` word, a `⟦ … ⟧` block may now
**read** the word's locals: `⇐x`, or a bare `x`, of a local the word has
named before the block. The block is called later, from wherever it was
passed to, so the compiler reaches the word's frame through the word's
**link cell** instead of `rbp`: a word with such a block points the cell at
its frame on entry and puts the old value back on every exit (`;` and every
`^`), so a recursive word's blocks read their own activation's locals.

```golfj
⊡‹add›⇒k⇒l ⇐l⟦k+⟧€;5⍳10‹add›⍕                                    ->  10 11 12 13 14 
⊡‹v›⇒k⇒f 2⍳⟦k+⟧€⇐f⍎;⊡‹w›⇒a ⟦a*⟧100‹v›;3‹w›⍕                     ->  300 303 
⊡‹q›⇒r⇒l⇒c⇐c←F≡[⋄1^]←N⍳⟦1\\≪"cl|r|$["c|\\"l|1≪\\r|1≫‹q›⋄_0]⟧€∑;8→N 255→F 0 0 0‹q›Ṅ   ->  92
```

- Line 2: `‹w›`'s block, called by `‹v›` while `‹v›`'s own block reads `‹v›`'s
  `k`, still reads `‹w›`'s `a`: every word has its own cell.
- Line 3 is N-Queens with bitmasks: `‹q›` maps a block over the columns, and
  the block reads the word's `c l r` and calls `‹q›` again.
- **Writes are still refused**: `⇒x`, `⇡x` and `⇣x` of a word's local inside
  a block, and `⇐x` of a local the word has not named yet, are
  `GOLF: block uses local x`, exit 2.
- Do not call such a block after its word has returned (store it and call it
  later): it would read whatever frame the cell points at then.
- Cost: only a word whose block reads a local pays — one hidden local and two
  small stubs after its body (its `sub rbp`/`add rbp` become calls to them).
  A read is 13 bytes instead of 5. The cells are one per name number, at
  `0x434000 + 8*name` (REGISTRY.md §3.6).
### More one-byte words

W13-C adds twelve one-byte prelude words, `0xE4`–`0xEF`, for the shapes that
LeetCode-style programs keep spelling out. Stack effects have the top of
stack on the right. The higher-order ones (`⍂ ⍃ ⍖ ⍷`) follow the threading
contract (see "Threading state through `€ ⇤ ⌿ ⊞`"): their function sees the
caller's stack directly under its arguments.

| glyph | mnemonic | stack effect | meaning |
|---|---|---|---|
| `Ṁ` | `\lmax` | `l -> x` | the largest element, signed. An empty list is `GOLF: empty reduce` |
| `Ṃ` | `\lmin` | `l -> x` | the smallest element, signed. An empty list is `GOLF: empty reduce` |
| `⍘` | `\uncons` | `l -> tail head` | `1↓` and `0⊇` in one word. An empty list is `GOLF: empty list` |
| `⍂` | `\rscan` | `l ′f -> l'` | right inclusive scan: exactly `⌽`, then `′f⍀`, then `⌽`. `f` gets `acc x` |
| `⍃` | `\xscan` | `l s ′f -> l'` | exclusive scan: `l'[0] = s`, `l'[i] = f(l'[i-1], l[i-1])`, and `≢l' = ≢l` |
| `Ċ` | `\counter` | `l -> d` | a dict from each element to its count, keys in first-seen order |
| `⍖` | `\dsort` | `l ′k -> l'` | stable sort by key, descending: equal keys keep their input order |
| `Ṕ` | `\prevocc` | `l -> l'` | `l'[i]` is the largest `j < i` with `l[j] = l[i]`, or `-1` |
| `⍷` | `\findfirst` | `l ′p -> i` | the first `i` where `p l[i]` is `0` (zero is true, as for `⌿`), or `-1`. Stops at the first hit |
| `ℑ` | `\indices` | `l -> l [0..n-1]` | the indices of `l`, keeping `l` under them |
| `Ǧ` | `\lookup` | `d k x -> v` | alias of `‹getor›`: `k`'s value, or `x` when `k` is absent |
| `ṭ` | `\tfword` | `f -> list` | alias of `‹tf›`: “true“ when `f` is `0`, else “false“ |

Notes:

- `Ṁ Ṃ` are one tight loop, about 30% faster than `′⌈⍁` / `′⌊⍁`, and exact on
  every integer, `INT64_MAX` and `INT64_MIN` included. They compare raw
  cells, so on a list of lists they compare addresses.
- `⍃` calls `f` `n-1` times: never on the last element, and not at all on a
  list of one. An empty list gives an empty list (the seed is dropped).
- `⍖` is `⍒` with each key bitwise-negated before the sort, so it never
  overflows and stays stable. `⍒` with a negating key `′(k ±)` also sorts
  descending, but `±` overflows on `INT64_MIN`.
- `Ṕ` makes one dict probe per element (O(n) expected). Keys match as in a
  dict: an int by value, a list by `≣`.
- `⍷` is not `⌿`'s index: it calls `p` only until the first hit.
- `Ċ` is `‹dict›′‹bump›⇤`, so `Ḳ` and `‹vals›` read it back.

```
5⍳3-²"ṀṄ" "ṂṄ                            ->  90
5⍳⍘Ṅ" "⍕                                 ->  01 2 3 4
5⍳′+⍂⍕                                   ->  10 10 9 7 4
5⍳⊕ 1′*⍃⍕                                ->  1 1 2 6 24
5⍳"Ċ‹vals›⍕⍕                             ->  1 1 1 1 1 0 1 2 3 4
6⍳′⊘⍖⍕                                   ->  4 5 2 3 0 1
6⍳′⊘€Ṕ⍕                                  ->  -1 0 -1 2 -1 4
:‹p›3-;6⍳′‹p›⍷Ṅ                          ->  3
:‹p›9-;6⍳′‹p›⍷Ṅ                          ->  -1
3⍳ℑ⍕⍕                                    ->  0 1 2 0 1 2
Ḋ"1 10Ṗ"1 99ǦṄ"2 99ǦṄ                    ->  1099
0ṭ⊐1ṭ⊐                                   ->  truefalse
0⍳Ṁ                                      ->  GOLF: empty reduce
```

The last one prints on stderr and exits 1.

### Output

The prelude's printers `Ṅ ⍕ ␤ 🗲 ⊐` write through one 8 KB output buffer
(W11-1C). It drains to fd 1 when it fills, when the program ends, at `.`,
before every `GOLF:` error message (so prior output comes first), before
`‹readline›`/`‹getc›`/`‹readall›` read stdin (so a prompt shows), and before
every raw `)` or `(`. `)` and `(` themselves are not buffered: still one
`write`/`read` per byte.

| word | stack effect | meaning |
|---|---|---|
| `‹flush›` | `->` | write the buffered output now. Needed only before raw output that bypasses it, i.e. a `⎈` write |

```
1000000⍳⍕                # 6.9 MB of output in about 840 write(2) calls
5Ṅ‹flush›1“b“4+1 1⎈_     # prints 5b; without ‹flush› the raw ⎈ write comes first: b5
```

**Booleans (W12-O6).** LeetCode answers are often `true` or `false`.

| word | stack effect | meaning |
|---|---|---|
| `‹tf›` | `f -> list` | the code list `true` when `f` is `0`, else `false`, printed with `⊐` (or left for implicit output, which prints it as text since W16). This is zero-is-true, like `[`, `∊` and `‹has›`. A comparison `≡ ≺ ≻ < »` pushes `-1` for true, so add `1+` first (`-1` becomes `0`). Each call makes a new list |

```
0‹tf›⊐                   ->  true
7‹tf›⊐                   ->  false
3 3≡1+‹tf›⊐              ->  true
“abc“⊃98∊‹tf›⊐           ->  true
“abc“⊃“x“⊃‹startswith›‹tf›⊐  ->  false
```

Output still pending when the process dies of a signal (a kill, or the
return-stack guard page's SIGSEGV) is lost. The cell `0x4F0988` (`5179784`)
holds the fd the buffer drains to; `0` means fd 1.

**Implicit output (W13-B).** When the program runs off its end (not `.`)
with exactly one value left on the data stack above the program's base, that
value is printed: with `⊐` if it is a **text** list (W16, below), with `⍕` if
it is any other list (`T` says list), else with `Ṅ`.
No newline is added. With two or more values left, the top one is printed the
same way if the program has written nothing so far (W15), so a program that
has not printed its answer need not clear what is under it. Zero values print
nothing, and neither do two or more once something has been written. Input
the program took implicitly (W15, "Input") is not a value left. It is the
prelude's: the end-of-program exit calls the end hook (cell `0x4F09A0`,
`5179808`) before the final flush, and only the prelude fills it, so a bare
program (`golfc -n`) and the compilers are unchanged. A string literal is a
byte block, not a list, so a lone `“…“` prints as its address; end with `🗲`,
or make it a list with `⊃` (a text list, so it prints as text).
A program whose last value is junk (a dict, a running minimum) ends with `_`.

**Text lists (W16).** A list made as text carries a *text mark*, and implicit
output prints a marked list as `⊐` would, so a text answer needs no `⊐`.
The words that make text: `⊃` (a string literal or byte block), `‹tf›`/`ṭ`,
`⏎`/`‹readline›`, `ℓ`, `⎕`/`‹readall›`, and implicit input when it is a line.
`⌽ ↑ ↓` keep the mark of their list, `⧺` keeps it when both lists have it,
and `⍆` keeps it when the vector grows. Every other word makes an unmarked
list (`“ab“⊃1+` is numbers again). Only implicit output looks at the mark:
`⍕` still prints numbers and `⊐` prints text, marked or not.

```
5⍳                       ->  0 1 2 3 4 
2 3*                     ->  6
“ab“⊃                    ->  ab
“ab“⊃⍕                   ->  97 98 
“abc“⊃⌽                  ->  cba
“ab“⊃1+                  ->  98 99 
3 3≡1+ṭ                  ->  true
7Ṅ“ “🗲8                 ->  7 8
1 2 9Ṅ                   ->  9
```

`1 2` prints `2` (two values, nothing written yet), `1 2 9Ṅ` prints only the
`9`, and `5 0.` prints nothing (`.` skips it).

### Input

The prelude's input words (W9-4C) have long names, so they take no letter
from your program. Text arrives as a **code list**, one byte per element, which
`⊐` prints back and every list word works on.

| word | stack effect | meaning |
|---|---|---|
| `‹readall›` | `-> list` | the rest of stdin as a code list; empty input gives the empty list |
| `‹readline›` | `-> list flag` | the next line without its `\n`. `flag` is `0` for a line (an empty line too) and `1` at end of input with nothing read, zero-is-true like `[`. A last line with no `\n` still comes back with `0` |
| `‹getc›` | `-> b` | the next byte, `0`–`255`, or `-1` at end of input |
| `‹words›` | `list -> list` | split a code list on runs of ASCII whitespace (tab, `\n`, `\v`, `\f`, `\r`, space) into a list of code lists. Never yields an empty word |
| `‹num›` | `list -> n` | parse a signed decimal: skip leading whitespace, one optional `+` or `-`, then digits up to the first non-digit. No digits gives `0` (`“12ab“⊃‹num›` is 12, `“x“⊃‹num›` is 0). Overflow wraps at 64 bits |
| `‹ints›` | `-> list` | all of stdin as integers, the same list as `‹readall›‹words›′‹num›€`: words split on the same whitespace, each parsed like `‹num›`, so a word that is not a number counts as `0` (`12ab` is 12, `x` is 0) and overflow wraps. Since W12-P1 it scans the input buffer directly into one list (1M ints: 0.05 s, 16 MB peak), with no code list or word lists in between |
| `‹readbytes›` | `-> block` | the rest of stdin as a byte block in the `“…“` layout, a 32-bit length then one byte per byte, so `🗲` prints it and `⊃` turns it into a code list. A raw block, not a tagged list (as a `“…“` literal is): list words do not take it, `⌫` frees it. Empty input gives length `0` |
| `‹args›` | `-> list` | the command-line arguments after the program name, as a list of code lists |

```
‹ints›∑Ṅ                 # printf '1 2 3' | ./sum   prints 6
{‹readline›"[_⊐␤0]}      # echo stdin line by line, until end of input
‹args›′‹num›€∑Ṅ          # ./add 2 40               prints 42
‹readbytes›🗲             # cat, at one byte per byte of input
‹readbytes›⊃≢Ṅ           # printf 'ab\n' | ./len   prints 3
```

**Implicit input (W15).** A program that takes a value from an empty stack
gets its input, so most programs need no input word at all. The first time
the stack runs empty the runtime looks at what is left of stdin. If its first
non-blank byte is a digit or `-`, or there is nothing, the input is every
integer in it, the list `‹ints›` gives. Otherwise it is the next line as a
code list, as `‹readline›` gives it. Every value taken from the empty stack
is that list, however many are taken, so a program reads as a function of
its input:

| program | stdin | prints | how |
|---|---|---|---|
| `∑` | `1 2 3` | `6` | the sum of the input |
| `+` | `1 2 3` | `2 4 6 ` | both operands are the input |
| `⌊⍀-Ṁ` | `7 1 5 3 6 4` | `5` | `⌊⍀` takes the prices, `-` takes them again under the running minimum |
| `⍘⌈⊟` | `3 1 3 -1 -3 5 3 6 7` | `3 3 5 5 6 7 ` | `⍘` splits "k, then the list" into the list and `k` |
| `≢` | `hello world` | `11` | a line of text is a code list |

- It is a **look-ahead**: stdin is not consumed. `ℤ`, `⏎`, `⎕` and the other
  input words still read from where the program had got to, so `⏎_` followed
  by an implicit read gives the first line and then the second, and a program
  that pops one value too many by mistake does not lose its input.
- All the copies are **one list**. Do not free it or store into it; the list
  words never do.
- Text that may begin with a digit or `-` has to be read with `⏎_` or `⎕`:
  the look at the first byte would take it for numbers.
- A program that takes from the empty stack with a terminal on stdin waits
  for the end of input, like any program that reads stdin.
- At most 512 values can be taken below the program's base; one more is a
  plain SIGSEGV, as any wild read is.

How it works: the prelude's first act (W15) is to move the data stack onto
256 MB of its own, mapped lazily, with one unmapped page above the base and
one below the far end. Taking from the empty stack faults on the page above;
a SIGSEGV handler (a Golf word, on its own 64 KB signal stack) maps that
page, fills it with the input value and returns to the faulting instruction.
A program that never underflows pays nothing. A fault on the page at the far
end is a data stack that has grown past 256 MB (33 million values): the
handler raises `data stack overflow` through `‹throw›`, so it is a `GOLF:`
error and catchable. Any other fault puts the default action back and dies
as before. A bare program (`golfc -n`) has no handler and the kernel's stack.

`ℤ`, `⎕` and `⏎` are one-byte aliases of `‹ints›`, `‹readall›` and
`‹readline›` (see "One-byte aliases"). `ℓ` (W16, the letter `B`) is `⏎`
without the flag: the next line, or the empty list at end of input.

The stdin words share one 8 KB buffer, so `‹readline›`, `‹getc›`,
`‹readall›`, `‹readbytes›` and `‹ints›` may be mixed freely (`‹readall›`,
`‹readbytes›` and `‹ints›` read to the end). `‹readall›` is `‹readbytes›`
widened into a list, so it peaks at about 10 bytes per input byte. The raw `(`
reads around that buffer: do not use it in a program that uses these words.
Names that start with `‹_in` or `‹_12p1` are the prelude's own helpers. See `examples/input.golfj`.

### Files

The file words (W11-1B) are long names too, built on `⎈`. A path is a **code
list**, the shape `“x.txt“⊃` and `‹args›` give, and so is a file's contents:
one element per byte, `0`–`255`. Writing stores each element's low byte.

| word | stack effect | meaning |
|---|---|---|
| `‹open›` | `path -> fd` | open a file for reading |
| `‹create›` | `path -> fd` | open a file for writing: create it (mode `0644`) or truncate it |
| `‹close›` | `fd ->` | close a file descriptor |
| `‹fread›` | `fd n -> list` | one `read(2)` of up to `n` bytes. It may return fewer. The empty list means end of file. A negative `n` counts as `0` |
| `‹fwrite›` | `list fd ->` | write every byte of `list` to `fd`, retrying short writes. Writes to one fd follow each other; the output buffer (`‹flush›`) is drained first, so `7Ṅ“ab“⊃1‹fwrite›8Ṅ` prints `7ab8` |
| `‹readfile›` | `path -> list` | the whole file as a code list. An empty file gives the empty list |
| `‹writefile›` | `list path ->` | create or truncate `path`, write `list` to it, close it |

```
“hi“⊃“x.txt“⊃‹writefile›          # x.txt now holds the two bytes 'hi'
“x.txt“⊃‹readfile›⊐               # prints hi
‹args›0⊇‹readfile›⊐               # ./cat f   prints the file f
“x.txt“⊃‹open›"5‹fread›⊐‹close›   # the first 5 bytes
```

**A failure throws** through `‹throw›`. The message names what was being done,
the path, and the errno: `GOLF: cannot open x.txt (ENOENT)`, exit status 1.
The verb is `open`, `create`, `read`, `write` or `close`. The fd words, which
have no path, name the fd instead: `GOLF: cannot read fd 9 (EBADF)`. Named
errnos are `EPERM ENOENT EIO EBADF EACCES EEXIST ENOTDIR EISDIR EINVAL EMFILE
EFBIG ENOSPC EROFS ENAMETOOLONG ELOOP`; any other shows as `errno N`. Before it
throws, the word stores the positive errno in the cell `5179712`
(`5179712⊙`), which is never cleared. Opening a directory works, but reading it
fails, so `“d“⊃‹readfile›` is `GOLF: cannot read d (EISDIR)`. Files are written
directly with `write(2)`, not through the stdout printers. Names that start
with `‹_1b` are the file words' helpers.
### More list words

The prelude's newer list words have long names, because the high bytes ran
out. They have no codepage row, so they are listed here. Like `⧺ ↑ ↓ ⍋`, each
one that returns a list returns a NEW tagged list and never writes its input.

| word | stack effect | meaning |
|---|---|---|
| `‹slice›` | `list i n -> list` | the `n` elements starting at index `i`. A negative `i` counts from the end (`-1` is the last element) and is then clamped to `0`. An `i` at or past the end gives an empty list. `n` is clamped to what is left, and a negative `n` counts as `0`. It copies only those `n` cells (O(n); before W17 it was `↓` then `↑`, O(length − i)), and a text list stays text |
| `‹indexof›` | `list x -> i` | index of the first element equal to `x`, or `-1` when there is none. Equality is raw cell equality (`﹣1﹤`, what `≡` was before W16), so an inner list is found only as that very list |
| `‹unique›` | `list -> list` | the first occurrence of each distinct element, in the original order. It uses a hash set, so it runs in O(n) expected time |
| `‹flatten›` | `list -> list` | every int in a nested list, depth-first, as one flat list. It works at any depth, because it loops one level at a time instead of recursing |

```
5⍳1 3‹slice›⍕            ->  1 2 3
5⍳0 2-9‹slice›⍕          ->  3 4
5⍳3‹indexof›Ṅ            ->  3
5⍳7‹indexof›Ṅ            ->  -1
5⍳"⧺⌽‹unique›⍕           ->  4 3 2 1 0
:s⍳′⍳€;4⍳′s€‹flatten›⍕  ->  0 0 0 1
```

The four words use 4 of the 1024 long names a program may have (the prelude
has 564 in all after W16-D, helpers included), so a program has 460 for itself.

### Sorting by key

`⍋` sorts the elements themselves. Two words sort by something else (W12-A4):

| word | stack effect | meaning |
|---|---|---|
| `⍒` (`0xD4`, `\ksort`) | `l ′k -> l'` | a new list: `l` sorted ascending by the key `k x` of each element. It is stable, so elements with equal keys keep their order. Descending is a negating key, `′±` or `′(k ±)` |
| `‹grade›` | `l -> perm` | the permutation that sorts `l`: a new list of the indices `0 … n-1` such that `l[perm[0]] ≤ l[perm[1]] ≤ …`. Stable: equal elements keep index order |

```
:f7%;10⍳′f⍒⍕                 ->  0 7 1 8 2 9 3 4 5 6
5⍳′±⍒⍕                       ->  4 3 2 1 0
5⍳⌽‹grade›⍕                  ->  4 3 2 1 0
:f7919*1000%;6⍳′f€"⍕"‹grade›⍕ ->  0 919 838 757 676 595 0 5 4 3 2 1
:k\\⊕\\±;0 5⍳′k⍒⍕Ṅ           ->  4 3 2 1 0 5
:i±;:k′i⍒0⊇;3⍳1+′⍳€⌽′k⍒⍕     ->  [0] [0 1] [0 1 2]
0⍳′±⍒≢Ṅ                      ->  0
```

- **Keys** compare as `⍋` compares: signed, on the raw 64-bit cell. An int
  key at or above `0x7FFF<<48` is a list value, and a list key compares by its
  tagged value (after every smaller int, among lists by address), so there is
  no lexicographic order on list keys. To sort by two ints, pack them into
  one, as `bench/leetcode/golf/topk.golfj` did before W13: `x - (count<<32)`
  sorts by count descending, then by `x`. (It now sorts the values with `⍋`
  and then by count with `⍖`, which is stable.)
- **`k` runs once per element**, in order, through `€`. So it sees the
  caller's stack under its element (see "Threading state" below) and may run
  `⍒` itself. The keys are computed first and then sorted with `⍋`'s merge
  sort, comparing keys by index: O(n log n) compares and n calls of `k`.
- Both words check their list for use after free and return a tagged list,
  and neither writes its input. Their scratch blocks (the keys and a merge
  buffer) go back to `⌫`. A throw inside `k` unwinds through `‹catch›` like
  any other, though the half-built key list is not freed.
- Cost at 1M elements: `‹grade›` is about as fast as `⍋` (~650 ns per
  element on the shared bench machine), and `⍒` adds about 15% for the key
  calls and the gather.

### Text

The text words (W11-1D) work on **code lists**, the one-code-per-cell lists
that `⊃`, `‹readall›` and `‹readline›` make and `⊐` prints. Each one that
returns a list returns a NEW list and never writes its input. A flag is
zero-is-true, like `∊` and `T`.

| word | stack effect | meaning |
|---|---|---|
| `‹fmt›` | `n -> list` | `n` in signed decimal, with a `-` first when `n < 0`. INT64_MIN works. `‹num›` reads it back |
| `‹hex›` | `n -> list` | `n` in lowercase hex, with no `0x` prefix. `n` is read as **unsigned** 64-bit (two's complement, like Rust's `{:x}`), so `-1` gives sixteen `f`s and nothing gets a sign |
| `‹parsehex›` | `list -> n` | parse hex: skip leading whitespace, one optional `+` or `-`, then the digits `0-9 a-f A-F` up to the first other byte. It never fails: no digits gives `0`, a `0x` prefix stops at the `x` (so it gives `0`), and overflow wraps at 64 bits, so `‹hex›‹parsehex›` gives back any int |
| `‹split›` | `list sep -> lists` | split on every element equal to `sep` (one element, such as `44` for a comma; `≡` equality). Empty fields are kept, as in Python's `str.split(sep)`: `k` separators always give `k+1` fields, and the empty list gives one empty field |
| `‹trim›` | `list -> list` | drop ASCII whitespace (tab, `\n`, `\v`, `\f`, `\r`, space) from both ends |
| `‹startswith›` | `list prefix -> f` | `0` if `prefix` is a prefix of `list`, else `1` (zero-is-true, like `∊`). The empty prefix always matches. Elements are compared with `≡` |
| `‹joinwith›` | `lists sep -> list` | concatenate the inner lists with `sep` between each pair. `sep` is a list, or an int taken as a one-element list. An empty `lists` gives the empty list. Every element of `lists` must be a list |
| `‹pad›` | `list width -> list` | left-pad with spaces (32) to `width` (right-justify, like Python's `str.rjust`). It never truncates: a list already `width` long or longer, or a negative `width`, gives a copy |

```
“a, b,c“⊃44‹split›′‹trim›€124‹joinwith›⊐  ->  a|b|c
“,a,,“⊃44‹split›≢Ṅ                         ->  4
0 42-‹fmt›⊐                                ->  -42
255‹hex›⊐                                  ->  ff
“  -ff“⊃‹parsehex›Ṅ                        ->  -255
“ hi “⊃‹trim›≢Ṅ                            ->  2
“golf“⊃“go“⊃‹startswith›Ṅ                  ->  0
3⍳′‹fmt›€“, “⊃‹joinwith›⊐                  ->  0, 1, 2
7‹fmt›3‹pad›⊐                              ->    7
```

Names that start with `‹_1d` are these words' helpers.

### Records

`⊜‹point›‹x›‹y›;` (byte `0xB7`, mnemonic `\rec`) declares a record: a name,
then its fields, up to `;` (W11-4A). The compiler turns the header into
ordinary words at compile time. Nothing runs at the `⊜` itself:

| word | stack effect | meaning |
|---|---|---|
| `‹point›` | `x y -> rec` | constructor: pops one value per field, the first field deepest, and returns a new list of that length |
| `‹point-x›` | `rec -> x` | accessor: field *k* is element *k*, read with `⊇`, so `index out of range` and `use after free` still apply |
| `‹set-point-x›` | `rec v -> rec` | setter: stores `v` in the field **in place** and leaves the record |

A record is a plain list underneath, so every list word works on it: `⍕`
prints its fields, `≢` counts them, `⊇` indexes them, `≣` compares two, and
`⌫` frees one. A word that takes a "point" takes any list long enough.

```
⊜‹point›‹x›‹y›; 3 4‹point›‹point-y›Ṅ                         ->  4
⊜‹point›‹x›‹y›; 3 4‹point›9‹set-point-x›⍕                    ->  9 4 
⊜‹point›‹x›‹y›; 3 4‹point›"‹point-x›²\\‹point-y›²+Ṅ          ->  25
⊜‹pair›a b; 1 2‹pair›"≢Ṅ 1 2‹pair›≣Ṅ                         ->  2-1
⊜p‹first›‹rest›; 7 3⍳p‹p-rest›⍕                              ->  0 1 2 
```

- **Names.** The accessor and setter names join the parts with `-`. `.` is
  not a long-name byte, so the plan's `‹point.x›` is spelled `‹point-x›`.
  The record name and each field are either a long name or one byte that may
  stand in a long name (`0-9 A-Z a-z _ -`), because that byte becomes part of
  `‹p-x›`. Whitespace may separate the fields. The record name follows `⊜`
  directly. At most 256 fields.
- **They are just words.** You can call them before the `⊜` (forward
  references), quote them (`′‹point-x›`), and use them as chain links. A field
  that does not exist is an ordinary undefined word:
  `GOLF: undefined word ‹point-z› at line N`, exit 2. A record declared in an
  included file works the same way.
- **Limits.** Every invented name counts against the 1024 long names, two
  per field, and so do the record and field names themselves. A name that
  would pass 60 bytes (`‹set-…›` is 4 longer than the record name plus the
  field) is `GOLF: bad long name ‹…›`.
- **Errors** (exit 2): `GOLF: record without fields ‹point›` (`⊜‹point›;`),
  `GOLF: record without ; ‹point›` (end of input first),
  `GOLF: bad record field (` (a byte that is not a name), `GOLF: bad record
  name (`, and `GOLF: too many record fields ‹point›`. Each ends with
  ` at line N`.

They compile to exactly what these definitions would (`8k+8` is field *k*'s
cell, past the length cell):

```golfj
:‹point› 2⍳ \\&16≪16>16﹢⊛ \\&16≪16>8﹢⊛ ;   # last field first
:‹point-x› 0⊇;
:‹set-point-x› &0⊇_ &16≪16>8﹢⊛;
```

### Modules

`⎘“path“` (byte `0xB6`, mnemonic `\import“path“`) includes a file (W11-2A).
The compiler reads that file's bytes as if they stood where the `⎘` is, then
goes on after the closing `“`. It is textual, like C's `#include`: the file's
definitions become the program's, and there are no namespaces. It may stand
anywhere a token may, but by convention the includes come first.

- **Search order:** the path as written, relative to the directory the
  compiler runs in, then `lib/` + path, then `vendor/` + path (W11-4A; where
  packages are fetched). An absolute path is used as it is.
- **Include-once:** a path that was already included is skipped, so a file
  included twice compiles once, and a file that includes itself is harmless.
  Paths are compared byte for byte as written, so `x.g2` and `lib/x.g2` count
  as two paths. The main program is not in the table.
- **Nesting:** an included file may include others, 8 levels deep. At most 60
  distinct files may be included, and a path may be at most 250 bytes.
- **Boundaries:** a file's end also ends its last token. So a number, a name or
  a `#` comment at the very end of a file never runs into the includer.
- **Form:** the compiler reads the bytes raw. That is code-page bytes, the form
  `golf2` reads on stdin (`.g2`). `tools/golfc` encodes every included `.golfj`
  file on the way, as it encodes the program itself (`-j`). So glyph source may
  include glyph source.

```
# lib/geom.golfj
:‹sq›"*;
:‹hyp2›‹sq›→a‹sq›←a+;          # a b -> a²+b²

# main.golfj — tools/golfc -j main.golfj main && ./main   prints 25
⎘“geom.golfj“⎘“geom.golfj“      # found in lib/; the second one is skipped
3 4‹hyp2›Ṅ
```

A missing file stops the compile: `GOLF: cannot include <path>` on stderr,
exit status 2, and no binary. So do a 9th level of nesting
(`GOLF: includes nested too deeply <path>`), a 61st file
(`GOLF: too many includes <path>`), and a path that is too long, unclosed, or
not a `“…“` literal (`GOLF: cannot include …`).

### Packages

A project pins the GOLF packages it uses in **`golf.deps`**, and
`tools/golfdeps` fetches them into **`vendor/<name>/`** next to that file
(W11-4E). The manifest is shaped like the repo's root `SEEDS` file. A `#`
starts a comment, at the start of a line or after a blank, and blank lines are
ignored. Every other line is one package with four fields:

```
# golf.deps — name  git-url                                 tag    sha256
mathx   https://github.com/example/golf-mathx.git    v1.2   3f1c8a0e5b2d4c6f8091a2b3c4d5e6f708192a3b4c5d6e7f8091a2b3c4d5e6f7
textx   file:///srv/git/textx                        v0.3   0000000000000000000000000000000000000000000000000000000000000000
```

- **name** is the directory under `vendor/`. It may use letters, digits, `_`,
  `-` and `.`, and may not start with `.`.
- **git-url** is anything `git clone` accepts: `https://`, ssh, `file://` or a
  local path.
- **tag** is cloned with `--depth 1 --branch <tag>`.
- **sha256** is the package hash (below), 64 lowercase hex digits. An all-zero
  pin asks for the hash: `fetch` refuses the package and prints the hash it
  got, as `SEEDS` does before a release.

```
tools/golfdeps fetch  [-f golf.deps]   # clone, check, install into vendor/<name>/
tools/golfdeps verify [-f golf.deps]   # re-hash vendor/<name>/; exit 1 if missing or modified
tools/golfdeps list   [-f golf.deps]   # name tag ok|missing|modified, one per line
tools/golfdeps hash   DIR              # the package hash of DIR, to fill in a pin
```

**The package hash** covers the files only, not git's metadata. So it is the
same for any clone, depth, git version or mirror. Take every regular file under
the package directory except the top-level `.git/`, by its relative path. Sort
the paths bytewise (`LC_ALL=C`). Write one line per file:
`<sha256 of its bytes> <path>` and a newline. The package hash is the sha256 of
those lines. File modes, timestamps and empty directories do not count. A
symlink, a device or a file name with a newline in it is refused.

`fetch` leaves alone a package whose `vendor/<name>/` already matches its pin,
so running it again does nothing ("up to date"). Any other package is cloned
into a temporary `vendor/.<name>.tmp/` and its `.git/` is removed. Then it is
hashed. On a match it replaces `vendor/<name>/`. On a mismatch, `fetch` removes
the clone and any old `vendor/<name>/`, prints the wanted and the computed
hash, and exits 1. So nothing unpinned is left in `vendor/` to be included.
`verify` changes nothing, and `fetch` puts a modified package back. The exit
status is 0 when all is well, 1 when a package failed (clone, hash or verify),
and 2 for a usage or manifest error (the message names the line).

**Using a package.** A package is plain GOLF source. A program in the
project directory includes its files through the include search path, which
W11-4A extends with `vendor/` after the path as written and `lib/`:

```
⎘“mathx/mathx.golfj“            # found as vendor/mathx/mathx.golfj (W11-4A)
3‹pkgcube›Ṅ                     # prints 27, with mathx.golfj holding :‹pkgcube›""**;
```

To be explicit, the same file can also be spelled
`⎘“vendor/mathx/mathx.golfj“`, its path as written. Inside a package, a file includes its siblings the same way, as
`⎘“<name>/<file>.golfj“`. Include-once compares paths as written, so a program
should spell a package's files one way only.

### Memory

`⌫` gives a list (or an `A` block) back to the allocator, and the next
allocation of the same size class reuses it. Since W11-2D a freed list is
**poisoned**: `⌫` writes `-559038737` into its length cell, and every list
word checks that cell on entry (`∑ ≢ ⍕ € ⇤ ∏ ⊇ ⌽ ⌿ ⊐ ⊞ ⧺ ↑ ↓ ⍋ ∊ ≣ ⍤`, the
bare `+ - *` on lists, and the long-named list and text words built on them).
A freed list that reaches one stops the program with `GOLF: use after free`
(exit 1). Freeing it again is still `GOLF: double free`.

| word | stack effect | meaning |
|---|---|---|
| `‹heapstats›` | `-> blocks bytes` | the number of allocator blocks now live (allocated and not yet freed) and their total size in bytes. A block counts whole: its header cell plus its size class, so `5⍳` (6 cells, class 8) is `(8+1)*8 = 72` bytes. The prelude's own blocks count too, so compare two readings |

```
‹heapstats›_→n 5⍳‹heapstats›_←n-Ṅ⌫                         ->  1
‹heapstats›→b_ 5⍳‹heapstats›←b-Ṅ                           ->  72
:d⊗;5⍳→l‹heapstats›_→n 1000→i{←l′d€⌫←i1-"→i0≡}‹heapstats›_←n-Ṅ  ->  0
5⍳"⌫ 5⍳"≢Ṅ                                                 ->  5
5⍳"⌫∑Ṅ      # stderr: GOLF: use after free     exit status 1
```

In the fourth example the second `5⍳` gets the freed block back, and it is an
ordinary live list: `A` clears the poison when it hands a block out again.
That is also what is **not** caught: a stale copy of a list that was freed and
then reused reads (or frees) the new owner's list without an error. A value
pointing into the middle of a block is not checked either. Names that start
with `‹_2d` are helpers.

### The collector (W17)

Temporaries are freed. Before W17 nothing was given back unless the program
called `⌫`, so a loop that built a list per step grew without bound
(Spiral Matrix's peel-and-rotate solution peaked at 646 MB). Now the
allocator runs a **conservative mark-and-sweep collector** when the live
bytes (what `‹heapstats›` counts) have grown by 64 MB, or by twice what
was live after the last collection, whichever is more (so programs under
64 MB never collect, and the total scanning stays about twice the final live heap). It finds every
block that is still reachable and gives the rest back exactly as `⌫` would,
so the next allocation of that size reuses them.

| word | stack effect | meaning |
|---|---|---|
| `‹gc›` | `->` | collect now. Nothing else changes: a program never has to call it |

- **Roots.** The data stack (including the implicit page, when a program
  has popped past its base), the return stack with every `⊡` frame's
  locals, the variable bank, the spill stack in use, and the runtime cells
  (`0x430000`–`0x43FFFF`, `0x4F0000`–`0x4F0FFF`). From there it follows
  every cell of every block it reaches.
- **Conservative.** Any cell whose value, with the tag stripped, points
  anywhere into a live block (its header, its first cell or the middle of
  it) keeps that block, so a loop's element pointer keeps its list. An
  integer that happens to look like such an address keeps a block alive a
  little longer; it never frees one early. Reached through a list value
  (the tag, pointing at the first cell) only cells `0 … len` are followed,
  so the stale cells past the length of a reused block keep nothing alive.
- **What it cannot see.** A reference kept only in an encoded form (an
  offset from the heap base, a negated or halved address) or in memory
  outside the roots above (a `⌁ mmap` of your own). Such a block can be
  freed under you, and the next use says `GOLF: use after free` or reads
  the block's next owner. Programs that only use values, variables, locals,
  lists, dicts and closures are unaffected.
- **Explicit `⌫` still works** and is still the fastest way to give a big
  block back at a known point. `‹heapstats›` stays exact: it counts what is
  live now, after any collection.
- **Size classes.** Requests of 257 to 65,536 cells are rounded up to a
  power of two (at least 512) with a free list per size, so a freed or
  collected big block is reused by any later request of its class. (Before,
  all of them shared one list that was popped only when its head was big
  enough.) Larger requests keep the old exact-size list.

```
‹heapstats›_→n 100⍳⟦1000⍳≢⟧€_ ‹gc›‹heapstats›_←n-3<Ṅ           ->  -1
100000⍳0⟦_1000⍳∑+⟧⇤Ṅ                                         ->  49950000000
```

The second line allocates 800 MB of lists and runs in about 20 MB. Spiral
Matrix now peaks at 50 MB instead of 646.

### Vectors and deques

W12-Z4 adds a store into a list, a growable **vector**, and a **deque**. None
of these words copies: each one changes its block in place.

| word | stack effect | meaning |
|---|---|---|
| `⍈` | `l i v -> l` | store `v` at index `i` of `l`, in place, and leave the same `l`. It is the twin of `⊇` and is checked the same way: an `i` at or past `≢l`, or any negative `i`, is `GOLF: index out of range` (a negative `i` does **not** count from the end, as with `⊇`). A freed `l` is `GOLF: use after free` |
| `‹vec›` | `-> v` | a new, empty vector: room for 3 elements before its first growth |
| `‹vecn›` | `n -> v` | a new, empty vector with room for at least `n` elements |
| `⍆` | `v x -> v` | push `x` on the end. **Use the returned `v`**: it is the same value while there is room and a new one after a growth (see below). On a deque, pushes at the back |
| `⍅` | `v -> v x` | pop the last element. `v` is left unchanged: the block never shrinks. An empty one is `GOLF: pop from empty`. On a deque, pops the back |
| `‹last›` | `v -> x` | the last element (a deque: the back), without removing it. Empty is `GOLF: index out of range` |
| `‹first›` | `v -> x` | the first element (a deque: the front), the same as `0⊇` on a vector |
| `‹deque›` | `-> d` | a new, empty deque (room for 6) |
| `‹pushf›` | `d x -> d` | push `x` at the front of a deque. Use the returned `d`, as with `⍆`. Anything but a deque is `GOLF: not a deque` |
| `‹popf›` | `d -> d x` | pop the front of a deque. Empty is `GOLF: pop from empty` |

**A vector is a list.** Every allocator block already records its capacity
in its header cell, and `A` rounds every request up to a size class, so most
lists have spare room: `5⍳` has room for 7. `⍆` writes into that room and
bumps the length cell. When the block is full, it allocates one of twice the
capacity, copies the elements, frees the old block with `⌫`, and returns the
new value. So a push is amortized O(1), and the rule is the one Go's `append`
has: keep what `⍆` returns (`←v x⍆→v`). After a growth the old value is a
freed list, and a list word on it is `GOLF: use after free`. Since the length
cell is still the first cell, every list word reads a vector: `≢ ⊇ ∑ ⍕ €`
and the rest. `⍆` works on any list, a `⍳` result included, and because it
appends in place, every other copy of that value sees the new element. `⌫`
of the current value frees the current block, and `‹heapstats›` stays exact.
A growth is one allocation and one free, so the block count does not change.

**A deque is not a list.** It is one block that holds the count, the head
index and a ring buffer, and its value carries its own tag (`0x7FFD<<48`
instead of the list tag `0x7FFF<<48`). `≢` gives its element count and `⌫`
frees it. `⍆ ⍅ ‹first› ‹last›` see the tag and work on either end; `⊇ ∑ ⍕ €`
and the other list words do not understand the ring and must not be given a
deque. A full ring doubles the same way a vector does, so both ends are
amortized O(1), and `⍆` and `‹pushf›` return the possibly new `d`.

```
5⍳2 9⍈⍕                                          ->  0 1 9 3 4
‹vec›3⍆1⍆4⍆⍕                                     ->  3 1 4
‹vec›3⍆1⍆5⍆⍅Ṅ∑Ṅ                                  ->  54
:p←v\\⍆→v0;‹vec›→v 1000⍳′p€_←v"≢Ṅ‹last›Ṅ         ->  1000999
5⍳→l ←l7⍆_ ←l≢Ṅ                                  ->  6
‹deque›1⍆2⍆0‹pushf›"≢Ṅ‹popf›Ṅ⍅Ṅ‹first›Ṅ           ->  3021
:p←v\\⍆→v0;1000⍳→l‹heapstats›_→n‹vec›→v←l′p€⌫‹heapstats›_←n-Ṅ  ->  1
‹vec›⍅                                           ->  GOLF: pop from empty
5⍳5 9⍈                                           ->  GOLF: index out of range
:‹f›‹vec›⍅;′‹f›‹catch›⊐                           ->  pop from empty
```

`Ṿ` is a one-byte alias of `‹vec›` (see "One-byte aliases").

In the third example `⍅` pops the `5` and leaves `3 1`. In the seventh,
the vector grows from 3 elements to 1023 over nine doublings and is still
one live block. The two `GOLF:` lines go to stderr with exit status 1, and
`‹catch›` turns the error into its message. The ten words use bytes `0xD5`
to `0xD7` and seven long names; names that start with `‹_12z4` are their
helpers.

### Priority queues

W12-O3 adds a min-priority queue: a binary heap kept in a vector, for
Dijkstra, merging k sorted lists and streaming top-k.

| word | stack effect | meaning |
|---|---|---|
| `‹pq›` | `-> q` | a new, empty queue |
| `‹pqpush›` | `q x -> q` | insert `x`, in O(log n). **Use the returned `q`**, as with `⍆`: a growth moves the queue to a new block and frees the old one |
| `‹pqpop›` | `q -> q x` | remove and return the smallest element, in O(log n). `q` itself is unchanged. An empty queue is `GOLF: pop from empty` |
| `‹pqtop›` | `q -> x` | the smallest element, without removing it. Empty is `GOLF: index out of range` |

Elements are ints compared **signed**, like the keys of `⍋` and `⍒`. There is
no key function. To order other things, pack the priority into the high bits:
`p 32≪ v|` sorts by `p` (any signed value that fits in 32 bits) and then by `v`
(0 to 2^32-1). `32≫` gets `p` back and `4294967295$` gets `v`. Equal elements
come out in no particular order.

A queue is a vector, so a list. `≢` is its size, `⌫` frees it, and
`‹heapstats›` counts it. `⍕` shows the heap's array order (smallest first,
each element no larger than its children at `2k+1` and `2k+2`), which is not
sorted order. Do not `⍆` or `⍈` into a queue: that breaks the heap order.

```
‹pq›5‹pqpush›1‹pqpush›4‹pqpush›"‹pqtop›Ṅ‹pqpop›Ṅ‹pqpop›Ṅ‹pqpop›Ṅ≢Ṅ  ->  11450
‹pq›3±‹pqpush›2‹pqpush›7±‹pqpush›⍕                    ->  -7 2 -3
‹pq›0→i{←i7*10%‹pqpush›←i1+"→i10<1+}{‹pqpop›Ṅ32)"≢0≡}_  ->  0 1 2 3 4 5 6 7 8 9
‹pq›2 32≪9|‹pqpush›1±32≪5|‹pqpush›‹pqpop›4294967295$Ṅ‹pqpop›32≫Ṅ  ->  52
‹pq›‹pqpop›                                          ->  GOLF: pop from empty
:‹f›‹pq›‹pqpop›;′‹f›‹catch›⊐                          ->  pop from empty
```

In the first example `‹pqtop›` sees `1` and leaves it in place. The fourth
packs priority `-1` with payload `5` and priority `2` with payload `9`, so the
payload `5` comes out first. On a million pushes followed by a million pops,
a push takes about 60 ns and a pop about 500 ns, against Python's C `heapq`
at 180 ns and 1.6 µs. Names that start with `‹_12o3` are reserved for the
queue's helpers.

### Dicts and sets

A **dict** (W11-2B) maps keys to values. A key is an int or a list, nested
to any depth. Keys are compared with `≣` (structural equality), so a code
list made at run time finds the entry that another, equal code list made.
Values can be anything. A **set** is a dict whose values are all `0`. It
uses the same words.

| word | stack effect | meaning |
|---|---|---|
| `‹hash›` | `v -> h` | FNV-1a, 64-bit. An int hashes its 8 bytes, low byte first. A list starts from the FNV basis and hashes each element's 8 bytes in turn. An inner list is replaced by its own `‹hash›`, so values that are `≣`-equal always hash equal |
| `‹dict›` | `-> d` | a new, empty dict |
| `‹put›` | `d k v -> d` | set key `k` to `v`. This inserts a new key or overwrites an existing one |
| `‹get›` | `d k -> v` | the value of `k`. A missing key throws `GOLF: key not found` (exit 1). Test with `‹has›` first if a key may be missing |
| `‹has›` | `d k -> f` | `0` if `k` is a key, else `1`. This is zero-is-true, like `∊`, so `‹has›[…]` runs on a hit |
| `‹del›` | `d k -> d` | remove `k`. Nothing happens if `k` is not a key |
| `‹keys›` | `d -> list` | the keys, in **insertion order**. A key that is deleted and then put again moves to the end. On a set, this lists the members. `‹keys›≢` is the count |
| `‹vals›` | `d -> list` | the values, in the same order as `‹keys›` |
| `‹set›` | `-> s` | a new, empty set (a dict) |
| `‹add›` | `s k -> s` | add `k` to the set. This is the same as `k 0‹put›`. `‹has›`, `‹del›` and `‹keys›` work on sets |
| `‹getor›` | `d k dflt -> v` | the value of `k`, or `dflt` when `k` is not a key. Nothing is inserted (W12-P2) |
| `‹bump›` | `d k -> d` | add 1 to the value of `k`. A missing key is inserted with the value 1. The counter word: `d k ‹bump›` is `d k 1 ‹put›` or `d k d k ‹get› 1+ ‹put›`, in one probe (W12-P2) |
| `‹upd›` | `d k ′f -> d` | replace the value `v` of `k` with `f(v)`. A missing key is inserted with `0` first, so `f` sees `0`. `f` runs with the caller's stack under `v`, as `€`'s function does (see "Threading state" below), and may use dicts itself, `d` included (W12-P2) |

```
‹dict›"1 10‹put›"2 20‹put›"1‹get›Ṅ                ->  10
‹dict›"“ab“⊃7‹put›"“ab“⊃‹get›Ṅ                    ->  7
‹dict›"3⍳3‹put›"3⍳‹has›Ṅ"4⍳‹has›Ṅ                 ->  01
‹dict›"5 1‹put›"6 2‹put›"5‹del›"5 3‹put›‹keys›⍕   ->  6 5
‹dict›"5 1‹put›"6 2‹put›‹vals›⍕                   ->  1 2
‹set›"4‹add›"2‹add›"4‹add›‹keys›⍕                 ->  4 2
3⍳′⍳€‹hash›3⍳′⍳€‹hash›≡Ṅ                          ->  -1
‹dict›9‹get›Ṅ                                     ->  GOLF: key not found
```

`Ḋ Ġ Ṗ Ḳ Ḃ` are one-byte aliases of `‹dict› ‹get› ‹put› ‹keys› ‹bump›` (see
"One-byte aliases").

The last example prints its message on stderr, not stdout, and exits with
status 1.

`‹getor›`, `‹bump›` and `‹upd›` find the key once, where `‹has›` then
`‹get›` then `‹put›` would hash and compare it three times:

```
‹dict›"7‹bump›"7‹bump›"9‹bump›‹vals›⍕              ->  2 1
‹dict›"1 10‹put›"1 0‹getor›Ṅ"2 0‹getor›Ṅ           ->  100
‹dict›"3′⊗‹upd›"3 5‹put›"3′⊗‹upd›3‹get›Ṅ           ->  10
‹dict›"“ab“⊃‹bump›"“ab“⊃‹bump›"“ab“⊃‹get›Ṅ‹keys›⍕   ->  2[97 98]
‹set›"4‹add›"4 9‹getor›Ṅ"5 9‹getor›Ṅ‹keys›⍕_         ->  094
:f&+;‹dict›→d 7←d 3′f‹upd›_←d 3′f‹upd›_←d 3‹get›ṄṄ   ->  147
```

In the last one `f` is `&+`: it adds the `7` left under the dict's value
(threading), so the value goes `0`, `7`, `14` and the `7` is still there at
the end. `‹bump›` adds with the raw `﹢`, so it is meant for int values.

**A dict is changed in place.** `‹put›`, `‹del›`, `‹add›`, `‹bump›` and
`‹upd›` hand back the same `d`, so you can drop the result (`‹put›_`) or chain from it. A dict is
a tagged list of 6 cells, so `≢d` is 6, not the number of keys. Its contents
are internal. Keys that are lists are stored **by reference**, not copied:
do not change or `⌫` a list while it is a key. The table is a compact dict, as
in CPython: an insertion-ordered entry array plus an open-addressing index
(power-of-two size, linear probing, load at most 1/2, tombstones for deleted
keys). It grows by doubling (by four once it reaches 131,072 slots) and gives
the old blocks back with `⌫`. Inserts, lookups and deletes take O(1) expected
time. An int key is placed by a cheap hash of its own (not `‹hash›`), which
keeps runs of consecutive ints together in memory, and is compared with `≡`;
a list key is placed by its `‹hash›` and compared with `≣`. A million int
`‹put›`s, or a million `‹bump›`s, take about 0.13 s (W12-P2; 0.55 s before).

A word count over stdin:

```
:‹tally›←‹d›\\‹bump›;
:‹show›→‹k›←‹d›←‹k›‹get›Ṅ“ “🗲←‹k›⊐␤0;
‹dict›→‹d›‹readall›‹words›′‹tally›€_←‹d›‹keys›′‹show›€_
```

It prints `count word` once for each distinct word, in order of first
appearance. `‹tally›` gets each word with the stack under it, puts the dict
under it with `\\` (swap) and bumps. Names that start with `‹_2b` and
`‹_12p2` are these words' helpers. With them
(and W11-2D's `‹heapstats›` and two helpers, and W11-3A's `‹catch›` and five, and W11-3C's three checked words, and W11-4B's two test words and three helpers, and W11-4C's `‹stack›`, and W12-P1's `‹readbytes›` and seven helpers, and W12-O1's two helpers, and W12-P2's three dict words and two helpers, and W12-Z4's seven vector and deque words and five helpers, and W12-P3's twenty-three helpers, and W12-A4's `‹grade›`, and W13-B's two implicit-output helpers, and W13-C's 26 digraph words and nine helpers, and W13-D's 39 LeetCode words, eight helpers and 18 digraph names, and W13-E's 76 LeetCode-library names, and W13-G's thirteen fast-path helpers, and W13-H's four closure words, and since then W14's scripting library and W15's 34 names, and W16-D's four), the prelude has 564 long
names, which leaves 460 for a program.

### Threading state through `€ ⇤ ⌿ ⊞`

A higher-order list word calls its function with **the caller's stack
underneath** the element (W12-0 made this a contract). The list words keep
their own loop state in the scratch cells and the spill stack, never on the
data stack. So the function may read the values below its element and leave
new ones there, and whatever it leaves is still there when the word returns.
That turns `€` into a map with an accumulator: a running sum, a running max,
an index counter.

```
:s+";0 5⍳1+′s€⍕Ṅ                 ->  1 3 6 10 15 15
:a⌈";0“31415“⊃48-′a€⍕_           ->  3 3 4 4 5
:f&+\\⊕\\;0 4⍳10*′f€⍕_            ->  0 11 22 33
:p\\⊕\\3∣;0 9⍳′p⌿⍕Ṅ               ->  0 3 6 9
:g+;0 3⍳10′g⇤ṄṄ                  ->  130
:z+\\⊕\\;0 3⍳3⍳10*′z⊞⍕Ṅ           ->  0 11 22 3
```

- **The running sum.** `s` is `+"`. With the accumulator `a` under the
  element `x`, `+` leaves `a+x`, and `"` keeps one copy as the result and the
  other below as the next accumulator. The `Ṅ` prints the final total, left
  under the list.
- **The counter.** `f` gets `c x` and leaves `c+1` below and `x+c` as the
  result.
- **The other words.** `⌿`'s predicate counts every element it sees (9).
  `⇤`'s step finds the `0` the caller left, under the accumulator: `13` is the
  fold and `0` is still there. `⊞` threads the same way, with `c a b`.

The function must consume exactly its own arguments (the element, or `⇤`'s
`acc x`, or `⊞`'s `a b`) and push exactly one result on top. Anything it
leaves or takes below that is the caller's business. Nesting works: a
function that runs `€` itself sees its own caller's stack under its own
element.

`⍒` (W12-A4) computes its keys with `€`, so its key function threads the same
way: `:k\\⊕\\±;0 5⍳′k⍒⍕Ṅ` prints `4 3 2 1 0 5`, the 5 being the count of calls.
### Scan, reduce and each-indexed

Three more higher-order list words (W12-A2, W12-A3). They keep the
threading contract above: the function sees the caller's stack under its
arguments, and the words keep their loop state in the scratch cells under
one spill frame, so they nest in each other and in `€ ⇤ ⌿ ⊞`. `⍀` and `⍸`
return a new tagged list and never write their input. A freed list is
`GOLF: use after free`.

| glyph | mnemonic | stack effect | meaning |
|---|---|---|---|
| `⍀` | `\scan` | `l ′f -> l'` | inclusive scan. `l'[0]` is `l[0]` and `l'[i]` is `f(l'[i-1], l[i])`, so `l'` is as long as `l`, and an empty `l` gives an empty list. `f` gets `acc x`, as `⇤`'s function does, and is called `≢l - 1` times. Scan from the right is `⌽…⍀⌽` |
| `⍁` | `\reduce` | `l ′f -> x` | fold with no seed: `l[0]` is the seed, then `x = f(x, l[i])`. It is the last element of `l ′f⍀`. An empty `l` is `GOLF: empty reduce` through `‹throw›`. `⧺⍁` joins in one pass (W20) |
| `⍸` | `\eachi` | `l ′f -> l'` | map with the index: `l'[i]` is `f(l[i], i)`, counting from `0` |

```
5⍳1+′+⍀⍕                    ->  1 3 6 10 15
“31415“⊃48-′⌈⍀⍕             ->  3 3 4 4 5
3⍳′⍳€′⧺⍀⍕                   ->  [] [0] [0 0 1]
0⍳′+⍀≢Ṅ                     ->  0
5⍳1+′*⍁Ṅ                    ->  120
“31415“⊃48-′⌊⍁Ṅ             ->  1
1⍳7+′-⍁Ṅ                    ->  7
:f+;4⍳10*′f⍸⍕               ->  0 11 22 33
“abc“⊃′+⍸⊐                  ->  ace
:c+\\⊕\\;0 5⍳′c⍀⍕Ṅ           ->  0 1 3 6 10 4
:c+\\⊕\\;0 5⍳′c⍁ṄṄ           ->  104
:c+\\⊕\\;0 4⍳′c⍸⍕Ṅ           ->  0 2 4 6 4
:g⍳′+⍀∑+;5⍳′g⍀⍕             ->  0 0 1 5 15
:h′+⍸;3⍳′⍳€′h€⍕             ->  [] [0] [0 2]
0⍳′+⍁Ṅ                      ->  GOLF: empty reduce
```

The last one prints on stderr and exits 1; under `‹catch›` it gives back
`empty reduce`. In the counter lines `c` is `+\\⊕\\`: it bumps the `0` the
caller left under `acc x` (or under `x i`), so the count `4` is the number of
calls: `⍀` and `⍁` do not call `f` on the seed. `g` runs a scan inside the
scan's function, and `h` runs `⍸` inside `€`'s.

### Two accumulators and `⟲` (W17)

`⇤` and `⍀` carry one value. Dynamic programs with two values of state
(House Robber, Climbing Stairs, Decode Ways, Kadane, counters next to a
running value) had to thread the second one under the list or keep it in a
global, and nothing reached three deep.

| glyph / word | stack effect | meaning |
|---|---|---|
| `⟲` (`0xAF`, `\rot`) | `a b c -> b c a` | rotate: the third item comes to the top. An atom (one inline template); a stack op, so it never quotes before an adverb |
| `‹fold2›` `ʘ&` | `l a b ′f -> a b` | fold with two accumulators: for each `x` of `l`, `a b x f` leaves the new `a b` |
| `‹scan2›` `ʘ^` | `l a b ′f -> l'` | the same, collecting `b` after each element: `≢l' = ≢l` |

`f` sees the caller's stack under `a b x` (the threading contract), and
`⟲` reaches the `a`. Neither word quotes the token before it (they are
digraphs, not adverbs), so the function is a block or a `′` reference.

```
1 2 3⟲‹stack›                         ->  <3> 2 3 1
10⍳0 1⟦_\\&+⟧ʘ&Ṅ_                       ->  89
5⍳0 1⟦_\\&+⟧ʘ^⍕                         ->  1 2 3 5 8 
5⍳1+0 0⟦⟲+&⌈⟧‹fold2›Ṅ_                 ->  9
```

- Line 2 is Fibonacci: `_` drops `x`, `\\&+` turns `a b` into `b a+b`.
- Line 4 is House Robber on `1 … 5`: `⟲` brings `a` up to `b x a`, `+`
  makes `b x+a`, and `&⌈` leaves `b max(b, x+a)`.

### `‹spiral›` and the native kernels (W18)

| word | stack effect | meaning |
|---|---|---|
| `‹spiral›` `ʘ⟲` | `g -> l` | the cells of the grid `g` (a list of rows) in clockwise spiral order from the top-left, O(rows·cols). An empty grid gives an empty list |

```
3 3*⍳3ʘ%ʘ⟲⍕                            ->  0 1 2 5 8 7 6 3 4 
```

W18 moved the prelude's hottest loops into native code. Nothing about what
a word computes changed; only its speed did. The routines live in
`lib/native.asm`, one `;; @word ‹name›` section each, and
`tools/mknative.py` assembles them (nasm) into the generated `NATIVE` block of
`lib/prelude.golfj` as raw blobs (`` `N … ``, then `⍎`). The script rejects
any byte a blob cannot hold (`0xF0`–`0xFF`, `#`, `0x8E`, `0x0D`), and
`mknative.py --check` fails when the block is stale. A routine takes its
operands on the data stack and uses only the registers compiled Golf leaves
free. The words that now run natively:

| word | kernel |
|---|---|
| `⧺` `↑` `‹slice›` and the other list copies | `‹_ncp›` (16 bytes a step) |
| `+ - * ⌈ ⌊ ≡` on lists, any shape | `‹_nelt›`, one loop for all six ops; a nested element goes back to Golf for the recursion |
| `± ⊕ ⊖ ²` on a list | `‹_nmap1›` |
| `≣` | `‹_ndiff›` skips the raw-equal prefix |
| list `‹hash›` | `‹_nhash›` (FNV-1a) |
| `‹words›`, `‹readline›`, `②`, `‹ints›` | `‹_nword›` `‹_nnl›` `‹_nwid›` `‹_nints›` |
| `⊇` gather, `‹where›`, `⌈/` `⌊/`, `‹startswith›` | `‹_ngat›` `‹_nwhere›` `‹_nmax›` `‹_nmin›` `‹_npre›` |
| `⍋` radix pass and min/max | `‹_npass›` `‹_nmm›` |
| `A` (classes up to 256 cells) | `‹_nA›` pops the free list or bumps; a collection, a big block or a `brk` falls through to the Golf body |
| the collector's walk, scan and sweep | `‹_nwalk›` `‹_nscan›` `‹_nsweep›` |

**Machine code is not the preferred way to make Golf fast (W19).** The
routines above stay, but every one now has a Golf twin `‹_gX›` with the same
stack effect, in `lib/kernels.golfj`, and `tools/mknative.py`
emits machine code only for the routines in its `ASM_KEPT` list: the ones
whose Golf twin, compiled by the optimizer below, is still clearly slower.
Every other `‹_nX›` is its Golf twin, copied into the NATIVE block under the
name `‹_nX›` (since W19 that is `‹_nA›`:
`A`'s own Golf body is as fast as its machine-code fast path was).
`python3 tools/mknative.py --golf` writes a prelude with no machine code at
all; `--asm` one with every routine in machine code. A new fast path should
be written in Golf; a routine joins `ASM_KEPT` only with a measurement.

### The optimizer (W19)

`golf2` (and `boot/golfref.py`, byte for byte) caches the top of the data
stack while it compiles. A push of a value the compiler can name — a
constant, a local (`⇐x` or a bare local), a variable (`←x`), or the result a
template just left in `rax` — is not emitted at once. Up to four such pushes
wait, and the next template that starts by popping takes them straight into
the registers it pops into. So `5→x` is `mov rax,5; mov [x],rax`, and
`⇐a3≪1﹢⇒a` is `mov rax,[rbp]; shl rax,3; add rax,1; mov [rbp],rax`, with no
push or pop at all. A constant before `﹢ ﹣ $ | =` or a shift (`≪ ≫ >`)
becomes an immediate operand. Anything else (a call, a label, a branch
target, any other template) writes the waiting pushes out first, so control
flow and every word always find the whole stack in memory, as before.

Nothing changes but the code: a program computes the same thing, only
faster (the 21 slow benchmarks: `bench/leetcode/README.md`, W19). `golf2 -n`
(and `golfref.py -n`) turns the optimizer off and emits exactly the pre-W19
bytes; that is what the bootstrap seed emits, and what `test/selfcheck.sh`
compares it with. `tools/golfc` always optimizes.

### Algorithms instead of brute force (W20)

Four library words let a solution use the right algorithm without paying
bytes for it. None changes the compiler.

| word | stack effect | meaning |
|---|---|---|
| `‹bisect›` `ʘb` | `l xs -> is` | with a **list** `xs`, the lower bound of every `x` in `xs` (a new list as long as `xs`). While `xs` ascends it gallops forward from the last answer, so sorted needles cost O(`≢l + ≢xs`), a merge. Any other order costs O(`≢xs · log ≢l`). An int `x` works as before |
| `⍁` with `⧺` | `l ′⧺ -> l'` | `⧺⍁` joins a list of two or more lists in one pass, O(total), instead of re-copying the prefix at every step (it was quadratic). The result is the same list, text-marked when every row is. Anything else, like an empty list or an element that is not a list, folds as before, errors included |
| `‹matches›` `ʘ*` | `s ws -> m` | for every position `i` of `s`, and one past the end, the ascending lengths of the words of `ws` that occur in `s` at `i`, so `≢m` is `≢s + 1`. It builds a trie over the words' alphabet, then walks it once from each position, so the cost is O(`≢s` · the longest walk). Codes must be 0 to 255: a word with any other code is `GOLF: matches: code out of range`. An empty word never matches |
| `‹cover›` `ʘ~` | `s t -> L` | for every `r`, the largest `l` such that `s[l..r]` holds every element of `t` at least as often as `t` does (a multiset). Where no window ending at `r` does, `L[r]` is `-1-≢s`, so `r - L[r]` is longer than any real window and `L[r]↓` drops everything. An empty `t` gives `r+1`. It is the two-pointer window, O(`≢s + ≢t +` the largest code). Codes must be 0 to 2^24-1 |

```
10⍳2* 7⍳3*ʘb⍕                          ->  0 2 3 5 6 8 9 
4⍳′⍳€⧺⍁⍕                               ->  0 0 1 0 1 2 
“abcab“⊃ “ab b abc ca“⊃ʘW ʘ*⟦⍕“|“🗲⟧€_   ->  2 3 |1 |2 |2 |1 ||
“ADOBECODEBANC“⊃“ABC“⊃ʘ~⍕              ->  -14 -14 -14 -14 -14 0 0 0 0 0 5 5 9 
```

What they replaced in `bench/leetcode`:

- `wordbreak` is a BFS over positions whose neighbours are `ʘ*`'s lengths:
  `①②ʘWʘ*"≢0⟦&&⊇+⟧ʘ>ʘ$0≺ṭ`.
- `minwindow` is the best `r - L[r]` over `ʘ~`.
- `charrep` sorts positions by letter, with `‹grade›`, into one ascending
  key list, and `ʘb` finds every window in one merge.
- `revpairs` counts its cross pairs with one vector `ʘb` per level.

The README's W20 section has the numbers. A problem whose shortest solution
is still a brute-force search keeps a fast form beside it, in
`bench/leetcode/golf/fast/`. The only one so far is `queens`.

W20 also fixed the collector. An int that happened to be a block's address
plus 1 to 7 mapped to the block's bit in the block-start bitmap, so
`‹_17_find›` returned the misaligned address as the block's start. The mark
scan then read a garbage capacity and ran off the heap. That caused the rare
segfaults in `balloons` and `ladder`, and it hit every run of `revpairs` and
`ladder` on some heap layouts. A misaligned pointer now takes the binary
search like any interior pointer.

### Atoms as the function: fast paths (W13-G)

When the function given to `€ ⌿ ⇤ ⍁ ⍀ ⍸ ⊞` is one of these atoms, the word
runs the atom inline in its own loop, with no call per element:

| words | atoms |
|---|---|
| `⇤ ⍁ ⍀ ⍸ ⊞` (two operands) | `+ - * ⌈ ⌊`, and `∔ ∸ ⨰ ⩌ ⩍`, which they hook to |
| `€ ⌿` (one operand) | `⊕ ⊖ ± ² ⊗ ⊘` |

This changes nothing you can see except the time. The loop runs the same
atom on the same operands in the same order, so a list element still goes to
`∔` (or raises `not a number`) exactly as before, errors are the same and come
in the same order (`use after free`, `empty reduce`, `spill stack
exhausted`), and `‹heapstats›` is the same. An atom never touches the stack
under its operands, so threading is not affected either. The function is
recognised by its code: `′+`, S1's `+⇤`, and a word `:f+;`, whose body is
`′+`'s bytes, all count. Anything else, such as `:f1+;` or a `∘` or `⊸`
thunk, gets the ordinary call per element. Per element, on a list that stays
in cache: `0′+⇤` about 1.9 ns (4.0 before), `′⊕€` 2.2 (4.6), `′⌈⍀` 3.0
(4.9), `"′+⊞` 3.1 (5.9), `′±⌿` 2.3 (4.0). bench/RESULTS.md has the details
(W13-G).

```
5⍳′⊕€⍕                      ->  1 2 3 4 5
5⍳0′+⇤Ṅ                     ->  10
“31415“⊃48-′⌈⍀⍕             ->  3 3 4 4 5
5⍳"′*⊞⍕                     ->  0 1 4 9 16
6⍳′⊖⌿⍕                      ->  1
3⍳′⍳€"′+⊞⍕                  ->  [] [0] [0 2]
```

The last line takes the fast path too. Its elements are lists, so each `+`
hands them to `∔`, as the function call would have.
### Structure adverbs (W15)

The solutions that are both short and fast have one shape: a small verb, and
a word that runs it through a data structure. `⌈⊟` is "max, through a
monotonic deque", `ʘn` is "next greater, through a stack". W15 adds the
structures the LeetCode set was still writing loops for. Each is linear (the
hash join expected linear), a `⊡` word, and re-entrant.

| word | stack effect | meaning |
|---|---|---|
| `⋈` (`0x98`, `\hjoin`) | `x y -> pairs` | **hash join.** For each `i`, in order, whose `y[i]` equals an earlier `x[j]` (`j < i`; the latest such `j`), the flat pair `j i`. One pass with an open-addressing table: `x[i]` goes in after `y[i]` is looked up. Two Sum is `⍘&-⋈`: `x` is the numbers, `y` is `target - x` |
| `⍙` (`0x99`, `\cancel`) | `l ′p -> l'` | **stack cancel.** Go through `l` with a stack: `x` cancels the top `t` (both go) when `t x p` leaves `0`, else `x` is pushed. The result is what is left on the stack, bottom first. `p` is not called on an empty stack. An adverb: `-⍙` is `′-⍙` |
| `⥮` (`0x9A`, `\both`) | `l ′f -> a b` | **both ways.** `a` is `f l`; `b` is `f` of `l` reversed, reversed back. `f` takes a list and gives a list. An adverb, usually on a block: `⟦1*⍃⟧⥮` is the products before and the products after each element |
| `⊞` | `l n ′f -> l'` or `n l ′f -> l'` | **broadcast (new in `⊞`).** When one of `⊞`'s two operands is not a list it pairs with every element of the other, in that operand order: `l 3≻⊞` is each `x 3≻`, and `7 l %⊞` is each `7 x %`. Two non-lists is just `f`. This is how the atoms that do not vectorise (`/ % ÷ ∣ ≡ ≺ ≻ $ \| =`) go over a list |
| `‹where›` (`ʘ?`) | `l -> idx` | the indices of the non-zero elements, ascending. After a comparison (true is `-1`) it is "the positions where" |
| `‹gdist›` (`ʘ@`) | `g src wall -> dist` | **grid BFS from many sources.** `g` is a list of equal-length rows. `dist`, flat in row order, is the number of 4-neighbour steps from the nearest cell equal to `src`, never stepping onto a cell equal to `wall`. A wall is `0`, a source is `0`, a cell no source reaches is `-1`. `ragged grid` if the rows differ in length |
| `‹bfsf›` (`ʘ>`) | `n s ′f -> dist` | **BFS over an implicit graph** on the vertices `0 … n-1` from `s`: `f` is called as `v f -> list` and gives `v`'s neighbours (the list is freed; entries outside `0 … n-1` are ignored). `dist[v]` is the number of steps, `-1` if unreached. `f` runs on the caller's stack, so it can read what lies under `n` |

```
“abbaca“⊃-⍙⊐                              ->  ca
“([]{()})“⊃⊖⊘⟦-⊕⟧⍙≢Ṅ                      ->  0
4⍳⊕⟦1*⍃⟧⥮*⍕                               ->  24 12 8 6 
“abcabc“⊃"⋈⍕                              ->  0 3 1 4 2 5 
5⍳3≻⊞⍕                                    ->  0 0 0 0 -1 
7 5⍳⊕%⊞⍕                                  ->  0 1 1 3 2 
5⍳"*3∣⊞ʘ?⍕                                ->  1 2 4 
“211 110 011“⊃ʘW50 48ʘ@⍕                  ->  0 1 2 1 2 0 0 3 4 
3⍳⊕"*13 0⟦&+⟧ʘ>⍕_                         ->  0 1 2 3 1 2 3 4 2 1 2 3 3 
```

- Line 1 removes adjacent equal pairs until none is left (`t x -` is `0` for
  equal). Line 2 is Valid Parentheses: `⊖⊘` maps `( )` to `19 20`, `[ ]` to
  `45 46` and `{ }` to `61 62`, so a closer is its opener plus one, and
  `t x - ⊕` is `0` exactly for a matching pair. The string is valid when
  nothing is left.
- Line 3 is Product of Array Except Self without division: `1*⍃` is the
  exclusive scan (the product of everything before), `⥮` gives it from both
  ends, `*` multiplies the two.
- Line 8 is Rotting Oranges: the minutes are the largest distance (`⊔⍁`),
  and a fresh orange that is never reached makes the smallest one `-1`.
- Line 9 is Coin Change as a shortest path: the vertices are the amounts
  `0 … 12`, and `&+` adds every coin (the list under `n`) to `v`. The answer
  for 12 with coins `1 4 9` is the last entry, `3`.
- **New digraphs:** `ʘ? ‹where›` `ʘ@ ‹gdist›` `ʘ> ‹bfsf›` `ʘ$ ‹last›`
  `ʘ= ‹uf›` `ʘ% ‹chunk›` `ʘ/ ‹dadj›` `ʘ| ‹dwadj›`.
- `‹uunion›` also takes the pair as one list, `u [a b] -> u f`, so a list of
  edges filters straight through it: `⟦ʘu⊖⟧⌿` keeps the edges whose ends were
  already connected.
- **Sorting is linear.** `⍋` and `‹grade›` (so `⍒ ⍖` and everything built on
  them) are an LSD radix sort on `key - min` since W15: the passes cover only
  the bits the keys differ in, 16 bits at a time for long lists and 8 for
  short ones, and under 13 elements it is an insertion sort. It is stable and
  takes any 64-bit keys. 1M random 32-bit ints sort in about 0.09 s over
  reading them (the merge sort took 0.54 s).
- `‹readline›` (`⏎`) now scans the input buffer a chunk at a time instead of
  calling `‹getc›` per byte: a 2 MB line is read in 0.03 s.
- Names that start with `‹_15` are these words' helpers.

### Text lists, `ʀ`, `ℓ` and `ʘ(` (W16)

Four small additions for answers that are text, ranges and lines. The text
mark is described under "Output" ("Text lists"): a list made by `⊃ ṭ ⏎ ℓ ⎕`
or text implicit input prints as text when implicit output prints it.

| word | bytes | stack effect | meaning |
|---|---|---|---|
| `ʀ` | `0x9F` (`\irange`) | `n -> list` | the inclusive range `[0 .. n]`: `⍳` of `n+1` |
| `ℓ` | `B` (`\line`) | `-> list` | the next line of stdin without its `\n`, text-marked: `⏎` with the flag dropped. At end of input, the empty list |
| `ʘ(` | `BD 28` (`‹balanced›`) | `l -> f` | `0` when the brackets `( ) [ ] { }` of the code list `l` are balanced and properly nested (every other byte is ignored), else `-1`. One pass, O(n), with the open brackets on a heap block, so any depth works |

```
3ʀ                       ->  0 1 2 3 
0ʀ∑                      ->  0
“{[()]}x“⊃ʘ(Ṅ            ->  0
“([)]“⊃ʘ(Ṅ               ->  -1
“(“⊃ʘ(ṭ                  ->  false
“a(b)c“⊃ʘ(ṭ              ->  true
“golf“⊃2↑                ->  go
“go“⊃“lf“⊃⧺⌽             ->  flog
```

`ℓ` reads stdin, so it has no example here: `printf 'ab\ncd\n' | ./p` with
`ℓ_ℓ` prints `cd`, and with `ℓℓℓ≢` prints `0` (the third line is past the
end). Valid Parentheses is `ʘ(ṭ` (input `()[]{}` prints `true`), Course
Schedule ends in `ṭ` with no `⊐`, and Counting Bits is `∑ʀ♯€`.

How the mark is kept: bit 40 of the list block's header cell (the cell in
front of the length, which holds the block's capacity; DESIGN.md "Text
mark"). The length and the elements are untouched, so every list word reads
a text list exactly as before.

### Search and except-self adverbs (W16)

Four one-byte prelude words, `0x9B`–`0x9E`, for the shapes three LeetCode
solutions were still writing loops for. `⍥ ⍭ ⍜` are adverbs (S1: `≢⍭` is
`′≢⍭`); `Ḍ` is a plain word. All are `⊡` words, re-entrant, and their
function runs with the caller's stack under its arguments (the threading
contract).

| word | stack effect | meaning |
|---|---|---|
| `⍥` (`0x9B`, `\prune`) | `n ′ok -> perms` | **pruned permutations.** The permutations of `0 … n-1`, each a list, in lexicographic order, whose every non-empty prefix passes `ok` (`ok` takes the prefix, a list, and leaves `0` for pass: zero is true, as for `⌿`). Backtracking: `ok` is called once per candidate prefix and a prefix that fails is never extended. `n < 1` gives one empty permutation, with no call |
| `Ḍ` (`0x9C`, `\distinct`) | `l -> f` | **all distinct.** `0` when no two elements of `l` are equal, else `-1`. Ints compare by value, lists by `≣`. O(n): a one-cell bitmask when the values lie within 32 of the first, else a hash set |
| `⍭` (`0x9D`, `\firstwhere`) | `l ′f -> x` | **first where.** The first element for which `f` leaves a **non-zero** value; `f` is not called on the elements after it. `-1` when there is none (or `l` is empty). Compare `⍷`, which gives the index of the first element whose predicate is `0` |
| `⍜` (`0x9E`, `\exself`) | `l ′f -> l'` | **except self.** `l'[i]` is `f` folded left to right (`f` gets `acc x`, as for `⍁`) over every element of `l` but `l[i]`. Computed in O(n) from the exclusive prefix folds and the exclusive suffix folds, combined with `f`: `3n - 6` calls, so **`f` must be associative** (it need not be commutative: the order is kept). Fewer than two elements: `GOLF: empty reduce`, through `‹throw›` |

```
4⟦"+⍸Ḍ\\-⍸Ḍ|⟧⍥⍕                     ->  [1 3 0 2] [2 0 3 1] 
3⟦_0⟧⍥≢Ṅ                            ->  6
3⟦0⊇2∣⟧⍥⍕                           ->  [0 1 2] [0 2 1] [2 0 1] [2 1 0] 
0⟦_0⟧⍥≢Ṅ                            ->  1
0 3⟦_⊕0⟧⍥≢ṄṄ                        ->  615
5⍳ḌṄ“abca“⊃ḌṄ                       ->  0-1
3⍳1000*"⧺ḌṄ                         ->  -1
3⍳′⍳€"⧺ḌṄ                           ->  -1
6⍳⟦3≻⟧⍭Ṅ                            ->  4
6⍳⟦9≻⟧⍭Ṅ                            ->  -1
0 6⍳⟦\\⊕\\2≡⟧⍭ṄṄ                    ->  23
5⍳⊕*⍜⍕                              ->  120 60 40 30 24 
4⍳+⍜⍕                               ->  6 5 4 3 
4⍳⌈⍜⍕                               ->  3 3 3 2 
“abc“⊃⟦1⍳+⟧€⧺⍜⍕                     ->  [98 99] [97 99] [97 98] 
1⍳*⍜⍕                               ->  GOLF: empty reduce
```

- Line 1 is 4-Queens: `ok` gets the prefix `p` of column numbers, one per
  row; `"+⍸Ḍ` says the `p[i]+i` are all distinct and `\\-⍸Ḍ` the same for
  the `p[i]-i` (the two diagonals); `|` passes only when both do. N-Queens
  II is `∑⟦"+⍸Ḍ\\-⍸Ḍ|⟧⍥≢` (14 bytes; `∑` turns the one-number input into
  `n`). At the bench size `n = 12` it makes 2,915,740 calls of `ok` and
  answers 14200 in about 1.4 s (the bitmask solution takes 0.02 s): the time
  is the two `⍸` lists and the two `Ḍ` of each call.
- Line 5 counts the calls through the stack: 3 + 6 + 6 = 15.
- Line 11 shows `⍭` stopping: `f` ran on 0, 1 and 2 only.
- Line 15 shows the order is kept with a non-commutative `f` (`⧺`).
- Redundant Connection is `⍘⊕ʘ=\\2ʘ%ʘu⍭` (11 bytes): `ʘu` answers `1`, and
  `⍭` stops, at the first edge whose ends were already joined.
- Product of Array Except Self is `*⍜` (2 bytes, implicit input): zeros
  need no special case, and a million values take about 0.14 s.
- **`⍥`'s prefix is one buffer.** `ok` always gets the same list, rewritten
  in place, its length set to the depth: `ok` must not keep it, change it or
  free it (`0+` makes a copy to keep).
- **What `ok` allocates is temporary.** Before each call `⍥` saves the heap
  pointer, the eight free-list heads, the two `‹heapstats›` counts and the
  stack pointer. When `ok` returns with the stack level (its one argument
  replaced by its one result) and every head unchanged, the blocks it took
  from the top of the heap are given back at once, so `"+⍸`'s lists cost no
  memory (`n = 12` would otherwise leave about 800 MB behind). So `ok` must
  not keep a list it built in a variable, a dict or a vector. One it leaves
  on the stack under its result is kept: the stack level then differs, and
  that call gives nothing back. Nor does a call in which `ok` reuses a block
  from a free list or frees one.

### Windows and fixpoints

W12-A5 and W12-A6 add two higher-order words. Both keep the threading
contract above: their function runs with the caller's stack underneath.

| word | stack effect | meaning |
|---|---|---|
| `⊟` | `l n ′f -> l'` | window reduce: `l'[i]` is `f` folded over the window `l[i] … l[i+n-1]` with no seed, `f(…f(l[i], l[i+1])…, l[i+n-1])`, so `≢l'` is `≢l-n+1`. `n = 1` copies `l` without calling `f`. `n > ≢l` (so any `n` on an empty list) gives the empty list. `n < 1` is `GOLF: window size < 1`. A freed `l` is `GOLF: use after free`. The result is a new list and `l` is unchanged |
| `⍣` | `x ′f -> y` | fixpoint (Jelly's `ÐL`): apply `f` until its result `≣` its argument, and leave that last result. `f` runs at least once. If `f` has no fixpoint from `x`, `⍣` never returns |

```
7⍳3′⌈⊟⍕                    ->  2 3 4 5 6
7⍳3′⌊⊟⍕                    ->  0 1 2 3 4
7⍳3′+⊟⍕                    ->  3 6 9 12 15
“31415926“⊃48-3′⌈⊟⍕        ->  4 4 5 9 9 9
5⍳1′+⊟⍕                    ->  0 1 2 3 4
5⍳9′+⊟≢Ṅ                   ->  0
3⍳4+′⍳€2′⧺⊟′∑€⍕            ->  16 25
:f+\\⊕\\;0 5⍳2′f⊟⍕Ṅ        ->  1 3 5 7 4
:d2/;100′d⍣Ṅ               ->  0
:h"≢1≻[^]1↓;5⍳′h⍣⍕         ->  4
:g\\⊕\\2/;0 100′g⍣ṄṄ       ->  08
```

- **`⊟` with `⌈` or `⌊` is O(≢l)**, whatever `n`: when `f` is `′⌈`, `′⌊`,
  `′⩌`, `′⩍`, or a word whose code is exactly that of `⌈` / `⌊` (`:m⌈;`),
  and no element of `l` is a list, `⊟` runs a monotonic deque instead of
  calling `f`. Any other `f` is called `n-1` times per window, so it costs
  O(≢l·n). Sliding-window maximum is `ℤ"1↓\\0⊇′⌈⊟⍕` (11 bytes; see "LeetCode in Golf" in section 4).
- **Threading.** `⊟`'s `f` gets `acc x`, as `⇤`'s does. The counter `f`
  above leaves `c+1` under the running sum, so the `4` printed last is the
  number of calls, `(n-1)·(≢l-n+1)`. `⍣`'s `f` gets just the value, and
  `g` counts its 8 calls (`100 50 25 12 6 3 1 0`, then `0` again).
- **`⍣` frees what it made.** Each intermediate value `⍣` got from `f`
  (never `x`, never the result) is given back with `⌫` once the next value has
  been computed and compared, so a long run holds two lists at a time, not
  all of them. It is kept when it is not a list, when `f` returned that same
  block (`f` may return its argument: that result `≣` itself, so `⍣` stops),
  or when `f`'s result is a list holding it as a direct element. So `f` must
  not `⌫` its argument, keep it in a variable, or nest it deeper than one level
  in its result. An `f` that changes its argument in place and returns it stops
  after one step.
- **`⍣` is O(n²) for rewrite-until-stable.** Each pass is a call of `f` plus
  one `≣`. Jelly's Valid Parentheses (delete every `()` until nothing changes)
  and Islands (flood one ring per pass) take up to n/2 passes over an input of
  size n: O(n²) in the worst case. A stack or a deque is O(n) there.

### Streams

A **stream** (W12-A8) hands out values one at a time, so a pipeline from
stdin to a result runs in constant memory. A stream is a small tagged list
`[step, free, state…]` on the heap. `⍞` (`0xDA`, `\next`) pulls one value:

| glyph | mnemonic | stack effect | meaning |
|---|---|---|---|
| `⍞` | `\next` | `s -> s x 0 \| s 1` | the next value `x` and `0`, or `1` when the stream has ended. The flag is zero-is-true, like `‹readline›`'s. An ended stream keeps answering `1`. `s` stays on the stack either way |

The other stream words have long names:

| word | stack effect | meaning |
|---|---|---|
| `‹sints›` | `-> s` | the integers on stdin, one per pull, read the same way as `‹ints›` (same whitespace, signs, `12ab` is 12, `x` is 0, overflow wraps). It parses straight out of the shared input buffer and leaves the buffer just past the number it returned, so `‹readline›`, `‹getc›` or `‹ints›` can carry on from there, and a pipeline that stops pulling reads no more input |
| `‹slines›` | `-> s` | the lines of stdin, as `‹readline›` returns them (a new code list each time, without the `\n`) |
| `‹sbytes›` | `-> s` | the bytes of stdin, `0`–`255`, as `‹getc›` returns them |
| `‹upto›` | `n -> s` | `0, 1, …, n-1`: a lazy `⍳` |
| `‹nat›` | `-> s` | `0, 1, 2, …` without end (it stops at `2^63-1`) |
| `‹stream›` | `l -> s` | the elements of the list `l`. The stream reads `l` in place and does not own it: keep `l` alive while the stream is in use |
| `‹smap›` | `s ′f -> s'` | `f x` for each `x` |
| `‹sfilter›` | `s ′p -> s'` | the `x` for which `p x` is `0`, like `⌿` |
| `‹sscan›` | `s ′f -> s'` | inclusive scan, like `⍀`: the first value, then `f(acc, x)` for each later one |
| `‹stake›` | `s n -> s'` | the first `n` values. After the `n`th it answers `1` without pulling `s` again, so `‹nat›n‹stake›` ends |
| `‹sdrop›` | `s n -> s'` | all but the first `n` values (skipped on the first pull) |
| `‹swhile›` | `s ′p -> s'` | the values up to the first one for which `p x` is not `0`. That one is dropped and the stream ends |
| `‹senum›` | `s ′f -> s'` | `f(x, i)` with `i` counting from `0`, like `⍸` |
| `‹szip›` | `s1 s2 ′f -> s'` | `f(a, b)` for each pair, until either stream ends |
| `‹swin›` | `s n -> s'` | the sliding windows of `n` values, from the `n`th value on. Each window is the stream's own list, shifted by one cell per value (O(n) a pull). It is valid until the next pull: copy it (`0↓`) to keep it, and do not `⌫` it. `n < 1` is `GOLF: window size` |
| `‹sfold›` | `s init ′f -> x` | fold, like `⇤`: `f(acc, x)` from `init` |
| `‹collect›` | `s -> l` | all the values as a new list |
| `‹sshow›` | `s ->` | print the values as `⍕` prints a list (an inner list as `[a b]`), each followed by a space |
| `‹sfind›` | `s ′p -> x 0 \| 1` | the first `x` for which `p x` is `0`, or `1` if there is none. It stops at the first hit and pulls nothing more |
| `‹sfree›` | `s ->` | free the stream and everything it owns |

```
5‹upto›‹collect›⍕                        ->  0 1 2 3 4
‹nat›′²‹smap›5‹stake›‹sshow›              ->  0 1 4 9 16
:p2∣;10‹upto›′p‹sfilter›‹sshow›           ->  0 2 4 6 8
“31415“⊃48-‹stream›′⌈‹sscan›‹sshow›       ->  3 3 4 4 5
‹nat›3‹sdrop›4‹stake›‹sshow›              ->  3 4 5 6
:p5≺1+;‹nat›′p‹swhile›‹sshow›             ->  0 1 2 3 4
“abc“⊃‹stream›′+‹senum›‹sshow›            ->  97 99 101
‹nat›5‹upto›′*‹szip›‹sshow›               ->  0 1 4 9 16
6‹upto›3‹swin›′∑‹smap›‹sshow›             ->  3 6 9 12
3‹upto›′⍳‹smap›‹sshow›                    ->  [] [0] [0 1]
10‹upto›0′+‹sfold›Ṅ                       ->  45
:p20≻1+;‹nat›′²‹smap›′p‹sfind›ṄṄ          ->  025
:p9≻1+;5‹upto›′p‹sfind›Ṅ                  ->  1
3‹upto›⍞_Ṅ⍞_Ṅ⍞_Ṅ⍞Ṅ‹sfree›                 ->  0121
:c\\⊕\\;0 5‹upto›′c‹smap›‹collect›⍕Ṅ       ->  0 1 2 3 4 5
:g+\\⊕\\;0 4‹upto›0′g‹sfold›ṄṄ             ->  64
‹heapstats›_→b 1000‹upto›9‹swin›′∑‹smap›0′+‹sfold›_‹heapstats›_←b-Ṅ  ->  0
5‹upto›"‹sfree›⍞                          ->  GOLF: use after free
```

On stdin:

```
‹sints›0′+‹sfold›Ṅ                       # printf '1 2 3' | ./sum    prints 6
‹slines›′≢‹smap›‹sshow›                  # the length of every line
:p10-;‹sbytes›′p‹sfilter›‹collect›≢Ṅ     # the number of newlines
:p\\&⌊\\&-;1 62≪‹sints›′p‹smap›0′⌈‹sfold›Ṅ_   # Stock: best x - min so far
```

- **Threading.** The function of `‹smap›`, `‹sfilter›`, `‹sscan›`,
  `‹swhile›`, `‹senum›`, `‹szip›`, `‹sfold›` and `‹sfind›` runs as `€`'s does
  (see "Threading state" above): with the stack of whoever called `⍞` or the
  sink underneath its arguments, so it may read and leave values there.
  Nothing a stream keeps is on the data stack while it runs: `⍞` and the
  sinks park the stream and the accumulator on the spill stack, one cell
  each. In the `c` line the counter under the pipeline ends at 5; in the `g`
  line `‹sfold›`'s function counts its 4 calls in the same way. The Stock
  line keeps the running minimum under the pipeline, and `p` turns each `x`
  into `x - min`.
- **Ownership.** A transformer owns the stream it was made from, and a sink
  owns the stream it is given. The sinks `‹sfold›`, `‹collect›`, `‹sshow›` and
  `‹sfind›` free the whole chain when they finish (`‹sfind›` too, after its
  hit). `‹sfree›` frees a stream you stop pulling by hand, with everything
  it owns: its upstream, recursively (both of `‹szip›`'s), and `‹swin›`'s
  window. `⌫` on a stream frees only its record. `‹stream›` does not own
  its list, and the lists `‹slines›` and the transformers hand out are the
  caller's (free them with `⌫` when done; `‹swin›`'s window is the exception
  above).
- **Constant memory.** A pull allocates nothing (except the list `‹slines›`
  returns and whatever the functions make). `‹sints›′⌊‹sscan›0′+‹sfold›`
  over 100M integers from a pipe keeps `‹heapstats›` within 8.5 KB of where it
  started, the input buffer included, and the process at 13 MB. 1M integers
  take about 70 ms (`‹ints›∑` takes about 55 ms and 16 MB).
- **Errors.** `⍞`, `‹sfree›` and the sinks check the record: a freed stream
  is `GOLF: use after free`, and so is a second `‹sfree›`. A throw inside a
  stream's function unwinds through `‹catch›` like one inside `€`, and the
  parked cells go with it. The stream is then not freed.
- Names that start with `‹_12a8` are these words' helpers.

### Closures

`⊸` (bind, W11-2C) makes a closure **by value**. `x ′f⊸` returns a new
quotation that pushes the `x` it captured and then calls `f`. Use it wherever
a quotation goes: `⍎ € ⇤ ⌿ ⊞`, or `∘` and `⊸` themselves.

| word | stack effect | meaning |
|---|---|---|
| `⊸` | `x ′f -> ′g` | `g` pushes `x`, then calls `f`. `x` is any 64-bit value, a list included. Since `x` lands above `g`'s own argument, `5′-⊸` is "subtract 5" (partial application of the right operand) |

The value is copied when `⊸` runs, so the variable it came from can change
afterwards. A word that reads a variable reads it at call time instead:

```
10→n ←n′+⊸→k 99→n 3⍳←k€⍕         ->  10 11 12
10→k :f←k+; 99→k 3⍳′f€⍕           ->  99 100 101
3⍳5′-⊸€⍕                          ->  -5 -4 -3
3⍳′⧺⊸→c 2⍳←c⍎⍕                    ->  0 1 0 1 2
:d⊗;3⍳10′+⊸′d∘€⍕                  ->  20 22 24
3 4′+⊸⊸⍎Ṅ                         ->  7
```

`∘` and `⊸` build **closure records**, not code (W13-H). A closure is an
ordinary 3-cell heap block holding the captured values and its kind:
`′f′g∘` is `[f g ‹_13h_cmp›]`, `x′f⊸` is `[f x ‹_13h_bnd›]`, and the quotation
is the block's address (an int, not a list, to `T` and the list words). `⍎`
tells the two kinds of function apart with one compare: every code address
(a word, a `′`-wrapped atom, a `⟦ ⟧` block) lies below the heap at `0x600000`,
so a value at or above it is a record, and `⍎` calls its kind word with the
record on the stack. Everything that calls a function value (`€ ⇤ ⌿ ⍀ ⍁ ⍸ ⊞
⊟ ⍣ ⇉ ⑂ ‹catch› ‹memo›`, streams) does it through `⍎`, so all of them take
closures. The heap itself is data only: since W13-H it is mapped
read-write, not executable (W12-O2 had made it RWX so that `∘` and `⊸` could
write machine-code thunks there).

Since W12-O2 there is no limit on how many closures a program makes, and `⌫`
gives one back: a closure costs one 40-byte block in `‹heapstats›` (a thunk
was 72), and freeing one twice is `GOLF: double free`. Calling a closure
after it has been freed is `GOLF: use after free` (catchable; before W13-H it
died of SIGSEGV). Not caught, as for lists: a stale copy of a closure whose
block has since been handed out again runs, or misreads, the new owner. A
quotation built from another one (`′f′g∘′h∘`, `x′f⊸⊸`) only points at the
inner one, so free the outer before the inner, and only when neither is
used again.

```
:f′⊕′⊗∘"⌫⌫;′f‹catch›⊐                          ->  double free
:g3′+⊸"⌫4\\⍎;′g‹catch›⊐                        ->  use after free
‹heapstats›→b_ 3′+⊸"4\\⍎Ṅ⌫ ‹heapstats›←b-Ṅ_       ->  70
‹heapstats›_→n 0→i{′⊕′⊗∘⌫←i1+"→i100000<1+}‹heapstats›_←n-Ṅ  ->  0
```

The third example prints `7` and then `0`: the closure was freed, so the
bytes in use are back where they were. The fourth makes and frees 100,000
compositions.

### Comparisons, divisions and bit atoms on lists (W16)

`≡ ≺ ≻` (compare), `/ % ÷ ∣ ⌹` (divide) and `♯ ⊣ ⊢ ⊥` (bits) now work on
lists, the way `+ - *` and `± ⊕` do. A binary one maps elementwise and
broadcasts a scalar: list with int, int with list, list with list (to the
shorter length), and an element that is itself a list maps again, to any
depth. A unary one maps over every element, to any depth. The result is a new
list; the operands are not changed.

```
5⍳2/⍕          ->  0 0 1 1 2 
5⍳3≡⍕          ->  0 0 0 -1 0 
1 5⍳≺⍕         ->  0 0 -1 -1 -1 
5⍳2∣0≡⍕        ->  -1 0 -1 0 -1 
3⍳′⍳€2≻⍕       ->  [] [0] [0 0] 
5⍳♯⍕           ->  0 1 1 2 1 
7 2⌹Ṅ          ->  4
0 7-2⌹Ṅ        ->  -3
5⍳3⌹⍕          ->  0 1 1 1 2 
5⍳0÷⍕          ->  GOLF: divide by zero
```

**`⌹` (`\cdiv`, 0x97) is ceiling division**, `a b -> ⌈a/b⌉`, signed, rounding
toward +infinity for every sign combination (`7 2⌹` is 4, `-7 2⌹` is -3,
`7 -2⌹` is -3, `-7 -2⌹` is 4). It is checked like `÷`: a zero divisor prints
`GOLF: divide by zero` to fd 2 and exits 1 (or raises it inside a
`‹catch›`), and `INT64_MIN -1⌹` is `INT64_MIN`, as `÷` gives. The usual
`a+b-1 b÷` spelling is wrong for negative operands and can overflow; `⌹`
is neither. Koko Eating Bananas is `⍘&Ṁ1\\⟦→k&←k⌹∑&≻⟧ʘh`: `←k⌹` divides
every pile by `k`, rounding up.

What changed for code that relied on the old meaning:

- **`≡` on two lists compares elements now**, not addresses: `l l≡` is a
  list of `-1`s. Write `﹣1﹤` for "is this the same cell" (`l m﹣1﹤`), or
  `≣` for structural equality (`≣` is unchanged). `≺ ≻` likewise; their raw
  signed spellings are `&&﹤==63≫` and `&&»==63≫`, and `63≫` is `0≺`.
- `x 0≡` on a list gives a list of flags, so a "is it zero" test on a value
  that may be a list is `1﹤` (`x <u 1`).
- `Ṅ` of a list still prints the tagged word as a number; the prelude spells
  its own compares and divisions so that nothing it does changes on a list.

**Cost.** On integers each of these ops pays one compare-and-branch on the
top byte of each operand (`cmp byte [rsp+7],0x7F`, then `[rsp+15]` for the
second): in a 300M-iteration loop (`5 300000000{"7≡_⊖"1﹤}`, best of 5 on
a shared machine), about +0.1 to +0.5 ns per op (`≡` 0.51 → 0.67 s, `≺`
0.55 → 0.63, `♯` 0.45 → 0.47; `/ ∣` within noise of the `div` itself).
Only a value whose top byte is `0x7F` reaches the hook, which maps only a
tagged value whose address is in the list heap, so `INT64_MAX` and the other
large integers stay numbers. Without the prelude (`golfc -n`, the compiler
itself) the hook cells are zero and the atoms are raw. Each use is 29 bytes
of code longer (22 for the unary ones). On a list the map calls the atom
once per element (`5⍳3⌹` calls `⌹`'s thunk five times), so it costs a few
ns per element.

### Checked arithmetic

The bare `+ - *` (and `﹢ ﹣ ﹡`) wrap at 64 bits, silently. The checked words
(W11-3C) are Rust's `checked_add` / `checked_sub` / `checked_mul` turned into
errors: the exact signed result when it fits in 64 bits, otherwise
`GOLF: integer overflow` through `‹throw›` (exit 1; `′f‹catch›` catches it and
returns the message, like any other error: `:‹f›9223372036854775807 1‹cadd›;′‹f›‹catch›⊐`
prints `integer overflow` and the program goes on).

| word | stack effect | meaning |
|---|---|---|
| `‹cadd›` | `a b -> a+b` | signed add; overflow (`INT64_MAX 1`, `INT64_MIN -1`, …) throws `integer overflow` |
| `‹csub›` | `a b -> a-b` | signed subtract; overflow (`INT64_MIN 1`, `0 INT64_MIN`, …) throws `integer overflow` |
| `‹cmul›` | `a b -> a*b` | signed multiply; overflow (`-1 INT64_MIN`, `3037000500 3037000500`, …) throws `integer overflow`; `0` times anything is `0` |

They are **scalar only**: no shape test, no broadcasting. They work through
the raw atoms, so a number whose top 16 bits are `0x7FFF` (which the bare ops
would take for a list, see Known limits in `DESIGN.md`) is just a number here,
`INT64_MAX` included — and a list passed to them is likewise just its tagged
64-bit address, never an error. Map them over a list with `€` or `⊞`.
`INT64_MIN` is `1 63≪`; a negative is `n±`.

```
3 4‹cadd›Ṅ                                ->  7
1 63≪ 1‹cadd›Ṅ                            ->  -9223372036854775807
3 10‹csub›Ṅ                               ->  -7
3037000499"‹cmul›Ṅ                        ->  9223372030926249001
0 1 63≪‹cmul›Ṅ                            ->  0
9223372036854775807⊕Ṅ                     ->  -9223372036854775808
9223372036854775807 1‹cadd›Ṅ              ->  GOLF: integer overflow
1± 1 63≪‹cmul›Ṅ                           ->  GOLF: integer overflow
```

The last two exit with status 1 (the message is on stderr). The sixth shows
the bare increment wrapping. Overflow is found from the wrapped result `r`:
for `‹cadd›` when `(a^r)&(b^r)` is negative, for `‹csub›` when `(a^b)&(a^r)`
is, and for `‹cmul›` when the high 64 bits of the exact 128-bit product
(computed from 32-bit halves) are not `r`'s sign, `r≫63`. Through W15
`‹cmul›` tested `r÷a ≠ b`; W16 made `÷` map over lists, so the test changed
to keep these words scalar.

### LeetCode library: search, counting, lists, math, text

W13-D adds the words LeetCode solutions keep rewriting: binary search,
grouping and counting, set operations on lists, early-exit predicates,
prefix sums and difference arrays, number theory, and character classes.
They are long names, and the eighteen most useful also have a two-byte
**digraph** `ʘB` (W13-S6: `ʘ` then one byte compiles as a call to
`‹_dgHH›`, HH the byte in hex).

The house rules hold throughout:

- **A flag is zero-is-true**, like `∊`, `‹has›` and `⌿`'s predicate: `0` is
  true and `1` is false. So `‹isdigit›` is a predicate for `⌿`, `‹countif›`
  and `‹any›` as it is, and `‹tf›` prints a flag as `true`/`false`. A
  comparison `≡ ≺ ≻` gives `-1` for true: add `1+` to get a flag, or use `±`
  to turn its `-1` into `1` (the opposite flag).
- **Higher-order words keep the threading contract**: the function runs with
  the caller's stack under its argument and must leave exactly one result.
  The words keep their own state in `⊡` locals, so they nest in each other
  and in `€ ⇤ ⌿ ⊞` freely.
- Every list result is a **new** list, and no word writes its input. A freed
  list is `GOLF: use after free`. Elements compare as `⍋` compares them
  (signed, on the raw cell), except in the set words, which compare as dict
  keys (`≣`).

**Binary search.** O(log n).

| word | digraph | stack effect | meaning |
|---|---|---|---|
| `‹bisect›` | `ʘb` | `l x -> i` | lower bound: the first `i` with `l[i] >= x`, or `≢l`. `l` must be sorted ascending. With a list `xs`, every lower bound at once (W20, "Algorithms instead of brute force") |
| `‹bisectr›` | | `l x -> i` | upper bound: the first `i` with `l[i] > x`, or `≢l` |
| `‹bsearch›` | `ʘh` | `lo hi ′p -> v` | binary search on the answer: the first `v` in `[lo, hi)` for which `p v` is `0` (true), assuming `p` is false up to some point and true from there on; `hi` if it never holds. `p` runs about log2(hi-lo) times |

**Counting and sets.**

| word | digraph | stack effect | meaning |
|---|---|---|---|
| `‹groupby›` | `ʘj` | `l ′k -> d` | a dict from each key `k x` to the list of the `x` with that key, in their order. `‹keys›` gives the keys in order of first appearance |
| `‹append›` | | `d k x -> d` | push `x` on the list that key `k` holds; a missing key gets the one-element list `[x]`. One lookup unless the list has to grow |
| `‹mostcommon›` | `ʘk` | `l k -> l'` | the `k` most frequent values, most frequent first; **ties in order of first appearance** in `l`. `k` is clamped to `0` … the number of distinct values. O(n + u log u) for u distinct values |
| `‹union›` | `ʘ3` | `a b -> l` | every value of `a` or `b` once: `a`'s in their first-appearance order, then `b`'s new ones |
| `‹inter›` | `ʘi` | `a b -> l` | the values of `a` that are in `b`, once each, in `a`'s order |
| `‹diff›` | | `a b -> l` | the values of `a` that are not in `b`, once each, in `a`'s order |

The set words use a hash set, so they take expected time linear in the two
lengths.

**List utilities.**

| word | digraph | stack effect | meaning |
|---|---|---|---|
| `‹argmax›` | `ʘm` | `l -> i` | the index of the first largest element; `-1` for the empty list |
| `‹argmin›` | `ʘ0` | `l -> i` | the index of the first smallest element; `-1` for the empty list |
| `‹any›` | `ʘa` | `l ′p -> f` | `0` if `p x` is `0` for some `x`, else `1`. Stops at the first hit |
| `‹all›` | `ʘe` | `l ′p -> f` | `0` if `p x` is `0` for every `x` (so `0` for the empty list), else `1`. Stops at the first miss |
| `‹countif›` | `ʘc` | `l ′p -> n` | how many `x` have `p x` = `0` |
| `‹takewhile›` | | `l ′p -> l'` | the longest prefix of `l` whose every `x` has `p x` = `0` |
| `‹dropwhile›` | | `l ′p -> l'` | what is left after that prefix |
| `‹chunk›` | | `l n -> ls` | `l` cut into pieces of `n`; the last piece may be shorter. `n < 1` is `GOLF: chunk size < 1` |
| `‹prefix›` | | `l -> p` | prefix sums, one longer than `l`: `p[0] = 0`, `p[i+1] = p[i] + l[i]` |
| `‹rangesum›` | | `p i j -> s` | `p[j] - p[i]`: for `p = l‹prefix›`, the sum of `l[i] … l[j-1]` in O(1). `i` and `j` are checked like `⊇` |
| `‹diffapply›` | | `n ups -> l` | `n` zeros, after each update `[i j v]` of `ups` adds `v` to `l[i] … l[j-1]` (half-open; `i` and `j` are clamped to `0 … n`). A difference array: O(n + number of updates). For an inclusive `[i, j]`, pass `j+1` |
| `‹lexcmp›` | | `a b -> c` | `-1`, `0` or `1` as `a` sorts before, equal to, or after `b`: element by element, and a proper prefix first |

`‹any›`, `‹all›`, `‹takewhile›` and `‹dropwhile›` call `p` in order and only
as far as they need to.

**Math.**

| word | digraph | stack effect | meaning |
|---|---|---|---|
| `‹gcd›` | `ʘg` | `a b -> g` | the greatest common divisor, never negative; `gcd(0, 0)` is `0` |
| `‹lcm›` | `ʘl` | `a b -> m` | the least common multiple, never negative; `0` when `a` or `b` is `0` |
| `‹abs›` | `ʘ1` | `x -> y` | the absolute value; on a list, a new list of them (nested lists too) |
| `‹sign›` | | `x -> y` | `-1`, `0` or `1`; on a list, elementwise like `‹abs›` |
| `‹powmod›` | | `b e m -> r` | `b^e mod m`, in `0 … m-1`. `b` may be negative; `e <= 0` gives `1 mod m`. `m` must be at least 1 (`0` is `GOLF: divide by zero`). Below `m = 2^32` each step is one multiply; above, an overflow-free shift-and-add mulmod (slower, still exact) |
| `‹isqrt›` | | `n -> r` | `floor(sqrt n)`, exact for every non-negative int. A negative `n` is `GOLF: isqrt of negative` |
| `‹divmod›` | `ʘd` | `a b -> q r` | **floor** division, as Python's `divmod`: `a = q*b + r` with `r` of `b`'s sign (`÷` and `∣` truncate toward zero). `b = 0` is `GOLF: divide by zero` |
| `‹sieve›` | | `n -> ps` | the primes below `n`, ascending: a sieve of Eratosthenes, one byte per number |

**Text.** These work on code lists (see "Text" above) and on single codes.

| word | digraph | stack effect | meaning |
|---|---|---|---|
| `‹isdigit›` | `ʘ2` | `c -> f` | `0` for `0`–`9`, else `1` |
| `‹isalpha›` | | `c -> f` | `0` for an ASCII letter |
| `‹isalnum›` | | `c -> f` | `0` for a letter or a digit |
| `‹isspace›` | | `c -> f` | `0` for tab, `\n`, `\v`, `\f`, `\r` and space |
| `‹isupper›` `‹islower›` | | `c -> f` | `0` for `A`–`Z` / `a`–`z` |
| `‹upper›` `‹lower›` | | `c -> c'` | ASCII case mapping; every other code is unchanged |
| `‹find›` | `ʘf` | `h n -> i` | the first index at which the list `n` occurs in `h`, `-1` if nowhere; the empty `n` is found at `0`. Knuth-Morris-Pratt, so linear in both lengths whatever the input. Elements compare with `≡` |
| `‹ispal›` | `ʘ4` | `l -> f` | `0` if `l` reads the same backwards, else `1` |

The class and case words take an int or a list: on a list they give a new
list, one result per element (nested lists too), so `“a1“⊃‹isdigit›` is
`1 0`. They are ASCII only.

```
5⍳2*3‹bisect›Ṅ                                   ->  2
5⍳2*4‹bisectr›Ṅ                                  ->  3
:p²50≺±;0 100′p‹bsearch›Ṅ                        ->  8
:k3∣;7⍳′k‹groupby›"‹keys›⍕‹vals›⍕                ->  0 1 2 [0 3 6] [1 4] [2 5]
Ḋ"1 5‹append›"1 6‹append›"2 7‹append›‹vals›⍕     ->  [5 6] [7]
“mississippi“⊃2‹mostcommon›⊐                      ->  is
“abcab“⊃“bcd“⊃‹union›⊐                            ->  abcd
“abcab“⊃“bcd“⊃‹inter›⊐                            ->  bc
“abcab“⊃“bcd“⊃‹diff›⊐                             ->  a
“31415926“⊃"‹argmax›Ṅ‹argmin›Ṅ                    ->  51
0⍳‹argmax›Ṅ                                      ->  -1
:e2∣;5⍳"′e‹any›Ṅ"′e‹all›Ṅ′e‹countif›Ṅ            ->  013
:e2∣;0⍳"′e‹any›Ṅ′e‹all›Ṅ                         ->  10
“123ab“⊃′‹isdigit›‹takewhile›⊐                   ->  123
“  hi“⊃′‹isspace›‹dropwhile›⊐                    ->  hi
:c\\⊕\\2∣;0 6⍳′c‹any›ṄṄ                          ->  01
7⍳3‹chunk›⍕                                      ->  [0 1 2] [3 4 5] [6]
5⍳1+‹prefix›"⍕1 4‹rangesum›Ṅ                     ->  0 1 3 6 10 15 9
:u‹words›′‹num›€;5Ṿ“0 2 10“⊃u⍆“1 9 5“⊃u⍆‹diffapply›⍕  ->  10 15 5 5 5
“abc“⊃“abd“⊃‹lexcmp›Ṅ“ab“⊃“a“⊃‹lexcmp›Ṅ            ->  -11
12 18‹gcd›Ṅ 4 6‹lcm›Ṅ                             ->  612
5⍳2-"‹abs›⍕‹sign›⍕                                ->  2 1 0 1 2 -1 -1 0 1 1
3 200 1000000007‹powmod›Ṅ                        ->  136318165
99‹isqrt›Ṅ 1 62≪‹isqrt›Ṅ                         ->  92147483648
0 7- 2‹divmod›ṄṄ                                 ->  1-4
30‹sieve›⍕                                       ->  2 3 5 7 11 13 17 19 23 29
“a1 B“⊃‹isdigit›⍕                                ->  1 0 1 1
“Hi 5“⊃"‹upper›⊐‹lower›⊐                          ->  HI 5hi 5
“hello world“⊃“wor“⊃‹find›Ṅ“abc“⊃“x“⊃‹find›Ṅ        ->  6-1
“A man, a plan, a canal: Panama“⊃′‹isalnum›⌿‹lower›‹ispal›‹tf›⊐  ->  true
5⍳0‹chunk›                                       ->  GOLF: chunk size < 1
0 1-‹isqrt›                                      ->  GOLF: isqrt of negative
```

Notes on the examples. `p` in the `‹bsearch›` line is "x² is not below 50"
(`≺` gives `-1` for below, and `±` makes that `1`, false), so the answer is
8. The `‹any›` line counts its calls in the `0` left under the list: it
stops after the first element. `‹divmod›` leaves `q r`, so `ṄṄ` prints `r`
first. The last line is LeetCode 125, Valid Palindrome. The two `GOLF:`
lines print on stderr and exit 1; under `‹catch›` they give back the
message. The digraph is the same call in two bytes: `ʘg` is `‹gcd›`, and
`′ʘ2` quotes `‹isdigit›` (through its alias `‹_dg32›`).

**Speed** (1M random ints or 2M chars on stdin, best of 3, reading the
input included): `ℤ′e‹countif›` 0.057 s against `ℤ′e⌿≢` 0.060 s;
`ℤ10‹mostcommon›` 0.17 s; `‹union›`, `‹inter›` and `‹diff›` of two 1M
lists 0.15–0.21 s (`‹unique›` of one is 0.13 s); `‹groupby›` 0.11 s;
`‹prefix›` 0.06 s; 1M `‹bisect›` queries on a sorted 1M list 0.3 s on top of
the sort; `‹find›` over 2M chars 0.05 s; `10000000‹sieve›` 0.14 s; 1M
`‹powmod›` calls with a 30-bit modulus 0.26 s; 1M `‹isqrt›` 0.07 s.

Names that start with `‹_13d_` are these words' helpers, and the `‹_dgHH›`
are the digraph names (REGISTRY.md, "Digraph page").
### LeetCode library: graphs, grids, DP, heaps, combinatorics

W13-E adds the standard pieces of interview problems as long-named prelude
words, so a solution names the algorithm instead of spelling it out. All of
them are linear or n log n, and none of them recurses: a depth-first walk
uses an explicit stack. The higher-order ones (`‹gcomps› ‹memo› ‹table1›
‹table2› ‹times›`) keep the threading contract (see "Threading state"
above): their function runs with the caller's stack under its arguments.
Every word keeps its loop state in its own `⊡` frame, so they nest in each
other and in `€ ⇤ ⌿` freely. They use no scratch cells.

**Graphs.** An adjacency list is a list of `n` lists: row `u` holds `u`'s
neighbours in edge order. Vertices are `0 … n-1`; any other is
`GOLF: vertex out of range`.

| word | stack effect | meaning |
|---|---|---|
| `‹adj›` | `n edges -> adj` | undirected adjacency list. `edges` is a flat list `u0 v0 u1 v1 …` or a list of pairs `[u v]`; each edge goes in both rows |
| `‹dadj›` | `n edges -> adj` | the same, directed: `u -> v` only |
| `‹wadj›` | `n edges -> adj` | weighted, undirected: `edges` is flat `u v w …` or a list of triples `[u v w]`; row `u` is flat `v w v w …` |
| `‹dwadj›` | `n edges -> adj` | weighted, directed |
| `‹bfs›` | `adj s -> dist` | hop count from `s` to each vertex, `-1` where unreachable. O(V+E) |
| `‹comps›` | `adj -> labels` | connected-component label of each vertex of an undirected list: `0` for vertex 0's component, then `1`, `2` … in order of first vertex, so the count is the largest label + 1 |
| `‹toposort›` | `adj -> order 0 \| 1` | Kahn's topological order of a directed list (ties in index order), and `0`; just `1` when there is a cycle, as `⍞` signals its end, so `‹toposort›[⍕]` prints an order or nothing |
| `‹dijkstra›` | `wadj s -> dist` | shortest distances from `s` over a weighted list (weights `>= 0`), `-1` where unreachable. Lazy Dijkstra on `‹pq›`, O(E log E); a distance must stay below `2^(63-b)` with `2^b >= n` |

**Grids.** A grid is a list of rows, each a list. A neighbour is a list
`[r c]`.

| word | stack effect | meaning |
|---|---|---|
| `‹gget›` | `g r c -> x` | `g[r][c]`, checked as `⊇` is |
| `‹gset›` | `g r c v -> g` | `g[r][c] = v` in place, checked as `⍈` is |
| `‹nbrs4›` | `g r c -> l` | the in-bounds neighbours up, left, right, down, as `[r c]` pairs |
| `‹nbrs8›` | `g r c -> l` | the same with the diagonals: the 3×3 block in row-major order, the centre left out |
| `‹gcomps›` | `g ′p -> k` | the number of 4-connected components of the cells `x` with `p x = 0` (zero-is-true, like `⌿`): Number of Islands. `p` runs once a cell. The grid is read as `≢g` rows of `≢g[0]` columns. O(cells): the marks sit in a block with a pre-marked border, so the flood fill tests no bounds |
| `‹transpose›` | `g -> g'` | rows become columns (every row at least `≢g[0]` long) |
| `‹rot90›` | `g -> g'` | a quarter turn clockwise |

**Union-find.** `‹uf›` is a list of `n+1` cells (parents, `-size` at a
root, and the set count last).

| word | stack effect | meaning |
|---|---|---|
| `‹uf›` | `n -> u` | `n` singletons |
| `‹ufind›` | `u x -> root` | the root of `x`, compressing the path |
| `‹uunion›` | `u a b -> u f` | merge the sets of `a` and `b` (union by size); `f` is `0` when they were apart and are now one, `1` when they already were. Since W15 the pair may be one list: `u [a b] -> u f` |
| `‹ucount›` | `u -> k` | the number of sets |

**Dynamic programming.**

| word | stack effect | meaning |
|---|---|---|
| `‹memo›` | `′f -> ′g` | `g x` is `f x`, computed once for each distinct `x` (an int or a list, compared as dict keys are) and looked up afterwards. To recurse through the cache, `f` calls a word that runs `g`: store `′g` in a variable and define `:‹fib›←‹F›⍎;` (the example below). A list key is kept by reference: do not change or `⌫` it |
| `‹table1›` | `n ′step -> t` | `t[i] = step(t, i)` for `i = 0 … n-1`; `step` sees `t` with `≢t = i`, so `‹last›` is `t[i-1]`. It must not `⍆` or `⌫` `t` |
| `‹table2›` | `r c ′step -> g` | `g[i][j] = step(g, i, j)`, row by row: rows `0 … i-1` are whole and row `i` has `j` entries |
| `‹times›` | `x n ′f -> y` | `f` applied `n` times |

**Heaps.** These build on the min-priority queue of "Priority queues".

| word | stack effect | meaning |
|---|---|---|
| `‹heapify›` | `l -> q` | a new `‹pq›` holding `l`'s elements, built in O(n); `‹pqpop›` and the rest work on it |
| `‹nsmallest›` | `l k -> l'` | the `k` smallest, ascending (`k` clamped to `0 … ≢l`), O(n + k log n) |
| `‹nlargest›` | `l k -> l'` | the `k` largest, descending |
| `‹pq2push›` | `q p x -> q` | push payload `x` (anything, a list too) with signed priority `p` onto a `‹pq›` used for pairs. Keep the returned `q`, as with `‹pqpush›`. `≢q` is twice the size |
| `‹pq2pop›` | `q -> q p x` | the pair with the smallest priority. Empty: `GOLF: pop from empty` |

**Monotonic stack.** `l -> idx`: for each `i`, the index of the nearest
element after (next) or before (prev) `i` that is strictly greater or
smaller, signed, or `-1`. O(n).

| word | finds |
|---|---|
| `‹nextgreater›` | the next strictly greater element (Daily Temperatures is its distance) |
| `‹nextsmaller›` | the next strictly smaller one |
| `‹prevgreater›` | the previous strictly greater one |
| `‹prevsmaller›` | the previous strictly smaller one |

**Combinatorics.** These are streams (see "Streams"): `⍞` pulls one value at
a time, so memory stays flat however many there are. Each value is a new
list that belongs to the caller (`⌫` it once used); `‹collect›` gathers
them all. The streams read their input lists in place and do not own them.

| word | stack effect | meaning |
|---|---|---|
| `‹perms›` | `l -> s` | the `≢l!` orderings, as Python's `itertools.permutations`: lexicographic by position, equal elements not merged |
| `‹combs›` | `l k -> s` | the `k`-element combinations in `itertools` order (none for `k < 0` or `k > ≢l`, one empty list for `k = 0`) |
| `‹subsets›` | `l -> s` | all `2^≢l` subsets; the `i`-th holds `l[j]` for each set bit `j` of `i`. At most 62 elements |
| `‹cartesian›` | `l1 l2 -> s` | the pairs `[a b]`, `a` in the outer loop |
| `‹nextperm›` | `l -> l f` | `l` rearranged in place into its next lexicographic permutation and `0`; after the last one, `l` sorted ascending and `1` (C++'s `next_permutation`). From a `⍋`-sorted list it walks the distinct permutations |

```
5Ṿ0⍆1⍆1⍆2⍆3⍆4⍆‹adj›⍕                       ->  [1] [0 2] [1] [4] [3]
4Ṿ0⍆1⍆1⍆2⍆0⍆2⍆2⍆3⍆‹adj›0‹bfs›⍕             ->  0 1 1 2
5Ṿ0⍆1⍆3⍆4⍆‹adj›‹comps›⍕                     ->  0 0 1 2 2
3Ṿ2⍆0⍆0⍆1⍆‹dadj›‹toposort›[⍕]               ->  2 0 1
2Ṿ0⍆1⍆1⍆0⍆‹dadj›‹toposort›Ṅ                 ->  1
3Ṿ0⍆1⍆4⍆1⍆2⍆1⍆0⍆2⍆9⍆‹wadj›0‹dijkstra›⍕       ->  0 4 5
:p49-;“110;010;001“⊃59‹split›′p‹gcomps›Ṅ     ->  2
:j⊐32)0;“ab;cd“⊃59‹split›‹rot90›′j€_          ->  ca db
“abc;def“⊃59‹split›‹transpose›⍕              ->  [97 100] [98 101] [99 102]
3⍳′⍳€"2 1 7‹gset›⍕"2 1‹gget›Ṅ_                ->  [] [0] [0 7] 7
⊡s⇒j⇒i_⇐i3*⇐j+;3 3′s‹table2›"⍕"0 0‹nbrs4›⍕1 1‹nbrs8›≢Ṅ  ->  [0 1 2] [3 4 5] [6 7 8] [0 1] [1 0] 8
5‹uf›0 1‹uunion›Ṅ1 0‹uunion›Ṅ3 4‹uunion›_"‹ucount›Ṅ4‹ufind›Ṅ  ->  0133
:‹f›"2≺["1-‹fib›\\2-‹fib›+⋄];′‹f›‹memo›→‹F›:‹fib›←‹F›⍎;90‹fib›Ṅ  ->  2880067194370816120
:s"[__1⋄\\‹last›*];6′s‹table1›⍕               ->  1 1 2 6 24 120
1 10′⊗‹times›Ṅ                               ->  1024
Ṿ5⍆1⍆4⍆2⍆3⍆"2‹nsmallest›⍕"2‹nlargest›⍕‹heapify›‹pqpop›Ṅ⌫  ->  1 2 5 4 1
‹pq›2“b“⊃‹pq2push›1“a“⊃‹pq2push›‹pq2pop›⊐Ṅ‹pq2pop›⊐Ṅ⌫  ->  a1b2
Ṿ2⍆1⍆5⍆3⍆"‹nextgreater›⍕‹prevsmaller›⍕        ->  2 2 -1 -1 -1 -1 1 1
3⍳‹perms›‹sshow›                             ->  [0 1 2] [0 2 1] [1 0 2] [1 2 0] [2 0 1] [2 1 0]
4⍳2‹combs›‹sshow›                            ->  [0 1] [0 2] [0 3] [1 2] [1 3] [2 3]
3⍳‹subsets›‹sshow›                           ->  [] [0] [1] [0 1] [2] [0 2] [1 2] [0 1 2]
2⍳3⍳‹cartesian›‹sshow›                       ->  [0 0] [0 1] [0 2] [1 0] [1 1] [1 2]
:f⌫1+;8⍳‹perms›0′f‹sfold›Ṅ                   ->  40320
0→c Ṿ1⍆1⍆2⍆{⇡c‹nextperm›}⍕←cṄ                 ->  1 1 2 3
3‹uf›5‹ufind›                                ->  GOLF: vertex out of range
```

- The `‹fib›` line is the memo pattern: `‹f›` calls `‹fib›` (a forward
  reference), `‹fib›` runs the cached `′g` kept in `‹F›`, so each
  `fib(k)` is computed once and 90 takes 91 calls of `‹f›`.
- In the `‹sfold›` line `f` frees each permutation as it counts it, so the
  8! lists never coexist. The `‹nextperm›` line counts 3 calls: two
  permutations follow `1 1 2`, then the third call wraps round to it.
- The error goes to stderr with exit status 1, as `‹throw›` does.
- **Digraphs** (W13 `ʘ`, the second byte's hex in `‹_dgHH›`): `ʘn ‹nextgreater›`
  `ʘo ‹toposort›` `ʘp ‹perms›` `ʘq ‹bfs›` `ʘr ‹rot90›` `ʘs ‹subsets›`
  `ʘt ‹table1›` `ʘu ‹uunion›` `ʘv ‹ufind›` `ʘw ‹dijkstra›` `ʘx ‹cartesian›`
  `ʘy ‹memo›` `ʘz ‹transpose›` `ʘ5 ‹nbrs4›` `ʘ6 ‹adj›` `ʘ7 ‹gcomps›`
  `ʘ8 ‹nbrs8›` `ʘ9 ‹combs›`. Number of Islands is `:p49-;⎕10‹split›′pʘ7Ṅ`
  (21 bytes, 27 with `‹gcomps›` spelled out), and runs the 1000 × 1000
  benchmark grid in 0.06 s. `bench/leetcode/golf/islands.golfj` is `⎕ʘW′⊣ʘ7`,
  7 bytes: `‹words›` for the rows, and the atom `⊣` (trailing zeros, `0` for
  the odd code of `1`) as the predicate.
- Speed (1M-edge random graph, 200k vertices, input included): `‹adj›` then
  `‹bfs›` 0.39 s, `‹wadj›` then `‹dijkstra›` 1.1 s, 1M `‹uunion›`s 0.19 s,
  `‹heapify›` of 1M ints 0.03 s over reading them, all 10! `‹perms›`
  0.52 s. Names that start with `‹_13e` are these words' helpers.

### Processes (W14-B)

The process words run other programs, the way a shell script or Python's
`subprocess` does. An **argv** is a list of code lists, program first:
`“ls -l“⊃32‹split›` is one, and so is `‹args›`. A program name with no `/`
is looked up on `$PATH`, as `execvp` does. The child gets this process's
environment. A **status** is the exit code `0`–`255`, or minus the signal
number when a signal killed the child (`-9` for SIGKILL), as in Python's
`returncode`.

| word | stack effect | meaning |
|---|---|---|
| `‹run›` | `argv -> status` | run the program with this process's stdin, stdout and stderr, and wait for it |
| `‹capture›` | `argv input -> out err status` | run it with `input` on its stdin, and collect its stdout and stderr as code lists. `input` is a code list, or `0` for `/dev/null`. One `poll(2)` loop feeds the input and drains both outputs, so no size of either deadlocks. A child that exits without reading all its input is not an error |
| `‹capturet›` | `argv input ms -> out err status` | `‹capture›` with a time limit. When `ms` milliseconds pass, the child gets SIGKILL and the status is **`-256`**, with whatever output arrived. A negative `ms` means no limit |
| `‹spawn›` | `argv io -> pid` | start the program and return at once. `io` is `0` to inherit fds 0, 1 and 2, or a 3-element list `[in out err]` of fds, where `-1` inherits that one |
| `‹wait›` | `pid -> status` | wait for a child to end |
| `‹waitr›` | `pid -> status kb` | the same, plus the child's peak resident set size in KB (`wait4`'s `ru_maxrss`) |
| `‹exec›` | `argv ->` | replace this process with the program. Buffered output is flushed first. Returns only by throwing |
| `‹pipe›` | `-> rfd wfd` | a new pipe, both ends close-on-exec. Pass an end to `‹spawn›` in `io`; `‹fread›`, `‹fwrite›` and `‹close›` work on it |
| `‹kill›` | `pid sig ->` | send signal `sig` to `pid` |
| `‹signame›` | `n -> list` | the signal's name, `SIGHUP` … `SIGSYS` for 1–31 (Python's `signal.Signals` names); any other `n` is `signal n` |

```
“printf hi“⊃32‹split›‹run›Ṅ                        ->  hi0
“false“⊃32‹split›‹run›Ṅ                            ->  1
“tr a-z A-Z“⊃32‹split›“golf“⊃‹capture›Ṅ\\⊐⊐         ->  0GOLF
“sleep 5“⊃32‹split›0 100‹capturet›Ṅ__              ->  -256
“sleep 5“⊃32‹split›0‹spawn›"9‹kill›‹wait›Ṅ         ->  -9
“printf x“⊃32‹split›5Ṅ‹exec›7Ṅ                     ->  5x
11‹signame›⊐ 64‹signame›⊐                          ->  SIGSEGVsignal 64
“nosuch“⊃32‹split›‹run›                            ->  GOLF: cannot run nosuch (ENOENT)
```

```
‹args›‹run›.                           # ./p sh -c 'exit 3'   exits 3
‹pipe›→‹w›→‹r›                         # a child writing into a pipe:
“date“⊃32‹split›3⍳1 ←‹w›⍈0 0 1-⍈2 0 1-⍈‹spawn›‹wait›_
←‹w›‹close›←‹r›100‹fread›⊐             # prints the date
```

- **A program that cannot run is an error in the parent.** The child
  reports `execve`'s errno back through a close-on-exec pipe, so `‹run›`,
  `‹spawn›` and `‹capture›` throw `GOLF: cannot run nosuch (ENOENT)` (or
  `EACCES` for a file that is not executable, and so on) instead of returning
  a status of 127. A bad fd in `io` is `cannot run prog (EBADF)`. As with
  `execvp`, when some `$PATH` entry gave `EACCES` and none ran, the error is
  `EACCES`. An empty `$PATH` entry is the current directory, and with no
  `$PATH` at all the search is `/bin:/usr/bin`. The other failures are
  `cannot fork (EAGAIN)`, `cannot make a pipe (EMFILE)`, `cannot wait for pid
  N (ECHILD)`, `cannot kill pid N (ESRCH)`, `cannot run an empty argv` and
  `io is not 0 or [in out err]` (an `io` list that is not 3 long). All
  of them go through `‹throw›`, so `‹catch›` catches them (see Errors).
- **Output order.** Every word that forks flushes the output buffer first, so
  what `Ṅ ⍕ 🗲 ⊐` printed comes out once, before the child's output.
- **Timeouts.** After the kill, `‹capturet›` reaps the child and then reads
  what is left in the pipes without blocking. A grandchild that still holds
  them open (`sh -c 'sleep 9'` leaves a `sleep` behind) is not waited for and
  not killed. A child that closes its stdout and stderr but keeps running is
  killed at the limit too.
- **`io` fds** may be given in any order (`[-1 2 1]` swaps stdout and stderr)
  and may be close-on-exec: the child copies them above fd 2 before it moves
  them onto 0, 1 and 2. The parent keeps its own copies, and closes them
  with `‹close›` when it is done (a pipe's reader sees end of file only when
  every write end is closed).
- `‹capture›` holds both outputs in memory, as a byte buffer that doubles,
  and widens each into a code list at the end (8 bytes a byte). While its loop
  runs it ignores SIGPIPE, and it restores the old disposition afterwards. The
  child is forked before that, so it starts with the usual SIGPIPE.
- **Peak RSS.** `‹waitr›` is what `bench/leetcode/rss.golfj` (the Golf port
  of `rss.py`) prints. It is the child's own peak. Python's
  `RUSAGE_CHILDREN` reading in `rss.py` also counts the forked Python before
  its `exec` (about 13 MB), so for a small child the two differ.

Names that start with `‹_14b` are these words' helpers.
### Environment and time (W14-D)

The words a script needs from its process: the environment, the terminal,
the clocks and its own resource use. They are long names on `⎈` and `⌁`, and
each one is re-entrant (no fixed cells). Strings are **code lists**, as in
"Text" and "Files".

| word | stack effect | meaning |
|---|---|---|
| `‹getenv›` | `name -> value f` | look `name` up in the environment the program was started with. Set (an empty value too): `f` is `0` and `value` is its code list. Not set: `f` is `1` and `value` is the empty list. Zero-is-true, like `‹readline›`, so `‹getenv›[…⋄_…]` runs its first branch on a hit. The first matching entry wins; the empty name is never set |
| `‹environ›` | `-> list` | every environment entry, `KEY=VALUE`, as a list of code lists in the order the kernel passed them (not sorted). An empty environment gives the empty list |
| `‹isatty›` | `fd -> f` | `0` if `fd` is a terminal (the `TCGETS` ioctl succeeds), else `1`: a file, a pipe, `/dev/null`, a closed or negative fd |
| `‹getpid›` | `-> pid` | the process id |
| `‹exit›` | `code ->` | exit with status `code`. It is exactly `.`, given a name: it runs the flush hook first, so buffered output is written and a failed `‹assert›` still turns a status `0` into `1`; like `.`, it prints no implicit output. Not catchable |
| `‹eputs›` | `list ->` | write a code list to stderr (fd 2). The stdout buffer is drained first, so on a terminal (or `2>&1`) the two streams keep their order. It is `2‹fwrite›` |
| `‹now›` | `-> ns` | `CLOCK_MONOTONIC` in nanoseconds: never goes backwards, for timing (`‹now›…‹now›\\-`) |
| `‹walltime›` | `-> ns` | `CLOCK_REALTIME` in nanoseconds since 1970-01-01 UTC (`1000000000/` gives Unix seconds) |
| `‹sleep›` | `ms ->` | sleep for `ms` milliseconds (`clock_nanosleep` on the monotonic clock). A signal that interrupts it (`EINTR`) restarts it with the time left; a negative `ms` counts as `0` |
| `‹rusage›` | `who -> list` | `getrusage(2)`: `who` `0` is this process, `-1` its waited-for children, `1` this thread. The list is `[user µs, system µs, maxrss KB]`. Linux keeps `maxrss` across `exec`, so a fresh process starts at its parent's high-water mark. A bad `who` throws `cannot getrusage (EINVAL)` |

```
“NO_SUCH_VAR“⊃‹getenv›Ṅ≢Ṅ               ->  10
““⊃‹getenv›Ṅ≢Ṅ                          ->  10
‹environ›T Ṅ                            ->  0
99‹isatty›Ṅ                             ->  1
0 1-‹isatty›Ṅ                           ->  1
‹getpid›0≻Ṅ                             ->  -1
‹now›‹now›≻Ṅ                            ->  0
‹walltime›1000000000/1700000000≻Ṅ       ->  -1
‹now›20‹sleep›‹now›\\-1000000/19≻Ṅ       ->  -1
0‹rusage›≢Ṅ0 1-‹rusage›⍕                ->  30 0 0 
:‹b›5‹rusage›;′‹b›‹catch›⊐              ->  cannot getrusage (EINVAL)
7Ṅ3‹exit›8Ṅ                             ->  7
```

The last one exits with status `3`. On the command line:

```
HOME=/h ./p                  # p: “HOME“⊃‹getenv›Ṅ⊐  prints 0/h
env -i A=1 B=2 ./p           # p: ‹environ›⍕         prints [65 61 49] [66 61 50]
./p > out.txt                # p: 1‹isatty›Ṅ          prints 1 into out.txt; 0 on a terminal
```

A failure stores the positive errno in the cell `5179712` first, as the
file words do. Names that start with `‹_14d` are these words' helpers.

### Scripts (W14-D)

`tools/golfrun` runs a program as a script:

```sh
tools/golfrun PROG.golfj [args...]   # glyph/mnemonic source, compiled with golfc -j
tools/golfrun PROG.g2 [args...]      # any other name: raw code-page bytes (golfc)
```

It compiles the program with `tools/golfc` into a cache,
`build/golfrun/<key>`, and then `exec`s the binary with the arguments, so
stdin, stdout, stderr and the exit status are the program's own and
`‹args›` sees exactly `args`. The key is a sha256 over the program, every file
it includes (`⎘“path“`, followed recursively and resolved as golfc does: as
written, then `lib/`, then `vendor/`, from the current directory),
`lib/prelude.golfj`, `tools/golfc`, the compiler's sources and
`build/golf2`. An edit to any of them recompiles; an unchanged script starts
at once (a few tens of ms, where a compile takes about 150). A compile error is
golfc's own (`GOLF: undefined word x at line 3`, exit 2), and nothing is
cached. `rm -rf build/golfrun` clears the cache.

**`#!` scripts.** `#` starts a comment in `.golfj` and in raw source, so a
first line `#!/path/to/expanded/tools/golfrun`, or `#!/usr/bin/env golfrun`
with `tools/` on `PATH`, costs nothing, and line numbers in errors still
count it:

```sh
$ cat hello.golfj
#!/usr/bin/env golfrun
“hello, “🗲‹args›0⊇⊐␤
$ chmod +x hello.golfj && PATH=$PWD/tools:$PATH ./hello.golfj world
hello, world
```

`examples/scripts/` has three: `printenv.golfj` (like `printenv(1)`: every
`KEY=VALUE`, or the named variables' values with exit status `1` if one is
not set), `stopwatch.golfj` (sleeps, then reports the time that passed on
`‹now›` and what `‹rusage›` says), and `procinfo.golfj` (pid, which of fds
0–2 are terminals, the epoch, `HOME`, with an `‹eputs›` message and status
`1` when it is not set).
### Filesystem (W14-E)

The filesystem words (W14-E) work on paths the way the file words do: a path
is a **code list** (`“d/x“⊃`, an element of `‹args›`), and so is every name or
path they return, always a NEW list. A flag is zero-is-true, like `∊` and
`‹has›`, so `‹isdir›[…]` runs on a directory. They are the `os` / `os.path`
calls the repo's Python tools use, each one or a few raw syscalls through `⎈`.

| word | stack effect | meaning |
|---|---|---|
| `‹stat›` | `path -> info` | the list `[size mode mtime dev ino nlink]` of `path`, following symlinks: `st_size`, `st_mode` (type and permission bits, as Python's `st_mode`), `st_mtime` in whole seconds, `st_dev`, `st_ino`, `st_nlink`. A missing path throws |
| `‹lstat›` | `path -> info` | the same, but a final symlink is described itself, not followed |
| `‹exists›` | `path -> f` | `0` when `path` exists (after symlinks: a dangling link does not), else `1`. Never throws |
| `‹isfile›` | `path -> f` | `0` for a regular file, after symlinks, else `1`. Never throws |
| `‹isdir›` | `path -> f` | `0` for a directory, after symlinks, else `1`. Never throws |
| `‹samefile›` | `a b -> f` | `0` when `a` and `b` are the same file (equal `dev` and `ino`: a hard link, a symlink and its target, `d` and `d/.`), else `1`. A missing path throws. This is what an include-once check needs instead of `realpath` |
| `‹mkdir›` | `path ->` | create a directory, mode `0755` less the umask. An existing `path` throws (`EEXIST`) |
| `‹makedirs›` | `path ->` | create every missing parent, then `path`. Nothing happens when `path` is already a directory (Python's `os.makedirs(path, exist_ok=True)`); a file in the way throws (`EEXIST`, or `ENOTDIR` for a parent) |
| `‹unlink›` | `path ->` | remove a file or a symlink (a directory is `EISDIR`) |
| `‹rmdir›` | `path ->` | remove an empty directory (`ENOTEMPTY` otherwise) |
| `‹rename›` | `old new ->` | `rename(2)`: move `old` to `new`, atomically replacing a file `new` |
| `‹listdir›` | `path -> names` | the names in a directory, without `.` and `..`, sorted bytewise (`‹lexcmp›` order, which is Python's `sorted` on bytes). An empty directory gives the empty list |
| `‹rmtree›` | `path ->` | delete `path` and everything under it. It never follows a symlink: a link inside the tree, or `path` itself, is unlinked and its target left alone (a trailing `/` is dropped first, so `link/` also removes just the link). A missing `path` is not an error |
| `‹mkdtemp›` | `prefix -> path` | create a new private directory (mode `0700`) `<tmp>/<prefix>XXXXXX` and return its path. `<tmp>` is `$TMPDIR` when it is set and non-empty, else `/tmp`; the six characters come from `getrandom(2)`, drawn from `a-z 0-9 _`. A name that exists is retried (up to 100 times) |
| `‹getcwd›` | `-> path` | the current directory, an absolute path |
| `‹chdir›` | `path ->` | change the current directory |
| `‹pathjoin›` | `a b -> path` | `os.path.join(a, b)`: `a`, one `/` unless `a` is empty or already ends with one, then `b`. An absolute `b` replaces `a`, so `“a“ “/b“` gives `/b`, and an empty `b` gives `a/` |
| `‹dirname›` | `path -> part` | `os.path.dirname`: everything before the last `/`, with trailing slashes dropped unless that is all it is (`/a` gives `/`, `//a` gives `//`, `a` gives the empty list) |
| `‹basename›` | `path -> part` | `os.path.basename`: everything after the last `/` (`a/b/` gives the empty list) |

```
“a/b/c.txt“⊃‹dirname›⊐                        ->  a/b
“a/b/“⊃‹basename›≢Ṅ                           ->  0
“a“⊃“b“⊃‹pathjoin›⊐                           ->  a/b
“a“⊃“/etc“⊃‹pathjoin›⊐                        ->  /etc
“/etc“⊃‹isdir›Ṅ“nope“⊃‹exists›Ṅ               ->  01
“t/u/v“⊃‹makedirs›“t“⊃‹listdir›⍕              ->  [117]
“hi“⊃“a.txt“⊃‹writefile›“a.txt“⊃‹stat›0⊇Ṅ     ->  2
“x“⊃‹mkdir›“x“⊃‹stat›1⊇12≫Ṅ                   ->  4
“t“⊃‹rmtree›“t“⊃‹exists›Ṅ“gone“⊃‹rmtree›       ->  1
“job-“⊃‹mkdtemp›"⊐“ “🗲‹basename›≢Ṅ            ->  /tmp/job-i0hftc 10
“nope“⊃‹stat›                                 ->  GOLF: cannot stat nope (ENOENT)
:‹f›“x“⊃‹rmdir›;′‹f›‹catch›⊐                   ->  cannot rmdir x (ENOENT)
```

Each example starts in an empty directory. The `4` is the mode's type field,
`S_IFDIR >> 12`; the six characters after `job-` differ on every call.

**A failure throws** through `‹throw›`, as the file words do (see "Files"):
`GOLF: cannot <verb> <path> (<ENAME>)`, exit status 1, catchable with
`‹catch›`. The verb is the word's name (`stat`, `lstat`, `mkdir`, `unlink`,
`rmdir`, `rename`, `listdir`, `rmtree`, `mkdtemp`, `chdir`; `‹makedirs›`
says `mkdir` and names the directory that failed, `‹rename›` names `old`),
and `‹getcwd›` says `cannot getcwd (<ENAME>)`. Besides the file words'
errno names, `ENOTEMPTY EXDEV EBUSY ERANGE` are named. The positive errno is
stored in the cell `5179712` first, as there.

Notes:

- The info list of `‹stat›` is a fresh list each call; `0⊇` is the size and
  `1⊇` the mode, so `1⊇61440$16384-` is `0` for a directory (`S_IFMT` is
  `61440`, `S_IFDIR` `16384`, `S_IFREG` `32768`, `S_IFLNK` `40960`).
- `‹listdir›` reads 32 KB of entries per `getdents64(2)` call and sorts with a
  merge sort on `‹lexcmp›`: 20,000 entries list in about 0.02 s. `‹rmtree›`
  recurses once per directory level, on the return stack.
- None of the words keeps state in a fixed cell: each is a `⊡` word, so they
  may run inside each other and inside `‹catch›`. Names that start with
  `‹_14e` are these words' helpers.
### Random numbers and SHA-256 (W14-J)

Two seeded generators and a hash, for scripts that must reproduce what a
Python tool did. A **generator** `r` is a small record (a tagged list) that
every word below updates **in place**, so keep it in a variable and pass it
again. Two kinds share the words, told apart by the record's first cell:

- `‹mtrng›` is MT19937 seeded **exactly** as CPython's `random.Random(seed)`.
  Every word then draws the same 32-bit outputs, in the same order, as the
  Python method named in the table, so a Golf port of a Python script that
  uses `random.Random(42)` makes the same choices.
- `‹rng›` is xoshiro256\*\* seeded through splitmix64: four times smaller
  (5 cells against 626) and faster. It has no Python twin.

| word | stack effect | meaning |
|---|---|---|
| `‹rng›` | `seed -> r` | a new xoshiro256\*\* generator. Its state is four splitmix64 outputs of `seed` (any 64-bit int) |
| `‹mtrng›` | `seed -> r` | a new MT19937 generator, as `random.Random(seed)`: `init_by_array` over the 32-bit chunks of the seed, low chunk first. A negative seed is used as `\|seed\|`, as CPython does |
| `‹rand›` | `r -> x` | 64 random bits (any int, negative too). MT: `getrandbits(64)`, so the first 32-bit output is the **low** half and the second the high half |
| `‹randbits›` | `r k -> x` | `k` random bits, `0 ≤ k ≤ 64`, as `getrandbits(k)`: one 32-bit output for `k ≤ 32` (its top `k` bits), two above (low word first). `k = 0` gives `0` and draws nothing |
| `‹randbelow›` | `r n -> x` | uniform in `[0, n)`, `n ≥ 1`, unbiased: `getrandbits(n.bit_length())` again until it is below `n`, which is CPython's `_randbelow_with_getrandbits` |
| `‹randint›` | `r lo hi -> x` | uniform in `[lo, hi]`, as `randint(lo, hi)` (`lo + _randbelow(hi-lo+1)`). Any 64-bit range works, up to the whole of them |
| `‹random53›` | `r -> x` | the 53-bit integer behind `random()`, which is this divided by 2^53: MT `a·2^26 + b` with `a`, `b` two outputs shifted right by 5 and 6. So `R.random() < 0.5` is `‹random53› 1 52≪<` (`-1` for true) |
| `‹choice›` | `r list -> x` | a random element, as `choice(seq)` |
| `‹shuffle›` | `r list -> list` | a **new** list in the order `shuffle` leaves a Python list in (Fisher–Yates from the back). The input is not changed |
| `‹sample›` | `r list k -> list` | `k` elements at distinct positions, in pick order, as `sample(seq, k)`, both of its branches: the pool one when the list is short (`n ≤ 21 + 4^⌈log₄ 3k⌉`, the power only for `k > 5`) and the set one otherwise |
| `‹sha256›` | `list -> digest` | the SHA-256 of a code list: a new list of the 32 digest bytes. Each element's low byte is hashed |
| `‹sha256hex›` | `list -> list` | the same digest as 64 lowercase hex digits, a code list (`hashlib.sha256(b).hexdigest()`) |

```
42‹mtrng›→r←r1 6‹randint›Ṅ←r1 6‹randint›Ṅ←r1 6‹randint›Ṅ  ->  611
42‹mtrng›“golf“⊃‹choice›)                              ->  g
42‹mtrng›10⍳‹shuffle›⍕                                 ->  7 3 2 8 5 6 9 4 0 1
42‹mtrng›100⍳5‹sample›⍕                                ->  81 14 3 94 35
42‹mtrng›→r 8⍳⟦_←r‹random53›1 52≪<1﹢⟧€⍕               ->  1 0 0 0 1 1 1 0
1 40≪3+‹mtrng›‹rand›Ṅ                                  ->  1122159575387338702
7‹mtrng›8‹randbits›Ṅ                                   ->  82
“abc“⊃‹sha256hex›16↑⊐                                  ->  ba7816bf8f01cfea
““⊃‹sha256›≢Ṅ                                          ->  32
‹readall›‹sha256hex›⊐                  # sha256sum, for stdin
```

In Python the first five are `random.Random(42)` followed by
`[r.randint(1, 6) for _ in range(3)]`, `r.choice("golf")`, `r.shuffle(l)`
for `l = list(range(10))`, `r.sample(range(100), 5)` and
`[0 if r.random() < 0.5 else 1 for _ in range(8)]`.

- **Failures** throw through `‹throw›`: `randbelow: empty range` (`n ≤ 0`),
  `randint: empty range` (`hi < lo`), `randbits: k out of range`,
  `choice: empty list`, `sample: k out of range` (`k < 0` or more than the
  list holds), `sha256: not a list` (a `“…“` byte block: add `⊃`), and
  `not a random generator` for anything that is not a list of 5 cells of
  kind 0 or 626 of kind 1. A freed generator is `use after free`.
- **Results are raw 64-bit ints.** `‹rand›`, `‹randbits› 64` and the
  xoshiro words can return a value in the tag band `[0x7FFF<<48, 2^63)`,
  which `+ - *` and `⍕` take for a list (see the notes after the
  code-page tables); add such values
  with the raw `﹢ ﹣ ﹡`, or draw fewer bits.
- **Cost.** The words are `⊡` words with no fixed cells, so they nest and
  recurse freely. A million `‹randbits›` or `‹rand›` draws take about 0.05 s
  with either kind (MT twists its 624 words at a time);
  hashing 1 MB of stdin takes about 0.07 s, `‹readall›` included. A generator
  is an ordinary list: `⌫` frees it. Names that start with `‹_14j` are these
  words' helpers.
### Formatting, bytes and UTF-8 (W14-G)

These words are for scripts: printf-style output, the Python string methods
that "Text" lacks, binary records and UTF-8. Text is a **code list**, one
byte per element (after `‹utf8›`, one code point per element). Every word that
returns a list returns a NEW list and never writes its input. The one
exception is `‹setle›`, which stores in place. A flag is zero-is-true, as for
`‹startswith›`.

| word | stack effect | meaning |
|---|---|---|
| `‹format›` | `tpl args -> list` | printf. `tpl` is a code list and `args` a list of values. A conversion is `%`, then any of the flags `-` (left-justify), `0` (zero-pad; numbers only), `+` and space (a sign for a non-negative `%d`), then a width, then `.N`, then one of `d u x X o b c s %`. `%d` is signed decimal. `%u %x %X %o %b` read the int as **unsigned** 64-bit, like C, so `-1` gives sixteen `f`s. `%c` is one element with that code. `%s` takes a code list (an int prints in decimal). `.N` keeps at most N bytes of a `%s`, and gives a number at least N digits. `%%` is `%` |
| `‹printf›` | `tpl args ->` | `‹format›`, then print it with `⊐` (buffered), then free it |
| `‹fixed›` | `n d k -> list` | `n/d` with `k` decimals, rounded half away from zero, computed exactly in integers: `1234567 1000000 3` is `1.235`. A `-` is shown only when the rounded value is not zero. `k < 0` counts as `0`. `d = 0` is `GOLF: divide by zero`. The absolute value of `d` must stay below 2^63/10 |
| `‹ljust›` | `list w -> list` | pad on the right with spaces to `w` (Python's `str.ljust`). It never truncates |
| `‹center›` | `list w -> list` | pad both sides, exactly as Python's `str.center` does: when the padding is odd, the extra space goes on the left if `w` is odd |
| `‹replace›` | `list old new -> list` | every non-overlapping `old`, left to right, replaced by `new` (`str.replace`). An empty `old` puts `new` in every gap, both ends included |
| `‹rfind›` | `h n -> i` | the last index at which the list `n` occurs in `h`, or `-1`. The empty `n` is found at `≢h`. `‹find›` (LeetCode library) is the first |
| `‹count›` | `h n -> k` | non-overlapping occurrences of `n` in `h`. The empty `n` gives `≢h + 1`, as in Python |
| `‹endswith›` | `list s -> f` | `0` if `s` is a suffix of `list`, else `1`. The empty `s` always matches |
| `‹partition›` | `list sep -> head tail f` | split at the first `sep`: what is before it, what is after it, and `0`. When `sep` is absent: a copy of `list`, the empty list, and `1` |
| `‹rpartition›` | `list sep -> head tail f` | the same at the last `sep`. Absent is again `list [] 1`. Python's `rpartition` gives `('', '', s)` there instead |
| `‹translate›` | `list from to -> list` | map bytes: every `from[i]` in `list` becomes `to[i]`. When `to` is empty, the bytes in `from` are deleted. Otherwise the lengths must match. An element outside `0`–`255` passes through unchanged |
| `‹le›` | `list off w -> n` | the unsigned little-endian int in the `w` bytes at `off` (`w` is 1, 2, 4 or 8). Each element's low byte is used |
| `‹les›` | `list off w -> n` | the same, sign-extended from `8w` bits |
| `‹tole›` | `n w -> list` | the low `w` bytes of `n`, little-endian |
| `‹setle›` | `list off n w -> list` | store the low `w` bytes of `n` at `off`, **in place**, and leave `list` |
| `‹hexbytes›` | `list -> list` | two lowercase hex digits per byte: `“hi“⊃` gives `6869` |
| `‹unhexbytes›` | `list -> list` | the inverse. Digits may be either case. Whitespace between two pairs is skipped |
| `‹utf8›` | `list -> cps` | decode UTF-8 into code points. Decoding is strict: overlong forms, surrogates and anything past U+10FFFF are invalid. Each byte `b` of an invalid sequence becomes `0xDC00+b`, as Python's `surrogateescape` does, so no input fails |
| `‹unutf8›` | `cps -> list` | encode code points as UTF-8. `0xDC80`–`0xDCFF` become the raw byte again, so `‹utf8›‹unutf8›` gives back any byte string |

```
“%-6s|%05d|%x“⊃Ṿ“ab“⊃⍆42⍆255⍆‹format›⊐            ->  ab    |00042|ff
“%+.2d %c%%“⊃Ṿ7⍆65⍆‹printf›                        ->  +07 A%
“[%5.2s] %X %o %b %u“⊃Ṿ“abc“⊃⍆255⍆8⍆5⍆0 1-⍆‹format›⊐  ->  [   ab] FF 10 101 18446744073709551615
1234567 1000000 3‹fixed›⊐                           ->  1.235
0 5-10 0‹fixed›⊐                                    ->  -1
“ab“⊃6‹center›⊐“|“🗲“ab“⊃5‹ljust›⊐“|“🗲              ->    ab  |ab   |
“a.b.c“⊃“.“⊃“::“⊃‹replace›⊐                         ->  a::b::c
“a.b.c“⊃“.“⊃‹rfind›Ṅ“a.b.c“⊃“.“⊃‹count›Ṅ             ->  32
“k=v=w“⊃“=“⊃‹partition›Ṅ\\⊐“,“🗲⊐                    ->  0k,v=w
“k=v=w“⊃“=“⊃‹rpartition›Ṅ\\⊐“,“🗲⊐                   ->  0k=v,w
“hello“⊃“el“⊃“ip“⊃‹translate›⊐                      ->  hippo
“hello“⊃“l“⊃0⍳‹translate›⊐                          ->  heo
“abcd“⊃0 4‹le›‹hex›⊐                                ->  64636261
0 2-2‹tole›"⍕0 2‹les›Ṅ                              ->  254 255 -2
4⍳1 258 2‹setle›⍕                                   ->  0 2 1 3 
“68 69“⊃‹unhexbytes›⊐                               ->  hi
“c3a9ff“⊃‹unhexbytes›‹utf8›⍕                        ->  233 56575 
Ṿ8364⍆56575⍆‹unutf8›‹hexbytes›⊐                     ->  e282acff
“%d %d“⊃Ṿ1⍆‹format›                                 ->  GOLF: format: not enough arguments
```

`Ṿ…⍆` builds the argument list (a vector is a list). The last line prints on
stderr and exits 1. Errors go through `‹throw›`, so `‹catch›` catches them:

- `‹format›`: `format: not enough arguments`, `format: too many arguments`,
  `format: bad conversion %q`, `format: incomplete conversion` (a `%` at the
  end), `format: %d needs a number` (a list given to a numeric conversion),
  and `format: args must be a list` / `format: template must be a list`. A
  `“…“` literal without `⊃` is not a list.
- `partition: empty separator` (`rpartition: …` too), `translate: from and to
  differ in length`, and `translate: not a byte` for a `from` element outside
  `0`–`255`.
- `le: width must be 1, 2, 4 or 8` and `le: offset out of range` when the `w`
  bytes at `off` are not all inside the list. `‹les›` says `le:` too, and
  `‹tole›` and `‹setle›` use their own names.
- `unhexbytes: odd number of hex digits`, `unhexbytes: bad hex digit` (which
  includes a space inside a pair), and `unutf8: invalid code point N` for a
  negative N, one past `0x10FFFF`, or a surrogate outside `0xDC80`–`0xDCFF`.

All of these are `⊡` words with no global state, so they are re-entrant.
`‹format›` and `‹fixed›` free their temporaries, and variable-length results
grow a vector. `run2.sh` checks the words against Python: `%`, `decimal`
with `ROUND_HALF_UP`, the `str` methods, `struct`, and `surrogateescape` on
every byte and on random UTF-8. Names that start with `‹_14g` are these
words' helpers.

### Prelude pruning

`tools/golfc` (W13-I) compiles only the part of `lib/prelude.golfj` that your
program can reach. The whole prelude compiles to about 182 KB of the 192 KB
image cap since W15 (170 KB after W14, 125 KB before it), so `golfc -P` leaves a
program only about 14 KB of its own; pruned, `1Ṅ` is a 20,986-byte binary (13,587
before W15: every program now carries the implicit-input reader) and the twenty
`bench/leetcode/golf/` programs are 22–35 KB (27 KB on average). Compiling is faster too (about 100 ms instead of 170 ms for `1Ṅ`).

| flag | prelude |
|---|---|
| (none) | the definitions the program reaches, plus all top-level code |
| `-P` (or `GOLFC_FULL=1`) | the whole prelude: the binary is byte-identical to the pre-W13-I one |
| `-n` | none |

The rule (`tools/golfprune.py`, between encoding and `golf2`):

- The encoded prelude is cut into **definitions** (`:x … ;`, `⊚x … ;`,
  `⊡x … ;` at top level) and **top-level code** (everything between them: the
  startup instructions that find the heap and install the M-VEC, not-a-number,
  divide-by-zero, flush and end hooks). Top-level code is always kept.
- A name is **reached** when it occurs in the program, in any file it includes
  (`⎘“…“`, `.golfj` or raw), in top-level prelude code, or in a kept
  definition: as a one-byte word, a `‹long name›`, a digraph `ʘB` (its
  `‹_dgHH›`), or the operand of `′ → ← ⇡ ⇣`. So quotes (`′f`), S1 adverbs
  (`f€`), chains, aliases (`Ǧ` → `‹getor›`, `ʘg` → `‹gcd›`) and forward
  references are all seen. Two compiler ops call prelude words that the source
  does not spell: a chain of three or more links forks through `⑂`, and a
  record header `⊜` calls `⍳` and `I`. Both count as reached when the op
  appears.
- Every definition of a reached name is kept, transitively. The rest are
  dropped, and each leaves its newlines behind, so prelude line numbers do not
  move. The program's own line numbers do not change either.
- The scan over-approximates on purpose. Every byte of the program, including
  bytes in strings and character literals, counts as a name. Keeping a word
  too many costs bytes. Dropping one would change what the program does.

Every call, quote and forward reference that is compiled binds to the same body
as with the whole prelude, so a program behaves the same either way. What
changes is addresses: word addresses (`golfc -g` lists only the kept words),
long-name numbers and the cells of long-named variables. **The escape:** a
program that reaches a prelude word only through an address it computes at run
time (for example, arithmetic on another word's address) is invisible to the
scan. Compile it with `golfc -P`.

`gtools/build` and the `cat` pipelines in `test/run2.sh` still compile the
whole prelude. `python3 tools/golfprune.py PRELUDE.gb PROG.gb… > CUT.gb`
writes the cut prelude for raw programs, for any of the three compilers.

### Errors

A runtime error prints one line, `GOLF: <message>`, on stderr (fd 2) and exits
with status 1; stdout gets nothing more — unless a `‹catch›` is armed, in which
case the error comes back to it as a value. The prelude raises its errors
through one word, which a program may call too:

| word | stack effect | meaning |
|---|---|---|
| `‹throw›` | `msg ->` | raise an error whose message is the code list `msg`. With no `‹catch›` armed: print `GOLF: `, `msg` as text and a newline on fd 2, exit 1. Never returns |
| `‹catch›` | `… ′f -> … results 0` or `… msg` | run `f`. If it returns, push `0` above its results. If anything it runs throws, `‹catch›` returns at once with the message (a code list, never `0`) |

On the error path the data stack is put back to its depth at the `‹catch›`
call (`′f` dropped) and the message pushed on top: whatever `f` pushed is
discarded. Values below that depth that `f` did not touch are intact; a cell
`f` consumed holds whatever `f` last stored there (as with Forth's `CATCH`,
the depth is restored, not the contents), so keep anything you need after an
error out of `f`'s arguments, in a variable or below them. The return stack
is unwound too (the `⊡` frames of every word in between are dropped), and so
is the spill stack the list words nest on, so `€ ⇤ ⌿ ⍕ …` interrupted
mid-loop leave nothing behind and the caller's own loop state is restored.
Not undone: stores to variables and memory, allocations, and output — what
`f` printed before the error stays printed. Catches nest: an error goes to
the newest armed `‹catch›`; a handler that calls `‹throw›` again (a rethrow)
reaches the next one out, and one with none left prints and exits as usual.
`‹throw›` uses the atoms `⊷` (`-> sp bp`) and `⊶` (`sp bp ->`), which read and
set the two stack pointers.

```
:‹bad›3⍳9⊇;′‹bad›‹catch›⊐  ->  index out of range
:‹ok›5 6;1′‹ok›‹catch›ṄṄṄṄ  ->  0651
“oops“⊃′‹throw›‹catch›⊐_  ->  oops
:‹f›1 2 3“no“⊃‹throw›;7′‹f›‹catch›⊐Ṅ  ->  no7
:‹in›“inner“⊃‹throw›;:‹out›′‹in›‹catch›⊐“outer“⊃‹throw›;′‹out›‹catch›⊐  ->  innerouter
:‹g›‹throw›;:‹h›“again“⊃′‹g›‹catch›‹throw›;′‹h›‹catch›⊐  ->  again
:‹d›7 0÷;′‹d›‹catch›⊐  ->  divide by zero
:‹r›1⍳′‹r›€;′‹r›‹catch›⊐ 3⍳′⍳€⍕  ->  spill stack exhausted[] [0] [0 1]
“no input“⊃‹throw›  ->  GOLF: no input
```

(The last line goes to stderr, with exit status 1.)

In the third line `f` is `‹throw›` itself, which takes the message under it.
The caught throw puts the stack back at its depth when `‹catch›` was called,
so the slot that message held comes back holding junk, under the caught
message. The `_` drops it: at the end of the program it would be the one
value left, and implicit output (W13-B, "Output") would print it.

Everything the runtime checks raises through `‹throw›`, so all of it is
catchable: `⊇` (`index out of range`), `⌫` (`free of a non-heap value`,
`double free`), `⍅` and `‹pqpop›` (`pop from empty`), `‹get›` (`key
not found`), `‹cadd›` `‹csub›` `‹cmul›` (`integer overflow`, see Checked
arithmetic above), every list word and `⍎` of a freed closure (`use after
free`, see Memory and Closures above), the file
words (`cannot open x.txt (ENOENT)` …), the spill stack (`spill stack
exhausted`, about 4000 nested list words deep), the divisor check of `/ %
÷ ∣` (`divide by zero`), and since W15 a data stack grown past its 256 MB
(`data stack overflow`, see "Input"). Not catchable: a return-stack overflow (a recursion
past ~138k plain calls dies of SIGSEGV on the guard page), any other signal,
`.` (exit is exit), and compile errors (`GOLF: undefined word x at line 3` …,
below), which exit 2. So does a program whose binary would pass 192 KB
(196608 bytes, the part of the prelude the program reaches included — see
"Prelude pruning"): `GOLF: program too large`, and no binary.

### Compile errors

A compile error prints one line on stderr, exits with status 2, and writes no
binary. Since W11-3B the line says where the error is:

```
GOLF: undefined word b at line 3          # in the program
GOLF: undefined word ‹sq2› at geom.golfj line 7   # in an included file
```

The line is a line of **your** file. The compiler counts newlines as it reads,
per file: an included file starts at its line 1, and the includer's count
resumes after it. `tools/golfc` puts a form feed (byte 12) between the prelude
and the program, and a form feed between tokens restarts the count at line 1,
so the prelude's lines are not counted. (Feeding `golf2` by hand works the same
way: put `\f` after the prelude.) An included `.golfj` is named as its `⎘`
wrote it, not by the encoded copy `golfc` hands the compiler.

| message | when |
|---|---|
| `undefined word x at …` | a name was called (or quoted with `′`, or used as a chain link) and never defined. Reported at end of input, at the line of the **first** use |
| `bad long name ‹…› at …` | a byte that may not be in a long name, an empty `‹›`, a name over 60 bytes, or a missing `›` |
| `too many long names ‹…› at …` | the 1025th long name |
| `local out of range x at …` | `⇒`/`⇐` of a one-byte name outside `a`…`z` (outside `a`…`h` when not in a `⊡` word), or a long-named local outside a `⊡` word |
| `too many locals ‹…› at …` | a 17th local in one `⊡` word |
| `cannot include <path> at …` | a missing file, a path over 250 bytes, `⎘` without `“…“`, an unclosed path (the place is the `⎘`'s, in the includer) |
| `includes nested too deeply <path> at …` · `too many includes <path> at …` | a 9th level of nesting · a 61st file |
| `⋄ outside [ ] or { } at …` · `⋄ twice in one block at …` | a `⋄` with no `[` or `{` open (top level, the body of a word, after a `]`) · a second `⋄` in one `[ ]` or `{ }` (W12-A7) |
| `⇡ needs a variable at …` · `⇣ needs a variable at …` | a `⇡`/`⇣` not followed by a letter or a `‹long name›` (W12-Z2) |
| `⟧ outside a block at …` · `⟦ inside a chain at …` | a `⟧` whose innermost open `[`/`{`/`⟦` is not a `⟦` · a `⟦` in the body of a `⊚` chain (W13-A) |
| `block uses local x at …` | inside a `⟦ … ⟧` in a `⊡` word: a `⇒x`, or a `⇡x` / `⇣x` naming one of the word's locals (W13-A), or a `⇐x` of a local the word has not named yet (since W16 a block may read the word's locals) |
| `program too large` | the binary would pass 192 KB. No place: it is the size of the whole image |

```
1Ṅ
5qṄ                  # stderr: GOLF: undefined word q at line 2   exit status 2
```

### REPL

`tools/golfi` (W11-4C) is an interactive loop: type a line of `.golfj`
source, see what it printed and then the data stack. Words, variables,
includes and the stack carry over from line to line. The stack line comes
from the prelude word `‹stack›`, which any program can call:

| word | stack effect | meaning |
|---|---|---|
| `‹stack›` | `->` | print the data stack bottom to top without changing it: `<depth>`, then each value (an int as `Ṅ` prints it, a list in brackets as `⍕` prints an inner one), then a newline. It shows what lies above the program's base: a result written back over implicit input the program consumed (W15) is not counted |

```
1 2 3⍳‹stack›                    ->  <3> 1 2 [0 1 2]
‹stack›                          ->  <0>
3⍳′⍳€ 5±‹stack›                  ->  <2> [[] [0] [0 1]] -5
:‹s›9‹stack›_;1 2‹s›             ->  <3> 1 2 9
```

The data stack is the machine stack, and calls keep their return addresses
on a separate stack, so `‹stack›` shows the same values inside a word (the
last example), inside `€` (the element on top of the caller's values) or
under `‹catch›`. Its base is where the stack stood at the end of the
prelude's own start-up, recorded in cell 5180480. A value whose top 16 bits
are `0x7FFF` prints as a list (DESIGN.md, known limits).

A session (`golf> ` is the prompt; `....> ` continues an entry):

```text
golf> :‹sq›"*;
<0>
golf> 3 4
<2> 3 4
golf> ‹sq›+
<1> 19
golf> oops
GOLF: undefined word o
(not kept)
golf> 3⍳9⊇
GOLF: index out of range
(not kept)
golf> “sq: “🗲3⍳‹sq›∑Ṅ
sq: 5
<1> 19
golf> :f
....> 1+;
<1> 19
golf> f
<1> 20
golf> :quit
```

**How it works: replay.** golfi keeps the session, the entries accepted so
far. For each new entry it compiles one whole program with `tools/golfc -j`
(the session, a marker, the entry, a marker, `‹stack›`, an end marker), runs
it with stdin from `/dev/null`, and shows only what came after the first
marker. So every side effect of earlier entries runs again, silently, each
time (a slow entry slows all later ones; `:reset` starts over), and a program
that reads stdin sees end of input rather than waiting. Each entry takes
about 0.11 s (compile and run), nearly all of it in `golfc`.

An entry is kept only if it compiles, runs, exits 0 and reaches the end
marker, so the session is always a valid program. An entry that fails
prints the compiler's or the runtime's `GOLF:` line (` at line N` is
dropped for a one-line entry, or given as `at line K of this entry`), or
`killed by SIGSEGV`, `exit status N`, `timed out after 10 s`
(`GOLFI_TIMEOUT`), and then `(not kept)`.

An entry spans lines while a `:` `⊡` `⊚` `⊜` definition, a `[` or `{`, or a
`“` string is still open. Commands, as a whole line: `:show` prints the
session's source, `:reset` empties it, `:quit` (or end of input) leaves.
`golfi -t` adds each entry's time as `(0.110 s)`. Prompts appear only on a
terminal and everything goes to stdout, so `golfi < script` gives a clean,
ordered transcript (test/run2.sh's W11-4C block checks one).

### Debugging

`tools/golfc -g prog.golfj prog` (with `-j`, `-n` as usual) also writes
**`prog.map`**, the symbol map: one line per defined word,

```
NAME 0xADDR
```

NAME is the word as source spells it: a glyph (`⌫`), an ASCII byte (`f`) or a
long name with its brackets (`‹sq›`). ADDR is the runtime virtual address of
the word's body in hex, where a `call` to the word lands. The program is one
`PT_LOAD` at `0x400000`, so the body's file offset is ADDR - `0x400000`. Lines
come in name-number order: one-byte names by byte value, then long names in
order of first appearance. The prelude's words are listed too, and a word
defined twice shows its last body. The binary is byte-identical with and
without `-g`. The map comes from `golf2 -g`, which writes it to stderr after a
successful compile, with one-byte names as raw bytes (`golfc` turns them into
glyphs).

```
:‹sq›"*;:f‹sq›;5fṄ   # prog.map has, among the prelude's words:
                     #   f 0x40…       (its address)
                     #   ‹sq› 0x40…    (and ‹sq›'s, where f's call lands)
```

Every word body starts with the same prologue (`sub rbp,8; pop [rbp]`, bytes
`48 83 ED 08 8F 45 00`), so a map line is easy to check against the binary.

**gdb by word name (W11-4D).** A GOLF binary has no symbols, and its stacks
are not C's: `rsp` is the data stack and `rbp` the return stack (the prologue
parks each call's return address at `[rbp]`), so gdb's own `break NAME` and
`bt` see nothing. `tools/golfgdb prog [args…]` reads `prog.map` and the
binary, writes a gdb script, and starts `gdb -q -x script --args prog args…`.
The script adds five commands, and prints `golf-where` at every stop:

| Command | What it does |
|---|---|
| `golf-break NAME…` | break in each word just after its prologue, so its arguments are on the data stack. NAME as the map spells it (`⌫`, `f`, `‹sq›`), or a long name without brackets (`sq`) |
| `golf-bt` | backtrace by word name, innermost first: `#0` is the word `$pc` is in, then one frame per return address on the return stack (rbp up to its top, `0x600000`) |
| `golf-stack [N]` | the data-stack depth and the top N cells (default 8), top first; a list shows as `list @addr len n [elements…]` |
| `golf-where` | the word `$pc` is in, as `NAME+offset` |
| `golf-words [TEXT]` | the map's words (names containing TEXT) with their address ranges |

A word's range comes from the `jmp` that skips its body (`E9 rel32` just
before ADDR); code in no word is `(top level)`, and a pc on the heap is named `(thunk)`
(no code runs there since W13-H; a `∘` or `⊸` closure is data, and a call
through one shows as its kind word, `‹_13h_cmp›` or `‹_13h_bnd›`). A return-stack cell counts as a return address only when the bytes
before it are a `call`, so `⊡` locals (which share the return stack) are
skipped. Plain gdb still works alongside: `stepi`, `x/8gx $rsp`,
`break *0x…`, `info registers` (and `golf-bt` / `golf-stack` are right even
when stopped inside a prologue). `tools/golfgdb --emit FILE prog` only writes
the script (use it with `gdb -x FILE prog`); `--batch-script CMDS prog` runs
`gdb -batch` with the script and then the commands in CMDS, which is how the
suite tests it. It needs gdb with Python (any distribution gdb). A program
that takes implicit input (W15) stops once in gdb on the SIGSEGV that
fetches it: `continue`, or `handle SIGSEGV nostop noprint pass` first.

Walkthrough: a word reached through two nested calls.

```
# deb.golfj
:‹inner›"*;
:‹mid›1+‹inner›;
:‹outer›‹mid›2*;
5‹outer›Ṅ
```

```
$ tools/golfc -j -g deb.golfj deb && tools/golfgdb deb
(gdb) golf-break inner
Breakpoint 1 at 0x40a32e
golf-break: inner at 0x40a32e
(gdb) run
Starting program: /home/me/deb

Breakpoint 1, 0x000000000040a32e in ?? ()
golf: 0x40a32e in ‹inner›+7
(gdb) golf-bt
#0  0x40a32e in ‹inner›+7
#1  0x40a3a7 in ‹mid›+60
#2  0x40a3c0 in ‹outer›+12
#3  0x40a404 in (top level)
(gdb) golf-stack
data stack: depth 1
  [0] 6
(gdb) continue
Continuing.
72[Inferior 1 (process 4242) exited normally]
```

`‹inner›` was called by `‹mid›`, called by `‹outer›`, called from the
program's top level, and is about to square the 6 that `‹mid›` left (5 1+);
`‹outer›` doubles the 36. The addresses move whenever the prelude changes
(the suite compares this transcript with them masked).

### Testing

Two prelude words check values (W11-4B), and `tools/golftest` runs test files.

| word | stack effect | meaning |
|---|---|---|
| `‹assert›` | `f msg ->` | passes when `f` is exactly `-1`, the "true" that the comparisons `≡ ≣ ≺ ≻ < »` push, so `a b≡“msg“⊃‹assert›` says what it checks. **Every other value fails**: `0`, and also `1` and any zero-is-true flag (`∊ ‹has› ‹startswith› T`, a difference `a b-`), so a flag of the other convention can never pass by accident. Turn one into a `-1` first with `0≡`: `l x∊0≡“has x“⊃‹assert›` |
| `‹expect›` | `actual expected msg ->` | passes when `actual ≣ expected` (structural equality, so ints, lists and nested lists alike) |

`msg` is a code list, `“text“⊃` (plain ASCII: a glyph inside `“…“` is
encoded to its byte). A check that passes prints nothing. One that fails
prints one line through the buffered printers, so on stdout and in order with
the program's own output:

```
FAIL: <msg>                              ‹assert›
FAIL: <msg>: expected <e> got <a>        ‹expect›
```

where an int shows as `Ṅ` prints it and a list as `[0 1 2]` (`⍕`'s elements in
brackets, nested lists as `⍕` shows them, no trailing space; `[]` when empty).
Then the program **carries on**: every check in a file runs. The failures are
counted in the cell `0x4F0C00` (`5180416⊙` reads it), and once one has failed
the program's **exit status becomes 1**: the end of the program exits 1
instead of 0, and an explicit `0.` exits 1 too (any other `.` status is kept;
an uncaught error still exits 1). There is no closing word to call. (How: the
first failure wraps the output-flush hook that every exit runs, W11-1C, in a
word that flushes and then turns the exit status 0 into 1.)

There are no line numbers: the compiler's line count exists only at compile
time, so **the message is the check's name** — make each one distinct.

```
1 1≡“one is one“⊃‹assert›“ok“⊃⊐  ->  ok
1 2≡“one is two“⊃‹assert›  ->  FAIL: one is two
0“zero is not true here“⊃‹assert›  ->  FAIL: zero is not true here
5⍳3∊0≡“3 in 0..4“⊃‹assert›“ok“⊃⊐  ->  ok
3⍳⌽ 3⍳“reversed“⊃‹expect›  ->  FAIL: reversed: expected [0 1 2] got [2 1 0]
6 7“six“⊃‹expect›  ->  FAIL: six: expected 7 got 6
2⍳′⍳€ 0⍳“nested“⊃‹expect›  ->  FAIL: nested: expected [] got [[] [0]]
2 3≺“signed less“⊃‹assert›“ok“⊃⊐  ->  ok
```

Each example that prints `FAIL:` exits with status 1. A program that goes on
after a failure keeps printing: `1 2≡“a“⊃‹assert›“still here“⊃⊐␤5180416⊙Ṅ`
prints `FAIL: a`, `still here` and `1` on three lines, and exits 1.

**`tools/golftest [DIR|FILE …]`** finds every `*_test.golfj` under each DIR
(recursively; the current directory when no argument is given) plus each FILE
named, compiles each with `tools/golfc -j` from the current directory (so `⎘`
includes resolve as usual), runs it with stdin from `/dev/null`, and prints
one line per file, then a summary:

```
PASS examples/tests/lists_test.golfj
FAIL test/fixtures/golftest/fail_test.golfj (exit 1)
  FAIL: one is two
  FAIL: reverse is identity: expected [0 1 2] got [2 1 0]
  FAIL: six: expected 7 got 6
1 passed, 1 failed
```

A file fails when it does not compile (`FAIL f (compile error)` and the
compiler's message, e.g. `GOLF: undefined word q at line 2`), when it exits
non-zero (`FAIL f (exit N)`, then its `FAIL:` lines and its stderr, such as a
`GOLF:` runtime error), when it prints a line starting `FAIL: ` even with exit
0, or when it runs past `GOLFTEST_TIMEOUT` seconds (default 60; `FAIL f
(timeout)`). `golftest` exits 0 when every file passed and 1 when any failed
or none was found. A test file is an ordinary program: it may define words,
`⎘` the code under test, and print.

## 4. Tutorial

Each example below is a complete program. Compile it with
`tools/golfc -j ex.golfj ex && ./ex`. The `text` block under each example is
its exact output, and `test/run2.sh` checks every one. A trailing space on a
line is ignored, because `⍕` ends every number with a space.

<!-- TUTORIAL BEGIN -->

**1. Arithmetic and output.** Numbers push themselves. Ops pop their operands
and push the result. `Ṅ` prints a signed decimal and `␤` prints a newline.

```golfj
2 3+4*Ṅ␤
0 5-Ṅ␤
```

```text
20
-5
```

**2. Bytes in, bytes out.** `'c` pushes a character code and `)` writes one
byte. This is the v1 language exactly: no prelude word is used.

```golfj
'H)'i)10)
```

```text
Hi
```

**3. Words, and zero-is-true.** `:s"*;` defines `s` (square). The `a` word
works out an absolute value. `"0≺` pushes `-1` for a negative number, and `1+`
turns that into `0`, which is "true" for `[`, so the block `±` negates it.

```golfj
:s"*;
:a"0≺1+[±];
7sṄ␤
0 5-aṄ␤
```

```text
49
5
```

**4. Loops.** `}` jumps back while the value it pops is `0`. `"0≡` is `-1` once
the counter reaches zero, which ends the loop. The final `_` drops the counter.

```golfj
5{"Ṅ␤1-"0≡}_
```

```text
5
4
3
2
1
```

**5. Variables.** `→x` stores and `←x` loads, so the expression needs no stack
juggling. Here it is (a+b)·(a−b). Note the signed output.

```golfj
3→a 4→b
←a←b+←a←b-*Ṅ␤
```

```text
-7
```

**6. Lists and quotations.** `⍳` builds `[0..n-1]`. `′²` quotes the square
atom, `€` maps it over the list, and `⍕` prints the list. A filter keeps the
elements for which the predicate gives `0`. Here that is the multiples of 3.

```golfj
10⍳∑Ṅ␤
5⍳′²€⍕␤
:t3%;
10⍳′t⌿⍕␤
```

```text
45
0 1 4 9 16
0 3 6 9
```

**7. Vectorization and folds.** A list on either side makes `+ - *` work
elementwise. `4⍳4⍳*∑` is a dot product. `⇤` folds a list from an initial
value, so the second line is 5!.

```golfj
4⍳4⍳*∑Ṅ␤
5⍳1+1′*⇤Ṅ␤
```

```text
14
120
```

**8. Tacit chains.** `⊚m∑≢÷;` defines `m` as the fork `÷(∑ x, ≢ x)`. That is
the (integer) mean of a list.

```golfj
⊚m∑≢÷;
10⍳mṄ␤
```

```text
4
```

**9. Recursion with locals.** A `⊡` word gets private locals (`a`–`z` or long
names, one cell each) per call, so recursion is safe. Global `→`/`←` variables would be overwritten by
the inner calls. This is the factorial of 10.

```golfj
⊡f"0-[_1^]⇒a⇐a1-f⇐a*;
10fṄ␤
```

```text
3628800
```

**10. Strings.** `“…“` is a byte string. `⊃` turns it into a list of codes,
`1+` shifts every code, and `⊐` prints the codes as text. This is a Caesar
shift by one.

```golfj
“Hello“⊃1+⊐␤
```

```text
Ifmmp
```

<!-- TUTORIAL END -->

### LeetCode in Golf

Here are three of the twenty problems in `bench/leetcode/`, in the form the
benchmark runs (its README has all twenty, notes on each, and the timings).
Each one takes its input from stdin: `tools/golfc -j ex.golfj ex && ./ex <
input`. The `stdin` block is a sample input and the `text` block is the
exact output. `test/run2.sh` (block W12-O5) checks both. It also checks that
each program here is the same text as its file in `bench/leetcode/golf/`.
None of them reads or prints anything itself. The input is implicit (W15,
"Input"): a word that takes from the empty stack gets the list of numbers.
The answer is the value left on the stack, and implicit output prints it
(`Ṅ` for a number, `⍕` for a list).

<!-- LEETCODE BEGIN -->

**Best Time to Buy and Sell Stock (121), `stock.golfj`, 4 bytes.** Buy on one
day and sell on a later one, for the largest profit, or 0. `⌊⍀` takes the
prices and makes the running minimum, the cheapest buy up to each day (`⌊⍀`
is `′⌊⍀`: an adverb quotes the atom in front of it). `-` needs a second
operand under that, finds the stack empty and takes the prices again, so it
gives the profit of selling on each day, and `Ṁ` takes the largest. The
first difference is always `0`, so a falling market prints `0`.

```golfj
⌊⍀-Ṁ
```

```stdin
7 1 5 3 6 4
```

```text
5
```

**Trapping Rain Water (42), `trap.golfj`, 7 bytes.** The water over a bar is
the lower of the highest bar to its left and the highest bar to its right,
less its own height. `⌈⍀` is the running maximum from the left, and `⥮`
right after it (an adverb after an adverb, W16) runs that derived verb both
ways: the running maximum from the left and, reversed back, the one from the
right, of the heights it takes from the input. `⌊` takes the smaller of the
two at each bar, `\\-` subtracts the heights (a second copy, swapped on top),
and `∑` adds up the water. Both maxima include the bar itself, so no term is
negative.

```golfj
⌈⍀⥮⌊\\-∑
```

```stdin
0 1 0 2 1 0 1 3 2 1 2 1
```

```text
6
```

**Sliding Window Maximum (239), `slidemax.golfj`, 3 bytes.** The input is
the window size `k`, then the numbers. `⍘` splits the input into its tail
and its head, which is just the numbers and `k` on top. `⌈⊟` is the window
reduce, the maximum of every window of `k` numbers. With `⌈` (or `⌊`), `⊟`
runs a monotonic deque, so it is O(n) for any `k`.

```golfj
⍘⌈⊟
```

```stdin
3
1 3 -1 -3 5 3 6 7
```

```text
3 3 5 5 6 7
```

<!-- LEETCODE END -->
