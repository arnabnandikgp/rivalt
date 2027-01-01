import TopUpInsuranceMove

namespace Program.TopUpInsuranceSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open TopUpInsuranceRule
variable {s t u z post : SvmState} {p len n pid : Ptr} {xs : List SerializedAccSpec}
    {rt : StartRule.Runtime} {b : Bundle} {rest input out : List Row} {msg : Bytes}
open TopUpInsuranceWire (slots resolve identify move)
open TopUpInsuranceAlias (many bundleRows splitSlots)
open TopUpInsuranceToken (Stack)
open TopUpInsuranceAddress (Service)
open TopUpInsuranceEffect (Written)
open MarketReservesInput (Reference)
open BankWire (message)
open GovernProof (Success)
variable {ev : Bytes}

/-- Standard serializer, stack and external services. The services
only connect calls at their actual arguments to independent models. -/
structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : StartRule.Runtime) (input : List Row) : Prop where
  wire : StartInput.Input s p len xs rt input
  auth : Reference xs input
  stack : Stack s
  service : ∀ b, input = rows b → selected (message s p xs len) →
    distinct b → header rt b → Service s (slots p xs len) (resolve s (slots p xs len)) rt b
  token : ∀ b, input = rows b → selected (message s p xs len) → distinct b → header rt b →
    TopUpInsuranceToken.Bank s (slots p xs len) b (amount (message s p xs len))

theorem shape (op : attempt rt s.slot msg input = some (out,ev)) :
    ∃ b, input = rows b ∧ approved rt msg b ∧
      out = rows (result b (amount msg)) ∧ ev = event s.slot b (amount msg) := by
  match input with
  | [g,d,m,i,y,a,v,w,k] => exact ⟨⟨g,d,m,i,y,a,v,w,k⟩,rfl,(attempted (b:=⟨g,d,m,i,y,a,v,w,k⟩)).mp op⟩
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_] | [_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_] | _::_::_::_::_::_::_::_::_::_::_ => simp [attempt] at op

theorem unpack (n : 9 ≤ input.length) :
    ∃ b rest, input = bundleRows b rest := by
  match input with
  | g::d::m::i::y::a::v::w::k::rest => exact ⟨⟨g,d,m,i,y,a,v,w,k⟩,rest,rfl⟩
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_] | [_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_] => simp at n

abbrev ids (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  identify (slots p xs len) (resolve s (slots p xs len))

theorem prepared (h : Bank s p len xs rt (rows b))
    (sel : selected (message s p xs len)) (diff : distinct b) (head : header rt b) :
    (Success (ids s p len xs s) ↔ parents rt b ∧ reserve rt b ∧ accounts b) ∧
    ∀ t, ids s p len xs s = .ok () t →
      TopUpInsuranceMove.Ready s t (slots p xs len) rt b (amount (message s p xs len)) := by
  have wire : StartInput.Input s p len xs rt (bundleRows b []) := h.wire
  have linked := TopUpInsuranceInput.linked wire h.auth
  have original := linked.canonical.mpr diff
  have orig := ((splitSlots wire).mp original).1
  have im := linked.input original
  have room := h.stack.room
  have check := TopUpInsuranceAddress.all (TopUpInsuranceAddress.inputs im)
    head.2.1 head.2.2 (h.service b rfl sel diff head) (by omega)
  exact ⟨check.iff,fun _ op => ⟨im,head,h.stack,TopUpInsuranceInput.space wire orig,
    check.frame _ op,op,h.token b rfl sel diff head⟩⟩

variable (h : Bank s p len xs rt input)
include h

theorem applied (op : TopUpInsurance.entry p s = .ok () t) :
    ∃ b, input = rows b ∧ approved rt (message s p xs len) b ∧
      Written s t (slots p xs len) b (amount (message s p xs len)) := by
  have bank := h.wire.bank
  rw [TopUpInsuranceWire.decode bank] at op
  split at op
  · next sel =>
    split at op
    · next bound =>
      obtain ⟨b,rest,rfl⟩ := unpack (show 9 ≤ input.length by rw [h.wire.count];exact bound)
      rw [TopUpInsuranceWire.parsed bank bound,TopUpInsuranceCheck.routed
        (TopUpInsuranceInput.linked h.wire h.auth)] at op
      obtain ⟨nine,diff,hd,t',matched,done⟩ := op
      have length := congrArg UInt64.toNat nine
      rw [MakerRoute.countEq bank.wire,show (9:Ptr).toNat = 9 by rfl,←h.wire.count] at length
      have empty : rest = [] := by
        apply List.eq_nil_of_length_eq_zero
        simp only [bundleRows,List.length_append,rows,List.length_cons,List.length_nil] at length
        omega
      subst rest
      obtain ⟨allowed,ready⟩ := prepared (b:=b) h sel diff hd
      obtain ⟨parents,reserve,accounts⟩ := allowed.mp ⟨_,matched⟩
      obtain ⟨⟨limits,pays,advances⟩,effect⟩ :=
        (TopUpInsuranceMove.transfer (ready t' matched)).committed done
      exact ⟨b,rfl,⟨⟨sel,diff,hd,parents,reserve,accounts,limits⟩,pays,advances⟩,effect⟩
    · contradiction
  · contradiction

theorem complete : Success (TopUpInsurance.entry p s) ↔
    ∃ out ev, attempt rt s.slot (message s p xs len) input = some (out,ev) := by
  constructor
  · rintro ⟨_,op⟩
    obtain ⟨b,rfl,ok,_⟩ := applied h op
    exact ⟨_,_,attempted.mpr ⟨ok,rfl,rfl⟩⟩
  · rintro ⟨out,ev,ok⟩
    obtain ⟨b,rfl,⟨⟨sel,diff,hd,parents,reserve,accounts,limit⟩,paid,adv⟩,_⟩ := shape ok
    have wire : StartInput.Input s p len xs rt (bundleRows b []) := h.wire
    have n : xs.length = 9 := by rw [←h.wire.count];rfl
    have sz : 9 ≤ xs.length := by omega
    obtain ⟨allowed,ready⟩ := prepared h sel diff hd
    obtain ⟨t,matchOp⟩ := allowed.mpr ⟨parents,reserve,accounts⟩
    obtain ⟨z,done⟩ := (TopUpInsuranceMove.transfer (ready t matchOp)).complete ⟨limit,paid,adv⟩
    refine ⟨z,?_⟩
    rw [TopUpInsuranceWire.decode h.wire.bank,ite_eq_left sel,ite_eq_left sz,
      TopUpInsuranceWire.parsed h.wire.bank sz,
      TopUpInsuranceCheck.routed (TopUpInsuranceInput.linked wire h.auth),n]
    exact ⟨rfl,diff,hd,t,matchOp,done⟩

theorem refused : attempt rt s.slot (message s p xs len) input = none ↔
    ∃ code st, TopUpInsurance.entry p s = .err code st ∧
      OwnerReceipt.visible s (TopUpInsurance.entry p s) = s := by
  constructor
  · intro no
    apply BankShape.rollback
    intro ok
    obtain ⟨_,_,hit⟩ := (complete h).mp ok
    rw [no] at hit;contradiction
  · rintro ⟨_,_,err,_⟩
    cases step : attempt rt s.slot (message s p xs len) input with
    | none => rfl
    | some pair =>
      obtain ⟨out,ev⟩ := pair
      obtain ⟨_,hit⟩ := (complete h).mpr ⟨out,ev,step⟩
      rw [err] at hit;contradiction

end Program.TopUpInsuranceSigned
