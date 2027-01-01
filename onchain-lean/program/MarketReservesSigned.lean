import MarketReservesEffect

namespace Program.MarketReservesSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle Bumps)
open MarketReservesWire (Slots slots)
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (asBytes)
variable {s t u v w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {b : Bundle}
    {rt : StartRule.Runtime} {rest : List Row} {q : Slots} {k : Bumps}
open MarketReservesRule (rows selected distinct header attempt result)
open MarketReservesInput (bundleRows Reference)
open MarketReservesPlan (Admit attempted)
open MarketReservesService (Service Ready)
open MarketReservesEffect (Effect)
open BankWire (message)
open GovernProof (Success)
variable {input out : List Row} {msg : Bytes}

structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : StartRule.Runtime) (input : List Row) : Prop where
  wire : StartInput.Input s p len xs rt input
  auth : Reference xs input
  service : ∀ b rest, input = bundleRows b rest → selected (message s p xs len) →
    distinct b → header rt b → Service s (slots p xs len) rt b

theorem prepared (h : Bank s p len xs rt (bundleRows b rest))
    (sel : selected (message s p xs len)) (diff : distinct b) (head : header rt b) :
    Ready s (slots p xs len) rt b := by
  have linked := MarketReservesSerialize.linked h.wire h.auth
  have original := linked.canonical.mpr diff
  have orig := ((MarketReservesAlias.splitSlots h.wire).mp original).1
  have lay := MarketReservesSpace.layout h.wire orig
  exact ⟨h.service b rest rfl sel diff head,linked.input original,lay,head,
    MarketReservesAuthority.located h.wire.bank (MarketReservesInput.many h.wire) lay
      (orig 0 (by decide) (by decide))⟩

theorem shape (op : attempt rt msg input = some out) :
    ∃ b k, input = rows b ∧ Admit rt msg b k ∧ rows (result rt b k) = out := by
  match input with
  | [a,c,d,m,y,z,v,i,f,l,x,e] =>
    let b : Bundle := ⟨a,c,d,m,y,z,v,i,f,l,x,e⟩
    obtain ⟨k,req,eq⟩ := (attempted (b:=b)).mp op
    exact ⟨b,k,rfl,req,eq⟩
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_] | [_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_] |
    _::_::_::_::_::_::_::_::_::_::_::_::_::_ => simp [attempt] at op

theorem unpack (n : 12 ≤ input.length) :
    ∃ b rest, input = bundleRows b rest := by
  match input with
  | a::c::d::m::y::z::v::i::f::l::x::e::rest => exact ⟨⟨a,c,d,m,y,z,v,i,f,l,x,e⟩,rest,rfl⟩
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_] | [_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_] => simp at n

variable (h : Bank s p len xs rt input)
include h

theorem applied (op : MarketReserves.entry p s = .ok () t) :
    ∃ b k, input = rows b ∧ Admit rt (message s p xs len) b k ∧
      Effect s t (slots p xs len) rt b k := by
  have bank := h.wire.bank
  rw [MarketReservesWire.decode bank] at op
  split at op
  · next sel =>
    split at op
    · next many =>
      obtain ⟨b,rest,rfl⟩ := unpack (show 12 ≤ input.length by rw [h.wire.count];exact many)
      rw [MarketReservesWire.parsed bank many,
        MarketReservesCheck.routed (MarketReservesSerialize.linked h.wire h.auth)] at op
      obtain ⟨diff,head,body⟩ := op
      obtain ⟨twelve,k,allow,par,found,effect⟩ :=
        MarketReservesEffect.applied (prepared h sel diff head) body
      have length := congrArg UInt64.toNat twelve
      rw [MakerRoute.countEq bank.wire,show (12:Ptr).toNat = 12 by rfl,←h.wire.count] at length
      have empty : rest = [] := by
        apply List.eq_nil_of_length_eq_zero
        simp only [bundleRows,List.length_append,rows,List.length_cons,List.length_nil] at length
        omega
      exact ⟨b,k,by rw [empty];rfl,⟨sel,diff,head,allow,par,found⟩,effect⟩
    · contradiction
  · contradiction

theorem complete : Success (MarketReserves.entry p s) ↔
    ∃ out, attempt rt (message s p xs len) input = some out := by
  constructor
  · rintro ⟨t,op⟩
    obtain ⟨b,k,rfl,req,_⟩ := applied h op
    exact ⟨_,attempted.mpr ⟨k,req,rfl⟩⟩
  · rintro ⟨out,ok⟩
    obtain ⟨b,k,rfl,⟨sel,diff,head,allow,par,found⟩,_⟩ := shape ok
    have pre : Bank s p len xs rt (bundleRows b []) := h
    have n : xs.length = 12 := by rw [←h.wire.count];rfl
    have sz : 12 ≤ xs.length := by omega
    have service := prepared pre sel diff head
    obtain ⟨t,step⟩ := MarketReservesEffect.possible service allow par found
    refine ⟨t,?_⟩
    rw [MarketReservesWire.decode h.wire.bank,ite_eq_left sel,ite_eq_left sz,
        MarketReservesWire.parsed h.wire.bank sz,
        MarketReservesCheck.routed (MarketReservesSerialize.linked pre.wire pre.auth),n]
    exact ⟨diff,head,step⟩

theorem refused : attempt rt (message s p xs len) input = none ↔
    ∃ code st, MarketReserves.entry p s = .err code st ∧
      OwnerReceipt.visible s (MarketReserves.entry p s) = s := by
  constructor
  · intro no
    apply BankShape.rollback
    intro ok
    obtain ⟨_,hit⟩ := (complete h).mp ok
    rw [no] at hit;contradiction
  · rintro ⟨_,_,err,_⟩
    cases step : attempt rt (message s p xs len) input with
    | none => rfl
    | some out =>
      obtain ⟨_,hit⟩ := (complete h).mpr ⟨out,step⟩
      rw [err] at hit;contradiction

end Program.MarketReservesSigned
