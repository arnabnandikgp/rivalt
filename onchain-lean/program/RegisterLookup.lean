import RegisterFlat
import GovernLookup

namespace Program.RegisterLookup
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerScratch OwnerEvents GovernInput GovernCheck

/-! Separate descriptor placement from the externally supplied account
address results. Each lookup is silent and preserves caller memory. -/

theorem writeFour {s t : SvmState} {buf : Ptr} (pre : Below s t buf)
    (off : Ptr) (value : UInt32) (room : buf.toNat + off.toNat + 4 ≤ s.stackSp.toNat) :
    Below s (t.writeU32 (buf+off) value) buf := by
  have fits := s.stackSp.toNat_lt
  have atPtr : (buf+off).toNat = buf.toNat + off.toNat :=
    u64_add_toNat_noWrap (by omega)
  refine ⟨pre.sp,?_⟩
  intro p hi
  rw [MemBytes.writeU32_mem_outside _ _ _ _ (by omega) (by omega)]
  exact pre.keep p hi

theorem fourTrace (s : SvmState) (p : Ptr) (v : UInt32) :
    traceOf (s.writeU32 p v) = traceOf s := rfl

def userArgs (s : SvmState) (p : Ptr) : SvmState :=
  let buf := s.stackSp-104
  let a := AccountView.dataPtr p
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+64) 0x6e696772616d
  let t := pair t buf 0 (buf+64) 6
  let t := pair t buf 16 (a+42) 32
  let t := pair t buf 32 (a+74) 4
  pair t buf 48 (a+9) 1

def userKey (p pid : Ptr) : SolanaM Unit := do
  let a := AccountView.dataPtr p
  let buf ← stackAlloc 104
  storeU64 buf 64 0x6e696772616d
  Owner.seed buf 0 (buf+64) 6
  Owner.seed buf 16 (a+42) 32
  Owner.seed buf 32 (a+74) 4
  Owner.seed buf 48 (a+9) 1
  Govern.checkAddress p pid buf 4 (buf+72)

def userResult (s : SvmState) (p pid : Ptr) :=
  target (userArgs s p) (s.stackSp-104) 4 pid 72

theorem user {s : SvmState} {p pid : Ptr} {m : Raw} {e : Env}
    (im : Image s p m) (space : 104 ≤ s.stackSp.toNat)
    (bind : Derives e m [Creation.seed "margin",field m 42 32,field m 74 4]
      (userResult s p pid)) :
    Spec s (userKey p pid s) 104
      (e.derive [Creation.seed "margin",field m 42 32,field m 74 4] =
        some (m.account.key,byte m 9)) := by
  let a := AccountView.dataPtr p
  let buf := s.stackSp-104
  have top : buf.toNat + 104 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (104:Ptr).toNat = 104 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have f0 := writeWord start 64 0x6e696772616d (by change buf.toNat+64+8 ≤ _;omega)
  have f1 := writePair f0 0 (buf+64) 6 (by change buf.toNat+0+16 ≤ _;omega)
  have f2 := writePair f1 16 (a+42) 32 (by change buf.toNat+16+16 ≤ _;omega)
  have f3 := writePair f2 32 (a+74) 4 (by change buf.toNat+32+16 ≤ _;omega)
  have f4 := writePair f3 48 (a+9) 1 (by change buf.toNat+48+16 ≤ _;omega)
  have quiet : traceOf (userArgs s p) = traceOf s := by
    simp only [userArgs,pairTrace,wordTrace]
    rfl
  exact address (count := 4) (pid := pid) (off := 72) im f4
    (by change buf.toNat+72+32 ≤ _;omega) top quiet bind

def layoutArgs (s : SvmState) (p : Ptr) : SvmState :=
  let buf := s.stackSp-96
  let a := AccountView.dataPtr p
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+48) 0x79616c5f6b736972
  let t := t.writeU32 (buf+56) 0x74756f
  let t := pair t buf 0 (buf+48) 11
  let t := pair t buf 16 (a+42) 4
  pair t buf 32 (a+9) 1

