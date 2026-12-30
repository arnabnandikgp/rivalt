import MakerQuoteResult

namespace Program.MakerQuoteCalculate
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRule (Order order base capacity)
open MakerQuoteInput (Input Values)
open MakerQuoteReady (Admitted)
open MakerRegionInput (ptr)
open MakerQuoteResult (Matches finish)
open MakerQuoteCapacity (Eligible)
variable {s : SvmState} {p a ix side lots inv used anchor : Ptr} {b r : Raw} {msg : Bytes}

def offer (shape a ix side lots inv used anchor : Ptr) : SolanaM Unit := do
  SolanaM.require (0 < anchor && anchor <= 1000000) 6004
  let ladder := if side == 0 then shape+237 else shape+45
  let available ← MakerQuote.capacity shape ladder side inv used
  SolanaM.require (0 < lots && lots <= available) 6004
  finish shape ladder a ix side lots inv used anchor available

theorem start (p a ix : Ptr) : MakerQuote.calculate (ptr p 190) a ix = (do
    MakerCurve.validate (ptr p 190)
    let side := (← loadU8 ix 117).toUInt64
    let lots ← loadU64 ix 118
    let inv ← loadU64 ix 126
    let used ← loadU64 ix 134
    let anchor ← loadU64 a 58
    offer (ptr p 190) a ix side lots inv used anchor) := by rfl

theorem refused (no : ¬Admitted b.data (order msg r)) :
    Matches s b r msg (.err 6004 s) := by
  have bad : ¬MakerQuoteRule.valid b.data (order msg r) = true :=
    fun good => no (MakerQuoteReady.criteria.mp good).1
  rw [Matches,ite_eq_right bad]

variable (h : Input s p a ix b r msg)
  (v : Values (order msg r) side lots inv used anchor)

include h v in
theorem offered (shape : MakerShape.Valid b.data 190) :
    Matches s b r msg (offer (ptr p 190) a ix side lots inv used anchor s) := by
  let o := order msg r
  have valid : (0 < anchor && anchor ≤ 1000000) = true ↔ 1 ≤ o.anchor ∧ o.anchor ≤ 1000000 := by
    simp only [Bool.and_eq_true,decide_eq_true_eq,UInt64.lt_iff_toNat_lt,
      UInt64.le_iff_toNat_le,v.anchorEq];rfl
  rw [offer,MakerQuoteSpace.test,MakerQuoteInput.grid v]
  split
  case isFalse no => exact refused (fun good => no (valid.mpr ⟨good.low,good.high⟩))
  next face =>
    obtain ⟨low,high⟩ := valid.mp face
    have space := MakerQuoteCapacity.complete h.book shape v.sideEq v.invEq v.usedEq
    by_cases ok : Eligible b.data o ∧ 0 < capacity b.data o
    case neg =>
      rw [ite_eq_right ok] at space
      rw [MakerQuoteGross.stop space]
      exact refused (fun g => ok ⟨⟨g.active,g.side,g.inventory,g.used⟩,Nat.lt_of_lt_of_le g.positive g.room⟩)
    rw [ite_eq_left ok] at space
    rw [MakerClock.bind space,MakerQuoteSpace.test]
    obtain ⟨⟨active,dir,inventory,used⟩,_⟩ := ok
    have small : capacity b.data o ≤ 100000000 := by
      rw [MakerQuoteRoom.exact]
      have bd := (MakerShape.bounded (MakerQuoteDepth.ladder shape o)).1
      omega
    have test : (0 < lots && lots ≤ UInt64.ofNat (capacity b.data o)) = true ↔
        0 < o.lots ∧ o.lots ≤ capacity b.data o := by
      simp only [Bool.and_eq_true,decide_eq_true_eq,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,
        UInt64.toNat_ofNat',v.lotsEq,Nat.mod_eq_of_lt (show capacity b.data o < 2^64 by omega)]
      rfl
    split
    · next qty =>
      obtain ⟨pos,room⟩ := test.mp qty
      exact MakerQuoteResult.complete h v ⟨shape,active,dir,low,high,inventory,used,pos,room⟩
    · next no => exact refused (fun g => no (test.mpr ⟨g.positive,g.room⟩))

include h in
theorem complete : Matches s b r msg (MakerQuote.calculate (ptr p 190) a ix s) := by
  rw [start]
  rcases MakerShapeFull.complete (k := 190) h.book h.size with ⟨shape,good⟩|⟨no,bad⟩
  · rw [MakerClock.bind good]
    exact offered h (MakerQuoteInput.values h) shape
  · rw [MakerQuoteGross.stop bad]
    exact refused fun g => no g.shape

end Program.MakerQuoteCalculate
