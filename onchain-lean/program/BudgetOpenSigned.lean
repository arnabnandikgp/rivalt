import BudgetOpenBank

namespace Program.BudgetOpenSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CollectSequence (bind refused)
open BankWire (message)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}

open BudgetOpenRule
variable {f : Fixed}

open BudgetOpenHeader (Slots slots)
open StartInput (Input)
variable {q : Slots}

open GovernProof (Success)
variable {count : Ptr}

open BudgetOpenEffect (body)

open BudgetOpenStored (Written)

open BudgetOpenBank (Bank prepared)
open BudgetOpenRoute (call)

variable (b : Bank s p len xs env rt rows)
include b

theorem applied (op : BudgetOpen.entry p s = .ok () t) :
    ∃ f n, rows = Fixed.list f [] ∧ proposed rt (message s p xs len) f = some n ∧
      permitted rt (message s p xs len) f ∧
      Written s t (slots p len xs) rt (message s p xs len) f n := by
  have bank := b.input.bank
  have size : 5 ≤ xs.length := by
    apply Classical.byContradiction
    intro bad
    exact BudgetOpenRoute.small bank (Nat.lt_of_not_ge bad) op
  rw [BudgetOpenRoute.dispatch bank size] at op
  split at op
  · rename_i sel
    have sz := b.input.count
    match rows with
    | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] =>
      simp at sz;omega
    | a::c::m::y::z::tail =>
      let f : Fixed := ⟨a,c,m,y,z⟩
      have input : Input s p len xs rt (f.list tail) := b.input
      rw [call,bind_ok_iff,OwnerContext.one] at op
      obtain ⟨u,h,body⟩ := op
      obtain ⟨diff,head,rfl⟩ := (BudgetOpenInput.checked input).mp h
      have ready := prepared (rest:=tail) b sel diff head
      obtain ⟨five,n,req,ok,effect⟩ :=
        BudgetOpenEffect.applied ready (BankWire.length ..) body
      have num := congrArg UInt64.toNat five
      rw [MakerRoute.countEq bank.wire,show (5:Ptr).toNat = 5 by rfl] at num
      have empty : tail = [] := by
        apply List.eq_nil_of_length_eq_zero
        simp only [List.length_cons] at sz;omega
      exact ⟨f,n,by rw [empty];rfl,req,ok,BudgetOpenStored.written ready ok.1 ok.2.2.2.1 effect⟩
  · contradiction

theorem complete : Success (BudgetOpen.entry p s) ↔
    ∃ out, attempt rt (message s p xs len) rows = some out := by
  constructor
  · rintro ⟨t,op⟩
    obtain ⟨f,n,rfl,req,ok,_⟩ := applied b op
    exact ⟨_,BudgetOpenPlan.requested.mpr ⟨n,req,ok,rfl⟩⟩
  · rintro ⟨out,step⟩
    obtain ⟨f,n,rfl,req,ok,_⟩ := BudgetOpenPlan.shape step
    obtain ⟨sel,diff,head,_⟩ := BudgetOpenPlan.proposedIff.mp req
    have bank := b.input.bank
    have sz : UInt64.ofNat xs.length = 5 := by rw [←b.input.count];rfl
    rw [BudgetOpenRoute.dispatch bank (BudgetOpenInput.many b.input),
      ite_eq_left sel,call,bind ((BudgetOpenInput.checked b.input).mpr ⟨diff,head,rfl⟩),sz]
    exact BudgetOpenEffect.accepts (prepared b sel diff head) (BankWire.length ..) req ok

theorem refused : attempt rt (message s p xs len) rows = none ↔
    ∃ code st, BudgetOpen.entry p s = .err code st ∧
      OwnerReceipt.visible s (BudgetOpen.entry p s) = s := by
  constructor
  · intro no
    apply BankShape.rollback
    intro ok
    obtain ⟨_,hit⟩ := (complete b).mp ok
    rw [no] at hit;contradiction
  · rintro ⟨_,_,err,_⟩
    cases step : attempt rt (message s p xs len) rows with
    | none => rfl
    | some out =>
      obtain ⟨_,hit⟩ := (complete b).mpr ⟨out,step⟩
      rw [err] at hit;contradiction

end Program.BudgetOpenSigned
