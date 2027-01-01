import JournalOpenBank

namespace Program.JournalOpenSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CollectSequence (bind refused)
open BankWire (message)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}
open JournalOpenRule
variable {f : Fixed}
open JournalOpenHeader (Slots slots Images)
open StartInput (Input)
variable {q : Slots}
open GovernProof (Success)
variable {count : Ptr}
open JournalOpenEffect (body)
open JournalOpenStored (Written)
open JournalOpenBank (Bank prepared)
open JournalOpenRoute (call)

variable (b : Bank s p len xs env rt rows)
include b

theorem applied (op : JournalOpen.entry p s = .ok () t) :
    ∃ f n, rows = Fixed.list f [] ∧ proposed rt (message s p xs len) f = some n ∧
      permitted rt (message s p xs len) f ∧
      Written s t (slots p len xs) rt (message s p xs len) f n := by
  have bank := b.input.bank
  have size : 7 ≤ xs.length := by
    apply Classical.byContradiction
    intro bad
    rw [JournalOpenRoute.small bank.wire (Nat.lt_of_not_ge bad)] at op
    contradiction
  rw [JournalOpenRoute.dispatch bank.wire bank.low size] at op
  split at op
  · rename_i sel
    have sz := b.input.count
    match rows with
    | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_] =>
      simp at sz;omega
    | a::c::d::m::i::y::z::tail =>
      let f : Fixed := ⟨a,c,d,m,i,y,z⟩
      have input : Input s p len xs rt (f.list tail) := b.input
      rw [call,bind_ok_iff,OwnerContext.one] at op
      obtain ⟨u,h,body⟩ := op
      obtain ⟨diff,head,rfl⟩ := (JournalOpenInput.checked input).mp h
      have ready := prepared (rest:=tail) b sel diff head
      obtain ⟨seven,n,req,ok,effect⟩ :=
        JournalOpenEffect.applied ready (BankWire.length ..) body
      have num := congrArg UInt64.toNat seven
      rw [MakerRoute.countEq bank.wire,show (7:Ptr).toNat = 7 by rfl] at num
      have empty : tail = [] := by
        apply List.eq_nil_of_length_eq_zero
        simp only [List.length_cons] at sz;omega
      exact ⟨f,n,by rw [empty];rfl,req,ok,JournalOpenStored.written ready ok.1 effect⟩
  · contradiction

theorem complete : Success (JournalOpen.entry p s) ↔
    ∃ out, attempt rt (message s p xs len) rows = some out := by
  constructor
  · rintro ⟨t,op⟩
    obtain ⟨f,n,rfl,req,ok,_⟩ := applied b op
    exact ⟨_,JournalOpenPlan.requested.mpr ⟨n,req,ok,rfl⟩⟩
  · rintro ⟨out,step⟩
    obtain ⟨f,n,rfl,req,ok,_⟩ := JournalOpenPlan.shape step
    obtain ⟨sel,diff,head,_⟩ := JournalOpenPlan.proposedIff.mp req
    have bank := b.input.bank
    have sz : UInt64.ofNat xs.length = 7 := by rw [←b.input.count];rfl
    rw [JournalOpenRoute.dispatch bank.wire bank.low (JournalOpenInput.many b.input),
      ite_eq_left sel,call,bind ((JournalOpenInput.checked b.input).mpr ⟨diff,head,rfl⟩),sz]
    exact JournalOpenEffect.accepts (prepared b sel diff head) (BankWire.length ..) req ok

theorem refused : attempt rt (message s p xs len) rows = none ↔
    ∃ code st, JournalOpen.entry p s = .err code st ∧
      OwnerReceipt.visible s (JournalOpen.entry p s) = s := by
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

end Program.JournalOpenSigned
