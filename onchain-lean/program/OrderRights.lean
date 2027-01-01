import OrderSigned

namespace Program.OrderRights
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Env Row Active Ready)
open OrderWrites (Written)
open OrderInput (Input)
open BankWire (message)
variable {s u : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {a b : Row} {e : Env}
    {rows : List Row}

/-- An occupied row contributes its full ID and held atoms. An inactive
row may have old bytes but contributes no current obligation. -/
structure Claim where
  id : UInt64
  held : Nat

def live (slots : Nat → Option Claim) : List Claim := (List.range 16).filterMap slots

def reserved (claims : List Claim) : Nat := (claims.map Claim.held).sum

def Indexed (page : Raw) (slots : Nat → Option Claim) : Prop :=
  ∀ i, i < 16 → ((slots i).isSome = true ↔ (Active page).testBit i = true)

theorem empty {slots : Nat → Option Claim} (layout : Indexed b.raw slots)
    (mask : Active b.raw = 0) : live slots = [] := by
  apply List.eq_nil_iff_forall_not_mem.mpr
  intro claim member
  obtain ⟨i,m,ok⟩ := List.mem_filterMap.mp member
  have occupied := (layout i (List.mem_range.mp m)).mp (by rw [ok];rfl)
  simp [mask] at occupied

/-- This is a storage invariant, never an extra runtime check.
The entire list of outstanding claims, including zero-reserve orders,
is preserved when the indexed page is removed. -/
theorem unaffected {slots : Nat → Option Claim} (layout : Indexed b.raw slots)
    (rest : List Claim) (ready : Ready e a b) :
    live slots ++ rest = rest ∧ (live slots ++ rest).length = rest.length ∧
      reserved (live slots ++ rest) = reserved rest := by
  rw [empty layout ready.2.2.2.1.2.2.2]
  exact ⟨rfl,rfl,rfl⟩

theorem receipt (q : Input s p len xs e rows)
    (op : OrderClose.run p e.height s = .ok () u) :
    ∃ a b, rows = [a,b] ∧ OrderRule.close e (message s p xs len) rows = some (OrderRule.output a b) ∧
      Ready e a b ∧ Written s u (accPtr p xs 0) (accPtr p xs 1) (a.funds+b.funds) ∧
      (u.readU64 (accPtr p xs 0+72)).toNat = a.funds.toNat+b.funds.toNat ∧
      ∀ slots, Indexed b.raw slots → live slots = [] := by
  obtain ⟨a,b,eq,sel,ready,writes⟩ := OrderSigned.committed q op
  refine ⟨a,b,eq,(OrderRule.commit ..).mpr ⟨a,b,eq,sel,ready,rfl⟩,ready,writes,?_,?_⟩
  · rw [writes.paid,OrderRule.sum ready.2.2.2.2]
  · exact fun _ index => empty index ready.2.2.2.1.2.2.2

theorem topLevel (q : Input s p len xs e rows) (depth : e.height ≠ 1) :
    OrderRule.close e (message s p xs len) rows = none ∧
      ∃ code st, OrderClose.run p e.height s = .err code st ∧ traceOf st = traceOf s ∧
        OwnerReceipt.visible s (OrderClose.run p e.height s) = s := by
  have none : OrderRule.close e (message s p xs len) rows = none := by
    cases op : OrderRule.close e (message s p xs len) rows with
    | none => rfl
    | some result =>
      obtain ⟨_,_,_,_,ready,_⟩ := (OrderRule.commit ..).mp op
      exact (depth ready.2.2.2.1.2.2.1).elim
  exact ⟨none,(OrderSigned.refused q).mp none⟩

end Program.OrderRights
