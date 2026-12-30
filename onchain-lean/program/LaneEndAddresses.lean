import LaneEndOutcome

namespace Program.LaneEndAddresses
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts MakerDynamic GovernInput GovernCheck
variable {o b a m l q p pid len : Ptr} {owner budget reg : Raw}
    {e : FirmRule.Env} {xs : List SerializedAccSpec} {keys : Nat → Key} {id : Key}
open OwnerScratch

def budgetArgs (s : SvmState) (b l : Ptr) : SvmState :=
  let buf := s.stackSp-112
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+64) 0x657275736f707865
  let t := t.writeU64 (buf+72) 0x7061635f
  let t := pair t buf 0 (buf+64) 12
  let t := pair t buf 16 (data l+42) 4
  let t := pair t buf 32 (buf+76) 2
  pair t buf 48 (data b+9) 1

def budgetKey (b l pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 112
  storeU64 buf 64 0x657275736f707865
  storeU64 buf 72 0x7061635f
  Owner.seed buf 0 (buf+64) 12
  Owner.seed buf 16 (data l+42) 4
  Owner.seed buf 32 (buf+76) 2
  Owner.seed buf 48 (data b+9) 1
  MakerAddress.verify b pid buf 4 80

def budgetResult (s : SvmState) (b l pid : Ptr) :=
  target (budgetArgs s b l) (s.stackSp-112) 4 pid 80

theorem budgetLookup (im : Address.Stored s (name b) id) (space : 112 ≤ s.stackSp.toNat) :
    Spec s (budgetKey b l pid s) 112 (budgetResult s b l pid = some id) := by
  let buf := s.stackSp-112
  have top : buf.toNat + 112 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (112:Ptr).toNat = 112 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have f0 := writeWord start 64 0x657275736f707865 (by change buf.toNat+64+8 ≤ _;omega)
  have f1 := writeWord f0 72 0x7061635f (by change buf.toNat+72+8 ≤ _;omega)
  have f2 := writePair f1 0 (buf+64) 12 (by change buf.toNat+0+16 ≤ _;omega)
  have f3 := writePair f2 16 (data l+42) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f4 := writePair f3 32 (buf+76) 2 (by change buf.toNat+32+16 ≤ _;omega)
  have f5 := writePair f4 48 (data b+9) 1 (by change buf.toNat+48+16 ≤ _;omega)
  have quiet : traceOf (budgetArgs s b l) = traceOf s := by
    simp only [budgetArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n:=4) (pid:=pid) (off:=80) im f5
    (by change buf.toNat+80+32 ≤ _;omega) top quiet

theorem budgetSilent (b l pid : Ptr) : BankTrace.Silent (budgetKey b l pid) := by
  intro state
  exact MakerAddress.quiet b pid (state.stackSp-112) 4 80 (budgetArgs state b l)

def positionArgs (s : SvmState) (m l q : Ptr) : SvmState :=
  let buf := s.stackSp-120
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+80) 0x6f7369
  let t := pair t buf 0 (buf+80) 3
  let t := pair t buf 16 (name m) 32
  let t := pair t buf 32 (data l+42) 4
  let t := pair t buf 48 (buf+83) 2
  pair t buf 64 (data q+9) 1

def positionKey (m l q pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 120
  storeU64 buf 80 0x6f7369
  Owner.seed buf 0 (buf+80) 3
  Owner.seed buf 16 (name m) 32
  Owner.seed buf 32 (data l+42) 4
  Owner.seed buf 48 (buf+83) 2
  Owner.seed buf 64 (data q+9) 1
  MakerAddress.verify q pid buf 5 88

def positionResult (s : SvmState) (m l q pid : Ptr) :=
  target (positionArgs s m l q) (s.stackSp-120) 5 pid 88

theorem positionLookup (im : Address.Stored s (name q) id) (space : 120 ≤ s.stackSp.toNat) :
    Spec s (positionKey m l q pid s) 120 (positionResult s m l q pid = some id) := by
  let buf := s.stackSp-120
  have top : buf.toNat + 120 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (120:Ptr).toNat = 120 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have f0 := writeWord start 80 0x6f7369 (by change buf.toNat+80+8 ≤ _;omega)
  have f1 := writePair f0 0 (buf+80) 3 (by change buf.toNat+0+16 ≤ _;omega)
  have f2 := writePair f1 16 (name m) 32 (by change buf.toNat+16+16 ≤ _;omega)
  have f3 := writePair f2 32 (data l+42) 4 (by change buf.toNat+32+16 ≤ _;omega)
  have f4 := writePair f3 48 (buf+83) 2 (by change buf.toNat+48+16 ≤ _;omega)
  have f5 := writePair f4 64 (data q+9) 1 (by change buf.toNat+64+16 ≤ _;omega)
  have quiet : traceOf (positionArgs s m l q) = traceOf s := by
    simp only [positionArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n:=5) (pid:=pid) (off:=88) im f5
    (by change buf.toNat+88+32 ≤ _;omega) top quiet

theorem positionSilent (m l q pid : Ptr) : BankTrace.Silent (positionKey m l q pid) := by
  intro state
  exact MakerAddress.quiet q pid (state.stackSp-120) 5 88 (positionArgs state m l q)

end Program.LaneEndAddresses
