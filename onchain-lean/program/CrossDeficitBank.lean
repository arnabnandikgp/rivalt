import CrossDeficitBegin
import CrossDeficitExecute
import CrossDeficitScope
import OwnerReceipt

namespace Program.CrossDeficitBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CrossDeficitWire (slots)
open CrossDeficitAdmission (audit)
open CrossDeficitValidate (suffix)
open CrossDeficitBegin (Initial)
open CrossDeficitPlan (Track attempt output rewrite)
open CrossDeficitDecision (approved trace)
open CrossDeficitWritten (Written)
open CrossDeficitAttest (Matches)
open BankWire (message)
open GovernInput (Frame)
open GovernProof (Success)
variable {s t : SvmState} {p len : Ptr} {ds : List SerializedAccSpec} {a : Track}
    {all out : List Row} {events : List Bytes}

/-- Canonical serialized inputs, service calls and memory interpretations at
reached rows. The latter are obligations for a concrete bank adapter. -/
structure Bank (s : SvmState) (p len : Ptr) (ds : List SerializedAccSpec) (rt : Runtime)
    (all : List Row) : Prop where
  input : StartInput.Input s p len ds rt all
  room : 600 < s.stackSp.toNat
  aligned : s.stackSp.toNat % 8 = 0
  links : CrossDeficitAliases.Targets ds (OrderInput.name all)
  address : ∀ b rest, all = rows b rest → selected (message s p ds len) →
    CrossDeficitInput.separate b ∧ header rt b →
    CrossDeficitParents.Services s (slots p ds len) rt b
  flow : ∀ b rest, all = rows b rest → ready rt b (message s p ds len) rest →
    ∀ t, Frame s t 560 →
      audit (slots p ds len) (suffix ds) s = .ok (t.stackSp,UInt64.ofNat (count b)) t →
      CrossDeficitExecute.Inputs s t p ds t.stackSp (suffix ds) (slots p ds len) rt s.slot b rest

theorem place (h : Bank s p len ds rt all) (fr : Frame s t 560) :
    ObserveTime.Place (MakerClock.ptr t) := by
  have room := h.room
  have align := h.aligned
  have low := h.input.bank.low
  have lev := fr.level
  have bound := s.stackSp.toNat_lt
  have pos : (MakerClock.ptr t).toNat+40 = t.stackSp.toNat := by
    rw [MakerClock.ptr,u64_sub_toNat_noWrap (by change 40 ≤ _;omega),show (40:Ptr).toNat = 40 by rfl]
    omega
  exact ⟨by rw [Ne,← UInt64.toNat_inj,UInt64.toNat_zero];omega,by omega,by omega,by omega⟩

theorem matched (h : Bank s p len ds rt (rows b rest)) :
    let q := slots p ds len
    let msg := message s p ds len
    Matches s p ds (dataPtr q.margin) q.session rt s.slot msg b rest
      (attempt rt s.slot msg (rows b rest)) (CrossDeficit.entry p s) := by
  have init : Initial s p len ds rt b rest :=
    ⟨h.input,h.links,h.address b rest rfl,by have := h.room;omega⟩
  by_cases yes : ready rt b (message s p ds len) rest
  · obtain ⟨t,fr,first,op⟩ := CrossDeficitBegin.accepted init yes
    rw [op]
    exact CrossDeficitExecute.matched yes (place h fr) fr.trace (h.flow b rest rfl yes t fr first)
  · obtain ⟨code,t,fail,quiet⟩ := CrossDeficitBegin.rejected init yes
    rw [fail]
    exact CrossDeficitExecute.silent (by rintro ⟨_,ok⟩;exact yes ok.1) quiet

theorem full (enough : 3 ≤ all.length) : ∃ b rest, all = rows b rest := by
  match all with
  | [] | [_] | [_,_] => simp at enough
  | d::ma::acct::tail => exact ⟨⟨d,ma,acct⟩,tail,rfl⟩

theorem short (h : Bank s p len ds rt all) (few : ¬3 ≤ all.length) :
    attempt rt s.slot (message s p ds len) all = (none,[]) ∧
      ∃ code, CrossDeficit.entry p s = .err code s := by
  have cap : ¬3 ≤ ds.length := by rw [← h.input.count];exact few
  constructor
  · match all with
    | [] | [_] | [_,_] => rfl
    | _::_::_::_ => simp at few
  · rw [CrossDeficitWire.decode h.input.bank,ite_eq_right cap]
    split <;> exact ⟨_,rfl⟩

end Program.CrossDeficitBank
