import BankWireThree

namespace Program.BankWireTriple
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTriple BankWireSupport
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {a b d : SerializedAccSpec} (wire : ValidSerializedInput s p xs len)
    (size : 8 ≤ len)
open BankWireMany BankOutcome
variable {initialized : Prop} (h : BankTriple.Input s p a b d len r)
    (canonical : BankAlias.Canonical [a,b,d] keys)
    (tag : triple ((message s p [a,b,d] len).take 8))
    (agree : Agreed s p a b d len r initialized)
include h

theorem original : BankOriginal.Unique [a,b,d] := by
  intro i hi
  match i with
  | 0 => exact h.one
  | 1 => exact h.two
  | 2 => exact h.three
  | n+3 => simp at hi;omega

include canonical in
theorem names :
    BankAlias.Distinct keys 3 ∧ (owner s p a b d).account.key = keys 0 ∧
    (margin s p a b d).account.key = keys 1 ∧ (target s p a b d).account.key = keys 2 :=
  ⟨(BankAlias.distinct canonical).mp (original h),canonical.named 0 (by simp) h.one,
    canonical.named 1 (by simp) h.two,canonical.named 2 (by simp) h.three⟩

theorem rent (post : BankStable.Preserved s t p a b d len) :
    ∀ i, i < 3 → s.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset) =
      t.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset) := by
  intro i hi
  have same {v : SerializedAccSpec} (atSlot : [a,b,d][i]? = some v) (orig : v.isDup = false) :=
    (BankOwnerNames.balance h.wire atSlot orig).trans
      (BankOwnerNames.balance post.serialized atSlot orig).symm
  match i with
  | 0 => exact same rfl h.one
  | 1 => exact same rfl h.two
  | 2 => exact same rfl h.three
  | n+3 => omega

include size tag agree

theorem receipt (ok : OwnerWire.entry p s = .ok () t) :
    ∃ events, BankTripleReceipt.Receipt s t p a b d len r events ∧
      ∀ i, i < 3 → s.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset) =
        t.readU64 (accPtr p [a,b,d] i+ABI.accLamportsOffset) := by
  rw [forwarded h.wire size tag (by simp)] at ok
  obtain ⟨es,post⟩ := BankTripleReceipt.committed h agree.1 ok
  exact ⟨es,post,rent h post.stable⟩

theorem decision :
    GovernProof.Success (OwnerWire.entry p s) ↔
      ∃ z, Membership.dispatch r (clock s) (message s p [a,b,d] len)
        [owner s p a b d,margin s p a b d,target s p a b d] = some z := by
  rw [forwarded h.wire size tag (by simp),agree.1.1]
  exact exists_congr (fun _ => (OwnerContract.dispatch_iff ..).symm)

theorem diagnostic (init : initialized) {code : Ptr} (err : OwnerWire.entry p s = .err code t) :
    OwnerFault.first (OwnerFault.checks r (clock s) (message s p [a,b,d] len)
      [owner s p a b d,margin s p a b d,target s p a b d]) = some (.custom code.toNat) ∧
      traceOf t = traceOf s ∧ OwnerReceipt.visible s (OwnerWire.entry p s) = s := by
  have visible : OwnerReceipt.visible s (OwnerWire.entry p s) = s := by rw [err];rfl
  rw [forwarded h.wire size tag (by simp)] at err
  exact and_assoc.mp ⟨BankOutcome.diagnostic agree init err,visible⟩

end Program.BankWireTriple
