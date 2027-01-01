import FlatDefaultBalances

namespace Program.FlatDefaultMove
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open FlatDefaultSpace (Space)
open FlatDefaultData (Data Width)
open FlatDefaultBudget (charges residues nfit rfit)
open FlatDefaultReserve (atom returned)
open FlatDefaultToken (Transfer Called Drawn Returned Service)
open FlatDefaultFrame (Stable stable refundInput)
open FlatDefaultPackets (returnPayment)
open FlatDefaultSeedsTable (payout)
open SweepFeesMath (plus minus)
open LaneEndSigns (wordNat)
open SweepFeesEligible (load)
open FundSpec (Spec)

open FlatDefaultBalances (check startIn startOut initial finalBalances)
open CollectSequence (bind)
open FlatDefaultOffer (move)

def tailOp (q : Slots) (b : Bundle) : SolanaM Unit := do
  if returned b != 0 then
    returnPayment q b
    FlatDefault.balances q.v q.w (startIn b+returned b) (startOut b-returned b)

theorem start (im : Data s q msg b) (w : Width b) :
    move q (atom b) (returned b) s = .ok () t ↔ ∃ u, payout q b s = .ok () u ∧
      (do FlatDefault.balances q.v q.w (startIn b) (startOut b)
          tailOp q b : SolanaM Unit) u = .ok () t := by
  have a : s.readU64 (dataPtr q.v+64) = word b.v.raw 64 :=
    OwnerRead.wordAt im.v.bytes 64 (Nat.le_trans (by decide : 72 ≤ 165) w.v)
  have c : s.readU64 (dataPtr q.w+64) = word b.w.raw 64 :=
    OwnerRead.wordAt im.w.bytes 64 (Nat.le_trans (by decide : 72 ≤ 165) w.w)
  rw [move,FlatDefault.movement,load,load,a,c,bind_ok_iff,OwnerContext.one]
  rfl

def Steps (s t : SvmState) (q : Slots) (b : Bundle) :=
  ∃ u, Drawn s u q b ∧ ((refund b = 0 ∧ t = u) ∨ (0 < refund b ∧ Returned u t q b))

structure Paid (s t : SvmState) (q : Slots) (b : Bundle) : Prop where
  steps : Steps s t q b
  frame : Stable s t q b [11,14]
  level : t.stackSp.toNat + (416 + if 0 < refund b then 440 else 0) = s.stackSp.toNat
  vault : BytesAt t (dataPtr q.v) (result b).v.raw.data
  custody : BytesAt t (dataPtr q.w) (result b).w.raw.data

theorem paid (h : Steps s t q b) : Paid s t q b := by
  obtain ⟨u,first,one|two⟩ := h
  · obtain ⟨nil,rfl⟩ := one
    have eq : net b = draw b := by rw [net,nil,Nat.sub_zero]
    have level := first.2.level
    have tr : Transfer s t q b (net b) := eq.symm ▸ first.1
    exact ⟨⟨_,first,.inl ⟨nil,rfl⟩⟩,stable tr (by omega),
      by rw [ite_eq_right (by omega)];exact level,tr.source,tr.custody⟩
  · obtain ⟨due,last⟩ := two
    have a := first.2.level
    have c := last.2.level
    have left := stable first.1 (by omega)
    have right := stable last.1 (by omega)
    refine ⟨⟨_,first,.inr ⟨due,last⟩⟩,⟨by omega,?_⟩,by rw [ite_eq_left due];omega,
      last.1.source,last.1.custody⟩
    intro p lo out
    exact (right.keep p (Nat.le_trans left.stack lo) out).trans (left.keep p lo out)

theorem remainder (acc : accounting b) :
    (returned b != 0) = true ↔ 0 < refund b := by
  rw [bne_iff_ne,ne_eq,← UInt64.toNat_inj,UInt64.toNat_zero,returned,rfit acc]
  omega

theorem checked (im : Data s q msg b) (w : Width b) (sp : Space q b)
    (room : 856 < s.stackSp.toNat) (hi : s.stackSp.toNat ≤ STACK_MEM_HI.toNat)
    (acc : accounting b) (service : Service s q b) :
    Spec s (move q (atom b) (returned b)) (token b) (fun z => Paid s z q b) := by
  have send := FlatDefaultToken.sent im w sp (by omega) hi service
  have first := initial acc
  have last := finalBalances acc
  have back : ∀ u, payout q b s = .ok () u → 0 < refund b →
      Spec u (returnPayment q b) (token b) (fun z => Returned u z q b) := by
    intro u done due
    have a := (send.committed done).2
    have level := a.2.level
    exact FlatDefaultToken.returned (refundInput (stable a.1 (by omega)) sp im) w sp
      (by omega) (by omega) service done a.1 due
  constructor
  · intro tok
    obtain ⟨u,done⟩ := send.complete tok
    have before := check (send.committed done).2.1 w first.1 first.2
    by_cases due : 0 < refund b
    · obtain ⟨z,run⟩ := (back u done due).complete tok
      refine ⟨z,(start im w).mpr ⟨u,done,?_⟩⟩
      rw [bind before,tailOp,ite_eq_left ((remainder acc).mpr due),bind run]
      exact check ((back u done due).committed run).2.1 w last.1 last.2
    · refine ⟨u,(start im w).mpr ⟨u,done,?_⟩⟩
      rw [bind before,tailOp,ite_eq_right (mt (remainder acc).mp due)]
      rfl
  · intro t run
    obtain ⟨u,done,after⟩ := (start im w).mp run
    obtain ⟨tok,drawn⟩ := send.committed done
    refine ⟨tok,paid ⟨u,drawn,?_⟩⟩
    rw [bind (check drawn.1 w first.1 first.2),tailOp] at after
    by_cases due : 0 < refund b
    · rw [ite_eq_left ((remainder acc).mpr due),bind_ok_iff,OwnerContext.one] at after
      obtain ⟨z,run,finish⟩ := after
      have ret := ((back u done due).committed run).2
      rw [check ret.1 w last.1 last.2] at finish
      cases finish
      exact .inr ⟨due,ret⟩
    · rw [ite_eq_right (mt (remainder acc).mp due)] at after
      cases after
      exact .inl ⟨by omega,rfl⟩

end Program.FlatDefaultMove
