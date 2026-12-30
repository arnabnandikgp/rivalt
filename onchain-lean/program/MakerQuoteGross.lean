import MakerQuoteAmount

namespace Program.MakerQuoteGross
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRule (Order base priced marginal cost)
open MakerQuoteReady (Admitted start)
open MakerRegionInput (ptr)
open MakerQuoteCheck (decidePrice)
variable {x : Bytes} {o : Order} {s : SvmState} {p side anchor : Ptr}

def run (p side anchor : Ptr) (x : Bytes) (o : Order) :=
  MakerQuoteMath.gross (ptr p (base o)) (UInt64.ofNat o.consumed) (UInt64.ofNat o.lots)
    (UInt64.ofNat (start x o)) (ptr p 190) side anchor

theorem prior (n m : Nat) (pos : 0 < m) :
    UInt64.ofNat n + UInt64.ofNat m - 1 = UInt64.ofNat (n+(m-1)) := by
  have e : m = (m-1)+1 := by omega
  conv => lhs; rw [e,UInt64.ofNat_add,← UInt64.add_assoc]
  rw [show UInt64.ofNat 1 = 1 by rfl,UInt64.add_sub_cancel,UInt64.ofNat_add]

theorem stop {α β : Type} {op : SolanaM α} (fail : op s = .err 6004 s)
    (k : α → SolanaM β) : (op >>= k) s = .err 6004 s := by
  simp only [Bind.bind,SolanaM.bind,fail]

variable (im : BytesAt s p x) (h : Admitted x o)
    (which : side.toNat = o.side) (face : anchor.toNat = o.anchor)

include im h which face in
theorem complete :
    run p side anchor x o s = if MakerQuoteRule.valid x o then
      .ok (UInt64.ofNat (cost x o o.lots).toNat) s else .err 6004 s := by
  have pos := h.positive
  have first := MakerQuoteCheck.run im h which face pos
  simp only [Nat.add_zero] at first
  have last := MakerQuoteCheck.run im h which face (show o.lots-1 < o.lots by omega)
  rw [run,MakerQuoteMath.gross,prior _ _ pos,prior _ _ pos]
  by_cases low : priced (marginal x o 0) = true
  case neg =>
    have no : ¬MakerQuoteRule.valid x o = true := fun e => low (MakerQuoteReady.criteria.mp e).2.1
    rw [decidePrice,ite_eq_right low] at first
    rw [stop first,ite_eq_right no]
  rw [decidePrice,ite_eq_left low] at first
  rw [MakerClock.bind first]
  by_cases high : priced (marginal x o (o.lots-1)) = true
  case neg =>
    have no : ¬MakerQuoteRule.valid x o = true := fun e => high (MakerQuoteReady.criteria.mp e).2.2
    rw [decidePrice,ite_eq_right high] at last
    rw [stop last,ite_eq_right no]
  have good := MakerQuoteReady.criteria.mpr ⟨h,low,high⟩
  rw [decidePrice,ite_eq_left high] at last
  have st : loadU64 (ptr p 190) 11 s = .ok (s.readU64 (ptr p 190+11)) s := rfl
  have tick : loadU64 (ptr p 190) 19 s = .ok (s.readU64 (ptr p 190+19)) s := rfl
  have beginAt := MakerQuoteAmount.unit im h (Nat.zero_le o.lots)
  simp only [Nat.add_zero] at beginAt
  have endAt := MakerQuoteAmount.unit im h (Nat.le_refl o.lots)
  have grid := MakerQuoteGrid.offsets im (MakerQuoteReady.width h) (MakerQuoteReady.ladder h)
  have a := grid (UInt64.ofNat o.consumed)
  have b := grid (UInt64.ofNat (o.consumed+o.lots))
  have cap := MakerQuoteReady.room h
  rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)] at a b
  rw [MakerClock.bind last,MakerClock.bind st,MakerClock.bind tick,MakerClock.bind beginAt,
    ← UInt64.ofNat_add,MakerClock.bind endAt,MakerClock.bind a,← UInt64.ofNat_add,
    MakerClock.bind b,ite_eq_left good]
  have amount := MakerQuoteAmount.computed x which face
  rw [← (MakerQuoteReady.reads h im).2,MakerQuoteWord.unsigned] at amount
  unfold MakerQuoteAmount.amount at amount
  obtain ⟨allow,out⟩ := MakerQuoteAmount.guard good
  rw [amount,allow,out]
  rfl

end Program.MakerQuoteGross
