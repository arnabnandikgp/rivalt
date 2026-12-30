import MakerManageOutcome

namespace Program.MakerManageComplete
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open MakerInitRule (part)
open Governance (asBytes)
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {owner ctrl book out : Raw} {msg event : Bytes}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : MakerRule.Env}
open MakerManageRule
open MakerManageRoute
open BankWire
open MakerWire (row)
open BankTable (descriptor)
open MakerManageBank
variable (h : Context s p xs len e keys)
open MakerManageAccess (entered)
open MakerClock (stamp)
open MakerManageInput
open MakerManageReadback (Output)
open MakerManageOutcome (Denied outcome)

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) (keys : Nat → Key) : SvmStep Unit → Prop
  | .ok _ post => Accept s p xs len e keys ∧ Output s post p xs len e
  | .err c post => ¬Accept s p xs len e keys ∧ traceOf post = traceOf s ∧
      OwnerReceipt.visible s (.err c post) = s

include h

theorem complete : Receipt s p xs len e keys (MakerManage.entry p s) := by
  rcases outcome h with ⟨yes,t,ok,out⟩ | ⟨no,c,t,err,quiet,_⟩
  · rw [ok];exact ⟨yes,out⟩
  · rw [err];exact ⟨no,quiet,rfl⟩

theorem accepted : Accept s p xs len e keys ↔
    ∃ post, MakerManage.entry p s = .ok () post ∧ Output s post p xs len e := by
  constructor
  · intro yes
    exact ((outcome h).resolve_right (fun no => no.1 yes)).2
  · rintro ⟨_,ok,_⟩
    have proof := complete h
    rw [ok,Receipt] at proof
    exact proof.1

theorem refused : ¬Accept s p xs len e keys ↔ Denied s p := by
  constructor
  · intro no
    exact ((outcome h).resolve_left (fun good => no good.1)).2
  · rintro ⟨_,_,err,_⟩
    have proof := complete h
    rw [err,Receipt] at proof
    exact proof.1

theorem oldPrice (ok : MakerManage.entry p s = .ok () post)
    (price : Raw) (old : Wire.read price.data 42 8 = Wire.read (row s p xs 2).data 182 8)
    (runtime : MakerRule.Env) (request : Bytes) :
    MakerQuoteRule.live runtime request (row post p xs 2) price = false := by
  have proof := complete h
  rw [ok,Receipt] at proof
  exact MakerManageFields.oldPrice proof.2.2.2.2.1 proof.1.2.2.2.2 price old runtime request

theorem previousEpoch (ok : MakerManage.entry p s = .ok () post) (runtime : MakerRule.Env) :
    valid runtime (row post p xs 2) (arg s p xs len) = false := by
  have proof := complete h
  rw [ok,Receipt] at proof
  have step := proof.2.2.2.2.2.2.1
  have agree := (admitted proof.1.2.2.2.2).1
  have ne : word (row post p xs 2) 182 ≠ word (row s p xs 2) 182 := by
    intro eq
    have bound (r : Raw) : Wire.read r.data 182 8 < 2^64 := OwnerDelegate.readBound _ _ _
    have equal := congrArg UInt64.toNat eq
    simp only [word,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (bound _)] at equal
    omega
  simp [valid,← agree,ne]

end Program.MakerManageComplete
