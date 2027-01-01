import AdlPermitWire
import JournalOpenAddress

namespace Program.AdlPermitSeeds
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open AdlPermitWire (Slots)
open OwnerScratch
open GovernCheck (Spec target)
variable {s : SvmState} {q : Slots} {who : Key}

def stateArgs (s : SvmState) (q : Slots) :=
  let buf := s.stackSp-88
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+48) 0x65746174736d
  let t := pair t buf 0 (buf+48) 6
  let t := pair t buf 16 (dataPtr q.m+42) 4
  let t := pair t buf 32 (dataPtr q.st+9) 1
  t

abbrev stateLookup (s : SvmState) (q : Slots) :=
  target (stateArgs s q) (s.stackSp-88) 3 q.pid 56

def stateKey (q : Slots) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU64 buf 48 0x65746174736d
  Owner.seed buf 0 (buf+48) 6
  Owner.seed buf 16 (dataPtr q.m+42) 4
  Owner.seed buf 32 (dataPtr q.st+9) 1
  MakerAddress.verify q.st q.pid buf 3 56

theorem stateAddress (key : Address.Stored s (keyPtr q.st) who) (room : 88 ≤ s.stackSp.toNat) :
    Spec s (stateKey q s) 88 (stateLookup s q = some who) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (88:Ptr).toNat = 88 by rfl]
    omega
  have step0 : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have step1 := writeWord step0 48 0x65746174736d
    (by change buf.toNat+48+8 ≤ _;omega)
  have step2 := writePair step1 0 (buf+48) 6
    (by change buf.toNat+0+16 ≤ _;omega)
  have step3 := writePair step2 16 (dataPtr q.m+42) 4
    (by change buf.toNat+16+16 ≤ _;omega)
  have step4 := writePair step3 32 (dataPtr q.st+9) 1
    (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (stateArgs s q) = traceOf s := by
    simp only [stateArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n:=3) (pid:=q.pid) (off:=56) key step4
    (by change buf.toNat+56+32 ≤ _;omega) top quiet

def guardianArgs (s : SvmState) (q : Slots) :=
  let buf := s.stackSp-136
  let t := {s with stackSp := buf}
  let t := t.writeU32 (buf+96) 0x656c6f72
  let t := t.writeU8 (buf+100) 2
  let t := pair t buf 0 (buf+96) 4
  let t := pair t buf 16 (dataPtr q.d+10) 2
  let t := pair t buf 32 (dataPtr q.m+42) 4
  let t := pair t buf 48 (buf+100) 1
  let t := pair t buf 64 (keyPtr q.g) 32
  let t := pair t buf 80 (dataPtr q.role+9) 1
  t

abbrev guardianLookup (s : SvmState) (q : Slots) :=
  target (guardianArgs s q) (s.stackSp-136) 6 q.pid 104

def guardianKey (q : Slots) : SolanaM Unit := do
  let buf ← stackAlloc 136
  storeU32 buf 96 0x656c6f72
  storeU8 buf 100 2
  Owner.seed buf 0 (buf+96) 4
  Owner.seed buf 16 (dataPtr q.d+10) 2
  Owner.seed buf 32 (dataPtr q.m+42) 4
  Owner.seed buf 48 (buf+100) 1
  Owner.seed buf 64 (keyPtr q.g) 32
  Owner.seed buf 80 (dataPtr q.role+9) 1
  MakerAddress.verify q.role q.pid buf 6 104

theorem guardianAddress (key : Address.Stored s (keyPtr q.role) who) (room : 136 ≤ s.stackSp.toNat) :
    Spec s (guardianKey q s) 136 (guardianLookup s q = some who) := by
  let buf := s.stackSp-136
  have top : buf.toNat + 136 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (136:Ptr).toNat = 136 by rfl]
    omega
  have step0 : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have step1 := RegisterLookup.writeFour step0 96 0x656c6f72
    (by change buf.toNat+96+4 ≤ _;omega)
  have step2 := GovernLookup.writeByte step1 100 2
    (by change buf.toNat+100+1 ≤ _;omega)
  have step3 := writePair step2 0 (buf+96) 4
    (by change buf.toNat+0+16 ≤ _;omega)
  have step4 := writePair step3 16 (dataPtr q.d+10) 2
    (by change buf.toNat+16+16 ≤ _;omega)
  have step5 := writePair step4 32 (dataPtr q.m+42) 4
    (by change buf.toNat+32+16 ≤ _;omega)
  have step6 := writePair step5 48 (buf+100) 1
    (by change buf.toNat+48+16 ≤ _;omega)
  have step7 := writePair step6 64 (keyPtr q.g) 32
    (by change buf.toNat+64+16 ≤ _;omega)
  have step8 := writePair step7 80 (dataPtr q.role+9) 1
    (by change buf.toNat+80+16 ≤ _;omega)
  have quiet : traceOf (guardianArgs s q) = traceOf s := by
    simp only [guardianArgs,pairTrace,RegisterLookup.fourTrace,GovernLookup.byteTrace]
    rfl
  exact MakerAddress.derived (n:=6) (pid:=q.pid) (off:=104) key step8
    (by change buf.toNat+104+32 ≤ _;omega) top quiet

