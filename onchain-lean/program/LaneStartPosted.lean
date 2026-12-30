import LaneStartTarget
import ProducerLedger

namespace Program.LaneStartPosted
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open LaneStartRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open LaneStartPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}

open LaneStartFront (Prepared Full)
open LaneStartServices (Services rent)
open LaneStartScope (Scope retained later together)
open LaneStartWire (identities)
variable (h : Services s p len xs env addr) (many : 14 ≤ xs.length)
    (front : Prepared s p xs len env addr)
    (a : openPos p len xs s = .ok mb t) (b : openLane p len xs t = .ok rb u)
open LaneStartWire (Find)
open LaneStartFinish (Can Terms)
open LaneStartLate (Checks)
open LaneStartStore (Base model ip cap)
open LaneStartScope (Away)
open LaneStartEconomics (Valid)
open LaneStartSaved (Written)
open MakerDynamic (data)
open CreateBank (cost)
variable {find : Find} {n lots : Ptr}
open LaneStartTarget (Runtime)
variable (rt : Runtime s p len xs env addr find) (ok : late p len xs u = .ok () v)
    (out : Written s v post p xs (runtime s env addr) mb rb n lots)
open LaneStartImages (ids logs)

def OutsideWrites (p : Ptr) (xs : List SerializedAccSpec) (q : Ptr) :=
  Away p xs q ∧ ¬LaneStartFrame.span p xs 4 q ∧ ¬LaneStartFrame.span p xs 6 q

structure Posted (s t u post : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (events : List Bytes) : Prop where
  scope : ∀ q, s.stackSp.toNat ≤ q.toNat → OutsideWrites p xs q → post.mem q = s.mem q
  positionHeader : BankFrame.same t post (position p xs) 88
  headers : ∀ i, i < xs.length → BankFrame.same u post (accPtr p xs i) 88
  trace : traceOf post = traceOf (OwnerTriple.logged u events)
  emitted : post.logs = (OwnerTriple.logged s events).logs

include many front a b rt ok out

theorem posted : Posted s t u post p xs (logs s p xs (runtime s env addr) rb n lots) := by
  have h := rt.services
  have tab := h.initial.tab
  have initial := LaneStartAfter.scope h a b
  have fr := (LaneStartTarget.lateResult many front a b rt ok).2
  have low := (later initial fr).stack
  have tr := out.events.trans (LaneStartSaved.same _ fr.trace)
  have second := (h.second _ _ _ _ a b).1
  have keep (q : Ptr) (hi : s.stackSp.toNat ≤ q.toNat)
      (safe : ∀ i ∈ ids, ¬LaneStartFrame.span p xs i q) : post.mem q = u.mem q :=
    (out.keep q (Nat.le_trans low hi) safe).trans (fr.keep q (Nat.le_trans initial.stack hi))
  have heads (i : Nat) (hi : i < xs.length) : BankFrame.same u post (accPtr p xs i) 88 := by
    intro q l r
    apply keep q (Nat.le_trans tab.below (Nat.le_trans (BankTable.bound tab hi).base l))
    intro j incl
    have idx : j < xs.length := by simp [ids] at incl;omega
    unfold LaneStartFrame.span inSpanNat
    by_cases lt : j < i
    · have sep := BankSetupSpace.boundary tab lt hi (LaneStartFrame.small j)
      unfold GovernRoute.data at sep
      unfold data
      omega
    · have order := BankRegion.order tab (i:=i) (j:=j) (by omega) (by omega)
      have off := (BankTable.bound tab idx).data
      unfold data
      omega
  refine ⟨?_,?_,heads,tr,?_⟩
  · intro q hi away
    apply Eq.trans _ (initial.keep q hi away.1)
    apply keep q hi
    intro i incl
    simp [ids] at incl
    rcases incl with rfl|rfl|rfl|rfl
    · exact away.2.2
    · exact away.2.1
    · exact ProducerPosted.apart tab (i:=7) (by omega) away.1.1
    · exact ProducerPosted.apart tab (i:=8) (by omega) away.1.2
  · intro q l r
    have bound := BankCreationCarry.slot tab (i:=7) (by omega)
    have before := Nat.le_trans tab.below bound.low
    have first := (h.first _ _ a).1.stack
    apply (heads 7 (by omega) q l r).trans
    unfold position at l r
    apply second.keep q (by omega)
    exact ProducerScope.outside tab (by omega) (i:=7) (by omega) (by decide)
      (k:=8) (by omega) (by decide) (by decide) q l (by have := bound.pad;omega)
  · have same := second.logs.trans (h.first _ _ a).1.logs
    have e := congrArg (fun x => x.2.2.1) tr
    simp only [traceOf,OwnerTriple.logged,same] at e ⊢
    exact e

end Program.LaneStartPosted
