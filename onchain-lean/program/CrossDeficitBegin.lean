import CrossDeficitQuiet
import CrossDeficitWritten

namespace Program.CrossDeficitBegin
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

open CrossDeficitAdmission (audit proceed verified)
open CrossDeficitValidate (suffix)
open CrossDeficitWire (slots Selector)
open CrossDeficitAliases (Targets)
open CrossDeficitParents (Services)
open BankWire (message)
open CollectSequence (bind refused)
open GovernInput (Frame)
open StartInput (Input)
variable {s t u : SvmState} {p len : Ptr} {ds : List SerializedAccSpec}

structure Initial (s : SvmState) (p len : Ptr) (ds : List SerializedAccSpec)
    (rt : Runtime) (b : Bundle) (rest : List Row) : Prop where
  input : Input s p len ds rt (rows b rest)
  links : Targets ds (OrderInput.name (rows b rest))
  address : selected (message s p ds len) → CrossDeficitInput.separate b ∧ header rt b →
    Services s (slots p ds len) rt b
  room : 560 ≤ s.stackSp.toNat

variable (h : Initial s p len ds rt b rest)
include h

theorem matchRule (sel : selected ix) :
    verified rt b ds rest ix ↔ ready rt b ix rest := by
  constructor
  · rintro ⟨⟨⟨early,head⟩,addresses,cap,tail,guard⟩,small,amount⟩
    have names := (CrossDeficitAliases.allowed h.links (CrossDeficitInput.countEq h.input)
      cap early).mp tail
    exact ⟨sel,names,head,addresses,cap,guard,small,amount⟩
  · rintro ⟨_,names,head,addresses,cap,guard,small,amount⟩
    have permitted := (CrossDeficitAliases.allowed h.links
      (CrossDeficitInput.countEq h.input) cap names.1).mpr names
    exact ⟨⟨⟨names.1,head⟩,addresses,cap,permitted,guard⟩,small,amount⟩

theorem accepted (ok : ready rt b (message s p ds len) rest) :
    ∃ t, Frame s t 560 ∧
      audit (slots p ds len) (suffix ds) s = .ok (t.stackSp,UInt64.ofNat (count b)) t ∧
      CrossDeficit.entry p s =
      CrossDeficitSteps.body (slots p ds len) t.stackSp (suffix ds) (count b) t := by
  have wide := ok.1.1
  rw [message,BankWire.length] at wide
  obtain ⟨iff,post⟩ := CrossDeficitAdmission.checked h.input (h.address ok.1) wide h.room
  obtain ⟨⟨ctx,n⟩,t,op⟩ := iff.mpr ((matchRule h ok.1).mpr ok)
  obtain ⟨fr,eq,amount⟩ := post _ _ op
  have enough := CrossDeficitInput.many h.input
  have sel : Selector s p ds len := ok.1.2
  have cap : n.toNat ≤ 16 := by rw [amount];exact ok.2.2.2.2.2.2.1
  have size : 24 ≤ len := UInt64.le_iff_toNat_le.mpr wide
  refine ⟨t,fr,?_,?_⟩
  · rw [op,← eq,← amount,UInt64.ofNat_toNat]
  rw [CrossDeficitWire.decode h.input.bank,ite_eq_left sel,ite_eq_left enough,
    ite_eq_left size,CrossDeficitWire.parsed h.input.bank enough,CrossDeficitAdmission.parts]
  change (audit _ (suffix ds) >>= proceed _ (suffix ds)) s = _
  rw [bind op,CrossDeficitSteps.parts _ _ _ _ cap,show n.toNat = count b from amount,show ctx = t.stackSp from eq]

theorem rejected (no : ¬ready rt b (message s p ds len) rest) :
    ∃ code t, CrossDeficit.entry p s = .err code t ∧ traceOf t = traceOf s := by
  have enough := CrossDeficitInput.many h.input
  rw [CrossDeficitWire.decode h.input.bank]
  by_cases sel : Selector s p ds len
  · rw [ite_eq_left sel,ite_eq_left enough]
    by_cases size : 24 ≤ len
    · rw [ite_eq_left size,CrossDeficitWire.parsed h.input.bank enough,CrossDeficitAdmission.parts]
      have wide : 24 ≤ len.toNat := UInt64.le_iff_toNat_le.mp size
      have chosen : selected (message s p ds len) := ⟨by rw [message,BankWire.length];exact wide,sel⟩
      obtain ⟨iff,_⟩ := CrossDeficitAdmission.checked h.input (h.address chosen) wide h.room
      change ∃ code t, (audit _ (suffix ds) >>= proceed _ (suffix ds)) s = .err code t ∧ _
      cases op : audit (slots p ds len) (suffix ds) s with
      | ok y t => exact (no ((matchRule h chosen).mp (iff.mp ⟨y,t,op⟩))).elim
      | err code t =>
        have quiet := CrossDeficitQuiet.audit (slots p ds len) (suffix ds) s
        rw [op] at quiet
        exact ⟨code,t,refused op _,quiet⟩
    · rw [ite_eq_right size]
      exact ⟨_,_,rfl,rfl⟩
  · rw [ite_eq_right sel]
    exact ⟨_,_,rfl,rfl⟩

end Program.CrossDeficitBegin