def snapshotArgs (s : SvmState) (q : Slots) :=
  let buf := s.stackSp-112
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+64) 0x616e735f6b736972
  let t := t.writeU8 (buf+72) 112
  let t := pair t buf 0 (buf+64) 9
  let t := pair t buf 16 (dataPtr q.d+10) 2
  let t := pair t buf 32 (dataPtr q.m+42) 4
  let t := pair t buf 48 (dataPtr q.risk+9) 1
  t

abbrev snapshotLookup (s : SvmState) (q : Slots) :=
  target (snapshotArgs s q) (s.stackSp-112) 4 q.pid 80

def snapshotKey (q : Slots) : SolanaM Unit := do
  let buf ← stackAlloc 112
  storeU64 buf 64 0x616e735f6b736972
  storeU8 buf 72 112
  Owner.seed buf 0 (buf+64) 9
  Owner.seed buf 16 (dataPtr q.d+10) 2
  Owner.seed buf 32 (dataPtr q.m+42) 4
  Owner.seed buf 48 (dataPtr q.risk+9) 1
  MakerAddress.verify q.risk q.pid buf 4 80

theorem snapshotAddress (key : Address.Stored s (keyPtr q.risk) who) (room : 112 ≤ s.stackSp.toNat) :
    Spec s (snapshotKey q s) 112 (snapshotLookup s q = some who) := by
  let buf := s.stackSp-112
  have top : buf.toNat + 112 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (112:Ptr).toNat = 112 by rfl]
    omega
  have step0 : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have step1 := writeWord step0 64 0x616e735f6b736972
    (by change buf.toNat+64+8 ≤ _;omega)
  have step2 := GovernLookup.writeByte step1 72 112
    (by change buf.toNat+72+1 ≤ _;omega)
  have step3 := writePair step2 0 (buf+64) 9
    (by change buf.toNat+0+16 ≤ _;omega)
  have step4 := writePair step3 16 (dataPtr q.d+10) 2
    (by change buf.toNat+16+16 ≤ _;omega)
  have step5 := writePair step4 32 (dataPtr q.m+42) 4
    (by change buf.toNat+32+16 ≤ _;omega)
  have step6 := writePair step5 48 (dataPtr q.risk+9) 1
    (by change buf.toNat+48+16 ≤ _;omega)
  have quiet : traceOf (snapshotArgs s q) = traceOf s := by
    simp only [snapshotArgs,pairTrace,wordTrace,GovernLookup.byteTrace]
    rfl
  exact MakerAddress.derived (n:=4) (pid:=q.pid) (off:=80) key step6
    (by change buf.toNat+80+32 ≤ _;omega) top quiet

