import MakerExitRoute

namespace Program.MakerExitLookup
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u : SvmState} {p o a b pid len count : Ptr}
  {owner reg m : Raw} {e : MakerExitRequest.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open OwnerScratch
variable {k : Key}

def regArgs (s : SvmState) (a : Ptr) : SvmState :=
  let buf := s.stackSp-88
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+48) 0x72656b616d
  let t := pair t buf 0 (buf+48) 5
  let t := pair t buf 16 (data a+10) 4
  pair t buf 32 (data a+9) 1

def regKey (a pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU64 buf 48 0x72656b616d
  Owner.seed buf 0 (buf+48) 5
  Owner.seed buf 16 (data a+10) 4
  Owner.seed buf 32 (data a+9) 1
  MakerAddress.verify a pid buf 3 56

def regResult (s : SvmState) (a pid : Ptr) :=
  target (regArgs s a) (s.stackSp-88) 3 pid 56

theorem regLookup (im : Address.Stored s (name a) k) (space : 88 ≤ s.stackSp.toNat) :
    Spec s (regKey a pid s) 88 (regResult s a pid = some k) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have arg := writeWord start 48 0x72656b616d (by change buf.toNat+48+8 ≤ _;omega)
  have f0 := writePair arg 0 (buf+48) 5 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (data a+10) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (data a+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (regArgs s a) = traceOf s := by
    simp only [regArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n := 3) (pid := pid) (off := 56) im f2
    (by change buf.toNat+56+32 ≤ _;omega) top quiet

theorem regSilent (a pid : Ptr) : BankTrace.Silent (regKey a pid) := by
  intro state
  exact MakerAddress.quiet a pid (state.stackSp-88) 3 56 (regArgs state a)

def marginArgs (s : SvmState) (o a b : Ptr) : SvmState :=
  let buf := s.stackSp-104
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+64) 0x6e696772616d
  let t := pair t buf 0 (buf+64) 6
  let t := pair t buf 16 (name o) 32
  let t := pair t buf 32 (data a+10) 4
  pair t buf 48 (data b+9) 1

def marginKey (o a b pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 104
  storeU64 buf 64 0x6e696772616d
  Owner.seed buf 0 (buf+64) 6
  Owner.seed buf 16 (name o) 32
  Owner.seed buf 32 (data a+10) 4
  Owner.seed buf 48 (data b+9) 1
  MakerAddress.verify b pid buf 4 72

def marginResult (s : SvmState) (o a b pid : Ptr) :=
  target (marginArgs s o a b) (s.stackSp-104) 4 pid 72

theorem marginLookup (im : Address.Stored s (name b) k) (space : 104 ≤ s.stackSp.toNat) :
    Spec s (marginKey o a b pid s) 104 (marginResult s o a b pid = some k) := by
  let buf := s.stackSp-104
  have top : buf.toNat + 104 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (104:Ptr).toNat = 104 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have arg := writeWord start 64 0x6e696772616d (by change buf.toNat+64+8 ≤ _;omega)
  have f0 := writePair arg 0 (buf+64) 6 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (name o) 32 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (data a+10) 4 (by change buf.toNat+32+16 ≤ _;omega)
  have f3 := writePair f2 48 (data b+9) 1 (by change buf.toNat+48+16 ≤ _;omega)
  have quiet : traceOf (marginArgs s o a b) = traceOf s := by
    simp only [marginArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n := 4) (pid := pid) (off := 72) im f3
    (by change buf.toNat+72+32 ≤ _;omega) top quiet

theorem marginSilent (o a b pid : Ptr) : BankTrace.Silent (marginKey o a b pid) := by
  intro state
  exact MakerAddress.quiet b pid (state.stackSp-104) 4 72 (marginArgs state o a b)

end Program.MakerExitLookup
