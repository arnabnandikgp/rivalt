import BackstopRegisterBody

namespace Program.BackstopRegisterSigned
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
open BackstopRegisterStored (Written)
open BackstopRegisterWire (body route)
open BackstopRegisterBody (Service Linked)
open BackstopRegisterPlan (Found requested)
open BankWire (message)
open GovernProof (Success)

structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : Runtime) (rows : List Row) : Prop where
  wire : StartInput.Input s p len xs rt rows
  service : ∀ f rest, rows = Fixed.list f rest → selected (message s p xs len) →
    distinct f = true → header rt f → Service s (slots p len xs) rt (message s p xs len) f

abbrev Admit (rt : Runtime) (msg : Bytes) (f : Fixed) (k : Bumps) :=
  approved rt msg f ∧ Found rt msg f k

theorem prepared (h : Bank s p len xs rt (f.list rest)) (sel : selected (message s p xs len))
    (diff : distinct f = true) (head : header rt f) :
    Linked s (slots p len xs) rt (message s p xs len) f := by
  have orig := (BackstopRegisterInput.unique h.wire).mpr diff
  exact ⟨h.service f rest rfl sel diff head,BackstopRegisterSpace.layout h.wire orig,head,
    BackstopRegisterInput.images h.wire orig,
    (BankLayout.instruction h.wire.bank.wire h.wire.bank.low).2.1⟩

theorem routed (h : StartInput.Input s p len xs rt (f.list rest)) {n : Ptr} :
    route (slots p len xs) len n s = .ok () t ↔
      distinct f = true ∧ header rt f ∧ body (slots p len xs) len n s = .ok () t := by
  rw [route,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨u,op,done⟩
    obtain ⟨diff,head,rfl⟩ := (BackstopRegisterInput.checked h).mp op
    exact ⟨diff,head,done⟩
  · rintro ⟨diff,head,done⟩
    exact ⟨s,(BackstopRegisterInput.checked h).mpr ⟨diff,head,rfl⟩,done⟩

theorem unpack (n : 11 ≤ rows.length) :
    ∃ f rest, rows = Fixed.list f rest := by
  match rows with
  | g::o::a::d::m::b::src::r::i::k::y::rest => exact ⟨⟨g,o,a,d,m,b,src,r,i,k,y⟩,rest,rfl⟩
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_] | [_,_,_,_,_,_,_]
  | [_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_] => simp at n

variable (h : Bank s p len xs rt rows)
include h

theorem applied (op : BackstopRegister.entry p s = .ok () t) :
    ∃ f k, rows = Fixed.list f [] ∧ Admit rt (message s p xs len) f k ∧
      Written s t (slots p len xs) rt (message s p xs len) f k := by
  have bank := h.wire.bank
  rw [BackstopRegisterWire.decode bank] at op
  split at op
  · next sel =>
    split at op
    · next many =>
      obtain ⟨f,rest,rfl⟩ := unpack (show 11 ≤ rows.length by rw [h.wire.count];exact many)
      rw [BackstopRegisterWire.parsed bank many,routed h.wire] at op
      obtain ⟨diff,head,step⟩ := op
      obtain ⟨count,pay,par,wide,ok,k,found,post⟩ :=
        BackstopRegisterBody.applied (prepared h sel diff head) (BankWire.length ..) step
      have length := congrArg UInt64.toNat count
      rw [MakerRoute.countEq bank.wire,show (11:Ptr).toNat = 11 by rfl,←h.wire.count] at length
      have empty : rest = [] := by
        apply List.eq_nil_of_length_eq_zero
        simp only [Fixed.list,List.length_cons] at length
        omega
      exact ⟨f,k,by rw [empty],⟨⟨sel,diff,head,pay,par,wide,ok⟩,found⟩,post⟩
    · contradiction
  · contradiction

theorem complete : Success (BackstopRegister.entry p s) ↔
    ∃ out events, attempt rt s.slot (message s p xs len) rows = some (out,events) := by
  constructor
  · rintro ⟨t,op⟩
    obtain ⟨f,k,rfl,⟨req,found⟩,_⟩ := applied h op
    exact ⟨_,_,requested.mpr ⟨req,k,found,rfl,rfl⟩⟩
  · rintro ⟨out,ev,ok⟩
    obtain ⟨f,rfl,⟨sel,diff,head,pay,par,wide,valid⟩,k,found,_⟩ := BackstopRegisterPlan.shape ok
    have n : xs.length = 11 := by rw [←h.wire.count];rfl
    have sz : 11 ≤ xs.length := by omega
    have setup := prepared h sel diff head
    obtain ⟨t,step⟩ := BackstopRegisterBody.possible setup (BankWire.length ..) pay par wide valid found
    refine ⟨t,?_⟩
    rw [BackstopRegisterWire.decode h.wire.bank,ite_eq_left sel,ite_eq_left sz,
      BackstopRegisterWire.parsed h.wire.bank sz,routed h.wire,n]
    exact ⟨diff,head,step⟩

theorem refused : attempt rt s.slot (message s p xs len) rows = none ↔
    ∃ code st, BackstopRegister.entry p s = .err code st ∧
      OwnerReceipt.visible s (BackstopRegister.entry p s) = s := by
  constructor
  · intro no
    apply BankShape.rollback
    intro ok
    obtain ⟨_,_,hit⟩ := (complete h).mp ok
    rw [no] at hit
    contradiction
  · rintro ⟨_,_,err,_⟩
    cases step : attempt rt s.slot (message s p xs len) rows with
    | none => rfl
    | some y =>
      obtain ⟨out,ev⟩ := y
      obtain ⟨_,hit⟩ := (complete h).mpr ⟨out,ev,step⟩
      rw [err] at hit
      contradiction

end Program.BackstopRegisterSigned
