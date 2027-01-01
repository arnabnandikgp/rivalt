import BackstopRegisterLedger
import BackstopExitEvent
import LaneEndTail

namespace Program.BackstopRegisterEvents
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BackstopRegisterRule
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {f : Fixed} {k : Bumps}
open BackstopRegisterWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open BackstopRegisterSpace (Layout)
open BackstopRegisterReady (Ready Assets)
open BackstopRegisterPost (Effect)
open FundChunk (Chunk part)
open Creation (zeros)
open Governance (asBytes)
open MarketReservesFrame (Window)
open CollectLogLevel (Stable bind copy)
open BackstopRegisterWriters (Root Pos Cap)
open BackstopRegisterOutput (Output Writes)
open FundBuffer (Source)
open OwnerTriple (logged)

def emit (q : Slots) (n : Ptr) : SolanaM Unit := do
  Owner.emit q.src q.src q.pos n 2
  BackstopExit.emit (dataPtr q.root) (dataPtr q.cap) (keyPtr q.cap)

theorem two {x y : Bytes} (a : traceOf u = traceOf (logged t [x]))
    (b : traceOf v = traceOf (logged u [y])) :
    traceOf v = traceOf (logged t [x,y]) := by
  rw [b,OwnerEmit.loggedTrace _ a]
  simp [logged,List.append_assoc]

variable (layout : Layout q f) (ready : Ready s q rt msg f) (head : header rt f)
    (ok : allowed msg f) (o : Writes s t q msg f k)
    (room : 480 ≤ s.stackSp.toNat) (aligned : s.stackSp.toNat % 8 = 0)
include layout ready head ok o room aligned

theorem inputs : OwnerEmit.Inputs t q.src q.src q.pos 2 (payment t.slot msg f) := by
  have low := ready.low
  have eq := congrArg UInt64.toNat o.level
  have ms := head.2.1.2.2.1.2.1
  obtain ⟨srcKey,posKey,_⟩ := Output.keys layout ready o.toOutput
  have ns := BackstopRegisterOutput.sizeSource msg f ms
  obtain ⟨left,rev,same⟩ := BackstopRegisterLedger.source ms ok
  obtain ⟨l0,l1,l2,l3,l4,l5,l6,l7,l8,l9,l10,l11,l12,l13,
    ⟨_,rk,ro,rf,rs,rd,_⟩,⟨_,pk,po,pf,ps,pd,_⟩,⟨_,ck,co,cf,cs,cd,_⟩,rp,pc,ci⟩ := layout
  have distinct : q.src ≠ q.pos := by
    intro dup
    have eq : dataPtr q.pos = dataPtr q.src := congrArg dataPtr dup.symm
    rw [eq] at pd
    omega
  have src : Source t (dataPtr q.src) (debited msg f) := ⟨o.src,by omega⟩
  have pos : Source t (dataPtr q.pos) (position msg f k.pos) := ⟨o.pos,by omega⟩
  let a := {f.src.raw with data := debited msg f}
  have unchanged (i : Nat) (fit : i+32 ≤ 83) :
      Address.Stored t (dataPtr q.src+UInt64.ofNat i) (key f.src.raw i) := by
    have kept : key a i = key f.src.raw i := by unfold key;dsimp only [a];rw [same i fit]
    rw [← kept]
    exact LaneEndMovementFields.identity (a:=a) src (by dsimp only [a];omega)
  refine ⟨⟨by omega,by omega,by rw [eq];exact aligned⟩,rfl,rfl,rfl,unchanged 10 (by decide),
    unchanged 42 (by decide),⟨by omega,srcKey⟩,⟨by omega,posKey⟩,
    LaneEndMovementFields.word (i:=101) (a:=a) src (by dsimp only [a];omega) rev,?_,?_⟩
  · rw [show OwnerEmit.cashAt q.src q.src 2 = dataPtr q.src+83 by simp [OwnerEmit.cashAt]]
    exact LaneEndMovementFields.word (i:=83) (a:=a) src (by dsimp only [a];omega) left
  · have paid : Wire.read (position msg f k.pos) 45 8 = amount msg :=
      LaneStartFields.cashField _ _ _ (Nat.lt_of_le_of_lt ok.2.2.2.1
        (Nat.lt_of_le_of_lt ok.2.2.2.2.1 (by decide)))
    rw [show OwnerEmit.cashAt q.src q.pos 2 = dataPtr q.pos+45 by simp [OwnerEmit.cashAt,distinct]]
    exact LaneEndMovementFields.word (i:=45) (a:={f.pos.raw with data := position msg f k.pos}) pos
      (show 45+8 ≤ (position msg f k.pos).length by rw [o.posLen];decide) paid

set_option maxHeartbeats 440000 in
theorem emitted : ∃ v, emit q (UInt64.ofNat (amount msg)) t = .ok () v ∧ Output s v q msg f k ∧
    traceOf v = traceOf (logged s (logs s.slot msg f k)) := by
  obtain ⟨u,one,first⟩ := OwnerEmit.emitted (inputs layout ready head ok o room aligned)
  have level := LaneStartMovement.movement one
  have dep : u.stackSp.toNat+240 = t.stackSp.toNat := by
    rw [level,UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr
      (by rw [o.level];change 240 ≤ _;omega)),show (240:Ptr).toNat = 240 by rfl,o.level]
    omega
  have low := ready.low
  have eq := congrArg UInt64.toNat o.level
  have slot : t.slot = s.slot := congrArg (fun x => x.2.1) o.quiet
  have win : Window t u s.stackSp.toNat (2^64) := fun j ge _ => first.keep j (by omega)
  have im := Output.later layout o.toOutput low win
  have capKey := (Output.keys layout ready im).2.2
  have lay := layout
  obtain ⟨l0,l1,l2,l3,l4,l5,l6,l7,l8,l9,l10,l11,l12,l13,
    ⟨_,rk,ro,rf,rs,rd,_⟩,⟨_,pk,po,pf,ps,pd,_⟩,⟨_,ck,co,cf,cs,cd,_⟩,rp,pc,ci⟩ := layout
  obtain ⟨v,other,second⟩ := BackstopExitEvent.logged ⟨im.root,by omega⟩
    (by rw [im.rootLen];decide) ⟨im.cap,by omega⟩ (by rw [im.capLen];decide)
    ⟨capKey,by omega⟩ (width ..) (by omega)
  have win2 : Window u v s.stackSp.toNat (2^64) := fun j ge _ => second.keep j (by omega)
  refine ⟨v,(bind_ok_iff ..).mpr ⟨(),u,one,other⟩,Output.later lay im low win2,?_⟩
  rw [two first.trace second.trace,LaneEndTail.logs o.quiet,slot]
  rfl

end Program.BackstopRegisterEvents
