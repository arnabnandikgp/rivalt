import ReceiptFinalWire
import AdlPermitSeeds

namespace Program.ReceiptFinalSeeds
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalWire (Slots)
open AccountView (keyPtr dataPtr)
open OwnerScratch
open GovernCheck (Spec target)
variable {s : SvmState} {q : Slots} {who : Key}

def receiptArgs (s : SvmState) (q : Slots) :=
  let buf := s.stackSp-152
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+112) 0x74706965636572
  let t := pair t buf 0 (buf+112) 7
  let t := pair t buf 16 (dataPtr q.r+10) 32
  let t := pair t buf 32 (dataPtr q.r+46) 32
  let t := pair t buf 48 (dataPtr q.r+89) 1
  let t := pair t buf 64 (dataPtr q.r+90) 8
  let t := pair t buf 80 (dataPtr q.r+98) 8
  let t := pair t buf 96 (dataPtr q.r+9) 1
  t

abbrev receiptLookup (s : SvmState) (q : Slots) :=
  target (receiptArgs s q) (s.stackSp-152) 7 q.pid 120

def receiptKey (q : Slots) : SolanaM Unit := do
  let buf ← stackAlloc 152
  storeU64 buf 112 0x74706965636572
  Owner.seed buf 0 (buf+112) 7
  Owner.seed buf 16 (dataPtr q.r+10) 32
  Owner.seed buf 32 (dataPtr q.r+46) 32
  Owner.seed buf 48 (dataPtr q.r+89) 1
  Owner.seed buf 64 (dataPtr q.r+90) 8
  Owner.seed buf 80 (dataPtr q.r+98) 8
  Owner.seed buf 96 (dataPtr q.r+9) 1
  MakerAddress.verify q.r q.pid buf 7 120

theorem receiptAddress (key : Address.Stored s (keyPtr q.r) who) (room : 152 ≤ s.stackSp.toNat) :
    Spec s (receiptKey q s) 152 (receiptLookup s q = some who) := by
  let buf := s.stackSp-152
  have top : buf.toNat + 152 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (152:Ptr).toNat = 152 by rfl]
    omega
  have step0 : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have step1 := writeWord step0 112 0x74706965636572
    (by change buf.toNat+112+8 ≤ _;omega)
  have step2 := writePair step1 0 (buf+112) 7
    (by change buf.toNat+0+16 ≤ _;omega)
  have step3 := writePair step2 16 (dataPtr q.r+10) 32
    (by change buf.toNat+16+16 ≤ _;omega)
  have step4 := writePair step3 32 (dataPtr q.r+46) 32
    (by change buf.toNat+32+16 ≤ _;omega)
  have step5 := writePair step4 48 (dataPtr q.r+89) 1
    (by change buf.toNat+48+16 ≤ _;omega)
  have step6 := writePair step5 64 (dataPtr q.r+90) 8
    (by change buf.toNat+64+16 ≤ _;omega)
  have step7 := writePair step6 80 (dataPtr q.r+98) 8
    (by change buf.toNat+80+16 ≤ _;omega)
  have step8 := writePair step7 96 (dataPtr q.r+9) 1
    (by change buf.toNat+96+16 ≤ _;omega)
  have quiet : traceOf (receiptArgs s q) = traceOf s := by
    simp only [receiptArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n:=7) (pid:=q.pid) (off:=120) key step8
    (by change buf.toNat+120+32 ≤ _;omega) top quiet

def progressArgs (s : SvmState) (q : Slots) :=
  let buf := s.stackSp-96
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+48) 0x5f74706965636572
  let t := t.writeU64 (buf+56) 0x656c74746573
  let t := pair t buf 0 (buf+48) 14
  let t := pair t buf 16 (keyPtr q.r) 32
  let t := pair t buf 32 (dataPtr q.g+9) 1
  t

abbrev progressLookup (s : SvmState) (q : Slots) :=
  target (progressArgs s q) (s.stackSp-96) 3 q.pid 64

def progressKey (q : Slots) : SolanaM Unit := do
  let buf ← stackAlloc 96
  storeU64 buf 48 0x5f74706965636572
  storeU64 buf 56 0x656c74746573
  Owner.seed buf 0 (buf+48) 14
  Owner.seed buf 16 (keyPtr q.r) 32
  Owner.seed buf 32 (dataPtr q.g+9) 1
  MakerAddress.verify q.g q.pid buf 3 64

theorem progressAddress (key : Address.Stored s (keyPtr q.g) who) (room : 96 ≤ s.stackSp.toNat) :
    Spec s (progressKey q s) 96 (progressLookup s q = some who) := by
  let buf := s.stackSp-96
  have top : buf.toNat + 96 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (96:Ptr).toNat = 96 by rfl]
    omega
  have step0 : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have step1 := writeWord step0 48 0x5f74706965636572
    (by change buf.toNat+48+8 ≤ _;omega)
  have step2 := writeWord step1 56 0x656c74746573
    (by change buf.toNat+56+8 ≤ _;omega)
  have step3 := writePair step2 0 (buf+48) 14
    (by change buf.toNat+0+16 ≤ _;omega)
  have step4 := writePair step3 16 (keyPtr q.r) 32
    (by change buf.toNat+16+16 ≤ _;omega)
  have step5 := writePair step4 32 (dataPtr q.g+9) 1
    (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (progressArgs s q) = traceOf s := by
    simp only [progressArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n:=3) (pid:=q.pid) (off:=64) key step5
    (by change buf.toNat+64+32 ≤ _;omega) top quiet

end Program.ReceiptFinalSeeds
