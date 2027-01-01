import LaneStartAfter
import ProducerApproval

namespace Program.LaneStartApproval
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

open LaneStartAfter (scope)
def shape (len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  SolanaM.require (len >= 24) Err.invalidInstructionData
  SolanaM.require (UInt64.ofNat xs.length == 14) 6000

abbrev verify (p : Ptr) (xs : List SerializedAccSpec) :=
  ProducerCode.verify (producer p xs) (code p xs) (AccountView.dataPtr (reg p xs)+174)

def Approved (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  ProducerRule.check (row s p xs 9) (row s p xs 10) (key (row s p xs 3) 174) = none

theorem size (tab : Table s p xs len) (t : SvmState) :
    shape len xs v = .ok () t ↔ (24 ≤ len.toNat ∧ xs.length = 14) ∧ t = v := by
  have count : UInt64.ofNat xs.length = 14 ↔ xs.length = 14 := by
    rw [← UInt64.toNat_inj,MakerRoute.countEq tab.wire];rfl
  simp only [shape,bind_ok_iff,OwnerContext.one,require_ok_iff,beq_iff_eq,
    decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le,count]
  constructor
  · rintro ⟨_,⟨l,rfl⟩,k,rfl⟩
    exact ⟨⟨l,k⟩,rfl⟩
  · rintro ⟨⟨l,k⟩,rfl⟩
    exact ⟨_,⟨l,rfl⟩,k,rfl⟩

include h many front a b

theorem input (fr : Frame u v 464) :
    ProducerVerified.Input v (producer p xs) (code p xs) (AccountView.dataPtr (reg p xs)+174)
      (row s p xs 9) (row s p xs 10) (key (row s p xs 3) 174) := by
  have sc := later (scope h a b) fr
  have tab := h.initial.tab
  have r := (retained tab many (i:=3) (by omega) (by decide) (by decide) (by decide) sc).1
  have width : (row s p xs 3).data.length = 215 := front.2.2.2.2.2.1.2.1
  refine ⟨(retained tab many (i:=9) (by omega) (by decide) (by decide) (by decide) sc).1,
    (retained tab many (i:=10) (by omega) (by decide) (by decide) (by decide) sc).1,
    ProducerBank.field r.bytes r.above 174 (by omega),?_⟩
  obtain ⟨room,aligned⟩ := (h.second t u mb rb a b).2
  have sp := fr.level
  refine ⟨by omega,?_⟩
  unfold ProducerSlice.base
  rw [u64_sub_toNat_noWrap (by change 48 ≤ v.stackSp.toNat;omega),
    show (48 : Ptr).toNat = 48 by rfl]
  omega

theorem checked (fr : Frame u v 464) :
    Spec v ((shape len xs >>= fun _ => verify p xs) v) 48
      ((24 ≤ len.toNat ∧ xs.length = 14) ∧ Approved s p xs) := by
  refine combine (b:=48) (asSpec (size h.initial.tab)) ?_
  intro w ok _
  obtain ⟨_,rfl⟩ := (size h.initial.tab _).mp ok
  have im := input h many front a b fr
  refine ⟨?_, fun _ hit => ProducerVerified.successFrame im hit⟩
  simp [GovernProof.Success,verify,ProducerVerified.accepted im,Approved]

theorem silent (fr : Frame u v 464) :
    observed ((shape len xs >>= fun _ => verify p xs) v) = traceOf v := by
  cases step : shape len xs v with
  | err e t =>
    have quiet : BankTrace.Silent (shape len xs) :=
      BankTrace.bind (BankTrace.require _ _) fun _ => BankTrace.require _ _
    have same := quiet v
    rw [step] at same
    simp only [Bind.bind,SolanaM.bind,step]
    exact same
  | ok x q =>
    cases x
    have eq : q = v := ((size h.initial.tab _).mp step).2
    subst q
    have view := input h many front a b fr
    rw [MakerClock.bind step]
    unfold verify
    cases result : ProducerCode.verify (producer p xs) (code p xs)
        (AccountView.dataPtr (reg p xs)+174) v with
    | ok x w =>
      cases x
      exact (ProducerVerified.successFrame view result).trace
    | err e w =>
      rcases ProducerVerified.failureFrame view result with ⟨rfl,_⟩|⟨frame,_⟩
      · rfl
      · exact frame.trace

end Program.LaneStartApproval
