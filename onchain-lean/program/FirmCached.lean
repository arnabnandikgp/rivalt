import FirmInterval

namespace Program.FirmCached
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire FirmInterval
open MakerWire (row)

variable {s post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : FirmRule.Env} {keys : Nat → Key} {t : Terms}

/-- The link left to the structural writers. It relates the decoded terms
and the two cached words, without assuming anything about the new anchor. -/
def Cached (book : Raw) (t : Terms) :=
  bounds t = some ((word book 138).toNat,(word book 146).toNat)

theorem test {book : Raw} (h : Cached book t) (a : UInt64) :
    (word book 138 ≤ a ∧ a ≤ word book 146) ↔ Safe t a.toNat := by
  rw [UInt64.le_iff_toNat_le,UInt64.le_iff_toNat_le]
  exact tight h _

theorem committed (h : FirmBank.Context s p xs len e keys)
    (tag : FirmRoute.Select s p len xs true)
    (ok : FirmChange.entry p s = .ok () post)
    (init : Cached (row s p xs 1) t) :
    Cached (row post p xs 1) t ∧ Safe t (word (row post p xs 1) 130).toNat ∧
    (row post p xs 1).data.drop 187 = (row s p xs 1).data.drop 187 := by
  have receipt := FirmComplete.repriced h tag
  rw [ok,FirmComplete.Receipt] at receipt
  have fields := receipt.2.2.2.2.1
  have change := fields.2.2.2.2
  simp only [ite_true] at change
  obtain ⟨_,_,_,_,_,low,high,stable⟩ := change
  have fixed : Cached (row post p xs 1) t := by
    unfold Cached word
    rw [stable 138 8 (.inl (by decide)),stable 146 8 (.inl (by decide))]
    exact init
  exact ⟨fixed,(test fixed _).mp ⟨low,high⟩,fields.2.2.1⟩

end Program.FirmCached
