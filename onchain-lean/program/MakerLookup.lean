import MakerAddress

namespace Program.MakerLookup
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic
open GovernInput GovernCheck
variable {pid n tag buf off : Ptr} {used : Nat} {k : Key}

open OwnerScratch

def bookArgs (s : SvmState) (book : Ptr) : SvmState :=
  let buf := s.stackSp-104
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+64) 0x6b6f6f62
  let t := pair t buf 0 (buf+64) 4
  let t := pair t buf 16 (data book+10) 32
  let t := pair t buf 32 (data book+106) 32
  pair t buf 48 (data book+9) 1

def bookKey (book pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 104
  storeU64 buf 64 0x6b6f6f62
  Owner.seed buf 0 (buf+64) 4
  Owner.seed buf 16 (data book+10) 32
  Owner.seed buf 32 (data book+106) 32
  Owner.seed buf 48 (data book+9) 1
  MakerAddress.verify book pid buf 4 72

def bookResult (s : SvmState) (book pid : Ptr) :=
  target (bookArgs s book) (s.stackSp-104) 4 pid 72

theorem bookLookup (im : Address.Stored s (name book) k) (space : 104 ≤ s.stackSp.toNat) :
    Spec s (bookKey book pid s) 104 (bookResult s book pid = some k) := by
  let buf := s.stackSp-104
  have top : buf.toNat + 104 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (104:Ptr).toNat = 104 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have arg := writeWord start 64 0x6b6f6f62 (by change buf.toNat+64+8 ≤ _;omega)
  have f0 := writePair arg 0 (buf+64) 4 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (data book+10) 32 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (data book+106) 32 (by change buf.toNat+32+16 ≤ _;omega)
  have f3 := writePair f2 48 (data book+9) 1 (by change buf.toNat+48+16 ≤ _;omega)
  have quiet : traceOf (bookArgs s book) = traceOf s := by
    simp only [bookArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n := 4) (pid := pid) (off := 72) im f3
    (by change buf.toNat+72+32 ≤ _;omega) top quiet

theorem bookSilent (book pid : Ptr) : BankTrace.Silent (bookKey book pid) := by
  intro state
  exact MakerAddress.quiet book pid (state.stackSp-104) 4 72 (bookArgs state book)

def priceArgs (s : SvmState) (book acc : Ptr) : SvmState :=
  let buf := s.stackSp-88
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+48) 0x6563697270
  let t := pair t buf 0 (buf+48) 5
  let t := pair t buf 16 (name book) 32
  pair t buf 32 (data acc+9) 1

def priceKey (book acc pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU64 buf 48 0x6563697270
  Owner.seed buf 0 (buf+48) 5
  Owner.seed buf 16 (name book) 32
  Owner.seed buf 32 (data acc+9) 1
  MakerAddress.verify acc pid buf 3 56

def priceResult (s : SvmState) (book acc pid : Ptr) :=
  target (priceArgs s book acc) (s.stackSp-88) 3 pid 56

theorem priceLookup (im : Address.Stored s (name acc) k) (space : 88 ≤ s.stackSp.toNat) :
    Spec s (priceKey book acc pid s) 88 (priceResult s book acc pid = some k) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have arg := writeWord start 48 0x6563697270 (by change buf.toNat+48+8 ≤ _;omega)
  have f0 := writePair arg 0 (buf+48) 5 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (name book) 32 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (data acc+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (priceArgs s book acc) = traceOf s := by
    simp only [priceArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n := 3) (pid := pid) (off := 56) im f2
    (by change buf.toNat+56+32 ≤ _;omega) top quiet

theorem priceSilent (book acc pid : Ptr) : BankTrace.Silent (priceKey book acc pid) := by
  intro state
  exact MakerAddress.quiet acc pid (state.stackSp-88) 3 56 (priceArgs state book acc)

end Program.MakerLookup