def evidenceArgs (s : SvmState) (q : Slots) :=
  let buf := s.stackSp-128
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+80) 0x5f746c7561666564
  let t := t.writeU32 (buf+88) 0x65736163
  let t := pair t buf 0 (buf+80) 12
  let t := pair t buf 16 (keyPtr q.d) 32
  let t := pair t buf 32 (dataPtr q.m+42) 4
  let t := pair t buf 48 (dataPtr q.risk+222) 8
  let t := pair t buf 64 (dataPtr q.e+9) 1
  t

abbrev evidenceLookup (s : SvmState) (q : Slots) :=
  target (evidenceArgs s q) (s.stackSp-128) 5 q.pid 96

def evidenceKey (q : Slots) : SolanaM Unit := do
  let buf ← stackAlloc 128
  storeU64 buf 80 0x5f746c7561666564
  storeU32 buf 88 0x65736163
  Owner.seed buf 0 (buf+80) 12
  Owner.seed buf 16 (keyPtr q.d) 32
  Owner.seed buf 32 (dataPtr q.m+42) 4
  Owner.seed buf 48 (dataPtr q.risk+222) 8
  Owner.seed buf 64 (dataPtr q.e+9) 1
  MakerAddress.verify q.e q.pid buf 5 96

theorem evidenceAddress (key : Address.Stored s (keyPtr q.e) who) (room : 128 ≤ s.stackSp.toNat) :
    Spec s (evidenceKey q s) 128 (evidenceLookup s q = some who) := by
  let buf := s.stackSp-128
  have top : buf.toNat + 128 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (128:Ptr).toNat = 128 by rfl]
    omega
  have step0 : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have step1 := writeWord step0 80 0x5f746c7561666564
    (by change buf.toNat+80+8 ≤ _;omega)
  have step2 := RegisterLookup.writeFour step1 88 0x65736163
    (by change buf.toNat+88+4 ≤ _;omega)
  have step3 := writePair step2 0 (buf+80) 12
    (by change buf.toNat+0+16 ≤ _;omega)
  have step4 := writePair step3 16 (keyPtr q.d) 32
    (by change buf.toNat+16+16 ≤ _;omega)
  have step5 := writePair step4 32 (dataPtr q.m+42) 4
    (by change buf.toNat+32+16 ≤ _;omega)
  have step6 := writePair step5 48 (dataPtr q.risk+222) 8
    (by change buf.toNat+48+16 ≤ _;omega)
  have step7 := writePair step6 64 (dataPtr q.e+9) 1
    (by change buf.toNat+64+16 ≤ _;omega)
  have quiet : traceOf (evidenceArgs s q) = traceOf s := by
    simp only [evidenceArgs,pairTrace,wordTrace,RegisterLookup.fourTrace]
    rfl
  exact MakerAddress.derived (n:=5) (pid:=q.pid) (off:=96) key step7
    (by change buf.toNat+96+32 ≤ _;omega) top quiet

def marginArgs (s : SvmState) (q : Slots) :=
  let buf := s.stackSp-104
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+64) 0x6e696772616d
  let t := pair t buf 0 (buf+64) 6
  let t := pair t buf 16 (dataPtr q.ma+42) 32
  let t := pair t buf 32 (dataPtr q.ma+74) 4
  let t := pair t buf 48 (dataPtr q.ma+9) 1
  t

abbrev marginLookup (s : SvmState) (q : Slots) :=
  target (marginArgs s q) (s.stackSp-104) 4 q.pid 72

def marginKey (q : Slots) : SolanaM Unit := do
  let buf ← stackAlloc 104
  storeU64 buf 64 0x6e696772616d
  Owner.seed buf 0 (buf+64) 6
  Owner.seed buf 16 (dataPtr q.ma+42) 32
  Owner.seed buf 32 (dataPtr q.ma+74) 4
  Owner.seed buf 48 (dataPtr q.ma+9) 1
  MakerAddress.verify q.ma q.pid buf 4 72