def layoutKey (p pid : Ptr) : SolanaM Unit := do
  let a := AccountView.dataPtr p
  let buf ← stackAlloc 96
  storeU64 buf 48 0x79616c5f6b736972
  storeU32 buf 56 0x74756f
  Owner.seed buf 0 (buf+48) 11
  Owner.seed buf 16 (a+42) 4
  Owner.seed buf 32 (a+9) 1
  Govern.checkAddress p pid buf 3 (buf+64)

def layoutResult (s : SvmState) (p pid : Ptr) :=
  target (layoutArgs s p) (s.stackSp-96) 3 pid 64

theorem layout {s : SvmState} {p pid : Ptr} {m : Raw} {e : Env}
    (im : Image s p m) (space : 96 ≤ s.stackSp.toNat)
    (bind : Derives e m [Creation.seed "risk_layout",field m 42 4]
      (layoutResult s p pid)) :
    Spec s (layoutKey p pid s) 96
      (e.derive [Creation.seed "risk_layout",field m 42 4] =
        some (m.account.key,byte m 9)) := by
  let a := AccountView.dataPtr p
  let buf := s.stackSp-96
  have top : buf.toNat + 96 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (96:Ptr).toNat = 96 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have f0 := writeWord start 48 0x79616c5f6b736972 (by change buf.toNat+48+8 ≤ _;omega)
  have f1 := writeFour f0 56 0x74756f (by change buf.toNat+56+4 ≤ _;omega)
  have f2 := writePair f1 0 (buf+48) 11 (by change buf.toNat+0+16 ≤ _;omega)
  have f3 := writePair f2 16 (a+42) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f4 := writePair f3 32 (a+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (layoutArgs s p) = traceOf s := by
    simp only [layoutArgs,pairTrace,wordTrace,fourTrace]
    rfl
  exact address (count := 3) (pid := pid) (off := 64) im f4
    (by change buf.toNat+64+32 ≤ _;omega) top quiet bind

def directoryArgs (s : SvmState) (p : Ptr) : SvmState :=
  let buf := s.stackSp-168
  let a := AccountView.dataPtr p
  let t := {s with stackSp := buf}
  let t := t.writeU32 (buf+164) 0x72696472
  let t := pair t buf 0 (buf+164) 4
  let t := pair t buf 16 (a+10) 4
  let t := pair t buf 32 (a+14) 1
  let t := pair t buf 48 (a+15) 2
  let t := pair t buf 64 (a+17) 1
  let t := pair t buf 80 (a+18) 8
  pair t buf 96 (a+9) 1

def directoryKey (p pid : Ptr) : SolanaM Unit := do
  let a := AccountView.dataPtr p
  let buf ← stackAlloc 168
  storeU32 buf 164 0x72696472
  Owner.seed buf 0 (buf+164) 4
  Owner.seed buf 16 (a+10) 4
  Owner.seed buf 32 (a+14) 1
  Owner.seed buf 48 (a+15) 2
  Owner.seed buf 64 (a+17) 1
  Owner.seed buf 80 (a+18) 8
  Owner.seed buf 96 (a+9) 1
  Govern.checkAddress p pid buf 7 (buf+128)

def directoryResult (s : SvmState) (p pid : Ptr) :=
  target (directoryArgs s p) (s.stackSp-168) 7 pid 128

theorem directory {s : SvmState} {p pid : Ptr} {m : Raw} {e : Env}
    (im : Image s p m) (space : 168 ≤ s.stackSp.toNat)
    (bind : Derives e m [Creation.seed "rdir",field m 10 4,[byte m 14],field m 15 2,[byte m 17],field m 18 8]
      (directoryResult s p pid)) :
    Spec s (directoryKey p pid s) 168
      (e.derive [Creation.seed "rdir",field m 10 4,[byte m 14],field m 15 2,[byte m 17],field m 18 8] =
        some (m.account.key,byte m 9)) := by
  let a := AccountView.dataPtr p
  let buf := s.stackSp-168
  have top : buf.toNat + 168 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (168:Ptr).toNat = 168 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have f0 := writeFour start 164 0x72696472 (by change buf.toNat+164+4 ≤ _;omega)
  have f1 := writePair f0 0 (buf+164) 4 (by change buf.toNat+0+16 ≤ _;omega)
  have f2 := writePair f1 16 (a+10) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f3 := writePair f2 32 (a+14) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have f4 := writePair f3 48 (a+15) 2 (by change buf.toNat+48+16 ≤ _;omega)
  have f5 := writePair f4 64 (a+17) 1 (by change buf.toNat+64+16 ≤ _;omega)
  have f6 := writePair f5 80 (a+18) 8 (by change buf.toNat+80+16 ≤ _;omega)
  have f7 := writePair f6 96 (a+9) 1 (by change buf.toNat+96+16 ≤ _;omega)
  have quiet : traceOf (directoryArgs s p) = traceOf s := by
    simp only [directoryArgs,pairTrace,fourTrace]
    rfl
  exact address (count := 7) (pid := pid) (off := 128) im f7
    (by change buf.toNat+128+32 ≤ _;omega) top quiet bind

def isoArgs (s : SvmState) (ma l p : Ptr) : SvmState :=
  let buf := s.stackSp-120
  let a := AccountView.dataPtr p
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+80) 0x6f7369
  let t := pair t buf 0 (buf+80) 3
  let t := pair t buf 16 (AccountView.keyPtr ma) 32
  let t := pair t buf 32 (AccountView.dataPtr l+42) 4
  let t := pair t buf 48 (a+42) 2
  pair t buf 64 (a+9) 1

