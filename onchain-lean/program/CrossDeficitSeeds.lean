import CrossDeficitHeader
import AdlPermitSeeds

namespace Program.CrossDeficitSeeds
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}
open BankSlot (Slot)
open CollectSequence (bind)
open AdlPermitHeader (view)
open CrossDeficitWire (Slots)
variable {s t u : SvmState} {p len : Ptr} {q : Slots}
open OwnerScratch
open GovernCheck (Spec target)
variable {who : Key}

def marginArgs (s : SvmState) (q : Slots) :=
  let buf := s.stackSp-104
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+64) 0x6e696772616d
  let t := pair t buf 0 (buf+64) 6
  let t := pair t buf 16 (dataPtr q.margin+42) 32
  let t := pair t buf 32 (dataPtr q.margin+74) 4
  let t := pair t buf 48 (dataPtr q.margin+9) 1
  t

abbrev marginLookup (s : SvmState) (q : Slots) :=
  target (marginArgs s q) (s.stackSp-104) 4 q.pid 72

theorem marginAddress (key : Address.Stored s (keyPtr q.margin) who) (room : 104 ≤ s.stackSp.toNat) :
    Spec s (OrderStart.marginKey q.margin q.pid s) 104 (marginLookup s q = some who) := by
  have parts : OrderStart.marginKey q.margin q.pid = (do
    let buf ← stackAlloc 104
    storeU64 buf 64 0x6e696772616d
    Owner.seed buf 0 (buf+64) 6
    Owner.seed buf 16 (dataPtr q.margin+42) 32
    Owner.seed buf 32 (dataPtr q.margin+74) 4
    Owner.seed buf 48 (dataPtr q.margin+9) 1
    MakerAddress.verify q.margin q.pid buf 4 72 : SolanaM Unit) := by
      simp only [OrderStart.marginKey,MakerAddress.verify]
  rw [parts]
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
  have step3 := writePair step2 16 (dataPtr q.margin+42) 32
    (by change buf.toNat+16+16 ≤ _;omega)
  have step4 := writePair step3 32 (dataPtr q.margin+74) 4
    (by change buf.toNat+32+16 ≤ _;omega)
  have step5 := writePair step4 48 (dataPtr q.margin+9) 1
    (by change buf.toNat+48+16 ≤ _;omega)
  have quiet : traceOf (marginArgs s q) = traceOf s := by
    simp only [marginArgs,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n:=4) (pid:=q.pid) (off:=72) key step5
    (by change buf.toNat+72+32 ≤ _;omega) top quiet

def sessionArgs (s : SvmState) (q : Slots) :=
  let buf := s.stackSp-112
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+64) 0x737365735f71696c
  let t := t.writeU32 (buf+72) 0x6e6f69
  let t := pair t buf 0 (buf+64) 11
  let t := pair t buf 16 (keyPtr q.margin) 32
  let t := pair t buf 32 (dataPtr q.session+74) 8
  let t := pair t buf 48 (dataPtr q.session+9) 1
  t

abbrev sessionLookup (s : SvmState) (q : Slots) :=
  target (sessionArgs s q) (s.stackSp-112) 4 q.pid 80

theorem sessionAddress (key : Address.Stored s (keyPtr q.session) who) (room : 112 ≤ s.stackSp.toNat) :
    Spec s (CrossDeficitAccounts.sessionKey q.margin q.session q.pid s) 112 (sessionLookup s q = some who) := by
  have parts : CrossDeficitAccounts.sessionKey q.margin q.session q.pid = (do
    let buf ← stackAlloc 112
    storeU64 buf 64 0x737365735f71696c
    storeU32 buf 72 0x6e6f69
    Owner.seed buf 0 (buf+64) 11
    Owner.seed buf 16 (keyPtr q.margin) 32
    Owner.seed buf 32 (dataPtr q.session+74) 8
    Owner.seed buf 48 (dataPtr q.session+9) 1
    MakerAddress.verify q.session q.pid buf 4 80 : SolanaM Unit) := by
      simp only [CrossDeficitAccounts.sessionKey,MakerAddress.verify]
  rw [parts]
  let buf := s.stackSp-112
  have top : buf.toNat + 112 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact room),show (112:Ptr).toNat = 112 by rfl]
    omega
  have step0 : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have step1 := writeWord step0 64 0x737365735f71696c
    (by change buf.toNat+64+8 ≤ _;omega)
  have block := RegisterLookup.writeFour step1 72 0x6e6f69 (by change buf.toNat+72+4 ≤ _;omega)
  have step2 := writePair block 0 (buf+64) 11
    (by change buf.toNat+0+16 ≤ _;omega)
  have step3 := writePair step2 16 (keyPtr q.margin) 32
    (by change buf.toNat+16+16 ≤ _;omega)
  have step4 := writePair step3 32 (dataPtr q.session+74) 8
    (by change buf.toNat+32+16 ≤ _;omega)
  have step5 := writePair step4 48 (dataPtr q.session+9) 1
    (by change buf.toNat+48+16 ≤ _;omega)
  have quiet : traceOf (sessionArgs s q) = traceOf s := by
    simp only [sessionArgs,pairTrace,wordTrace,RegisterLookup.fourTrace]
    rfl
  exact MakerAddress.derived (n:=4) (pid:=q.pid) (off:=80) key step5
    (by change buf.toNat+80+32 ≤ _;omega) top quiet


end Program.CrossDeficitSeeds