theorem marginAddress (key : Address.Stored s (keyPtr q.ma) who) (room : 104 ≤ s.stackSp.toNat) :
    Spec s (marginKey q s) 104 (marginLookup s q = some who) := by
  let buf := s.stackSp-104
  have top : buf.toNat + 104 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (104:Ptr).toNat = 104 by rfl]
    omega
  have step0 : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have step1 := writeWord step0 64 0x6e696772616d
    (by change buf.toNat+64+8 ≤ _;omega)
  have step2 := writePair step1 0 (buf+64) 6
    (by change buf.toNat+0+16 ≤ _;omega)
  have step3 := writePair step2 16 (dataPtr q.ma+42) 32
    (by change buf.toNat+16+16 ≤ _;omega)
  have step4 := writePair step3 32 (dataPtr q.ma+74) 4
    (by change buf.toNat+32+16 ≤ _;omega)
  have step5 := writePair step4 48 (dataPtr q.ma+9) 1
    (by change buf.toNat+48+16 ≤ _;omega)
  have quiet : traceOf (marginArgs s q) = traceOf s := by
    simp only [marginArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n:=4) (pid:=q.pid) (off:=72) key step5
    (by change buf.toNat+72+32 ≤ _;omega) top quiet

def isolatedArgs (s : SvmState) (q : Slots) :=
  let buf := s.stackSp-120
  let t := {s with stackSp := buf}
  let t := t.writeU32 (buf+80) 0x6f7369
  let t := pair t buf 0 (buf+80) 3
  let t := pair t buf 16 (keyPtr q.ma) 32
  let t := pair t buf 32 (dataPtr q.m+42) 4
  let t := pair t buf 48 (dataPtr q.ip+42) 2
  let t := pair t buf 64 (dataPtr q.ip+9) 1
  t

abbrev isolatedLookup (s : SvmState) (q : Slots) :=
  target (isolatedArgs s q) (s.stackSp-120) 5 q.pid 88

def isolatedKey (q : Slots) : SolanaM Unit := do
  let buf ← stackAlloc 120
  storeU32 buf 80 0x6f7369
  Owner.seed buf 0 (buf+80) 3
  Owner.seed buf 16 (keyPtr q.ma) 32
  Owner.seed buf 32 (dataPtr q.m+42) 4
  Owner.seed buf 48 (dataPtr q.ip+42) 2
  Owner.seed buf 64 (dataPtr q.ip+9) 1
  MakerAddress.verify q.ip q.pid buf 5 88

theorem isolatedAddress (key : Address.Stored s (keyPtr q.ip) who) (room : 120 ≤ s.stackSp.toNat) :
    Spec s (isolatedKey q s) 120 (isolatedLookup s q = some who) := by
  let buf := s.stackSp-120
  have top : buf.toNat + 120 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (120:Ptr).toNat = 120 by rfl]
    omega
  have step0 : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have step1 := RegisterLookup.writeFour step0 80 0x6f7369
    (by change buf.toNat+80+4 ≤ _;omega)
  have step2 := writePair step1 0 (buf+80) 3
    (by change buf.toNat+0+16 ≤ _;omega)
  have step3 := writePair step2 16 (keyPtr q.ma) 32
    (by change buf.toNat+16+16 ≤ _;omega)
  have step4 := writePair step3 32 (dataPtr q.m+42) 4
    (by change buf.toNat+32+16 ≤ _;omega)
  have step5 := writePair step4 48 (dataPtr q.ip+42) 2
    (by change buf.toNat+48+16 ≤ _;omega)
  have step6 := writePair step5 64 (dataPtr q.ip+9) 1
    (by change buf.toNat+64+16 ≤ _;omega)
  have quiet : traceOf (isolatedArgs s q) = traceOf s := by
    simp only [isolatedArgs,pairTrace,RegisterLookup.fourTrace]
    rfl
  exact MakerAddress.derived (n:=5) (pid:=q.pid) (off:=88) key step6
    (by change buf.toNat+88+32 ≤ _;omega) top quiet

def layoutArgs (s : SvmState) (q : Slots) :=
  let buf := s.stackSp-96
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+48) 0x79616c5f6b736972
  let t := t.writeU32 (buf+56) 0x74756f
  let t := pair t buf 0 (buf+48) 11
  let t := pair t buf 16 (dataPtr q.m+42) 4
  let t := pair t buf 32 (dataPtr q.l+9) 1
  t

