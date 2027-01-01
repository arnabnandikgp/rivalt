import LaneStartFinish

namespace Program.LaneStartTarget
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

structure Runtime (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (env : Governance.Env) (addr : List Bytes → Option Key) (find : Find) : Prop where
  services : Services s p len xs env addr
  clock : ∀ t u mb rb, openPos p len xs s = .ok mb t → openLane p len xs t = .ok rb u →
    u.slot = s.slot
  authority : ∀ t u mb rb, Prepared s p xs len env addr → openPos p len xs s = .ok mb t →
    openLane p len xs t = .ok rb u → LaneStartAfter.Search s u p len xs addr
  publication : ∀ t u v w mb rb, Prepared s p xs len env addr → openPos p len xs s = .ok mb t →
    openLane p len xs t = .ok rb u → late p len xs u = .ok () v →
    LaneStart.assign (data (budget p xs)) (LaneStartFinish.count v p xs) v = .ok () w →
    LaneStartBooks.Search s w p xs find

variable (rt : Runtime s p len xs env addr find) (ok : late p len xs u = .ok () v)
include many front a b

theorem base (fr : Frame u v 512) (h : Services s p len xs env addr) :
    Base s v p len xs := by
  obtain ⟨pos,dst⟩ := LaneStartLayout.blank h many front a b fr
  obtain ⟨_,_,_,_,_,_,m,k,g⟩ := front
  exact ⟨h.initial.tab,many,later (LaneStartAfter.scope h a b) fr,m.2.2.1,k.2.1,g.2.2.1,pos,dst⟩

include rt ok

theorem lateResult : Checks s p xs len (runtime s env addr) ∧ Frame u v 512 := by
  have spec := LaneStartLate.spec rt.services many front a b (rt.authority _ _ _ _ front a b)
  exact ⟨spec.iff.mp ⟨_,ok⟩,spec.frame _ ok⟩

theorem result : LaneStartFinish.Result s v p len xs (runtime s env addr) find mb rb
    (complete p xs mb rb v) := by
  obtain ⟨yes,fr⟩ := lateResult many front a b rt ok
  obtain ⟨room,aligned⟩ := (rt.services.second _ _ _ _ a b).2
  have depth := fr.level
  have stamp : v.slot = s.slot := (congrArg (fun a => a.2.1) fr.trace).trans (rt.clock _ _ _ _ a b)
  exact LaneStartFinish.done (base many front a b fr rt.services) yes.2.1 front.2.2.2.2.2.1.2.1
    (by omega) (by omega) stamp (fun w => rt.publication _ _ _ w _ _ front a b ok) mb rb

theorem allowed : GovernProof.Success (complete p xs mb rb v) ↔ Can s p len xs find := by
  have done := result many front a b rt ok
  cases hit : complete p xs mb rb v with
  | ok x post =>
    rw [hit,LaneStartFinish.Result] at done
    obtain ⟨n,l,terms,bound,valid,_⟩ := done
    exact ⟨fun _ => (LaneStartFinish.can terms).mpr ⟨bound,valid⟩,fun _ => ⟨post,rfl⟩⟩
  | err e post =>
    rw [hit,LaneStartFinish.Result] at done
    simp [GovernProof.Success,done.1]

end Program.LaneStartTarget