def isoKey (ma l p pid : Ptr) : SolanaM Unit := do
  let a := AccountView.dataPtr p
  let buf ← stackAlloc 120
  storeU64 buf 80 0x6f7369
  Owner.seed buf 0 (buf+80) 3
  Owner.seed buf 16 (AccountView.keyPtr ma) 32
  Owner.seed buf 32 (AccountView.dataPtr l+42) 4
  Owner.seed buf 48 (a+42) 2
  Owner.seed buf 64 (a+9) 1
  Govern.checkAddress p pid buf 5 (buf+88)

def isoResult (s : SvmState) (ma l p pid : Ptr) :=
  target (isoArgs s ma l p) (s.stackSp-120) 5 pid 88

theorem iso {s : SvmState} {ma l p pid : Ptr} {m : Raw} {e : Env} {parent : Key} {mid : Bytes}
    (im : Image s p m) (space : 120 ≤ s.stackSp.toNat)
    (bind : Derives e m [Creation.seed "iso",asBytes parent,mid,field m 42 2]
      (isoResult s ma l p pid)) :
    Spec s (isoKey ma l p pid s) 120
      (e.derive [Creation.seed "iso",asBytes parent,mid,field m 42 2] =
        some (m.account.key,byte m 9)) := by
  let a := AccountView.dataPtr p
  let buf := s.stackSp-120
  have top : buf.toNat + 120 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (120:Ptr).toNat = 120 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have f0 := writeWord start 80 0x6f7369 (by change buf.toNat+80+8 ≤ _;omega)
  have f1 := writePair f0 0 (buf+80) 3 (by change buf.toNat+0+16 ≤ _;omega)
  have f2 := writePair f1 16 (AccountView.keyPtr ma) 32 (by change buf.toNat+16+16 ≤ _;omega)
  have f3 := writePair f2 32 (AccountView.dataPtr l+42) 4 (by change buf.toNat+32+16 ≤ _;omega)
  have f4 := writePair f3 48 (a+42) 2 (by change buf.toNat+48+16 ≤ _;omega)
  have f5 := writePair f4 64 (a+9) 1 (by change buf.toNat+64+16 ≤ _;omega)
  have quiet : traceOf (isoArgs s ma l p) = traceOf s := by
    simp only [isoArgs,pairTrace,wordTrace]
    rfl
  exact address (count := 5) (pid := pid) (off := 88) im f5
    (by change buf.toNat+88+32 ≤ _;omega) top quiet bind

end Program.RegisterLookup