abbrev layoutLookup (s : SvmState) (q : Slots) :=
  target (layoutArgs s q) (s.stackSp-96) 3 q.pid 64

def layoutKey (q : Slots) : SolanaM Unit := do
  let buf ← stackAlloc 96
  storeU64 buf 48 0x79616c5f6b736972
  storeU32 buf 56 0x74756f
  Owner.seed buf 0 (buf+48) 11
  Owner.seed buf 16 (dataPtr q.m+42) 4
  Owner.seed buf 32 (dataPtr q.l+9) 1
  MakerAddress.verify q.l q.pid buf 3 64

theorem layoutAddress (key : Address.Stored s (keyPtr q.l) who) (room : 96 ≤ s.stackSp.toNat) :
    Spec s (layoutKey q s) 96 (layoutLookup s q = some who) := by
  let buf := s.stackSp-96
  have top : buf.toNat + 96 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (96:Ptr).toNat = 96 by rfl]
    omega
  have step0 : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have step1 := writeWord step0 48 0x79616c5f6b736972
    (by change buf.toNat+48+8 ≤ _;omega)
  have step2 := RegisterLookup.writeFour step1 56 0x74756f
    (by change buf.toNat+56+4 ≤ _;omega)
  have step3 := writePair step2 0 (buf+48) 11
    (by change buf.toNat+0+16 ≤ _;omega)
  have step4 := writePair step3 16 (dataPtr q.m+42) 4
    (by change buf.toNat+16+16 ≤ _;omega)
  have step5 := writePair step4 32 (dataPtr q.l+9) 1
    (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (layoutArgs s q) = traceOf s := by
    simp only [layoutArgs,pairTrace,wordTrace,RegisterLookup.fourTrace]
    rfl
  exact MakerAddress.derived (n:=3) (pid:=q.pid) (off:=64) key step5
    (by change buf.toNat+64+32 ≤ _;omega) top quiet

def executionArgs (s : SvmState) (q : Slots) :=
  let buf := s.stackSp-88
  let t := {s with stackSp := buf}
  let t := t.writeU32 (buf+48) 0x63657865
  let t := pair t buf 0 (buf+48) 4
  let t := pair t buf 16 (keyPtr q.ip) 32
  let t := pair t buf 32 (dataPtr q.r+9) 1
  t

abbrev executionLookup (s : SvmState) (q : Slots) :=
  target (executionArgs s q) (s.stackSp-88) 3 q.pid 56

def executionKey (q : Slots) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU32 buf 48 0x63657865
  Owner.seed buf 0 (buf+48) 4
  Owner.seed buf 16 (keyPtr q.ip) 32
  Owner.seed buf 32 (dataPtr q.r+9) 1
  MakerAddress.verify q.r q.pid buf 3 56

theorem executionAddress (key : Address.Stored s (keyPtr q.r) who) (room : 88 ≤ s.stackSp.toNat) :
    Spec s (executionKey q s) 88 (executionLookup s q = some who) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (88:Ptr).toNat = 88 by rfl]
    omega
  have step0 : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have step1 := RegisterLookup.writeFour step0 48 0x63657865
    (by change buf.toNat+48+4 ≤ _;omega)
  have step2 := writePair step1 0 (buf+48) 4
    (by change buf.toNat+0+16 ≤ _;omega)
  have step3 := writePair step2 16 (keyPtr q.ip) 32
    (by change buf.toNat+16+16 ≤ _;omega)
  have step4 := writePair step3 32 (dataPtr q.r+9) 1
    (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (executionArgs s q) = traceOf s := by
    simp only [executionArgs,pairTrace,RegisterLookup.fourTrace]
    rfl
  exact MakerAddress.derived (n:=3) (pid:=q.pid) (off:=56) key step4
    (by change buf.toNat+56+32 ≤ _;omega) top quiet

end Program.AdlPermitSeeds
