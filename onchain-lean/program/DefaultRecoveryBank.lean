import DefaultRecoveryPublish

namespace Program.DefaultRecoveryBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultRecoveryRule
open DefaultRecoveryWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultRecoveryWire (ptrs)
open AdlPermitFields (Data Width)
open CollectSequence (bind)
variable {slot : UInt64} {d : Ptr}
open BankWire (message)

/-- The bounded source stack, address derivations, live clock and page lookup
are required services. No account creation or rent service is used. -/
structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (rt : Runtime)
    (all : List Row) : Prop where
  input : StartInput.Input s p len xs rt all
  room : 1808 ≤ s.stackSp.toNat
  service : ∀ b rest, all = rows b rest → selected (message s p xs len) →
    distinct b → header rt b → DefaultRecoveryBody.Service s (slots p xs len) rt s.slot b rest

theorem inputs (h : Bank s p len xs rt (rows b rest)) (sel : selected (message s p xs len))
    (diff : distinct b) (hd : header rt b) :
    DefaultRecoveryBody.Input s (slots p xs len) rt s.slot b rest := by
  have im := DefaultRecoveryInput.images h.input ((DefaultRecoveryInput.canonical h.input).mpr diff)
  have arity := h.input.count
  simp only [rows,List.length_cons] at arity
  have cap := h.input.bank.wire.lenLt64
  exact ⟨h.service b rest rfl sel diff hd,DefaultRecoveryHeader.data im,
    DefaultRecoveryHeader.width hd,h.room,DefaultRecoverySpace.ready h.input diff,by omega,
    DefaultRecoverySpace.disjoint h.input diff⟩

abbrev uniqueRisk (q : Slots) := DefaultRecovery.distinctRisk q.risk q.e q.ma q.ip q.l q.r

theorem checked : uniqueRisk q s = .ok () t ↔
    s.mem q.risk = ABI.nonDupMarker ∧
      (s.mem q.e != 5 && s.mem q.ma != 5 && s.mem q.ip != 5 &&
        s.mem q.l != 5 && s.mem q.r != 5) = true ∧ t = s := by
  rw [uniqueRisk,DefaultRecovery.distinctRisk,bind_ok_iff,OwnerContext.one]
  simp only [requireNonDup_ok_iff,and_assoc,exists_and_left,exists_eq_left]
  have load (a : Ptr) : rawLoadU8 a s = .ok (s.mem a) s := rfl
  rw [bind (load q.e),bind (load q.ma),bind (load q.ip),bind (load q.l),bind (load q.r),require_ok_iff]

theorem unique (ok : uniqueRisk q s = .ok () t) : t = s :=
  (checked.mp ok).2.2

theorem passes (orig : DefaultRecoveryHeader.Original s q) : uniqueRisk q s = .ok () s := by
  obtain ⟨_,_,_,_,risk,e,ma,ip,l,r⟩ := orig
  exact checked.mpr ⟨risk,by rw [e,ma,ip,l,r];decide,rfl⟩

theorem count (h : StartInput.Input s p len xs rt (rows b rest)) :
    UInt64.ofNat xs.length - 11 = UInt64.ofNat rest.length := by
  have arity := h.count
  simp only [rows,List.length_cons] at arity
  rw [show xs.length = rest.length+11 by omega,UInt64.ofNat_add,
    show UInt64.ofNat 11 = 11 by rfl,UInt64.add_sub_cancel]

end Program.DefaultRecoveryBank
