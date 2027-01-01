import FlatDefaultWire
import AdlPermitSeeds

namespace Program.FlatDefaultSeeds
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultWire (Slots)
open AccountView (keyPtr dataPtr)
open OwnerScratch
open GovernCheck (Spec target)
variable {s : SvmState} {q : Slots} {who : Key}

def settlementArgs (s : SvmState) (q : Slots) :=
  let buf := s.stackSp-104
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+64) 0x656c74746573
  let t := pair t buf 0 (buf+64) 6
  let t := pair t buf 16 (dataPtr q.m+42) 4
  let t := pair t buf 32 (buf+70) 2
  let t := pair t buf 48 (dataPtr q.pool+9) 1
  t

abbrev settlementLookup (s : SvmState) (q : Slots) :=
  target (settlementArgs s q) (s.stackSp-104) 4 q.pid 72

def settlementKey (q : Slots) : SolanaM Unit := do
  let buf ← stackAlloc 104
  storeU64 buf 64 0x656c74746573
  Owner.seed buf 0 (buf+64) 6
  Owner.seed buf 16 (dataPtr q.m+42) 4
  Owner.seed buf 32 (buf+70) 2
  Owner.seed buf 48 (dataPtr q.pool+9) 1
  MakerAddress.verify q.pool q.pid buf 4 72

theorem settlementAddress (key : Address.Stored s (keyPtr q.pool) who) (room : 104 ≤ s.stackSp.toNat) :
    Spec s (settlementKey q s) 104 (settlementLookup s q = some who) := by
  let buf := s.stackSp-104
  have top : buf.toNat + 104 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (104:Ptr).toNat = 104 by rfl]
    omega
  have step0 : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have step1 := writeWord step0 64 0x656c74746573
    (by change buf.toNat+64+8 ≤ _;omega)
  have step3 := writePair step1 0 (buf+64) 6
    (by change buf.toNat+0+16 ≤ _;omega)
  have step5 := writePair step3 16 (dataPtr q.m+42) 4
    (by change buf.toNat+16+16 ≤ _;omega)
  have step6 := writePair step5 32 (buf+70) 2
    (by change buf.toNat+32+16 ≤ _;omega)
  have step7 := writePair step6 48 (dataPtr q.pool+9) 1
    (by change buf.toNat+48+16 ≤ _;omega)
  have quiet : traceOf (settlementArgs s q) = traceOf s := by
    simp only [settlementArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n:=4) (pid:=q.pid) (off:=72) key step7
    (by change buf.toNat+72+32 ≤ _;omega) top quiet

def journalArgs (s : SvmState) (q : Slots) :=
  let buf := s.stackSp-128
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+80) 0x72756f6a5f736e69
  let t := t.writeU64 (buf+88) 0x6c616e
  let t := pair t buf 0 (buf+80) 11
  let t := pair t buf 16 (keyPtr q.d) 32
  let t := pair t buf 32 (dataPtr q.m+42) 4
  let t := pair t buf 48 (buf+91) 2
  let t := pair t buf 64 (dataPtr q.j+9) 1
  t

abbrev journalLookup (s : SvmState) (q : Slots) :=
  target (journalArgs s q) (s.stackSp-128) 5 q.pid 96

def journalKey (q : Slots) : SolanaM Unit := do
  let buf ← stackAlloc 128
  storeU64 buf 80 0x72756f6a5f736e69
  storeU64 buf 88 0x6c616e
  Owner.seed buf 0 (buf+80) 11
  Owner.seed buf 16 (keyPtr q.d) 32
  Owner.seed buf 32 (dataPtr q.m+42) 4
  Owner.seed buf 48 (buf+91) 2
  Owner.seed buf 64 (dataPtr q.j+9) 1
  MakerAddress.verify q.j q.pid buf 5 96

theorem journalAddress (key : Address.Stored s (keyPtr q.j) who) (room : 128 ≤ s.stackSp.toNat) :
    Spec s (journalKey q s) 128 (journalLookup s q = some who) := by
  let buf := s.stackSp-128
  have top : buf.toNat + 128 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (128:Ptr).toNat = 128 by rfl]
    omega
  have step0 : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have step1 := writeWord step0 80 0x72756f6a5f736e69
    (by change buf.toNat+80+8 ≤ _;omega)
  have step2 := writeWord step1 88 0x6c616e
    (by change buf.toNat+88+8 ≤ _;omega)
  have step3 := writePair step2 0 (buf+80) 11
    (by change buf.toNat+0+16 ≤ _;omega)
  have step4 := writePair step3 16 (keyPtr q.d) 32
    (by change buf.toNat+16+16 ≤ _;omega)
  have step5 := writePair step4 32 (dataPtr q.m+42) 4
    (by change buf.toNat+32+16 ≤ _;omega)
  have step6 := writePair step5 48 (buf+91) 2
    (by change buf.toNat+48+16 ≤ _;omega)
  have step7 := writePair step6 64 (dataPtr q.j+9) 1
    (by change buf.toNat+64+16 ≤ _;omega)
  have quiet : traceOf (journalArgs s q) = traceOf s := by
    simp only [journalArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n:=5) (pid:=q.pid) (off:=96) key step7
    (by change buf.toNat+96+32 ≤ _;omega) top quiet

def evidenceArgs (s : SvmState) (q : Slots) :=
  let buf := s.stackSp-128
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+80) 0x5f746c7561666564
  let t := t.writeU32 (buf+88) 0x65736163
  let t := pair t buf 0 (buf+80) 12
  let t := pair t buf 16 (keyPtr q.d) 32
  let t := pair t buf 32 (dataPtr q.m+42) 4
  let t := pair t buf 48 (q.ix+8) 8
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
  Owner.seed buf 48 (q.ix+8) 8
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
  have step6 := writePair step5 48 (q.ix+8) 8
    (by change buf.toNat+48+16 ≤ _;omega)
  have step7 := writePair step6 64 (dataPtr q.e+9) 1
    (by change buf.toNat+64+16 ≤ _;omega)
  have quiet : traceOf (evidenceArgs s q) = traceOf s := by
    simp only [evidenceArgs,pairTrace,wordTrace,RegisterLookup.fourTrace]
    rfl
  exact MakerAddress.derived (n:=5) (pid:=q.pid) (off:=96) key step7
    (by change buf.toNat+96+32 ≤ _;omega) top quiet

end Program.FlatDefaultSeeds
