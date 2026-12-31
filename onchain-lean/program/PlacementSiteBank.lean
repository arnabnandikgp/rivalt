import PlacementSitePass

namespace Program.PlacementSiteBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail)
open PlacementChosen (cursor Chosen)
open PlacementBranchStart (buffer)
open PlacementContextData (Inputs)
open MakerClock (ptr stamp)
variable {s t u v z : SvmState} {p len height mask i : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {rt : StartRule.Runtime} {keys : Nat → Key} {k : Key} {b : UInt8}
    {ip : Raw} {used : Nat}

open PlacementPositionRoute (request)
open PlacementBankTail (count)
open PlacementBranchStart (endArgs)
open PlacementContext (base state)
open CollectSequence (bind)
variable {ctx slot now prior : Ptr}

open PlacementBankTail (rest)
open PlacementTickPass (position tick)
open LaneCashLeg (inspect spent)
open PlacementContextView (Known)
open PlacementRequestPass (Stable)
variable {w : SvmState}

open PlacementSiteRuntime (Bank)
open PlacementSitePass (Rule Outcome Calls)
open PlacementTickEntry (Aligned)
open PlacementRequestRoute (prepare)
open CollectTable (input)
variable {older : List Key}

def origin (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (i : Ptr)
    (w : SvmState) (ctx : Ptr) (e : Governance.Env) (ip : Raw) (older : List Key) :=
  let x := slots p xs len
  let y := rows s p xs
  Bank s w p len xs ctx (position p xs i) (dataPtr x.exec) (dataPtr x.layout) e ip y.exec y.layout
    (key y.exec 10 :: older)

theorem receiver (h : PlacementRawEntry.Runtime s p xs len e) (fr : Frame s w used) :
    Address.Stored (input w) (OwnerPair.program p xs len) e.runtime.clearing := by
  have low : 0x400000000 ≤ p.toNat := h.bank.wire.aboveAccLo
  have high := h.bank.wire.noWrap
  have endAt : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
    h.bank.wire.accPtr_toNat (Nat.le_refl _)
  have msg : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  have pid : (OwnerPair.program p xs len).toNat = (OwnerPair.message p xs).toNat+len.toNat :=
    u64_add_toNat_noWrap (by omega)
  have cap : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  rw [← h.receiverId]
  apply CollectProgress.held (s:=s) (fun j ge => fr.keep j (by omega))
  exact BankWire.stored (s:=input s) (by change 0x400000000 ≤ _;omega) (by omega)

variable (h : PlacementRawEntry.Runtime s p xs len e) (ready : Ready s p xs len height e true)
    (tail : Tail xs keys) (chosen : Chosen s p xs e i ip)
    (facts : Inputs s t z u p len xs e mask i k b) (room : 1888 ≤ s.stackSp.toNat)
    (aligned : Aligned (rows s p xs).exec (rows s p xs).layout)
    (valid : Portfolio.validLeg (Venue.Release.leg ip) = true)
    (fr : Frame u w (spent u (position p xs i)))
include h ready tail chosen facts room aligned valid fr

theorem bank :
    ∃ older, CollectMask.Tracked mask (rest s p xs) older ∧ Known (rest s p xs) older ∧
      origin s p len xs i w (base z) e ip older := by
  have win := PlacementTickWindow.window h ready tail chosen facts (by omega) fr
  have top := win.high
  have first := facts.frame.level
  have cap := (PlacementContextData.bounds (BankWire.message s p xs len)).2
  have next := fr.level
  have cost : spent u (position p xs i) ≤ 48 := by
    unfold spent CollectPosition.used
    split <;> decide
  have low : s.stackSp.toNat ≤ 0x400000000 := h.bank.low
  have equal : (base z).toNat = u.stackSp.toNat := congrArg UInt64.toNat facts.pointers.stack.symm
  have pos : (base z+152).toNat = (base z).toNat+152 := u64_add_ofNat_toNat_noWrap (k:=152) (by omega)
  have start : w.readU64 (base z+152) = u.readU64 (base z+152) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge _ => fr.keep j (by omega))
  have fixed := PlacementRawEntry.input h ready.1
  have im := PlacementBankInput.images fixed
  have record := PlacementBankInput.slot fixed (i:=8) (by decide)
  have initial := (PlacementChosen.located h ready tail
    (show Frame s s 0 from ⟨rfl,fun _ _ => rfl,rfl⟩) chosen).2
  obtain ⟨older,tracked,known,view⟩ := win.marked
  refine ⟨older,tracked,known,h.bank,win.frame,by omega,top,start.trans facts.pointers.start,view,?_,
    ⟨win.selected.bytes,chosen.2.2.2.2.2.1,valid,by omega,win.low,Nat.le_trans top initial.above⟩,
    win.record.bytes,im.execSize,record.high,win.layout.bytes,im.layoutSize,by omega,aligned⟩
  rw [win.pid]
  exact receiver h (compose facts.frame fr)

end Program.PlacementSiteBank
